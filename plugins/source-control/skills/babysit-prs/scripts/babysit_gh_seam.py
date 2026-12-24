from __future__ import annotations

import contextlib
import math
import ntpath
import os
import re
import shutil
import subprocess
import time
from collections.abc import Generator, Mapping
from contextvars import ContextVar
from pathlib import Path
from typing import Any

import babysit_gh_budget as _budget
import babysit_gh_rate_stops as _stops
from babysit_util import DEFAULT_COMMAND_TIMEOUT_SECONDS

_default_timeout_seconds = DEFAULT_COMMAND_TIMEOUT_SECONDS


def set_gh_timeout_seconds(seconds: float) -> None:
    if not math.isfinite(seconds) or seconds <= 0:
        raise ValueError("gh timeout must be a finite number greater than zero")
    global _default_timeout_seconds
    _default_timeout_seconds = float(seconds)


def gh_timeout_seconds() -> float:
    return _default_timeout_seconds


GH_HTTP_STATUS_RE = re.compile(r"\(HTTP (\d{3})\)")
GRAPHQL_UNAVAILABLE_MARKERS = ("graphql is not available from claude code sessions",)


class GraphQLUnavailableError(RuntimeError):
    pass


def gh_http_status(text: str) -> int | None:
    matches = GH_HTTP_STATUS_RE.findall(text or "")
    return int(matches[-1]) if matches else None


def is_graphql_unavailable(failure: BaseException | str) -> bool:
    text = str(failure) or ""
    if any(marker in text.casefold() for marker in GRAPHQL_UNAVAILABLE_MARKERS):
        return True
    return gh_http_status(text) == 403


def _endpoint(args: list[str]) -> str:
    if args[:1] != ["api"]:
        return ""
    rest = iter(args[1:])
    for arg in rest:
        flag = arg.partition("=")[0]
        if arg.startswith("-"):
            if flag in _budget._GH_API_VALUE_FLAGS and "=" not in arg:
                next(rest, "")
            continue
        return arg
    return ""


def _call_pool(args: list[str]) -> str | None:
    if args[:1] == ["search"]:
        return "search"
    if args[:1] != ["api"]:
        return None
    url = _endpoint(args)
    return next((p for r, p in _stops.URL_POOLS if r.search(url)), "core")


def _limits_pool(args: list[str], env_overrides: Mapping[str, str] | None) -> str:
    if _call_pool(args) == "graphql":
        return "graphql"
    name = _budget._budget_token_name(env_overrides)
    if name in _stops.TOKEN_POOLS:
        return name
    return (
        "github-token" if os.environ.get("GITHUB_ACTIONS") == "true" else "owner-token"
    )


def _is_write(args: list[str]) -> bool:
    if args[:1] == ["search"]:
        return False
    if args[:1] != ["api"]:
        return len(args) > 1 and args[1] not in _stops._READ_VERBS
    if _call_pool(args) == "graphql":
        query = next((a.partition("=")[2] for a in args if a.startswith("query=")), "")
        return query.lstrip().startswith("mutation")
    return _budget.gh_call_kind(args, None).split(" ")[1] != "GET"


READ_ATTEMPTS = 3
READ_RETRY_ALLOWANCE = 10
RETRY_BASE_SECONDS = 4.0
RETRY_CAP_SECONDS = 8.0
_GRAPHQL_WRITE = re.compile(r"\b(?:mutation|subscription)\b")
_single_attempt: ContextVar[bool] = ContextVar("single_attempt", default=False)
_read_retries_sent = 0


@contextlib.contextmanager
def single_attempt() -> Generator[None, None, None]:
    token = _single_attempt.set(True)
    try:
        yield
    finally:
        _single_attempt.reset(token)


def _retry_sleep(seconds: float) -> None:
    time.sleep(seconds)


def _retry_clock() -> float:
    return time.monotonic()


def _retryable_read(args: list[str]) -> bool:
    if not args or args[0] in _stops._LOCAL_SUBCOMMANDS or _is_write(args):
        return False
    if _call_pool(args) != "graphql":
        return True
    documents = [a.partition("=")[2] for a in args if a.startswith("query=")]
    return (
        bool(documents)
        and not any(a.partition("=")[0] == "--input" for a in args)
        and not any(d.startswith("@") or _GRAPHQL_WRITE.search(d) for d in documents)
    )


def _transient_status(
    args: list[str],
    proc: subprocess.CompletedProcess[Any],
    status: int | None,
    headers: Mapping[str, str],
    *,
    binary: bool,
) -> int | None:
    if (
        proc.returncode == 0
        or _single_attempt.get()
        or _read_retries_sent >= READ_RETRY_ALLOWANCE
        or not (not binary and _budget._includes_headers(args))
        or "retry-after" in headers
        or not _retryable_read(args)
    ):
        return None
    return status if status is not None and 500 <= status <= 599 else None


def _reset_read_retries() -> None:
    global _read_retries_sent
    _read_retries_sent = 0


def _increment_read_retries() -> None:
    global _read_retries_sent
    _read_retries_sent += 1


SEAM_COOL_DOWN_EXIT = 75
_WINDOWS = os.name == "nt"


def _seam_argv() -> list[str] | None:
    if (
        os.environ.get("RUNNER_TEMP")
        or _stops._SEAM is None
        or not _stops._SEAM.is_file()
    ):
        return None
    bash = _seam_bash()
    return None if bash is None else [bash, _seam_path(str(_stops._SEAM))]


def _ghx_bin(cwd: str | None = None) -> str:
    name = os.environ.get("GHX_BIN") or "gh"
    cwd = cwd or str(Path.cwd())
    if not _WINDOWS:
        return f"{cwd}/{name}" if "/" in name and not name.startswith("/") else name
    if not re.search(r"[\\/]", name) or name.startswith("/"):
        return name
    return ntpath.abspath(ntpath.join(cwd, name))


def _seam_path(path: str) -> str:
    return path.replace("\\", "/") if _WINDOWS else path


def _seam_bash() -> str | None:
    if not _WINDOWS:
        return shutil.which("bash")
    git = shutil.which("git")
    if git is None:
        return None
    bash = Path(git).parents[1] / "bin" / "bash.exe"
    return str(bash) if bash.is_file() else None


__all__ = (
    "GH_HTTP_STATUS_RE",
    "GRAPHQL_UNAVAILABLE_MARKERS",
    "READ_ATTEMPTS",
    "READ_RETRY_ALLOWANCE",
    "RETRY_BASE_SECONDS",
    "RETRY_CAP_SECONDS",
    "SEAM_COOL_DOWN_EXIT",
    "_GRAPHQL_WRITE",
    "_WINDOWS",
    "GraphQLUnavailableError",
    "_call_pool",
    "_default_timeout_seconds",
    "_endpoint",
    "_ghx_bin",
    "_increment_read_retries",
    "_is_write",
    "_limits_pool",
    "_read_retries_sent",
    "_reset_read_retries",
    "_retry_clock",
    "_retry_sleep",
    "_retryable_read",
    "_seam_argv",
    "_seam_bash",
    "_seam_path",
    "_single_attempt",
    "_transient_status",
    "gh_http_status",
    "gh_timeout_seconds",
    "is_graphql_unavailable",
    "set_gh_timeout_seconds",
    "single_attempt",
)
