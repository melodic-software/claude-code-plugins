from __future__ import annotations

import contextlib
import json
import os
import re
import sys
import time
from collections.abc import Mapping
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from babysit_util import json_array, json_object, run_command

RATE_LIMIT_STATUSES = frozenset({403, 429})
RATE_LIMIT_MESSAGE = re.compile(r"rate limit|abuse detection", re.IGNORECASE)
SECONDARY_MESSAGE = re.compile(r"secondary rate limit|abuse detection", re.IGNORECASE)
GRAPHQL_RATE_LIMITED = "RATE_LIMITED"
FALLBACK_RESET_SECONDS = 60
PRIMARY_FALLBACK_SECONDS = 3600
MAX_RESET = 999_999_999_999
RESOURCE_RE = re.compile(r"^[a-z_]+$")
URL_POOLS = (
    (re.compile(r"(^|/)graphql(\?|$)"), "graphql"),
    (re.compile(r"(^|/)search/code([/?]|$)"), "code_search"),
    (re.compile(r"(^|/)search/"), "search"),
)
_INT_HEADER = re.compile(r"\d{1,12}")
ALL_POOLS = "*"
_SUBCOMMAND_POOLS = ("core", "graphql")
_PARENTS = Path(__file__).resolve().parents
_RAW_REPO_ROOT = _PARENTS[5] if len(_PARENTS) > 5 else None
_REPO_ROOT = (
    _RAW_REPO_ROOT.parents[1]
    if _RAW_REPO_ROOT is not None
    and _RAW_REPO_ROOT.name == "test-root"
    and _RAW_REPO_ROOT.parent.name == ".dist"
    else _RAW_REPO_ROOT
)
_SEAM = _PARENTS[3] / "lib" / "gh-reads.sh" if len(_PARENTS) > 3 else None
_CONVENTIONS = (
    None
    if _REPO_ROOT is None
    else (
        _REPO_ROOT / "config"
        if (_REPO_ROOT / "config" / "pr-pipeline.yaml").exists()
        else _REPO_ROOT / "docs" / "conventions"
    )
)
LIMITS_CONFIG = None if _CONVENTIONS is None else _CONVENTIONS / "pr-pipeline.yaml"
LIMITS_DEFAULTS = (
    None
    if _REPO_ROOT is None
    else _REPO_ROOT
    / ".shared-files/ci-workflows/.github/actions/setup-api-budget/rate-limits.json"
)
LIMITS_FIELDS = ("writer-pause", "read-floor")
NO_MARGINS: dict[str, float] = dict.fromkeys(LIMITS_FIELDS, 0.0)
TOKEN_POOLS = frozenset({"github-token", "lanes-app", "owner-token"})
_reader_run = run_command
_LOCAL_SUBCOMMANDS = frozenset({"--version", "version", "help", "config"})
_READ_VERBS = frozenset({"checks", "diff", "download", "list", "status", "view"})


class RateLimitExhausted(BaseException):
    def __init__(
        self,
        pool: str,
        reset: float | None,
        reason: str,
        server_status: int | None = None,
    ) -> None:
        super().__init__(pool, reset, reason)
        self.pool = pool
        self.reset = reset
        self.reason = reason
        self.server_status = server_status

    def error_line(self) -> str:
        reset = "unknown"
        if self.reset is not None:
            try:
                reset = datetime.fromtimestamp(self.reset, UTC).strftime(
                    "%Y-%m-%dT%H:%M:%SZ"
                )
            except (OverflowError, OSError, ValueError):
                reset = f"epoch second {int(self.reset)}"
        if self.server_status is not None:
            return (
                "::error title=GitHub server error::"
                f"GitHub answered HTTP {self.server_status} with a Retry-After; "
                f"no GitHub call is sent before {reset}"
            )
        return (
            "::error title=GitHub rate limit::"
            f"{_pool_label(self.pool)} pool is exhausted "
            f"({self.reason}); no GitHub call is sent before {reset}"
        )

    def __str__(self) -> str:
        return self.error_line()


class WritesPausedError(RuntimeError):
    pass


READ_FLOOR_STOP_ENV = "BABYSIT_READ_FLOOR_STOP"
READ_FLOOR_REFUSAL = "is below its read-floor share"


class ReadsFlooredError(RuntimeError):
    pass


READ_FLOOR_WAIT_ENV = "BABYSIT_READ_FLOOR_WAIT_SECONDS"


_job_stops: dict[str, int] | None = None
_job_stops_error: str | None = None
_STOP_LINE = re.compile(r"([a-z_]+|\*) ([0-9]{1,12})")
_CAUSE_LINE = re.compile(r"([a-z_]+|\*) ([0-9]{1,12}) (limit|server-5[0-9]{2})")
_job_causes: list[tuple[str, int, str]] = []


def reset_job_stops() -> None:
    global _job_stops, _job_stops_error
    _job_stops = None
    _job_stops_error = None
    _job_causes.clear()


def _stop_file() -> Path | None:
    temp = os.environ.get("RUNNER_TEMP")
    return Path(temp) / "api-budget" / "stop" if temp else None


def _cause_file() -> Path | None:
    path = _stop_file()
    return None if path is None else path.with_name("cause")


def _read_job_causes() -> list[tuple[str, int, str]]:
    path = _cause_file()
    try:
        text = path.read_bytes().decode("utf-8", "replace") if path else ""
    except OSError:
        text = ""
    causes: list[tuple[str, int, str]] = []
    for line in text.split("\n")[:-1]:
        match = _CAUSE_LINE.fullmatch(line)
        if match:
            causes.append((match[1], int(match[2]), match[3]))
    return causes


def stop_server_status(pool: str, *, now: float | None = None) -> int | None:
    at = stopped_until(pool, now=now)
    status = None
    for held in dict.fromkeys((pool, ALL_POOLS)):
        if at is None or (_job_stops or {}).get(held) != at:
            continue
        own = [c for p, r, c in _job_causes if p == held and r == at]
        if not own or "limit" in own:
            return None
        status = int(own[-1].removeprefix("server-"))
    return status


def _under_a_file(path: Path | None) -> bool:
    if path is None:
        return False
    parent = path.parent
    for ancestor in (parent, *parent.parents):
        if ancestor.exists():
            return not ancestor.is_dir()
    return False


def _read_job_stops() -> dict[str, int]:
    global _job_stops_error
    path = _stop_file()
    try:
        text = path.read_bytes().decode("utf-8", "replace") if path else ""
    except OSError as exc:
        if isinstance(exc, FileNotFoundError) and not _under_a_file(path):
            return {}
        _job_stops_error = (
            f"the job's stop file {path} cannot be read ({exc.strerror or exc})"
        )
        print(
            f"::error title=GitHub rate limit::{_job_stops_error}, so every "
            "GitHub API pool counts as stopped",
            file=sys.stderr,
            flush=True,
        )
        return {ALL_POOLS: MAX_RESET}
    stops: dict[str, int] = {}
    for line in text.split("\n")[:-1]:
        match = _STOP_LINE.fullmatch(line)
        if match:
            stops[match[1]] = max(stops.get(match[1], 0), int(match[2]))
    return stops


def stopped_until(pool: str, *, now: float | None = None) -> int | None:
    global _job_stops
    if _job_stops is None:
        _job_stops = _read_job_stops()
        _job_causes[:] = _read_job_causes()
    at = max(_job_stops.get(ALL_POOLS, 0), _job_stops.get(pool, 0))
    return at if at > (time.time() if now is None else now) else None


def _pool_label(pool: str) -> str:
    return "every" if pool == ALL_POOLS else f"the {pool}"


def _record_stop(pool: str, reset: float, server_status: int | None = None) -> None:
    path = _stop_file()
    if path is None:
        return
    cause = "limit" if server_status is None else f"server-{server_status}"
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("a", encoding="utf-8", newline="\n") as handle:
            handle.write(f"{pool} {int(reset)}\n")
        with (
            contextlib.suppress(OSError),
            path.with_name("cause").open(
                "a",
                encoding="utf-8",
                newline="\n",
            ) as handle,
        ):
            handle.write(f"{pool} {int(reset)} {cause}\n")
    except OSError as exc:
        print(
            "::error title=GitHub rate limit::"
            f"{_pool_label(pool)} pool's stop could not be "
            f"recorded in the job's stop file ({exc.strerror or exc}), so later "
            "steps do not see it",
            file=sys.stderr,
            flush=True,
        )


def _int_header(headers: Mapping[str, Any], name: str) -> int | None:
    value = headers.get(name)
    text = "" if value is None or isinstance(value, bool) else str(value)
    return int(text) if _INT_HEADER.fullmatch(text) else None


def _body_and_errors(body: Any) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    if isinstance(body, str):
        try:
            body = json.loads(body)
        except ValueError:
            body = None
    body = json_object(body)
    return body, [json_object(error) for error in json_array(body.get("errors"))]


def server_error_hold(
    *, status: int | None, headers: Mapping[str, Any], body: Any
) -> bool:
    if status is None or not 500 <= status <= 599:
        return False
    if _int_header(headers, "retry-after") is None:
        return False
    if _int_header(headers, "x-ratelimit-remaining") == 0:
        return False
    body, errors = _body_and_errors(body)
    texts = [body.get("message"), *(error.get("message") for error in errors)]
    if any(RATE_LIMIT_MESSAGE.search(str("" if t is None else t)) for t in texts):
        return False
    return not any(error.get("type") == GRAPHQL_RATE_LIMITED for error in errors)


__all__ = (
    "ALL_POOLS",
    "FALLBACK_RESET_SECONDS",
    "GRAPHQL_RATE_LIMITED",
    "LIMITS_CONFIG",
    "LIMITS_DEFAULTS",
    "LIMITS_FIELDS",
    "MAX_RESET",
    "NO_MARGINS",
    "PRIMARY_FALLBACK_SECONDS",
    "RATE_LIMIT_MESSAGE",
    "RATE_LIMIT_STATUSES",
    "READ_FLOOR_REFUSAL",
    "READ_FLOOR_STOP_ENV",
    "READ_FLOOR_WAIT_ENV",
    "RESOURCE_RE",
    "SECONDARY_MESSAGE",
    "TOKEN_POOLS",
    "URL_POOLS",
    "_CAUSE_LINE",
    "_CONVENTIONS",
    "_INT_HEADER",
    "_LOCAL_SUBCOMMANDS",
    "_PARENTS",
    "_READ_VERBS",
    "_REPO_ROOT",
    "_SEAM",
    "_STOP_LINE",
    "_SUBCOMMAND_POOLS",
    "RateLimitExhausted",
    "ReadsFlooredError",
    "WritesPausedError",
    "_body_and_errors",
    "_cause_file",
    "_int_header",
    "_job_causes",
    "_job_stops",
    "_job_stops_error",
    "_pool_label",
    "_read_job_causes",
    "_read_job_stops",
    "_reader_run",
    "_record_stop",
    "_stop_file",
    "_under_a_file",
    "reset_job_stops",
    "server_error_hold",
    "stop_server_status",
    "stopped_until",
)
