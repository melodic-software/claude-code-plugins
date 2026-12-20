"""GitHub CLI call counting, API budget logging, and REST route normalization."""

from __future__ import annotations

import atexit
import json
import os
import re
import sys
from collections.abc import Iterable, Mapping
from pathlib import Path

GH_CALLS_PREFIX = "babysit-gh-calls"
_GH_API_VALUE_FLAGS = frozenset(
    {"-X", "--method", "-f", "--raw-field", "-F", "--field", "-H", "--header"}
    | {"-q", "--jq", "-t", "--template", "--input", "-p", "--preview"}
    | {"--hostname", "--cache"}
)
_GH_API_BODY_FLAGS = frozenset({"-f", "--raw-field", "-F", "--field", "--input"})
_ROUTE_WORDS = frozenset(
    {"actions", "activity", "annotations", "app", "artifacts", "attempts"}
    | {"branches", "check-runs", "collaborators", "comments", "commits"}
    | {"compare", "contents", "dependabot", "dispatches", "files", "git"}
    | {"heads", "issues", "jobs", "labels", "logs", "merge-async"}
    | {"organization-variables", "orgs", "permission", "pulls", "reactions"}
    | {"ref", "repos", "rerun", "rerun-failed-jobs", "reviews", "rules", "runs"}
    | {"stacks", "status", "timeline", "trees", "update-branch", "user"}
    | {"users", "variables", "workflows", "zip"}
)
_ROUTE_WORD_MAP = {word: word for word in _ROUTE_WORDS}
_REST_IS_VALUE_WORDS = frozenset({"contents", "heads"})
_VALUE_AFTER_WORDS = frozenset({"orgs", "users", "branches", "commits", "compare"})
_HTTP_METHODS = {
    method: method for method in ("GET", "POST", "PUT", "PATCH", "DELETE", "HEAD")
}
_GH_SUBCOMMAND_WORDS = {
    word: word
    for word in (
        "auth",
        "browse",
        "cache",
        "checks",
        "close",
        "codespace",
        "comment",
        "create",
        "delete",
        "diff",
        "edit",
        "extension",
        "gist",
        "gpg-key",
        "issue",
        "label",
        "list",
        "merge",
        "org",
        "pr",
        "project",
        "ready",
        "release",
        "reopen",
        "repo",
        "rerun",
        "review",
        "ruleset",
        "run",
        "search",
        "secret",
        "ssh-key",
        "status",
        "variable",
        "view",
        "watch",
        "workflow",
    )
}
_SAFE_WORKFLOW_CHARS = {c: c for c in "abcdefghijklmnopqrstuvwxyz0123456789_-."}
_SAFE_RESOURCE_CHARS = {c: c for c in "abcdefghijklmnopqrstuvwxyz_"}
_gh_call_counts: dict[str, int] = {}
_summary_emitted = False


def _gh_call_kind(args: list[str], *, has_override: bool) -> str:
    """The counter key for one gh invocation: scope, then endpoint kind.

    The scope is `override` when the call carries its own `GH_TOKEN`, else
    `default`. An `api` call is `graphql` or its HTTP method and route template:
    `gh api` sends GET, or POST once a body flag is given, unless `-X` names one.
    Every segment that is not one of `_ROUTE_WORDS`, the owner and repository
    after `repos/`, the segment after a `_VALUE_AFTER_WORDS` word, and
    everything after `contents` or `heads` become `{}`, and
    the query string is dropped, so no identifier, branch name, path,
    or other value reaches the log. `+paginate` marks a key whose invocations
    each make one HTTP request per page. Any other subcommand is `gh <sub> <verb>`.
    """
    scope = "override" if has_override else "default"
    if not args or args[0] != "api":
        safe_cmd = [_GH_SUBCOMMAND_WORDS.get(token, "{}") for token in args[:2]]
        return f"{scope} gh {' '.join(safe_cmd)}"
    method = ""
    has_body = paginate = False
    endpoint = None
    rest = iter(args[1:])
    for arg in rest:
        flag, has_value, value = arg.partition("=")
        if arg.startswith("-") and flag in _GH_API_VALUE_FLAGS:
            value = value if has_value else next(rest, "")
            if flag in ("-X", "--method"):
                upper = value.upper()
                method = _HTTP_METHODS.get(upper, "OTHER")
            has_body = has_body or flag in _GH_API_BODY_FLAGS
        elif arg == "--paginate":
            paginate = True
        elif not arg.startswith("-") and endpoint is None:
            endpoint = arg
    suffix = "+paginate" if paginate else ""
    if endpoint == "graphql":
        return f"{scope} graphql{suffix}"
    segments = (endpoint or "").split("?", 1)[0].strip("/").split("/")
    route: list[str] = []
    for index, segment in enumerate(segments):
        owned = (segments[0] == "repos" and index in (1, 2)) or (
            index > 0 and segments[index - 1] in _VALUE_AFTER_WORDS
        )
        canonical = _ROUTE_WORD_MAP.get(segment)
        route.append(canonical if canonical is not None and not owned else "{}")
        if segment in _REST_IS_VALUE_WORDS and not owned:
            route += ["{}"] if index < len(segments) - 1 else []
            break
    method = method or ("POST" if has_body else "GET")
    return f"{scope} {method} {'/'.join(route)}{suffix}"


def gh_call_kind(args: list[str], env_overrides: Mapping[str, str] | None) -> str:
    """The counter key for one gh invocation: scope, then endpoint kind."""
    return _gh_call_kind(
        args, has_override=bool(env_overrides and "GH_TOKEN" in env_overrides)
    )


def gh_call_counts() -> dict[str, int]:
    """This process's gh invocations so far, by `gh_call_kind`."""
    return dict(_gh_call_counts)


def reset_gh_call_counts() -> None:
    global _summary_emitted
    _gh_call_counts.clear()
    _summary_emitted = False


def gh_call_summary() -> str | None:
    """One line for the job log, or None when this process made no gh call."""
    if not _gh_call_counts:
        return None
    payload = {
        "unit": "gh invocations",
        "script": Path(sys.argv[0]).name if sys.argv else "",
        "total": sum(_gh_call_counts.values()),
        "calls": dict(sorted(_gh_call_counts.items())),
    }
    return f"{GH_CALLS_PREFIX} {json.dumps(payload, sort_keys=True)}"


def _emit_gh_call_summary() -> None:
    global _summary_emitted
    if _summary_emitted:
        return
    line = gh_call_summary()
    if line is not None:
        _summary_emitted = True
        print(line, file=sys.stderr, flush=True)


def _budget_bucket_name(has_override: bool) -> str:
    env_name = "API_BUDGET_OVERRIDE_TOKEN" if has_override else "API_BUDGET_TOKEN"
    return os.environ.get(env_name, "")


def _budget_token_name(env_overrides: Mapping[str, str] | None) -> str:
    return _budget_bucket_name(bool(env_overrides and "GH_TOKEN" in env_overrides))


_API_BUDGET_SKIP_FLAGS = frozenset(
    {"-i", "--include", "--silent", "--slurp", "--paginate"}
)
_API_BUDGET_NAME = re.compile(r"[a-z][a-z0-9-]{0,39}")
_API_BUDGET_STATUS = re.compile(r"HTTP/[0-9.]+ ([0-9]{3})(?:\s|$)")
_API_BUDGET_VALUES = {
    "limit": re.compile(r"[0-9]+"),
    "remaining": re.compile(r"[0-9]+"),
    "used": re.compile(r"[0-9]+"),
    "reset": re.compile(r"[0-9]+"),
    "resource": re.compile(r"[a-z_]+"),
}


def _includes_headers(args: list[str]) -> bool:
    return (
        args[:1] == ["api"]
        and "rate_limit" not in args
        and not _API_BUDGET_SKIP_FLAGS.intersection(args)
    )


def _api_budget_bucket(has_override: bool) -> str | None:
    label = _budget_bucket_name(has_override)
    match = _API_BUDGET_NAME.fullmatch(label)
    if not os.environ.get("RUNNER_TEMP") or match is None:
        return None
    return match.group(0)


def _api_budget_token(env_overrides: Mapping[str, str] | None) -> str | None:
    return _api_budget_bucket(bool(env_overrides and "GH_TOKEN" in env_overrides))


def _split_headers(stdout: str) -> tuple[int | None, dict[str, str], str]:
    """`gh api -i` output split into its status, its lowercase headers and the
    body after them. Only the block at the very start is headers: body text
    that looks like a status line stays body."""
    lines = stdout.splitlines(keepends=True)
    match = _API_BUDGET_STATUS.match(lines[0].rstrip("\r\n")) if lines else None
    if match is None:
        return None, {}, stdout
    headers: dict[str, str] = {}
    offset = len(lines[0])
    for line in lines[1:]:
        offset += len(line)
        bare = line.rstrip("\r\n")
        if bare == "":
            break
        name, _, value = bare.partition(":")
        headers[name.strip().lower()] = value.strip()
    return int(match.group(1)), headers, stdout[offset:]


def _api_budget_write(
    bucket: str, status: int, headers: Mapping[str, str], route: str = "other"
) -> None:
    readings = {
        header_name.removeprefix("x-ratelimit-"): value
        for header_name, value in headers.items()
        if header_name.startswith("x-ratelimit-")
    }
    _api_budget_append(bucket, [_api_budget_line(str(status), readings, route)])


def _api_budget_append(bucket: str, lines: Iterable[str]) -> None:
    """Append lines to the bucket's file under $RUNNER_TEMP/api-budget. Never
    raises: lines that cannot be written are dropped."""
    match = _API_BUDGET_NAME.fullmatch(bucket)
    if match is None:
        return
    try:
        path = Path(os.environ["RUNNER_TEMP"]) / "api-budget"
        path.mkdir(parents=True, exist_ok=True)
        with (path / match.group(0)).open("a", encoding="utf-8") as handle:
            handle.writelines(lines)
    except OSError:
        pass


def _api_budget_line(
    status: str, headers: Mapping[str, str], route: str = "other"
) -> str:
    values: list[str] = []
    for field, pattern in _API_BUDGET_VALUES.items():
        match = pattern.fullmatch(headers.get(field, ""))
        if match is None:
            values.append("na")
        elif field == "resource":
            values.append("".join(_SAFE_RESOURCE_CHARS[c] for c in match.group(0)))
        else:
            values.append(str(int(match.group(0))))
    safe_status = str(int(status)) if status.isdigit() else "na"
    return f"{safe_status} {' '.join(values)} {route}\n"


_TRACE_API_URL = re.compile(r"https://((api|uploads)\.github\.com|[^/]+/api)/")
_TRACE_DROP = re.compile(r"\* (Using proxy|Skipping TLS verification): |\[git[] ]")


def _api_budget_trace(bucket: str, stderr: str) -> str:
    """stderr without what GH_DEBUG=1 adds, after appending one `request`
    line per API request to the bucket's file. Never raises on the write."""
    kept: list[str] = []
    routes: list[str] = []
    open_requests = 0
    last = ""
    for line in stderr.splitlines():
        if line.startswith("* Request at "):
            open_requests += 1
        elif line.startswith("* Request took "):
            open_requests = max(open_requests - 1, 0)
        elif line.startswith("* Request to "):
            parts = line.split()
            if len(parts) >= 4 and _TRACE_API_URL.match(parts[3]):
                routes.append(api_route(parts[3]))
        elif _TRACE_DROP.match(line) or (open_requests and line.startswith("* ")):
            pass
        elif line.startswith("lookup ") and last.startswith("error connecting to "):
            last = ""
        else:
            kept.append(line)
            last = line
    if routes:
        _api_budget_append(bucket, [f"request {route}\n" for route in routes])
    text = "\n".join(kept)
    return text + "\n" if text and stderr.endswith("\n") else text


REST_PATH_WORDS = frozenset(
    {
        "api",
        "v3",
        "repos",
        "orgs",
        "users",
        "user",
        "installation",
        "app",
        "graphql",
        "pulls",
        "issues",
        "comments",
        "reviews",
        "requested_reviewers",
        "git",
        "refs",
        "ref",
        "heads",
        "tags",
        "trees",
        "blobs",
        "commits",
        "compare",
        "merges",
        "merge",
        "check-runs",
        "check-suites",
        "statuses",
        "status",
        "labels",
        "assignees",
        "milestones",
        "events",
        "timeline",
        "actions",
        "runs",
        "jobs",
        "attempts",
        "artifacts",
        "logs",
        "rerun",
        "rerun-failed-jobs",
        "workflows",
        "dispatches",
        "variables",
        "secrets",
        "contents",
        "branches",
        "protection",
        "rules",
        "rulesets",
        "collaborators",
        "permission",
        "teams",
        "members",
        "hooks",
        "deployments",
        "environments",
        "releases",
        "search",
        "code",
        "reactions",
        "files",
        "rate_limit",
        "annotations",
        "repositories",
        "installations",
        "access_tokens",
        "pending_deployments",
        "cancel",
        "update-branch",
        "dismissals",
        "readme",
        "matching-refs",
        "languages",
        "notifications",
    }
)
_REST_PATH_WORD_MAP = {word: word for word in REST_PATH_WORDS}
_ROUTE_TAIL = frozenset(
    {"contents", "ref", "refs", "matching-refs", "readme", "compare", "trees"}
)
_ROUTE_NAME = frozenset(
    {"labels", "branches", "tags", "users", "orgs", "teams", "members"}
    | {"collaborators", "assignees", "environments", "secrets", "variables"}
    | {"workflows", "commits", "blobs", "statuses", "releases"}
)
_ROUTE_URL = re.compile(r"([a-z][a-z0-9+.-]*://)([^/?#]*)([^?#]*)", re.IGNORECASE)
_ROUTE_API_HOST = re.compile(r"(api|uploads)\.github\.com", re.IGNORECASE)
_ROUTE_NUMBER = re.compile(r"[0-9]+")
_ROUTE_SHA = re.compile(r"[0-9a-fA-F]{7,}")
_ROUTE_WORKFLOW_FILE = re.compile(r"[a-z0-9][a-z0-9_-]*\.ya?ml")


def _route_placeholder(seg: str) -> str:
    if _ROUTE_NUMBER.fullmatch(seg):
        return "{n}"
    return "{sha}" if _ROUTE_SHA.fullmatch(seg) else "{x}"


def api_route(url: str) -> str:
    """A request's URL or `gh api` path as a route that holds no query, name
    or token. Twin of rate-guard.mjs `routeOf` and api-budget.bash
    `API_BUDGET_ROUTE`: change all of them together; rate-guard.vectors.json
    holds the rules, and test_babysit_gh_api_budget.py checks this against it."""
    url = str(url)
    host = _ROUTE_URL.match(url)
    if host:
        if not _ROUTE_API_HOST.fullmatch(host[2]) and not host[3].startswith("/api/"):
            return "other"
        url = url[len(host[1]) + len(host[2]) :]
    path = re.split(r"[?#]", url, maxsplit=1)[0].lstrip("/")
    path = re.sub(r"^api/(v3/)?", "", path).rstrip("/")
    if path == "":
        return "other"
    if path == "graphql":
        return "graphql"
    segments = path.split("/")
    out: list[str] = []
    tail = name = False
    file = -1
    index = 0
    while index < len(segments):
        seg = segments[index]
        if (
            name
            and not tail
            and segments[index - 1] == "workflows"
            and _ROUTE_WORKFLOW_FILE.fullmatch(seg)
        ):
            file, name = len(out), False
            out.append("".join(_SAFE_WORKFLOW_CHARS[c] for c in seg))
        elif tail or name:
            out.append(_route_placeholder(seg))
            name = False
        elif index == 1 and segments[0] == "repos" and len(segments) >= 3:
            out.append("{repo}")
            index += 1
        elif seg in _REST_PATH_WORD_MAP and seg not in ("api", "v3", "graphql"):
            out.append(_REST_PATH_WORD_MAP[seg])
            tail, name = seg in _ROUTE_TAIL, seg in _ROUTE_NAME
        else:
            out.append(_route_placeholder(seg))
        index += 1
    if file >= 0 and len("/".join(out)) > 80:
        out[file] = "{x}"
    route = "/".join(out)
    return "other" if len(route) > 80 else route


atexit.register(_emit_gh_call_summary)

__all__ = (
    "GH_CALLS_PREFIX",
    "REST_PATH_WORDS",
    "_API_BUDGET_NAME",
    "_API_BUDGET_SKIP_FLAGS",
    "_API_BUDGET_STATUS",
    "_API_BUDGET_VALUES",
    "_GH_API_BODY_FLAGS",
    "_GH_API_VALUE_FLAGS",
    "_REST_IS_VALUE_WORDS",
    "_ROUTE_API_HOST",
    "_ROUTE_NAME",
    "_ROUTE_NUMBER",
    "_ROUTE_SHA",
    "_ROUTE_TAIL",
    "_ROUTE_URL",
    "_ROUTE_WORDS",
    "_ROUTE_WORKFLOW_FILE",
    "_TRACE_API_URL",
    "_TRACE_DROP",
    "_VALUE_AFTER_WORDS",
    "_api_budget_append",
    "_api_budget_bucket",
    "_api_budget_line",
    "_api_budget_token",
    "_api_budget_trace",
    "_api_budget_write",
    "_budget_bucket_name",
    "_budget_token_name",
    "_emit_gh_call_summary",
    "_gh_call_counts",
    "_gh_call_kind",
    "_includes_headers",
    "_split_headers",
    "api_route",
    "gh_call_counts",
    "gh_call_kind",
    "gh_call_summary",
    "reset_gh_call_counts",
)
