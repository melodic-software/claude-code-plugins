from __future__ import annotations

import json
import re
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass, replace
from datetime import datetime
from typing import Any, TypeGuard, cast

import babysit_lane_binding as lane_binding
import babysit_merge_settings as settings
from diff_risk import LONG_LINE_BYTES, Floor, LaneEvidence, glob_match

_time = lane_binding._time

LANES: dict[str, tuple[str, tuple[str, ...]]] = {
    lane: (caller, status)
    for lane, (caller, status, _) in settings.load().review_lane_checks.items()
}


CALLER_JOBS: dict[str, frozenset[str]] = {
    lane: frozenset(name.split(" / ", 1)[0] for name in jobs)
    for lane, (_, jobs) in LANES.items()
}


def lane_of_job(name: Any) -> str:
    return next((lane for lane, (_, jobs) in LANES.items() if name in jobs), "")


LANE_SOURCE_PREFIXES = (
    ".github/workflows/",
    "docs/standards/",
    "docs/review/",
    "docs/contracts/instruction-exception-register/",
    "docs/contracts/untrusted-content/",
    "docs/conventions/instruction-exception-register/",
    "docs/conventions/untrusted-content/",
    ".claude-lane/",
)
LANE_SOURCE_SEGMENT = ".claude"
LANE_SOURCE_NAMES = (
    ".mcp.json",
    "CLAUDE.md",
    "CLAUDE.local.md",
    "AGENTS.md",
    "REVIEW.md",
    ".gitattributes",
)

MAIN_REVIEW_WORKFLOW = ".github/workflows/pr-review-main.yml"
MAIN_REVIEW_PREFIX = "pr-review-main"
MAIN_REVIEW_SCHEMA = 1
MAIN_REVIEW_TITLE = "PR Review Main"
MAIN_REVIEW_PENDING = "main-review-pending"
REQUIRE_CHECKS_WORKFLOW = ".github/workflows/pr-require-checks.yml"


def main_review_title(pr: int, head: str) -> str:
    return f"{MAIN_REVIEW_TITLE} #{pr} {head}"


def main_review_pending(head: str, context: Mapping[str, Any] | None) -> bool:
    if not isinstance(context, Mapping):
        return False
    pr, branch = context.get("pr"), context.get("branch")
    listed: dict[str, list[Mapping[str, Any]]] = {
        key: [cast(Mapping[str, Any], run) for run in runs if isinstance(run, Mapping)]
        if isinstance(runs := context.get(key), list | tuple)
        else []
        for key in ("require_runs", "review_runs")
    }
    require = [
        run
        for run in listed["require_runs"]
        if run.get("path") == REQUIRE_CHECKS_WORKFLOW
        and run.get("event") == "pull_request"
        and run.get("head_sha") == head
        and isinstance(run.get("id"), int)
    ]
    if require and max(require, key=_run_order).get("status") != "completed":
        return True
    if not _count(pr):
        return False
    return any(
        run.get("path") == MAIN_REVIEW_WORKFLOW
        and run.get("event") == "workflow_run"
        and run.get("head_branch") == branch
        and run.get("display_title") == main_review_title(pr, head)
        and run.get("status") != "completed"
        for run in listed["review_runs"]
    )


def main_review_check(lane: str) -> str:
    return f"{MAIN_REVIEW_PREFIX}: {lane}"


def main_review_name(lane: str, pr: int, tree: str) -> str:
    return f"{MAIN_REVIEW_PREFIX}-{lane}-{pr}-{tree}"


WORKFLOW_PATH_RE = re.compile(r"^\.github/workflows/([a-z0-9][a-z0-9_-]*)\.yml$")
REVIEW_CALLERS = frozenset(path for path, _ in LANES.values() if path)
WORKFLOW_KEYS = frozenset(
    {"name", "run-name", "on", "permissions", "env", "defaults", "concurrency", "jobs"}
)
JOB_KEYS = frozenset(
    {
        "name",
        "permissions",
        "needs",
        "if",
        "runs-on",
        "snapshot",
        "environment",
        "concurrency",
        "outputs",
        "env",
        "defaults",
        "steps",
        "timeout-minutes",
        "strategy",
        "continue-on-error",
        "container",
        "services",
        "uses",
        "with",
    }
)
DENIED_TRIGGERS = frozenset({"pull_request_target", "workflow_run", "workflow_call"})
SECRETS_RE = re.compile(r"\bsecrets\b", re.IGNORECASE)
GITHUB_TOKEN_SECRET_RE = re.compile(r"\bsecrets\.github_token\b", re.IGNORECASE)
WORKFLOW_DENIED_TEXT_RE = re.compile(
    r"id-token|pull_request_target|workflow_run|workflow_call"
    r"|:\s*['\"]?write(?:-all)?['\"]?\s*(?:[,}\]#]|$)",
    re.IGNORECASE | re.MULTILINE,
)

RECORD_TITLE = "claude-lane-review-complete"
_SHA = r"[0-9a-f]{40}"
_COUNT = r"\d{1,6}"
RECORD_RE = re.compile(
    rf"^{RECORD_TITLE} lane=(?P<lane>[\w-]+) sha=(?P<sha>{_SHA}) "
    rf"(?:findings=(?P<n>{_COUNT}) inline=(?P<k>{_COUNT}) "
    rf"scope=(?:(?P<whole>whole)|incremental since=(?P<since>{_SHA}))"
    rf"|skip=no-change through=(?P<through>{_SHA})"
    rf"|skip=(?P<skip>[\w-]+))"
    rf"(?: account=fallback)?$"
)
SHA_RE = re.compile(rf"^{_SHA}$")
HUNK_HEADER_RE = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")
LANE_OUTCOME_MARKER = "lane-outcome "
LANE_OUTCOME_MAX = 1224
RATE_LIMIT_FAILURE_RE = re.compile(r"(?<![\w-])failure-class=rate-limit(?![\w-])")


def record_class(message: str) -> str | None:
    at = message.find(LANE_OUTCOME_MARKER)
    if at < 0:
        return None
    start = at + len(LANE_OUTCOME_MARKER)
    try:
        value, _ = json.JSONDecoder().raw_decode(
            message[start : start + LANE_OUTCOME_MAX]
        )
    except ValueError:
        return None
    if not isinstance(value, dict) or value.get("v") != 1:
        return None
    found = value.get("class")
    return found if isinstance(found, str) else None


def _rate_limited(message: str) -> bool:
    return (
        record_class(message) == "rate-limit"
        or RATE_LIMIT_FAILURE_RE.search(message) is not None
    )


AUTH_FAILURE_RE = re.compile(r"(?P<lane>[\w-]+): failure-class=auth: ")
PUBLISH_RATE_LIMIT_RE = re.compile(
    r"(?P<lane>[\w-]+): failure-class=publish-failed: [^(\n]*"
    r"\((?:API rate limit exceeded|You have exceeded a secondary rate limit)\b"
)
INSTALL_FAILED = "install-failed"
INSTALL_FAILURE_RE = re.compile(
    rf"(?P<lane>[\w-]+): failure-class={re.escape(INSTALL_FAILED)}: "
)
NO_OUTCOME = "no-outcome"
TIMEOUT = "timeout"
NO_OUTCOME_RE = re.compile(
    rf"(?P<lane>[\w-]+): failure-class="
    rf"(?:{re.escape(NO_OUTCOME)}|{re.escape(TIMEOUT)}): "
)
LOST = "lost"
LOST_CONCLUSIONS = frozenset({"cancelled", "timed_out", "startup_failure"})
KILL_SWITCH_JOBS = frozenset({"Kill Switch", "kill-switch", "Check Kill Switch"})
KILL_SWITCH_NOTICE_RE = {
    "claude-review": re.compile(r"a kill switch stops this review \("),
    "claude-security-review": re.compile(
        r"a kill switch stops this security review \("
    ),
}
UPSTREAM_DEGRADED = "upstream-degraded"
UPSTREAM_STOP_RE = {
    "claude-review": re.compile(r"an upstream outage stops this review \("),
    "claude-security-review": re.compile(
        r"an upstream outage stops this security review \("
    ),
}
MARKER_AUTHOR = "github-actions[bot]"
MARKER_RE = re.compile(
    rf"^<!-- claude-lane-reviewed-head lane=([\w-]+) sha=({_SHA}) -->$"
)
CLAUDE_APP_LOGINS = frozenset({"claude", "claude[bot]"})
LANE_TAG_RE = re.compile(r"^\s*`?claude-lane: ([\w-]+)`?\s*$", re.MULTILINE)
ACTIONS_LOGINS = frozenset({"github-actions", "github-actions[bot]"})
LANE_AUTHORS = ACTIONS_LOGINS | CLAUDE_APP_LOGINS


def _marker(body: str) -> re.Match[str] | None:
    return MARKER_RE.match(body.split("\n", 1)[0].rstrip("\r"))


def _footer_lane(body: str) -> str | None:
    lines = [line for line in body.splitlines() if line.strip()]
    tag = LANE_TAG_RE.fullmatch(lines[-1]) if lines else None
    return tag[1] if tag else None


def _actions_verdict(record: Mapping[str, Any], view: Mapping[str, Any]) -> bool | None:
    verdict = record.get(lane_binding.VERDICT)
    if isinstance(verdict, bool):
        return verdict
    if lane_binding.binding_of(view.get("body")) is None:
        return lane_binding.legacy_counts(view)
    return None


def _lane_comment(
    lane: str,
    login: object,
    record: Mapping[str, Any],
    view: Mapping[str, Any],
    posted: bool = False,
) -> bool:
    body = str(view.get("body") or "")
    if login in CLAUDE_APP_LOGINS:
        tag = LANE_TAG_RE.search(body)
        return tag is None or tag[1] == lane
    if login not in ACTIONS_LOGINS or _footer_lane(body) != lane:
        return False
    return posted or _actions_verdict(record, view) is True


def _lane_body(login: object, body: str) -> str:
    return lane_binding.without_binding(body) if login in ACTIONS_LOGINS else body


SEVERITY_LANE = "claude-security-review"
SEVERITY_RE = re.compile(
    r"^\s*`?severity: (CRITICAL|IMPORTANT|SUGGESTION)`?\s*$", re.MULTILINE
)
SUMMARY_CRITICAL_RE = re.compile(
    r"^\s*`?critical-findings: (\d{1,6})`?\s*$", re.MULTILINE
)
MAX_CHAIN = 100
SKIP_HOPS = 10


@dataclass(frozen=True)
class _Record:
    sha: str
    findings: int | None = None
    inline: int = 0
    whole: bool = False
    since: str | None = None
    through: str | None = None
    skip: str | None = None
    completed: datetime | None = None


class UnboundError(Exception):
    def __init__(self, reason: str) -> None:
        super().__init__(reason)
        self.reason = reason


Unbound = UnboundError


@dataclass(frozen=True)
class BindRequest:
    head_sha: Any
    runs: Any
    comments: Any
    threads: Any
    is_human: Callable[[Any], bool]
    changed_paths: Sequence[str] | None
    floor: Floor
    retargeted_at: str | None = None
    head_file: Callable[[str, str], str | None] | None = None
    base_sha: str | None = None
    main_reviews: Sequence[Mapping[str, Any]] | None = None
    main_context: Mapping[str, Any] | None = None


@dataclass(frozen=True)
class _EvidenceScope:
    head: Any
    runs: Any
    comments: Any
    threads: Any
    is_human: Callable[[Any], bool]
    head_file: Callable[[str, str], str | None] | None
    after: datetime | None = None


@dataclass(frozen=True)
class _ChainContext:
    lane: str
    lane_runs: list[Mapping[str, Any]]
    seen: set[str]
    posted: Poster
    after: datetime | None = None


@dataclass(frozen=True)
class RerunPair:
    first: Mapping[str, Any]
    sha: str | None = None
    second: Mapping[str, Any] | None = None
    posted: Poster | None = None


@dataclass(frozen=True)
class PostedWindow:
    since: Any
    until: Any = None


@dataclass(frozen=True)
class _GateRule:
    conclusion: str
    level: str
    patterns: Mapping[str, re.Pattern[str]]


@dataclass(frozen=True)
class _FindingsInput:
    lane: str
    lane_runs: list[Mapping[str, Any]]
    scope: _EvidenceScope
    claimed: set[str]
    reviewed: str
    chain: Sequence[_Record]
    summaries: Sequence[tuple[datetime | None, str]] = ()
    revisions: Sequence[tuple[datetime, str]] = ()


def bind(request: BindRequest) -> tuple[LaneEvidence, ...]:
    head_sha = request.head_sha
    changed_paths = request.changed_paths
    retargeted_at = request.retargeted_at
    scope = _EvidenceScope(
        head=head_sha,
        runs=request.runs,
        comments=request.comments,
        threads=request.threads,
        is_human=request.is_human,
        head_file=request.head_file,
    )
    try:
        if not isinstance(head_sha, str) or not SHA_RE.match(head_sha):
            raise Unbound("bad-head")
        after = None if retargeted_at is None else _time(retargeted_at)
        if retargeted_at is not None and after is None:
            raise Unbound("evidence-error")
        if not isinstance(changed_paths, list | tuple):
            raise Unbound("changed-files-unread")
        scoped = replace(scope, after=after)
        if needs_main_review(
            changed_paths, request.head_file, request.base_sha, request.floor
        ):
            return tuple(
                _main_lane(lane, request.main_reviews, request.main_context, scoped)
                for lane in LANES
            )
        claimed: set[str] = set()
        return tuple(_bind_lane(lane, scoped, claimed) for lane in LANES)
    except Exception as exc:
        reason = exc.reason if isinstance(exc, Unbound) else "evidence-error"
        return tuple(_unbound(lane, reason, scope) for lane in LANES)


def needs_main_review(
    changed_paths: Sequence[str] | None,
    head_file: Callable[[str, str], str | None] | None,
    base_sha: str | None,
    floor: Floor,
) -> bool:
    if not isinstance(changed_paths, list | tuple):
        return True
    sources = [path for path in changed_paths if lane_source(path)]
    return not all(_readonly_candidate(path, floor) for path in sources) or not all(
        readonly_workflow(path, head_file, base_sha, floor) for path in sources
    )


def _main_lane(
    lane: str,
    records: Sequence[Mapping[str, Any]] | None,
    context: Mapping[str, Any] | None,
    scope: _EvidenceScope,
) -> LaneEvidence:
    head = scope.head
    try:
        found = _main_bound(lane, head, records, context, scope.after)
    except Exception:
        found = None
    recorded = _recorded_critical(lane, context)
    reason = "lane-source-changed"
    if found is None and (stop := _head_stop(lane, context)):
        reason = f"main-review-stop:{stop}"
    elif found is None and main_review_pending(head, context):
        return LaneEvidence(lane, False, MAIN_REVIEW_PENDING, None, False, None)
    if lane != SEVERITY_LANE:
        if found is None or recorded is None:
            return _unbound(lane, reason, scope)
        return LaneEvidence(lane, True, None, found[0], False, None)
    left = _carried_blocking(scope)
    if found is None or recorded is None:
        held = max(left or 0, recorded or 0)
        return LaneEvidence(lane, False, reason, None, False, held or None)
    findings, critical = found
    blocking = max(critical, left or 0)
    return LaneEvidence(lane, True, None, max(findings, blocking), False, blocking)


def _head_stop(lane: str, context: Mapping[str, Any] | None) -> str | None:
    found = context.get("head_stops") if isinstance(context, Mapping) else None
    stops = found.get(lane) if isinstance(found, Mapping) else None
    if not isinstance(stops, list | tuple):
        return None
    return next((each for each in stops if isinstance(each, str) and each), None)


def _recorded_critical(lane: str, context: Mapping[str, Any] | None) -> int | None:
    found = context.get("carried_critical") if isinstance(context, Mapping) else None
    value = found.get(lane) if isinstance(found, Mapping) else None
    return value if _count(value) else None


def _main_bound(
    lane: str,
    head: str,
    records: Sequence[Mapping[str, Any]] | None,
    context: Mapping[str, Any] | None,
    after: datetime | None = None,
) -> tuple[int, int] | None:
    if not isinstance(records, list | tuple) or not isinstance(context, Mapping):
        return None
    found = [
        (*each, record["run"])
        for record in records
        if (each := _main_review_counted(lane, record, context)) is not None
    ]
    head_records = context.get("head_records")
    recorded = head_records.get(lane) if isinstance(head_records, Mapping) else None
    if not isinstance(recorded, list | tuple):
        return None
    if not any(
        done
        and verdict["head_sha"] == head
        and [verdict["findings"], verdict["critical"]] in [list(r) for r in recorded]
        and _created_after(run, after)
        for verdict, done, run in found
    ):
        return None
    counted = [verdict for verdict, _, _ in found]
    return (
        max(verdict["findings"] for verdict in counted),
        max(verdict["critical"] for verdict in counted),
    )


def _count(value: Any) -> TypeGuard[int]:
    return (
        isinstance(value, int) and not isinstance(value, bool) and 0 <= value <= 10**6
    )


def _main_review_counted(
    lane: str, record: Any, context: Mapping[str, Any]
) -> tuple[Mapping[str, Any], bool] | None:
    repo, pr, tree, branch = (context.get(k) for k in ("repo", "pr", "tree", "branch"))
    if not (
        isinstance(repo, str)
        and repo
        and _count(pr)
        and isinstance(tree, str)
        and SHA_RE.match(tree)
        and isinstance(branch, str)
        and branch
        and isinstance(record, Mapping)
        and record.get("lane") == lane
    ):
        return None
    artifact, run, verdict = (record.get(k) for k in ("artifact", "run", "verdict"))
    if not (
        isinstance(artifact, Mapping)
        and isinstance(run, Mapping)
        and isinstance(verdict, Mapping)
    ):
        return None
    source = artifact.get("workflow_run")
    run_id = run.get("id")
    head_sha = run.get("head_sha")
    if not (
        artifact.get("name") == main_review_name(lane, pr, tree)
        and artifact.get("expired") is not True
        and isinstance(source, Mapping)
        and isinstance(run_id, int)
        and not isinstance(run_id, bool)
        and source.get("id") == run_id
        and run.get("path") == MAIN_REVIEW_WORKFLOW
        and run.get("event") == "workflow_run"
        and run.get("head_branch") == branch
        and _full_name(run.get("repository")) == repo
        and _full_name(run.get("head_repository")) == repo
        and isinstance(head_sha, str)
        and SHA_RE.match(head_sha)
        and record.get("on_branch") is True
    ):
        return None
    done = run.get("status") == "completed" and run.get("conclusion") == "success"
    findings, critical = verdict.get("findings"), verdict.get("critical")
    reviewed = verdict.get("head_sha")
    longest = verdict.get("max_line_bytes")
    if not (
        _count(longest)
        and longest <= LONG_LINE_BYTES
        and verdict.get("schema") == MAIN_REVIEW_SCHEMA
        and verdict.get("lane") == lane
        and verdict.get("pr") == pr
        and verdict.get("tree") == tree
        and isinstance(reviewed, str)
        and SHA_RE.match(reviewed)
        and _count(findings)
        and _count(critical)
        and critical <= findings
    ):
        return None
    return verdict, done


def _full_name(repository: Any) -> Any:
    return repository.get("full_name") if isinstance(repository, Mapping) else None


def lane_source(path: Any) -> bool:
    if not isinstance(path, str):
        return True
    parts = path.split("/")
    return (
        f"{path}/".startswith(LANE_SOURCE_PREFIXES)
        or LANE_SOURCE_SEGMENT in parts
        or parts[-1] in LANE_SOURCE_NAMES
    )


def _readonly_candidate(path: Any, floor: Floor) -> bool:
    return (
        isinstance(path, str)
        and bool(WORKFLOW_PATH_RE.match(path))
        and path not in REVIEW_CALLERS
        and not any(glob_match(glob, path) for glob in floor.all)
    )


def readonly_workflow(
    path: str,
    head_file: Callable[[str, str], str | None] | None,
    base_sha: str | None,
    floor: Floor,
) -> bool:
    if not _readonly_candidate(path, floor) or head_file is None:
        return False
    if not isinstance(base_sha, str) or not SHA_RE.match(base_sha):
        return False
    try:
        text = head_file(path, base_sha)
    except Exception:
        return False
    named = WORKFLOW_PATH_RE.match(path)
    if text is None or named is None:
        return False
    return isinstance(text, str) and _readonly_workflow_text(text, named[1])


WORKFLOW_NAME_WORDS = {
    "acl": "ACL",
    "api": "API",
    "ci": "CI",
    "cli": "CLI",
    "dotnet": ".NET",
    "editorconfig": "EditorConfig",
    "markdownlint": "markdownlint",
    "nuget": "NuGet",
    "oidc": "OIDC",
    "pr": "PR",
    "psscriptanalyzer": "PSScriptAnalyzer",
    "wip": "WIP",
    "yq": "yq",
}


def workflow_display_name(stem: str) -> str:
    return " ".join(
        WORKFLOW_NAME_WORDS.get(word, word.capitalize()) for word in stem.split("-")
    )


def _parse_plain_yaml_mapping(text: str, yaml: Any) -> dict[str, Any] | None:
    try:
        for event in yaml.parse(text, Loader=yaml.SafeLoader):
            if (
                isinstance(event, yaml.AliasEvent)
                or getattr(event, "anchor", None)
                or getattr(event, "tag", None) is not None
            ):
                return None
            if isinstance(event, yaml.DocumentStartEvent) and (
                event.version or event.tags
            ):
                return None
        return _yaml_mapping(yaml.compose(text, Loader=yaml.SafeLoader), yaml)
    except Exception:
        return None


def _readonly_jobs_ok(job_map: dict[str, Any], default: Any, yaml: Any) -> bool:
    for job in job_map.values():
        keys = _yaml_mapping(job, yaml)
        if keys is None or not set(keys) <= JOB_KEYS:
            return False
        own = keys.get("permissions")
        if own is None and default is None:
            return False
        if own is not None and not _readonly_permissions(own, yaml):
            return False
    return True


def _readonly_workflow_text(text: str, stem: str) -> bool:
    try:
        import yaml
    except ImportError:
        return False
    if WORKFLOW_DENIED_TEXT_RE.search(text) or _mentions_secrets(text):
        return False
    top = _parse_plain_yaml_mapping(text, yaml)
    if top is None or not set(top) <= WORKFLOW_KEYS:
        return False
    name, on, jobs = top.get("name"), top.get("on"), top.get("jobs")
    if not isinstance(name, yaml.ScalarNode) or name.value not in (
        stem,
        workflow_display_name(stem),
    ):
        return False
    triggers = _yaml_names(on, yaml)
    if not triggers or {t.casefold() for t in triggers} & DENIED_TRIGGERS:
        return False
    default = top.get("permissions")
    if default is not None and not _readonly_permissions(default, yaml):
        return False
    job_map = _yaml_mapping(jobs, yaml)
    return bool(job_map) and _readonly_jobs_ok(job_map, default, yaml)


def _mentions_secrets(text: str) -> bool:
    return bool(SECRETS_RE.search(GITHUB_TOKEN_SECRET_RE.sub("", text)))


def _yaml_mapping(node: Any, yaml: Any) -> dict[str, Any] | None:
    if not isinstance(node, yaml.MappingNode):
        return None
    _check_yaml_tree(node, yaml)
    return {key.value: value for key, value in node.value}


def _check_yaml_tree(node: Any, yaml: Any) -> None:
    if isinstance(node, yaml.ScalarNode):
        if _mentions_secrets(str(node.value)):
            raise ValueError("secrets")
        return
    if isinstance(node, yaml.SequenceNode):
        for item in node.value:
            _check_yaml_tree(item, yaml)
        return
    if not isinstance(node, yaml.MappingNode):
        raise ValueError("node")
    seen: set[str] = set()
    for key, value in node.value:
        if not isinstance(key, yaml.ScalarNode):
            raise ValueError("key")
        folded = str(key.value).casefold()
        if key.value == "<<" or folded in seen:
            raise ValueError("key")
        seen.add(folded)
        _check_yaml_tree(key, yaml)
        _check_yaml_tree(value, yaml)


def _yaml_names(node: Any, yaml: Any) -> list[str]:
    if isinstance(node, yaml.ScalarNode):
        return [str(node.value)] if node.value else []
    if isinstance(node, yaml.SequenceNode):
        items = node.value
        if all(isinstance(item, yaml.ScalarNode) for item in items):
            return [str(item.value) for item in items]
        return []
    if isinstance(node, yaml.MappingNode):
        return [str(key.value) for key, _ in node.value]
    return []


def _readonly_permissions(node: Any, yaml: Any) -> bool:
    if isinstance(node, yaml.ScalarNode):
        return node.value == "read-all"
    if not isinstance(node, yaml.MappingNode):
        return False
    for key, value in node.value:
        if not isinstance(value, yaml.ScalarNode) or value.value not in (
            "read",
            "none",
        ):
            return False
        if str(key.value).casefold() == "id-token" and value.value != "none":
            return False
    return True


def _lane_findings(
    lane: str,
    lane_runs: list[Mapping[str, Any]],
    scope: _EvidenceScope,
    claimed: set[str],
    newest_only: bool = True,
) -> tuple[int, bool, int]:
    reviewed, chain = _resolve(
        lane,
        scope.head,
        lane_runs,
        _poster(scope.comments, scope.threads),
        scope.after,
    )
    marker = _require_marker(lane, scope.head, scope.comments, newest_only)
    _require_marked_runs(lane, lane_runs, scope.comments)
    return _open_findings(
        _FindingsInput(
            lane=lane,
            lane_runs=lane_runs,
            scope=scope,
            claimed=claimed,
            reviewed=reviewed,
            chain=chain,
            summaries=[(None, marker), *_summary_comments(lane, scope.comments)],
            revisions=_marker_revisions(lane, scope.comments),
        )
    )


def _bind_lane(
    lane: str,
    scope: _EvidenceScope,
    claimed: set[str],
) -> LaneEvidence:
    try:
        lane_runs = _lane_runs(lane, scope.runs)
        count, clears, critical = _lane_findings(lane, lane_runs, scope, claimed)
    except Unbound as exc:
        return _unbound(lane, exc.reason, scope)
    blocking = critical if lane == SEVERITY_LANE else None
    return LaneEvidence(lane, True, None, count, clears, blocking)


def _unbound(
    lane: str,
    reason: str,
    scope: _EvidenceScope,
) -> LaneEvidence:
    carried = _carried_blocking(scope) if lane == SEVERITY_LANE else None
    return LaneEvidence(lane, False, reason, None, False, carried or None)


def _carried_blocking_for_sha(
    sha: str,
    lane_runs: list[Mapping[str, Any]],
    scope: _EvidenceScope,
) -> int | None:
    try:
        _, _, critical = _lane_findings(
            SEVERITY_LANE,
            lane_runs,
            replace(scope, head=sha, after=None),
            set(),
            newest_only=False,
        )
    except Exception:
        return None
    return critical


def _carried_blocking(scope: _EvidenceScope) -> int | None:
    try:
        lane_runs = _lane_runs(SEVERITY_LANE, scope.runs)
        ordered = sorted(lane_runs, key=_run_order, reverse=True)
        heads = [scope.head, *dict.fromkeys(item["head_sha"] for item in ordered)]
    except Exception:
        return None
    for sha in dict.fromkeys(h for h in heads if isinstance(h, str)):
        critical = _carried_blocking_for_sha(sha, lane_runs, scope)
        if critical is not None:
            return critical
    return None


def _run_order(item: Mapping[str, Any]) -> tuple[str, int]:
    return str(item.get("created_at") or ""), item["id"]


def _lane_runs(lane: str, runs: Sequence[Mapping[str, Any]]) -> list[Mapping[str, Any]]:
    path = LANES[lane][0]
    if not isinstance(runs, list | tuple):
        raise Unbound("evidence-error")
    selected = []
    for item in runs:
        if not isinstance(item, Mapping):
            raise Unbound("evidence-error")
        if item.get("path") != path or item.get("event") != "pull_request":
            continue
        if not isinstance(item.get("id"), int) or not isinstance(
            item.get("head_sha"), str
        ):
            raise Unbound("evidence-error")
        selected.append(item)
    return selected


Poster = Callable[[str, str, Any, Any], bool]


def _resolve(
    lane: str,
    head: str,
    lane_runs: list[Mapping[str, Any]],
    posted: Poster,
    after: datetime | None,
) -> tuple[str, list[_Record]]:
    rec = _bound_record(lane, head, lane_runs, posted, after)
    ctx = _ChainContext(lane, lane_runs, {head}, posted, after)
    if rec.skip is not None:
        raise Unbound("skip-not-no-change")
    if rec.through is not None:
        rec = _skip_target(rec.through, ctx)
    reviewed = rec.sha
    chain = [rec]
    for _ in range(MAX_CHAIN):
        if rec.whole:
            return reviewed, chain
        if rec.since is None:
            raise Unbound("incremental-gap")
        rec = _link(rec.since, ctx)
        if rec.skip is not None:
            raise Unbound("incremental-gap")
        if rec.through is not None:
            rec = _skip_target(rec.through, ctx)
        chain.append(rec)
    raise Unbound("incremental-gap")


def _skip_target(sha: str, ctx: _ChainContext) -> _Record:
    for _ in range(SKIP_HOPS):
        rec = _link(sha, ctx)
        if rec.skip is not None:
            raise Unbound("skip-not-no-change")
        if rec.through is None:
            return rec
        sha = rec.through
    raise Unbound("incremental-gap")


def _link(sha: str, ctx: _ChainContext) -> _Record:
    if sha in ctx.seen:
        raise Unbound("incremental-gap")
    ctx.seen.add(sha)
    try:
        return _bound_record(ctx.lane, sha, ctx.lane_runs, ctx.posted, ctx.after)
    except Unbound as exc:
        if exc.reason in {
            "base-retargeted",
            "count-inconsistent",
            "evidence-error",
            "evidence-missing",
        }:
            raise
        raise Unbound("incremental-gap") from exc


def _created_after(run: Mapping[str, Any], after: datetime | None) -> bool:
    if after is None:
        return True
    created = _time(run.get("created_at"))
    return created is not None and created > after


def _verified_latest_attempt(
    lane: str, sha: str, newest: Mapping[str, Any], posted: Poster
) -> Mapping[str, Any]:
    latest_n = newest.get("run_attempt")
    if not isinstance(latest_n, int) or isinstance(latest_n, bool) or latest_n < 1:
        raise Unbound("evidence-error")
    attempts = _attempts(newest)
    latest = attempts.get(latest_n)
    if latest is None:
        raise Unbound("evidence-missing")
    if max(attempts) != latest_n:
        raise Unbound("evidence-error")
    if (
        latest.get("status") != "completed"
        or latest.get("conclusion") != "success"
        or latest.get("head_sha") != sha
    ):
        raise Unbound("run-not-success")
    if latest_n > 1:
        first = attempts.get(1)
        if latest_n > 2:
            raise Unbound("rerun-not-allowed")
        if first is None:
            raise Unbound("evidence-missing")
        if not rerun_binds(lane, newest["id"], RerunPair(first, sha, latest, posted)):
            raise Unbound("rerun-not-allowed")
    return latest


def _bound_record(
    lane: str,
    sha: str,
    lane_runs: list[Mapping[str, Any]],
    posted: Poster,
    after: datetime | None = None,
) -> _Record:
    at_sha = [item for item in lane_runs if item["head_sha"] == sha]
    if not at_sha:
        raise Unbound("no-run")
    newest = max(at_sha, key=_run_order)
    if not _created_after(newest, after):
        raise Unbound("base-retargeted")
    if newest.get("status") != "completed" or newest.get("conclusion") != "success":
        raise Unbound("run-not-success")
    latest = _verified_latest_attempt(lane, sha, newest, posted)
    job = _lane_job(lane, newest["id"], latest)
    if job.get("conclusion") != "success" or job.get("head_sha") != sha:
        raise Unbound("run-not-success")
    rec = _record(lane, sha, job)
    if rec is None:
        raise Unbound("no-record")
    if rec.findings is not None and rec.findings < rec.inline:
        raise Unbound("count-inconsistent")
    return rec


def _attempts(item: Mapping[str, Any]) -> dict[int, Mapping[str, Any]]:
    attempts = item.get("attempts")
    if not isinstance(attempts, list | tuple):
        raise Unbound("evidence-missing")
    by_n: dict[int, Mapping[str, Any]] = {}
    for attempt in attempts:
        if not isinstance(attempt, Mapping):
            raise Unbound("evidence-error")
        n = attempt.get("run_attempt")
        if not isinstance(n, int) or n in by_n or attempt.get("id") != item["id"]:
            raise Unbound("evidence-error")
        by_n[n] = attempt
    return by_n


def _lane_job(lane: str, run_id: int, attempt: Mapping[str, Any]) -> Mapping[str, Any]:
    jobs = attempt.get("jobs")
    if not isinstance(jobs, list | tuple):
        raise Unbound("evidence-missing")
    matches = [
        job
        for job in jobs
        if isinstance(job, Mapping) and lane_of_job(job.get("name")) == lane
    ]
    if not matches:
        raise Unbound("no-lane-job" if jobs else "evidence-missing")
    if len(matches) > 1:
        raise Unbound("record-malformed")
    job = matches[0]
    _require_attempt_job(job, run_id, attempt)
    return job


def _require_attempt_job(
    job: Mapping[str, Any], run_id: int, attempt: Mapping[str, Any]
) -> None:
    if job.get("run_id") != run_id or job.get("run_attempt") != attempt.get(
        "run_attempt"
    ):
        raise Unbound("evidence-error")
    if not isinstance(job.get("annotations"), list | tuple):
        raise Unbound("evidence-missing")


def _messages(job: Mapping[str, Any], level: str) -> list[str]:
    return [
        str(a.get("message") or "")
        for a in job["annotations"]
        if isinstance(a, Mapping) and a.get("annotation_level") == level
    ]


def _failures(job: Mapping[str, Any]) -> list[str]:
    return _messages(job, "failure")


def _lane_line(pattern: re.Pattern[str], lane: str, message: str) -> bool:
    found = pattern.match(message)
    return found is not None and found["lane"] == lane


RERUN_CLASSES: dict[str, Callable[[str, str], bool]] = {
    "rate-limit": lambda _lane, m: _rate_limited(m),
    "publish-rate-limit": lambda lane, m: _lane_line(PUBLISH_RATE_LIMIT_RE, lane, m),
    "auth": lambda lane, m: _lane_line(AUTH_FAILURE_RE, lane, m),
    INSTALL_FAILED: lambda lane, m: _lane_line(INSTALL_FAILURE_RE, lane, m),
}
GATE_RERUN_CLASSES = frozenset(
    {"rate-limit", "publish-rate-limit", INSTALL_FAILED, LOST}
)


def rerun_classes(lane: str, job: Mapping[str, Any]) -> frozenset[str]:
    failures = _failures(job)
    return frozenset(
        name
        for name, test in RERUN_CLASSES.items()
        if any(test(lane, m) for m in failures)
    )


def rerun_binds(
    lane: str,
    run_id: int,
    pair: RerunPair,
) -> bool:
    first = pair.first
    if first.get("conclusion") == "success":
        return _kill_switch_stopped(lane, run_id, first) or _rate_held(
            lane, run_id, first
        )
    if first.get("conclusion") in LOST_CONCLUSIONS:
        return _lost_unposted(lane, run_id, pair)
    if first.get("conclusion") != "failure":
        return False
    if _upstream_stopped(lane, run_id, first):
        return True
    job = _lane_job(lane, run_id, first)
    if rerun_classes(lane, job):
        return True
    return (
        any(_lane_line(NO_OUTCOME_RE, lane, m) for m in _failures(job))
        and not recorded(job)
        and _unposted(lane, pair)
    )


def recorded(job: Mapping[str, Any]) -> bool:
    return any(
        isinstance(a, Mapping) and a.get("title") == RECORD_TITLE
        for a in job.get("annotations") or ()
    )


def _lost_unposted(
    lane: str,
    run_id: int,
    pair: RerunPair,
) -> bool:
    if pair.sha is None or pair.second is None or pair.posted is None:
        return False
    jobs = pair.first.get("jobs")
    if not isinstance(jobs, list | tuple):
        raise Unbound("evidence-missing")
    if _has_lane_job(lane, jobs):
        job = _lane_job(lane, run_id, pair.first)
        if job.get("conclusion") not in LOST_CONCLUSIONS or recorded(job):
            return False
    return _unposted(lane, pair)


def _unposted(lane: str, pair: RerunPair) -> bool:
    if pair.sha is None or pair.second is None or pair.posted is None:
        return False
    return not pair.posted(
        lane,
        pair.sha,
        pair.first.get("run_started_at"),
        pair.second.get("run_started_at"),
    )


def _comment_posted_in_window(
    lane: str,
    head: str,
    comment: Any,
    within: Callable[[Any], bool],
    open_ended: bool,
) -> bool:
    if not isinstance(comment, Mapping):
        return True
    user = comment.get("user")
    login = user.get("login") if isinstance(user, Mapping) else None
    body = str(comment.get("body") or "")
    mark = _marker(body)
    if mark is not None:
        if login == MARKER_AUTHOR and mark[1] == lane:
            if mark[2] == head and within(comment.get("created_at")):
                return True
            if _marker_rewritten(lane, head, comment, within, open_ended):
                return True
        return False
    view = lane_binding.issue_comment_view(comment)
    return _lane_comment(lane, login, comment, view, posted=True) and within(
        comment.get("created_at")
    )


def lane_posted(
    lane: str,
    head: str,
    window: PostedWindow,
    comments: Any,
    threads: Any,
) -> bool:
    start = _time(window.since)
    if start is None or not isinstance(comments, list | tuple):
        return True
    end = _time(window.until)

    def within(value: Any) -> bool:
        at = _time(value)
        return at is None or (start <= at and (end is None or at < end))

    if any(
        _comment_posted_in_window(lane, head, comment, within, end is None)
        for comment in comments
    ):
        return True
    if not isinstance(threads, list | tuple):
        return True
    for thread in threads:
        if not isinstance(thread, Mapping):
            return True
        if _lane_thread(lane, thread, posted=True) and within(
            thread["comments"][0].get("createdAt")
        ):
            return True
    return False


def _history_nodes(edit: Mapping[str, Any]) -> Sequence[Any] | None:
    history = edit.get("history")
    nodes = history.get("nodes") if isinstance(history, Mapping) else None
    if (
        not isinstance(nodes, list | tuple)
        or not nodes
        or history.get("totalCount") != len(nodes)
    ):
        return None
    return nodes


def _marker_rewritten(
    lane: str,
    head: str,
    comment: Mapping[str, Any],
    within: Callable[[Any], bool],
    open_ended: bool,
) -> bool:
    edit = comment.get("edit")
    if not isinstance(edit, Mapping) or "lastEditedAt" not in edit:
        created, updated = comment.get("created_at"), comment.get("updated_at")
        if isinstance(created, str) and created and created == updated:
            return False
        return not open_ended or within(updated)
    if edit["lastEditedAt"] is None:
        return False
    nodes = _history_nodes(edit)
    if nodes is None:
        return True
    for node in nodes:
        if (
            not isinstance(node, Mapping)
            or node.get("deletedAt") is not None
            or not isinstance(node.get("diff"), str)
        ):
            return True
        if not within(node.get("editedAt")):
            continue
        mark = _marker(node["diff"])
        if mark is None or (mark[1] == lane and mark[2] == head):
            return True
    return False


def _has_lane_job(lane: str, jobs: Sequence[Any]) -> bool:
    return any(
        isinstance(job, Mapping) and lane_of_job(job.get("name")) == lane
        for job in jobs
    )


def _jobs_without_lane(lane: str, attempt: Mapping[str, Any]) -> Sequence[Any] | None:
    jobs = attempt.get("jobs")
    if not isinstance(jobs, list | tuple) or _has_lane_job(lane, jobs):
        return None
    return jobs


def _lost_before_lane_job(lane: str, attempt: Mapping[str, Any]) -> bool:
    return (
        attempt.get("conclusion") in LOST_CONCLUSIONS
        and _jobs_without_lane(lane, attempt) is not None
    )


def _kill_switch_failed(lane: str, attempt: Mapping[str, Any]) -> bool:
    jobs = _jobs_without_lane(lane, attempt)
    return (
        attempt.get("conclusion") == "failure"
        and jobs is not None
        and [
            job.get("conclusion")
            for job in jobs
            if isinstance(job, Mapping) and job.get("name") in KILL_SWITCH_JOBS
        ]
        == ["failure"]
    )


def _caller_skipped(lane: str, attempt: Mapping[str, Any]) -> bool:
    jobs = _jobs_without_lane(lane, attempt)
    return (
        attempt.get("conclusion") == "success"
        and jobs is not None
        and any(
            isinstance(job, Mapping)
            and job.get("name") in CALLER_JOBS[lane]
            and job.get("conclusion") == "skipped"
            for job in jobs
        )
    )


def _poster(comments: Any, threads: Any) -> Poster:
    return lambda lane, head, since, until: lane_posted(
        lane, head, PostedWindow(since, until), comments, threads
    )


def _kill_switch_stopped(lane: str, run_id: int, attempt: Mapping[str, Any]) -> bool:
    return _gate_stopped(
        lane, run_id, attempt, _GateRule("success", "notice", KILL_SWITCH_NOTICE_RE)
    )


LEG_HOLD_NOTE = "this leg holds and runs no review"
LEG_RATE_REFUSAL_RE = re.compile(
    r"\b(?:403|429)\b.*x-ratelimit-remaining[:=] *0\b", re.IGNORECASE
)


def _rate_held(lane: str, run_id: int, attempt: Mapping[str, Any]) -> bool:
    jobs = attempt.get("jobs")
    if not isinstance(jobs, list | tuple) or not _has_lane_job(lane, jobs):
        return False
    job = _lane_job(lane, run_id, attempt)
    held = f"held: {lane} did not review {attempt.get('head_sha')}: "
    if recorded(job) or not any(m.startswith(held) for m in _messages(job, "notice")):
        return False
    for leg in jobs:
        if leg is job or not isinstance(leg, Mapping):
            continue
        messages = [
            str(a.get("message") or "")
            for a in leg.get("annotations") or ()
            if isinstance(a, Mapping)
        ]
        if any(LEG_HOLD_NOTE in m for m in messages) and any(
            LEG_RATE_REFUSAL_RE.search(m) for m in messages
        ):
            return True
    return False


def _upstream_stopped(lane: str, run_id: int, attempt: Mapping[str, Any]) -> bool:
    return _gate_stopped(
        lane, run_id, attempt, _GateRule("failure", "failure", UPSTREAM_STOP_RE)
    )


def _gate_stopped(
    lane: str,
    run_id: int,
    attempt: Mapping[str, Any],
    rule: _GateRule,
) -> bool:
    jobs = attempt.get("jobs")
    if not isinstance(jobs, list | tuple) or not all(
        isinstance(job, Mapping) for job in jobs
    ):
        raise Unbound("evidence-missing")
    if _has_lane_job(lane, jobs):
        return False
    kills = [job for job in jobs if job.get("name") in KILL_SWITCH_JOBS]
    if len(kills) != 1 or kills[0].get("conclusion") != rule.conclusion:
        return False
    kill = kills[0]
    _require_attempt_job(kill, run_id, attempt)
    return any(rule.patterns[lane].match(m) for m in _messages(kill, rule.level))


def _record(lane: str, sha: str, job: Mapping[str, Any]) -> _Record | None:
    found = [
        a
        for a in job["annotations"]
        if isinstance(a, Mapping) and a.get("title") == RECORD_TITLE
    ]
    if not found:
        return None
    if len(found) > 1 or found[0].get("annotation_level") != "notice":
        raise Unbound("record-malformed")
    match = RECORD_RE.match(str(found[0].get("message") or ""))
    if not match or match["lane"] != lane or match["sha"] != sha:
        raise Unbound("record-malformed")
    if match["skip"] is not None:
        return _Record(sha, skip=match["skip"])
    if match["through"] is not None:
        return _Record(sha, through=match["through"])
    return _Record(
        sha,
        findings=int(match["n"]),
        inline=int(match["k"]),
        whole=match["whole"] is not None,
        since=match["since"],
        completed=_time(job.get("completed_at")),
    )


def _require_marker(
    lane: str,
    head: str,
    comments: Sequence[Mapping[str, Any]],
    newest_only: bool = True,
) -> str:
    if not isinstance(comments, list | tuple):
        raise Unbound("evidence-error")
    newest: tuple[str, int, str, str] | None = None
    for comment in comments:
        if not isinstance(comment, Mapping):
            raise Unbound("evidence-error")
        user = comment.get("user")
        if not isinstance(user, Mapping) or user.get("login") != MARKER_AUTHOR:
            continue
        if _edited_by_another(user, comment.get("edit")):
            raise Unbound("comment-edited")
        match = _marker(str(comment.get("body") or ""))
        if not match or match[1] != lane or not (newest_only or match[2] == head):
            continue
        key = (
            str(comment.get("created_at") or ""),
            int(comment.get("id") or 0),
            match[2],
            str(comment.get("body") or ""),
        )
        if newest is None or key[:2] > newest[:2]:
            newest = key
    if newest is None or newest[2] != head:
        raise Unbound("no-marker")
    return newest[3]


def _summary_comments(
    lane: str, comments: Sequence[Mapping[str, Any]]
) -> list[tuple[datetime | None, str]]:
    found = []
    for comment in comments:
        user = comment.get("user")
        if not isinstance(user, Mapping):
            continue
        body = str(comment.get("body") or "")
        created = _time(comment.get("created_at"))
        if MARKER_RE.match(body.split("\n", 1)[0]):
            continue
        if user.get("login") in ACTIONS_LOGINS and (
            user.get("login") != MARKER_AUTHOR or user.get("type") != "Bot"
        ):
            continue
        if user.get("login") in LANE_AUTHORS and _edited_by_another(
            user, comment.get("edit")
        ):
            raise Unbound("comment-edited")
        view = lane_binding.issue_comment_view(comment)
        if not _lane_comment(lane, user.get("login"), comment, view):
            continue
        if created is not None:
            found.append((created, _lane_body(user.get("login"), body)))
    return found


def _marker_revisions(
    lane: str, comments: Sequence[Mapping[str, Any]]
) -> list[tuple[datetime, str]]:
    found: list[tuple[datetime, str]] = []
    for comment in comments:
        user = comment.get("user")
        body = str(comment.get("body") or "")
        match = _marker(body)
        if (
            not isinstance(user, Mapping)
            or user.get("login") != MARKER_AUTHOR
            or not match
            or match[1] != lane
        ):
            continue
        edit = comment.get("edit")
        if not isinstance(edit, Mapping) or "lastEditedAt" not in edit:
            continue
        if edit["lastEditedAt"] is None:
            created = _time(comment.get("created_at"))
            if created is not None:
                found.append((created, body))
            continue
        nodes = _history_nodes(edit)
        if nodes is None:
            continue
        revisions = []
        for node in nodes:
            at = _time(node.get("editedAt")) if isinstance(node, Mapping) else None
            if (
                at is None
                or node.get("deletedAt") is not None
                or not isinstance(node.get("diff"), str)
                or _edited_by_another(
                    user,
                    {"lastEditedAt": node["editedAt"], "editor": node.get("editor")},
                )
            ):
                break
            revisions.append((at, node["diff"]))
        else:
            found.extend(revisions)
    return found


def _require_marked_runs(
    lane: str,
    lane_runs: list[Mapping[str, Any]],
    comments: Sequence[Mapping[str, Any]],
) -> None:
    listed = {item["head_sha"] for item in lane_runs}
    for comment in comments:
        user = comment.get("user")
        if not isinstance(user, Mapping) or user.get("login") != MARKER_AUTHOR:
            continue
        match = _marker(str(comment.get("body") or ""))
        if match and match[1] == lane and match[2] not in listed:
            raise Unbound("run-missing")


def _attempt_skippable(
    lane: str, reviewed: str, item: Mapping[str, Any], attempt: Mapping[str, Any]
) -> bool:
    return (
        attempt.get("status") != "completed"
        or attempt.get("conclusion") == "skipped"
        or _kill_switch_stopped(lane, item["id"], attempt)
        or (
            attempt.get("conclusion") == "failure"
            and _upstream_stopped(lane, item["id"], attempt)
        )
        or _lost_before_lane_job(lane, attempt)
        or _caller_skipped(lane, attempt)
        or (item["head_sha"] != reviewed and _kill_switch_failed(lane, attempt))
    )


@dataclass(frozen=True)
class _RunInfo:
    span: tuple[datetime | None, datetime | None] | None
    windows: list[tuple[datetime | None, datetime | None, int, str]]
    first: datetime | None
    trees: dict[str, str]
    head_max: dict[str, int]
    summary_max: dict[str, int]
    summary_reviews: dict[str, int]
    reporter: dict[str, tuple[str, datetime | None, datetime | None, int]]
    spent: set[str]


def _collect_run_windows(
    lane: str,
    reviewed: str,
    lane_runs: list[Mapping[str, Any]],
    chain_head: _Record,
) -> _RunInfo:
    span: tuple[datetime | None, datetime | None] | None = None
    windows: list[tuple[datetime | None, datetime | None, int, str]] = []
    first: datetime | None = None
    trees: dict[str, str] = {}
    head_max: dict[str, int] = {}
    summary_max: dict[str, int] = {}
    summary_reviews: dict[str, int] = {}
    reporter: dict[str, tuple[str, datetime | None, datetime | None, int]] = {}
    spent: set[str] = set()
    for item in lane_runs:
        for attempt in _attempts(item).values():
            if _attempt_skippable(lane, reviewed, item, attempt):
                continue
            job = _lane_job(lane, item["id"], attempt)
            rec = _record(lane, item["head_sha"], job)
            if rec is None or rec.findings is None:
                continue
            if rec.findings < rec.inline:
                raise Unbound("count-inconsistent")
            tree = _tree(item)
            if trees.setdefault(rec.sha, tree) != tree:
                raise Unbound("evidence-error")
            head_max[tree] = max(head_max.get(tree, 0), rec.findings)
            in_summary = rec.findings - rec.inline
            summary_max[tree] = max(summary_max.get(tree, 0), in_summary)
            started = _time(job.get("started_at"))
            if in_summary > 0:
                summary_reviews[tree] = summary_reviews.get(tree, 0) + 1
                reporter[tree] = (rec.sha, started, rec.completed, in_summary)
            if rec == chain_head:
                span = (started, rec.completed)
            windows.append((started, rec.completed, rec.inline, tree))
            if rec.whole or rec.findings > 0:
                spent.add(tree)
            if (
                item["head_sha"] == reviewed
                and started
                and (first is None or started < first)
            ):
                first = started
    return _RunInfo(
        span=span,
        windows=windows,
        first=first,
        trees=trees,
        head_max=head_max,
        summary_max=summary_max,
        summary_reviews=summary_reviews,
        reporter=reporter,
        spent=spent,
    )


def _tally_lane_threads(
    data: _FindingsInput,
    run_info: _RunInfo,
    cleared: bool,
    read_through: datetime | None,
) -> tuple[int, int, int, list[int]]:
    threads = data.scope.threads
    if not isinstance(threads, list | tuple):
        raise Unbound("evidence-error")
    windows = run_info.windows
    first = run_info.first
    covered = [0] * len(windows)
    unresolved = held = critical = 0
    for thread in threads:
        if not isinstance(thread, Mapping):
            raise Unbound("evidence-error")
        if not _lane_thread(data.lane, thread):
            continue
        created = _time(thread["comments"][0].get("createdAt"))
        thread_id = thread.get("id")
        if created and isinstance(thread_id, str) and thread_id not in data.claimed:
            for i, (start, end, k, _) in enumerate(windows):
                if start and end and start <= created <= end and covered[i] < k:
                    covered[i] += 1
                    data.claimed.add(thread_id)
                    break
        if thread.get("isResolved") is not True:
            unresolved += 1
        elif cleared and read_through and created and created < read_through:
            continue
        elif not (
            thread.get("isOutdated") is True
            and first
            and created
            and created < first
            and _line_changed(thread, data.scope.head_file)
        ) and not data.scope.is_human(thread.get("resolvedBy")):
            held += 1
        else:
            continue
        first_comment = thread["comments"][0]
        severities = SEVERITY_RE.findall(
            _lane_body(
                first_comment["author"].get("login"),
                str(first_comment.get("body") or ""),
            )
        )
        if len(severities) != 1 or severities[0] == "CRITICAL":
            critical += 1
    return unresolved, held, critical, covered


def _adjust_critical_summary(
    data: _FindingsInput,
    run_info: _RunInfo,
    chain_trees: list[str],
    summary: int,
) -> int:
    summary_max = run_info.summary_max
    summary_reviews = run_info.summary_reviews
    reporter = run_info.reporter
    newest = data.chain[0]
    if newest.findings is None:
        raise TypeError("a record in the chain has no findings count")
    own = newest.findings - newest.inline
    start, end = run_info.span or (None, None)
    lines = [
        line
        for at, body in data.summaries
        if at is None or (start and end and start <= at <= end)
        for line in SUMMARY_CRITICAL_RE.findall(body)
    ]
    rest = summary - summary_max.get(chain_trees[0], 0)
    if (
        own == summary_max.get(chain_trees[0], 0)
        and summary_reviews.get(chain_trees[0], 0) <= 1
        and len(lines) == 1
    ):
        summary = rest + min(int(lines[0]), own)
    for tree in chain_trees[1:]:
        if summary_reviews.get(tree, 0) != 1:
            continue
        sha, start, end, reported = reporter[tree]
        if not (start and end):
            continue
        named = [
            body
            for at, body in data.revisions
            if start <= at <= end
            and (mark := _marker(body))
            and mark[1] == data.lane
            and mark[2] == sha
        ]
        posted = [body for at, body in data.summaries if at and start <= at <= end]
        lines = [
            line
            for body in named + posted
            for line in SUMMARY_CRITICAL_RE.findall(body)
        ]
        if len(lines) == 1:
            summary -= reported - min(int(lines[0]), reported)
    return summary


def _open_findings(data: _FindingsInput) -> tuple[int, bool, int]:
    if data.scope.threads is None:
        raise Unbound("threads-unread")
    run_info = _collect_run_windows(
        data.lane, data.reviewed, data.lane_runs, data.chain[0]
    )
    trees = run_info.trees
    if any(rec.sha not in trees for rec in data.chain):
        raise Unbound("tree-unread")
    chain_trees = list(dict.fromkeys(trees[rec.sha] for rec in data.chain))
    head_spent = chain_trees[0] in run_info.spent
    summary = sum(run_info.summary_max.get(tree, 0) for tree in chain_trees)
    cleared = not any(run_info.head_max.get(tree) for tree in chain_trees)
    unresolved, held, critical, covered = _tally_lane_threads(
        data, run_info, cleared, data.chain[0].completed
    )
    gone = [
        (tree, max(k - n, 0))
        for (_, _, k, tree), n in zip(run_info.windows, covered, strict=True)
    ]
    missing = sum(
        max((g for at, g in gone if at == tree), default=0) for tree in chain_trees
    )
    count = summary + unresolved + held + missing
    summary = _adjust_critical_summary(data, run_info, chain_trees, summary)
    return (
        count,
        count > 0 and not unresolved and not head_spent,
        summary + critical + missing,
    )


def _tree(item: Mapping[str, Any]) -> str:
    commit = item.get("head_commit")
    tree = commit.get("tree_id") if isinstance(commit, Mapping) else None
    if not isinstance(tree, str) or not SHA_RE.match(tree):
        raise Unbound("tree-unread")
    return tree


def _line_changed(
    thread: Mapping[str, Any], head_file: Callable[[str, str], str | None] | None
) -> bool:
    if head_file is None:
        return False
    try:
        first = thread["comments"][0]
        path, hunk = first.get("path"), first.get("diffHunk")
        oid = (first.get("originalCommit") or {}).get("oid")
        end = thread.get("originalLine")
        start = thread.get("originalStartLine")
        start = end if start is None else start
        if not (
            isinstance(path, str)
            and path
            and isinstance(hunk, str)
            and isinstance(oid, str)
            and SHA_RE.match(oid)
            and type(start) is int
            and type(end) is int
            and 1 <= start <= end
        ):
            return False
        rows = [row.rstrip("\r") for row in hunk.rstrip("\n").split("\n")]
        header = HUNK_HEADER_RE.match(rows[0])
        if not header or rows[-1][:1] not in ("+", " "):
            return False
        number, flagged = int(header[1]), []
        for row in rows[1:]:
            if row[:1] in ("+", " "):
                if start <= number:
                    flagged.append(row[1:])
                number += 1
        if number - 1 != end or len(flagged) != end - start + 1:
            return False
        flagged = [line for line in flagged if line.strip()]
        if not flagged:
            return False
        text = head_file(path, oid)
        if text is None:
            return True
        if not isinstance(text, str):
            return False
        present = {line.rstrip("\r") for line in text.split("\n")}
        return not any(line in present for line in flagged)
    except Exception:
        return False


def _edited_by_another(author: Mapping[str, Any], record: Any) -> bool:
    if not isinstance(record, Mapping) or "lastEditedAt" not in record:
        return True
    if record["lastEditedAt"] is None:
        return False
    editor = record.get("editor")
    return not (
        isinstance(editor, Mapping)
        and editor.get("__typename") == "Bot"
        and _bare_login(editor.get("login")) == _bare_login(author.get("login"))
    )


def _bare_login(login: Any) -> str | None:
    if not isinstance(login, str) or not login:
        return None
    return login.removesuffix("[bot]")


def _lane_thread(lane: str, thread: Mapping[str, Any], posted: bool = False) -> bool:
    comments = thread.get("comments")
    if not isinstance(comments, list | tuple):
        raise Unbound("evidence-error")
    if not comments:
        return False
    first = comments[0]
    if not isinstance(first, Mapping):
        raise Unbound("evidence-error")
    author = first.get("author")
    if not isinstance(author, Mapping) or author.get("__typename") != "Bot":
        return False
    if author.get("login") in LANE_AUTHORS and _edited_by_another(author, first):
        raise Unbound("comment-edited")
    return _lane_comment(
        lane,
        author.get("login"),
        first,
        lane_binding.review_comment_view(first),
        posted,
    )
