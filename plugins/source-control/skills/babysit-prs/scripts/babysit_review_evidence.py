"""Per-lane AI review evidence, bound to the lane's workflow runs and the
pinned head SHA.

A green review check alone proves nothing: a lane has concluded success
with no review done. `bind()` counts a lane as reviewed only when its newest
workflow run on the pinned head succeeded on an allowed attempt, the lane
job left exactly one completion record for that head, an incremental or
no-change record leads back to a whole review, and the lane's
reviewed-head marker names the head. Anything doubtful is unbound; the
function never raises.

Inputs are raw GitHub API shapes the caller collects for one pull request:

- `runs`: the caller workflow runs of both lanes on this pull request (the
  `actions/workflows/{file}/runs` listing), each with an `attempts` list
  (`actions/runs/{id}/attempts/{n}`), each attempt with its `jobs`
  (`.../attempts/{n}/jobs`), each job with its check run's `annotations`
  (`check-runs/{job id}/annotations`). Each run's `head_commit.tree_id`
  names its head's tree, which finding closure keys on (`_open_findings`).
- `comments`: the pull request's issue comments (REST), each by
  github-actions[bot] or the Claude App carrying an `edit` record: GraphQL's
  `lastEditedAt` and `editor{__typename login}` for it (`_edited_by_another`),
  and for an edited comment its `userContentEdits` as `history`
  (`_marker_revisions`). A github-actions[bot] comment, or a thread's first
  comment, that ends in a lane footer and carries a binding line also
  carries the lane-binding verdict (`babysit_lane_binding.VERDICT`,
  babysit_merge._attach_lane_bindings); one without it is not the lane's.
- `threads`: `babysit_gh.fetch_review_threads(..., include_resolved=True)`,
  whose comments carry `lastEditedAt` and `editor`, or None when they could
  not be read.
- `is_human`: the merge policy's test of one GraphQL actor (or None).
- `head_file`: reads a file at the pinned head, given its path and the
  commit a thread was raised on: its text, None when that file was deleted
  since, raising when neither is proven.

The record format is the lane producer's (ci-workflows
`.github/workflows/pr-review-cli.yml`, and `pr-review.yml` for older runs).
"""

from __future__ import annotations

import json
import re
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from datetime import datetime
from typing import Any, cast

import babysit_lane_binding as lane_binding
import babysit_merge_settings as settings
from diff_risk import Floor, LONG_LINE_BYTES, LaneEvidence, glob_match

# Lane id -> (caller workflow path, status job names), read only from the
# operator's settings: https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/hook-config-delivery/README.md
LANES: dict[str, tuple[str, tuple[str, ...]]] = {
    lane: (caller, status)
    for lane, (caller, status, _) in settings.load().review_lane_checks.items()
}


CALLER_JOBS: dict[str, frozenset[str]] = {
    lane: frozenset(name.split(" / ", 1)[0] for name in jobs)
    for lane, (_, jobs) in LANES.items()
}


def lane_of_job(name: Any) -> str:
    """The lane whose status job `name` is, else ''."""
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
    """The `run-name` pr-review-main.yml renders for the pull request and
    head its upstream run names, the shape pr-rate-merge-risk.yml uses."""
    return f"{MAIN_REVIEW_TITLE} #{pr} {head}"


def main_review_pending(head: str, context: Mapping[str, Any] | None) -> bool:
    """Whether a main-run review of `head` may still come: the head's newest
    `REQUIRE_CHECKS_WORKFLOW` pull_request run (`context["require_runs"]`),
    whose completion starts that review, has not completed, or a
    `MAIN_REVIEW_WORKFLOW` run from the default branch titled
    `main_review_title` for this pull request and head
    (`context["review_runs"]`) has not. A listing that did not read is
    nothing pending."""
    if not isinstance(context, Mapping):
        return False
    pr, branch = context.get("pr"), context.get("branch")
    listed: dict[str, Sequence[Any]] = {
        key: runs if isinstance(runs := context.get(key), list | tuple) else ()
        for key in ("require_runs", "review_runs")
    }
    require: list[Mapping[str, Any]] = [
        cast(Mapping[str, Any], run)
        for run in listed["require_runs"]
        if isinstance(run, Mapping)
        and cast(Mapping[str, Any], run).get("path") == REQUIRE_CHECKS_WORKFLOW
        and cast(Mapping[str, Any], run).get("event") == "pull_request"
        and cast(Mapping[str, Any], run).get("head_sha") == head
        and isinstance(cast(Mapping[str, Any], run).get("id"), int)
    ]
    if require and max(require, key=_run_order).get("status") != "completed":
        return True
    if not isinstance(pr, int) or isinstance(pr, bool) or pr <= 0:
        return False
    return any(
        isinstance(run, Mapping)
        and cast(Mapping[str, Any], run).get("path") == MAIN_REVIEW_WORKFLOW
        and cast(Mapping[str, Any], run).get("event") == "workflow_run"
        and cast(Mapping[str, Any], run).get("head_branch") == branch
        and cast(Mapping[str, Any], run).get("display_title")
        == main_review_title(pr, head)
        and cast(Mapping[str, Any], run).get("status") != "completed"
        for run in listed["review_runs"]
    )


def main_review_check(lane: str) -> str:
    """The check run pr-review-main.yml's report-review-counts job posts for `lane` on each
    head it reviewed, titled `findings=<n> critical=<m>`."""
    return f"{MAIN_REVIEW_PREFIX}: {lane}"


def main_review_name(lane: str, pr: int, tree: str) -> str:
    """The artifact a main-run review of `lane` uploads for a pull request
    head whose tree is `tree`: every review of one tree shares the name, so
    one exact-name listing returns them all."""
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
    """The `class` of the first v1 lane-outcome record in `message`, or None
    when it has none, the JSON after the marker does not parse, or `v` is not 1.
    """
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
    """The lane a body's last non-blank line names as its `claude-lane:`
    footer, None when that line is no footer."""
    lines = [line for line in body.splitlines() if line.strip()]
    tag = LANE_TAG_RE.fullmatch(lines[-1]) if lines else None
    return tag[1] if tag else None


def _actions_verdict(record: Mapping[str, Any], view: Mapping[str, Any]) -> bool | None:
    """Whether a footed github-actions[bot] comment is its lane's own: the
    verdict the caller attached (`babysit_lane_binding.VERDICT`), else, for
    a comment with no binding, the legacy rule. A bound comment no check
    has judged is None: unknown."""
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
    """A Claude App comment untagged or tagged for `lane`, or a
    github-actions[bot] comment whose footer names `lane` and that the
    lane-binding check accepts (`_actions_verdict`). With `posted` (whether
    the lane may have posted it, `lane_posted`), the footer alone will do:
    a run lost before it uploaded its records leaves its comments unproven,
    and reading them as not posted could trade that run's verdict away.
    `record` is the comment as read and `view` its lane-binding view."""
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
    inline: int | None = None
    whole: bool = False
    since: str | None = None
    through: str | None = None
    skip: str | None = None
    completed: datetime | None = None


class Unbound(Exception):
    def __init__(self, reason: str) -> None:
        super().__init__(reason)
        self.reason = reason


_UNSET: Any = object()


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


_LEGACY_BIND_POS = ("head_sha", "runs", "comments", "threads")
_LEGACY_BIND_REQ_KW = ("is_human", "changed_paths", "floor")
_LEGACY_BIND_OPT_KW: dict[str, Any] = {
    "retargeted_at": None,
    "head_file": None,
    "base_sha": None,
    "main_reviews": None,
    "main_context": None,
}


def _resolve_bind_request(
    request: Any,
    legacy_args: tuple[Any, ...],
    legacy_kwargs: dict[str, Any],
) -> BindRequest:
    if isinstance(request, BindRequest):
        if legacy_args or legacy_kwargs:
            raise TypeError("bind() takes no extra arguments when given a BindRequest")
        return request
    pos_vals = (() if request is _UNSET else (request,)) + legacy_args
    if len(pos_vals) > len(_LEGACY_BIND_POS):
        raise TypeError(
            f"bind() takes at most 4 positional arguments ({len(pos_vals)} given)"
        )
    bound: dict[str, Any] = {}
    for name, val in zip(_LEGACY_BIND_POS, pos_vals, strict=False):
        bound[name] = val
    allowed = (
        set(_LEGACY_BIND_POS) | set(_LEGACY_BIND_REQ_KW) | set(_LEGACY_BIND_OPT_KW)
    )
    for key, val in legacy_kwargs.items():
        if key not in allowed:
            raise TypeError(f"bind() got an unexpected keyword argument {key!r}")
        if key in bound:
            raise TypeError(f"bind() got multiple values for argument {key!r}")
        bound[key] = val
    missing = [
        name for name in (*_LEGACY_BIND_POS, *_LEGACY_BIND_REQ_KW) if name not in bound
    ]
    if missing:
        raise TypeError(f"bind() missing required arguments: {', '.join(missing)}")
    return BindRequest(
        head_sha=bound["head_sha"],
        runs=bound["runs"],
        comments=bound["comments"],
        threads=bound["threads"],
        is_human=bound["is_human"],
        changed_paths=bound["changed_paths"],
        floor=bound["floor"],
        retargeted_at=bound.get("retargeted_at"),
        head_file=bound.get("head_file"),
        base_sha=bound.get("base_sha"),
        main_reviews=bound.get("main_reviews"),
        main_context=bound.get("main_context"),
    )


def bind(
    request: Any = _UNSET,
    *legacy_args: Any,
    **legacy_kwargs: Any,
) -> tuple[LaneEvidence, ...]:
    """Evidence for every lane in `LANES`, in that order.

    Caller contract (`babysit_gh.collect_lane_runs` meets it): list each lane
    workflow's runs by branch, with no `head_sha` filter, and keep those whose
    `pull_requests` name this pull request, so the earlier whole reviews an
    incremental chain leads back to are included. Read each run's attempt
    numbers from a fresh `GET actions/runs/{id}` taken after the listing, not
    from the listing's `run_attempt`, so a re-run that starts in between is
    seen; except that a run the listing shows completed may be taken from a
    saved read of that same completed attempt, whose listing record then
    stands in for the fresh read. `is_human` takes one actor and must return False for the agent
    identity, the pull request's author and its head pushers.
    `retargeted_at` is the time of the pull request's newest base change, or
    None when it was never retargeted: a review from a run created at or
    before it read a diff against another base, so a lane binds only on runs
    created after it, every link of its review chain included, and unbinds
    as `base-retargeted` otherwise; an unreadable time binds no lane. A
    blocking finding an older review left open still carries
    (`_carried_blocking`). `changed_paths` holds every
    path the pull request changes (both sides of a rename), or None when the
    list is unread or incomplete: no lane binds then, nor when one is a lane
    source (`lane_source`) that `readonly_workflow` does not clear through
    `head_file`, with `base_sha` (the pull request's base commit) proving a
    deletion.

    A lane binds only when every head its reviewed-head markers name still
    has a listed run: a deleted or expired run would drop its findings from
    the count, so it unbinds the lane rather than lowering the count.

    A pull request that changes such a lane source binds a lane only on a
    main-run review (`main_reviews`, `_main_bound`): its pull_request runs,
    threads and comments, a reviewed-head marker included, come from a
    workflow the head can rewrite, so none of them counts. `main_context`
    holds what those records are checked against: `repo`, `pr` (the pull
    request number), `tree` (the pinned head's tree) and `branch` (the
    default branch). With either missing, a lane source unbinds as
    `lane-source-changed`.
    """
    req = _resolve_bind_request(request, legacy_args, legacy_kwargs)
    head_sha = req.head_sha
    runs = req.runs
    comments = req.comments
    threads = req.threads
    is_human = req.is_human
    changed_paths = req.changed_paths
    retargeted_at = req.retargeted_at
    head_file = req.head_file
    base_sha = req.base_sha
    main_reviews = req.main_reviews
    main_context = req.main_context
    floor = req.floor
    scope = _EvidenceScope(head_sha, runs, comments, threads, is_human, head_file)
    try:
        if not isinstance(head_sha, str) or not SHA_RE.match(head_sha):
            raise Unbound("bad-head")
        after = None if retargeted_at is None else _time(retargeted_at)
        if retargeted_at is not None and after is None:
            raise Unbound("evidence-error")
        if not isinstance(changed_paths, list | tuple):
            raise Unbound("changed-files-unread")
        scoped = _EvidenceScope(
            head_sha, runs, comments, threads, is_human, head_file, after
        )
        if needs_main_review(changed_paths, head_file, base_sha, floor):
            return tuple(
                _main_lane(lane, main_reviews, main_context, scoped) for lane in LANES
            )
        claimed: set[str] = set()
        return tuple(_bind_lane(lane, scoped, claimed) for lane in LANES)
    except Exception as exc:  # noqa: BLE001 - any doubt is unbound
        reason = exc.reason if isinstance(exc, Unbound) else "evidence-error"
        return tuple(_unbound(lane, reason, scope) for lane in LANES)


def needs_main_review(
    changed_paths: Sequence[str] | None,
    head_file: Callable[[str, str], str | None] | None,
    base_sha: str | None,
    floor: Floor,
) -> bool:
    """Whether `bind()` would read only a main-run review for these changed
    paths: some lane source that `readonly_workflow` does not clear. An
    unread list is True, so the caller collects rather than guesses."""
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
    """The lane's evidence for a pull request that changes a lane source:
    bound when a counted main-run review created after `scope.after` names the
    pinned head (`_main_bound`) and the recorded counts were read, else unbound as
    `lane-source-changed`, or as `main-review-stop:<reason>` when no verdict
    binds and the report-review-counts job posted a designed stop on the head,
    or as `MAIN_REVIEW_PENDING`, holding no blocking count, when no verdict
    binds and the head's review may still come (`main_review_pending`): the
    merge waits for that review rather than going to a person on an earlier
    head's count. Bound, the security lane's blocking count is the
    most of the main-run reviews' CRITICAL findings at this tree and any its
    pull_request review left open (`_carried_blocking`): a CRITICAL an
    earlier head's main-run review recorded clears once this head's own
    review records none, since a main-run finding has no thread to resolve.
    Unbound, it also holds the most any main-run review recorded on any
    head (`_recorded_critical`), so an unreviewed head, a whitespace push
    included, never clears one."""
    head = scope.head
    try:
        found = _main_bound(lane, head, records, context, scope.after)
    except Exception:  # noqa: BLE001 - any doubt is unbound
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
    """The most CRITICAL findings a main-run review recorded for `lane` on any
    head of this pull request (`main_context["carried_critical"]`). It holds
    the lane until a main-run review binds the pinned head, so a push no
    review has covered never clears one an earlier tree's review found.
    None when it was not read: the lane then does not bind."""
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
    """(findings, CRITICAL findings) for `lane` at `head` from main-run
    reviews, or None when none binds. A record counts only when
    `_main_review_counted` proves its origin. As for pr-verify's FAIL, a
    finding counts from a run of that origin whatever its status or
    conclusion, since the upload comes before the run's later steps and the
    other lane's job; the lane binds only when a counted verdict from a
    completed, successful run created after `after` (`_created_after`) names
    `head`. It then counts the most findings,
    and the most CRITICAL ones, any counted review of the head's tree
    reported, so a re-run, a failed run, or an empty commit with the same
    tree never clears one. The binding verdict also needs the report-review-counts job's
    check run on `head` with the same counts (`context["head_records"]`), so
    a run cancelled before it recorded, whose CRITICAL would not carry,
    binds nothing."""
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


def _count(value: Any) -> bool:
    return (
        isinstance(value, int) and not isinstance(value, bool) and 0 <= value <= 10**6
    )


def _main_review_counted(
    lane: str, record: Any, context: Mapping[str, Any]
) -> tuple[Mapping[str, Any], bool] | None:
    """A main-run review's verdict, when its record proves it: the artifact
    is the one `main_review_name` names for this lane, pull request and
    tree, uploaded by its listed run; that run is `MAIN_REVIEW_WORKFLOW`,
    event `workflow_run`, on the default branch of this repository with a
    head in this repository that the branch holds (the caller's
    `on_branch`); and `verdict.json` names this lane, pull request and
    tree, a full head SHA, well-formed counts and a longest diff line within
    `LONG_LINE_BYTES`. With it, whether the run
    completed with success, the one kind that binds. Anything else, a
    head's forged artifact included, is None."""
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
    """Whether a changed path is one the pull request's checkout feeds its
    own review; a path that is not a string counts as one."""
    if not isinstance(path, str):
        return True
    parts = path.split("/")
    return (
        f"{path}/".startswith(LANE_SOURCE_PREFIXES)
        or LANE_SOURCE_SEGMENT in parts
        or parts[-1] in LANE_SOURCE_NAMES
    )


def _readonly_candidate(path: Any, floor: Floor) -> bool:
    """A lane source `readonly_workflow` may clear by its content: a workflow
    that is neither a review caller nor on the merge floor (`floor`), whose
    text no rewrite may clear."""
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
    """Whether a changed workflow file cannot post as github-actions[bot] with
    write access, nor reach a credential that could: a head copy that passes
    `_readonly_workflow_text`. A deleted workflow is not cleared, since what it
    enforced goes with it; nor is a review caller, a floor workflow, any other
    lane source, or any doubt (no reader, no base, a read that fails)."""
    if not _readonly_candidate(path, floor) or head_file is None:
        return False
    if not isinstance(base_sha, str) or not SHA_RE.match(base_sha):
        return False
    try:
        text = head_file(path, base_sha)
    except Exception:  # noqa: BLE001 - unread is not cleared
        return False
    if text is None:
        return False
    stem = WORKFLOW_PATH_RE.match(path)[1]  # type: ignore[index]
    return isinstance(text, str) and _readonly_workflow_text(text, stem)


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
    """A lowercase file stem's workflow `name:`: hyphens to spaces, Title
    Case, listed words as `WORKFLOW_NAME_WORDS` spells them, the rule a
    workflow naming lint can enforce on a repository's workflow files."""
    return " ".join(
        WORKFLOW_NAME_WORDS.get(word, word.capitalize()) for word in stem.split("-")
    )


def _readonly_workflow_text(text: str, stem: str) -> bool:
    """Whether workflow text, read as GitHub would, grants its token no write
    scope and reaches no secret:

    - one plain YAML document: no anchor, alias, explicit tag, directive,
      `<<` merge key or repeated key (PyYAML and GitHub's parser could read
      those differently), and only known top-level and job keys;
    - `name:` equal to the file stem or `workflow_display_name` of it, two
      forms per stem and neither another stem's, so no `workflow_run`
      listener that names another workflow fires on it (its `workflows`
      filter matches names, and an omitted name is the file path);
    - no `pull_request_target`, `workflow_run` or `workflow_call` trigger;
    - every job's token set by a `permissions:` of its own or the top level,
      each scope `read` or `none` (`read-all` or `{}` too): a scope set
      leaves every other `none`, while a job with neither inherits the
      repository default, which the pull request cannot show;
    - no `secrets` reference but `secrets.GITHUB_TOKEN`, the job's own
      token, which also rules out `secrets: inherit` on a reusable call (a
      called workflow's permissions can only be kept or reduced);
    - none of `WORKFLOW_DENIED_TEXT_RE` anywhere in the raw text.

    Without PyYAML nothing clears."""
    try:
        import yaml
    except ImportError:
        return False
    if WORKFLOW_DENIED_TEXT_RE.search(text) or _mentions_secrets(text):
        return False
    try:
        for event in yaml.parse(text, Loader=yaml.SafeLoader):
            if isinstance(event, yaml.AliasEvent) or getattr(event, "anchor", None):
                return False
            if getattr(event, "tag", None) is not None:
                return False
            if isinstance(event, yaml.DocumentStartEvent) and (
                event.version or event.tags
            ):
                return False
        root = yaml.compose(text, Loader=yaml.SafeLoader)
        top = _yaml_mapping(root, yaml)
    except Exception:  # noqa: BLE001 - unreadable is not cleared
        return False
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
    if not job_map:
        return False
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


def _mentions_secrets(text: str) -> bool:
    return bool(SECRETS_RE.search(GITHUB_TOKEN_SECRET_RE.sub("", text)))


def _yaml_mapping(node: Any, yaml: Any) -> dict[str, Any] | None:
    """A mapping node's values by key, after checking every node under it:
    each mapping key a plain string scalar, not `<<`, and unique even
    ignoring case; each decoded scalar free of `secrets`. None when `node`
    is not a mapping; raises on a check that fails."""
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
    """`read-all`, or a mapping whose every scope is `read` or `none` and
    whose `id-token`, which has no read level, is `none`."""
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


def _bind_lane(
    lane: str,
    scope: _EvidenceScope,
    claimed: set[str],
) -> LaneEvidence:
    try:
        lane_runs = _lane_runs(lane, scope.runs)
        reviewed, chain = _resolve(
            lane,
            scope.head,
            lane_runs,
            _poster(scope.comments, scope.threads),
            scope.after,
        )
        marker = _require_marker(lane, scope.head, scope.comments)
        _require_marked_runs(lane, lane_runs, scope.comments)
        count, clears, critical = _open_findings(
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
    except Unbound as exc:
        return _unbound(lane, exc.reason, scope)
    blocking = critical if lane == SEVERITY_LANE else None
    return LaneEvidence(lane, True, None, count, clears, blocking)


def _unbound(
    lane: str,
    reason: str,
    scope: _EvidenceScope,
) -> LaneEvidence:
    """The unbound evidence for `lane`, carrying for the security lane the
    blocking findings its last bound review on this pull request still
    leaves open (`_carried_blocking`), so an unbind never hides one."""
    carried = _carried_blocking(scope) if lane == SEVERITY_LANE else None
    return LaneEvidence(lane, False, reason, None, False, carried or None)


def _carried_blocking(scope: _EvidenceScope) -> int | None:
    try:
        lane_runs = _lane_runs(SEVERITY_LANE, scope.runs)
        ordered = sorted(lane_runs, key=_run_order, reverse=True)
        heads = [scope.head, *dict.fromkeys(item["head_sha"] for item in ordered)]
    except Exception:  # noqa: BLE001 - nothing read, nothing carried
        return None
    posted = _poster(scope.comments, scope.threads)
    for sha in dict.fromkeys(h for h in heads if isinstance(h, str)):
        try:
            reviewed, chain = _resolve(SEVERITY_LANE, sha, lane_runs, posted)
            marker = _require_marker(
                SEVERITY_LANE, sha, scope.comments, newest_only=False
            )
            _require_marked_runs(SEVERITY_LANE, lane_runs, scope.comments)
            _, _, critical = _open_findings(
                _FindingsInput(
                    lane=SEVERITY_LANE,
                    lane_runs=lane_runs,
                    scope=scope,
                    claimed=set(),
                    reviewed=reviewed,
                    chain=chain,
                    summaries=[
                        (None, marker),
                        *_summary_comments(SEVERITY_LANE, scope.comments),
                    ],
                    revisions=_marker_revisions(SEVERITY_LANE, scope.comments),
                )
            )
        except Exception:  # noqa: BLE001 - this head does not bind; try older
            continue
        return critical
    return None


def _run_order(item: Mapping[str, Any]) -> tuple[str, int]:
    """A run's place in creation order, newest last."""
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
    after: datetime | None = None,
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
        rec = _link(rec.since, ctx)  # type: ignore[arg-type]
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
    """Whether `run` was created after `after`, the newest retarget; True
    when there was none. A re-run keeps its run's creation time and its
    event's base, so it never counts as later."""
    if after is None:
        return True
    created = _time(run.get("created_at"))
    return created is not None and created > after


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
    job = _lane_job(lane, newest["id"], latest)
    if job.get("conclusion") != "success" or job.get("head_sha") != sha:
        raise Unbound("run-not-success")
    rec = _record(lane, sha, job)
    if rec is None:
        raise Unbound("no-record")
    if rec.findings is not None and rec.findings < rec.inline:  # type: ignore[operator]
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
    if job.get("run_id") != run_id or job.get("run_attempt") != attempt.get(
        "run_attempt"
    ):
        raise Unbound("evidence-error")
    if not isinstance(job.get("annotations"), list | tuple):
        raise Unbound("evidence-missing")
    return job


def _failures(job: Mapping[str, Any]) -> list[str]:
    return [
        str(a.get("message") or "")
        for a in job["annotations"]
        if isinstance(a, Mapping) and a.get("annotation_level") == "failure"
    ]


def _lane_line(pattern: re.Pattern[str], lane: str, message: str) -> bool:
    found = pattern.match(message)
    return found is not None and found["lane"] == lane


RERUN_CLASSES: dict[str, Callable[[str, str], bool]] = {
    "rate-limit": lambda lane, m: _rate_limited(m),
    "publish-rate-limit": lambda lane, m: _lane_line(PUBLISH_RATE_LIMIT_RE, lane, m),
    "auth": lambda lane, m: _lane_line(AUTH_FAILURE_RE, lane, m),
    INSTALL_FAILED: lambda lane, m: _lane_line(INSTALL_FAILURE_RE, lane, m),
}
GATE_RERUN_CLASSES = frozenset(
    {"rate-limit", "publish-rate-limit", INSTALL_FAILED, LOST}
)


def rerun_classes(lane: str, job: Mapping[str, Any]) -> frozenset[str]:
    """The `RERUN_CLASSES` a failure annotation of the lane's job names."""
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
    """Whether attempt 1 (`pair.first`) left no verdict, so attempt 2 (`pair.second`, at
    `pair.sha`) binds: it failed on one of `RERUN_CLASSES`, a kill switch or the
    upstream-status gate stopped it (`_kill_switch_stopped`,
    `_upstream_stopped`), a leg held on a GitHub API rate limit (`_rate_held`),
    or an outage lost it, or its lane job ended with `NO_OUTCOME`, before its
    lane posted (`_lost_unposted`, `_unposted`)."""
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
        and _unposted(lane, first, pair.sha, pair.second, pair.posted)
    )


def recorded(job: Mapping[str, Any]) -> bool:
    """Whether a job's annotations hold a completion record, well formed or not."""
    return any(
        isinstance(a, Mapping) and a.get("title") == RECORD_TITLE
        for a in job.get("annotations") or ()
    )


def _lost_unposted(
    lane: str,
    run_id: int,
    pair: RerunPair,
) -> bool:
    """Whether lost attempt 1 reached no side effect: its lane job, when it
    has one, was lost too and left no completion record, and the lane posted
    nothing on the head (`_unposted`). A lane job that ended on its own judged
    the head unless it failed on a class `rerun_binds` accepts, so a re-run
    could trade its verdict away."""
    if pair.sha is None or pair.second is None or pair.posted is None:
        return False
    jobs = pair.first.get("jobs")
    if not isinstance(jobs, list | tuple):
        raise Unbound("evidence-missing")
    if _has_lane_job(lane, jobs):
        job = _lane_job(lane, run_id, pair.first)
        if job.get("conclusion") not in LOST_CONCLUSIONS or recorded(job):
            return False
    return _unposted(lane, pair.first, pair.sha, pair.second, pair.posted)


def _unposted(
    lane: str,
    first: Mapping[str, Any],
    sha: str | None,
    second: Mapping[str, Any] | None,
    posted: Poster | None,
) -> bool:
    """Whether the lane posted nothing on `sha` from attempt 1's start to
    attempt 2's (`lane_posted`), a marker rewrite included; unknown inputs
    read as posted."""
    if sha is None or second is None or posted is None:
        return False
    return not posted(
        lane, sha, first.get("run_started_at"), second.get("run_started_at")
    )


def lane_posted(
    lane: str,
    head: str,
    window: PostedWindow,
    comments: Any,
    threads: Any,
) -> bool:
    """Whether the lane posted on `head` from `window.since` to before `window.until` (both
    timestamps; `window.until` None is now): its reviewed-head marker created or
    rewritten naming `head` then (`_marker_rewritten`), another lane comment,
    or a lane thread opened then. An unreadable `since`, time or input counts
    as posted; an unreadable `until` reads as now."""
    start = _time(window.since)
    if start is None or not isinstance(comments, list | tuple):
        return True
    end = _time(window.until)

    def within(value: Any) -> bool:
        at = _time(value)
        return at is None or (start <= at and (end is None or at < end))

    for comment in comments:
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
                if _marker_rewritten(lane, head, comment, within, end is None):
                    return True
            continue
        view = lane_binding.issue_comment_view(comment)
        if _lane_comment(lane, login, comment, view, posted=True) and within(
            comment.get("created_at")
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


def _marker_rewritten(
    lane: str,
    head: str,
    comment: Mapping[str, Any],
    within: Callable[[Any], bool],
    open_ended: bool,
) -> bool:
    """Whether the lane's marker `comment` was rewritten naming `head` at a
    time `within` accepts. The producer edits one marker in place per review
    (ci-workflows publish.cjs `writeMarker`), so its creation time misses a
    later review, and a still later rewrite hides it from `lastEditedAt`:
    each revision in the `edit` record's history (`_marker_revisions`)
    counts. With no `edit` record, REST's `updated_at` serves only for a
    window open to now (`open_ended`), where no later rewrite can hide one:
    unedited when it equals `created_at`, else rewritten when `within`. A
    record or history that is missing, incomplete or empty, or a revision
    that is deleted or unreadable, counts as rewritten."""
    edit = comment.get("edit")
    if not isinstance(edit, Mapping) or "lastEditedAt" not in edit:
        created, updated = comment.get("created_at"), comment.get("updated_at")
        if isinstance(created, str) and created and created == updated:
            return False
        return not open_ended or within(updated)
    if edit["lastEditedAt"] is None:
        return False
    history = edit.get("history")
    nodes = history.get("nodes") if isinstance(history, Mapping) else None
    if (
        not isinstance(nodes, list | tuple)
        or not nodes
        or history.get("totalCount") != len(nodes)
    ):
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


def _lost_before_lane_job(lane: str, attempt: Mapping[str, Any]) -> bool:
    jobs = attempt.get("jobs")
    return (
        attempt.get("conclusion") in LOST_CONCLUSIONS
        and isinstance(jobs, list | tuple)
        and not _has_lane_job(lane, jobs)
    )


def _kill_switch_failed(lane: str, attempt: Mapping[str, Any]) -> bool:
    jobs = attempt.get("jobs")
    return (
        attempt.get("conclusion") == "failure"
        and isinstance(jobs, list | tuple)
        and not _has_lane_job(lane, jobs)
        and [
            job.get("conclusion")
            for job in jobs
            if isinstance(job, Mapping) and job.get("name") in KILL_SWITCH_JOBS
        ]
        == ["failure"]
    )


def _caller_skipped(lane: str, attempt: Mapping[str, Any]) -> bool:
    """Whether this attempt succeeded with the lane's caller job skipped and
    no lane job: the caller job never ran, so the attempt has no record. Wait
    Refine skips it, for one, when the head moved while it waited."""
    jobs = attempt.get("jobs")
    return (
        attempt.get("conclusion") == "success"
        and isinstance(jobs, list | tuple)
        and not _has_lane_job(lane, jobs)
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
    if recorded(job) or not any(
        isinstance(a, Mapping)
        and a.get("annotation_level") == "notice"
        and str(a.get("message") or "").startswith(held)
        for a in job["annotations"]
    ):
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
    conclusion = rule.conclusion
    level = rule.level
    patterns = rule.patterns
    jobs = attempt.get("jobs")
    if not isinstance(jobs, list | tuple) or not all(
        isinstance(job, Mapping) for job in jobs
    ):
        raise Unbound("evidence-missing")
    if _has_lane_job(lane, jobs):
        return False
    kills = [job for job in jobs if job.get("name") in KILL_SWITCH_JOBS]
    if len(kills) != 1 or kills[0].get("conclusion") != conclusion:
        return False
    kill = kills[0]
    if kill.get("run_id") != run_id or kill.get("run_attempt") != attempt.get(
        "run_attempt"
    ):
        raise Unbound("evidence-error")
    if not isinstance(kill.get("annotations"), list | tuple):
        raise Unbound("evidence-missing")
    return any(
        isinstance(a, Mapping)
        and a.get("annotation_level") == level
        and patterns[lane].match(str(a.get("message") or ""))
        for a in kill["annotations"]
    )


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
    """Every body the lane's reviewed-head marker comments have held, with
    when it was written: the lane producer edits one marker in place per head
    (ci-workflows publish.cjs `writeMarker`), so an earlier review's summary
    survives only in the comment's edit history (GraphQL `userContentEdits`,
    each node's `diff` the whole body after that edit). An unedited marker's
    one body counts at its creation. A comment whose history is missing,
    incomplete, has a deleted revision or one written by anyone but its
    author yields nothing, so the summaries it held stay unread."""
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
        history = edit.get("history")
        nodes = history.get("nodes") if isinstance(history, Mapping) else None
        if not isinstance(nodes, list | tuple) or history.get("totalCount") != len(
            nodes
        ):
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
    """Every head a reviewed-head marker of the lane names has a listed run, so
    no reviewed run's findings are missing from the count."""
    listed = {item["head_sha"] for item in lane_runs}
    for comment in comments:
        user = comment.get("user")
        if not isinstance(user, Mapping) or user.get("login") != MARKER_AUTHOR:
            continue
        match = _marker(str(comment.get("body") or ""))
        if match and match[1] == lane and match[2] not in listed:
            raise Unbound("run-missing")


def _open_findings(data: _FindingsInput) -> tuple[int, bool, int]:
    """Summary findings of the review chain covering the pinned head
    (`data.chain`, from `_resolve`), plus inline threads still open, plus inline
    findings of the chain whose thread is gone. A summary or thread-less
    inline finding from a review of an earlier head outside that chain is
    closed: the covering review no longer reports it. Reviews of one head
    never supersede each other, whatever their kind: each link counts the
    most summary findings, and the most inline findings left without a
    thread, that any completed review of its head (whole or incremental)
    reported. A head here is its tree (the run's `head_commit.tree_id`), so
    commits with one tree are one head. So a finding any review of a head
    reported clears only by a new head (a fix that changes the tree) or a
    human resolution; re-running the review of the same head, or of an
    empty commit on it, until it comes back clean never clears it. A
    reviewed run with no readable tree unbinds the lane.

    A resolved thread is closed when:
    - a human resolved it;
    - no completed review of a chain link's head (whole or incremental)
      reported a finding, and the thread was opened before the covering
      review's job completed, so that review read past it. A whole review of
      the head is a chain of one, so a clean whole review closes a thread
      whoever resolved it, unless another review of that head reported a
      finding. An incremental review reads only what changed and never closes
      an unchanged thread this way. Closure is per lane: a security-lane
      (HIGH) thread needs the security lane's own clean whole review;
    - or GitHub marks it outdated, it was opened before the first review at
      `reviewed` (the head whose review covers the pinned head) started, and
      no line of its flagged range is left at the pinned head
      (`_line_changed`): a later review read the changed lines.
    Otherwise it stays open until a human resolves it: resolving a thread
    alone never closes it, so the reviewer clears a finding, not the agent
    that resolved it. A thread stands for a recorded inline finding only when
    it was opened inside that lane job's run, and it stands for one finding
    across both lanes (`claimed`), so neither an unrecorded review's thread
    nor the other lane's untagged thread hides a missing one.

    Also returns whether a clean whole review of `reviewed` would close every
    open finding: none is an unresolved thread, no completed review of
    `reviewed`'s tree reported a finding, and none of them was a whole
    review; and how many open findings are CRITICAL (`SEVERITY_RE`): open
    threads whose comment is not marked IMPORTANT or SUGGESTION, every inline
    finding whose thread is gone, and the summary findings. A chain tree's
    summary findings count fewer only when one review of that tree alone
    reported any: by its one `critical-findings:` line. For the covering
    review that line is read from `summaries` (the reviewed-head marker,
    which carries the summary, and each Claude App summary comment posted
    inside that review's job). For an earlier link's tree it is read from the
    marker bodies in `revisions` (`_marker_revisions`) that name the
    reporting review's head and were written inside its job, and from the
    summary comments posted inside it; with no such line, or more than one,
    all its findings count."""
    lane = data.lane
    lane_runs = data.lane_runs
    threads = data.scope.threads
    is_human = data.scope.is_human
    claimed = data.claimed
    reviewed = data.reviewed
    chain = data.chain
    head_file = data.scope.head_file
    summaries = data.summaries
    revisions = data.revisions
    if threads is None:
        raise Unbound("threads-unread")
    span: tuple[datetime | None, datetime | None] | None = None
    windows: list[tuple[datetime | None, datetime | None, int]] = []
    window_trees: list[str] = []
    first: datetime | None = None
    trees: dict[str, str] = {}
    head_max: dict[str, int] = {}
    summary_max: dict[str, int] = {}
    summary_reviews: dict[str, int] = {}
    reporter: dict[str, tuple[str, datetime | None, datetime | None, int]] = {}
    spent: set[str] = set()
    for item in lane_runs:
        for attempt in _attempts(item).values():
            if (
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
            ):
                continue
            job = _lane_job(lane, item["id"], attempt)
            rec = _record(lane, item["head_sha"], job)
            if rec is None or rec.findings is None:
                continue
            if rec.findings < rec.inline:  # type: ignore[operator]
                raise Unbound("count-inconsistent")
            tree = _tree(item)
            if trees.setdefault(rec.sha, tree) != tree:
                raise Unbound("evidence-error")
            head_max[tree] = max(head_max.get(tree, 0), rec.findings)
            in_summary = rec.findings - rec.inline  # type: ignore[operator]
            summary_max[tree] = max(summary_max.get(tree, 0), in_summary)
            started = _time(job.get("started_at"))
            if in_summary > 0:
                summary_reviews[tree] = summary_reviews.get(tree, 0) + 1
                reporter[tree] = (rec.sha, started, rec.completed, in_summary)
            if rec == chain[0]:
                span = (started, rec.completed)
            windows.append((started, rec.completed, rec.inline))  # type: ignore[arg-type]
            window_trees.append(tree)
            if rec.whole or rec.findings > 0:
                spent.add(tree)
            if (
                item["head_sha"] == reviewed
                and started
                and (first is None or started < first)
            ):
                first = started
    if any(rec.sha not in trees for rec in chain):
        raise Unbound("tree-unread")
    chain_trees = list(dict.fromkeys(trees[rec.sha] for rec in chain))
    head_spent = chain_trees[0] in spent
    summary = sum(summary_max.get(tree, 0) for tree in chain_trees)
    cleared = not any(head_max.get(tree) for tree in chain_trees)
    read_through = chain[0].completed
    if not isinstance(threads, list | tuple):
        raise Unbound("evidence-error")
    covered = [0] * len(windows)
    unresolved = held = critical = 0
    for thread in threads:
        if not isinstance(thread, Mapping):
            raise Unbound("evidence-error")
        if not _lane_thread(lane, thread):
            continue
        created = _time(thread["comments"][0].get("createdAt"))
        thread_id = thread.get("id")
        if created and isinstance(thread_id, str) and thread_id not in claimed:
            for i, (start, end, k) in enumerate(windows):
                if start and end and start <= created <= end and covered[i] < k:
                    covered[i] += 1
                    claimed.add(thread_id)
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
            and _line_changed(thread, head_file)
        ) and not is_human(thread.get("resolvedBy")):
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
    gone = [max(k - n, 0) for (_, _, k), n in zip(windows, covered)]
    missing = sum(
        max((g for g, at in zip(gone, window_trees) if at == tree), default=0)
        for tree in chain_trees
    )
    count = summary + unresolved + held + missing
    own = chain[0].findings - chain[0].inline  # type: ignore[operator]
    start, end = span or (None, None)
    lines = [
        line
        for at, body in summaries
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
            for at, body in revisions
            if start <= at <= end
            and (mark := _marker(body))
            and mark[1] == lane
            and mark[2] == sha
        ]
        posted = [body for at, body in summaries if at and start <= at <= end]
        lines = [
            line
            for body in named + posted
            for line in SUMMARY_CRITICAL_RE.findall(body)
        ]
        if len(lines) == 1:
            summary -= reported - min(int(lines[0]), reported)
    return (
        count,
        count > 0 and not unresolved and not head_spent,
        summary + critical + missing,
    )


def _tree(item: Mapping[str, Any]) -> str:
    """The tree of a run's head commit (`head_commit.tree_id`, which GitHub
    may leave null); unreadable unbinds."""
    commit = item.get("head_commit")
    tree = commit.get("tree_id") if isinstance(commit, Mapping) else None
    if not isinstance(tree, str) or not SHA_RE.match(tree):
        raise Unbound("tree-unread")
    return tree


def _line_changed(
    thread: Mapping[str, Any], head_file: Callable[[str, str], str | None] | None
) -> bool:
    """Whether every non-blank line of the range a thread flagged
    (`originalStartLine`..`originalLine` on the new side, read from the end of
    its diff hunk) is absent from its file at the pinned head, or the file was
    deleted. No reader, a range the hunk does not end on, an all-blank range
    or anything unreadable is no evidence."""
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
    except Exception:  # noqa: BLE001 - unreadable is no evidence
        return False


def _edited_by_another(author: Mapping[str, Any], record: Any) -> bool:
    """Whether a lane comment's text may not be its author's: anyone with
    write access can edit a comment, and the last editor wrote the whole body
    (GraphQL `editor`, "The actor who edited the comment", and
    `lastEditedAt`, "The moment the editor made the last edit"). `record`
    holds those two fields: a thread comment itself, or the `edit` record the
    caller attaches to an issue comment. The lane producer edits its own
    reviewed-head marker on each review (ci-workflows publish.cjs
    `writeMarker`), so an edit by the author, a Bot, is its own text. A
    record that is missing or unreadable is not proven unedited."""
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


def _time(value: Any) -> datetime | None:
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value)
    except ValueError:
        return None
    return parsed if parsed.tzinfo is not None else None


def _lane_thread(lane: str, thread: Mapping[str, Any], posted: bool = False) -> bool:
    """A thread the Claude App opened, untagged or tagged for `lane`, or
    github-actions[bot] opened with `lane`'s footer last and accepted
    (`_lane_comment`, whose `posted` this passes)."""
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
