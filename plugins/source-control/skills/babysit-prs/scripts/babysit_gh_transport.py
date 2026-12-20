"""Isolated gh subprocess invocation, retries, header capture, and pagination."""

from __future__ import annotations

import json
import os
import random
import re
import subprocess
import sys
import time
from collections.abc import Mapping
from typing import Any, Literal, overload

import babysit_gh_budget as _budget
import babysit_gh_rate_guard as _rate_guard
import babysit_gh_rate_stops as _stops
import babysit_gh_seam as _seam
from babysit_util import (
    CommandOptions,
    is_json_array,
    is_json_object,
    read_seconds_left,
    run_command,
)


def _run_gh(
    args: list[str],
    *,
    timeout_seconds: float | None,
    check: bool,
    env_overrides: Mapping[str, str] | None = None,
    binary: bool = False,
) -> subprocess.CompletedProcess[Any]:
    """The one gh invocation seam; `None` means the process-wide default timeout.
    `env_overrides` layers onto the environment for this call only, such as a
    `GH_TOKEN` other than the process's; `binary` keeps stdout as bytes. Every
    call is counted before it runs, so a failed or timed-out call is counted
    too, and the process prints the counts to stderr on exit
    (`gh_call_summary`). A REST `api <endpoint> --paginate --slurp` read goes
    one guarded page at a time (`_run_pages`)."""
    if not binary and _is_paged_read(args):
        proc = _run_pages(
            args, timeout_seconds=timeout_seconds, env_overrides=env_overrides
        )
    else:
        proc, _ = _send(
            args,
            timeout_seconds=timeout_seconds,
            env_overrides=env_overrides,
            binary=binary,
        )
    if check and proc.returncode != 0:
        detail = proc.stderr.strip() or ("" if binary else proc.stdout.strip())
        raise RuntimeError(f"{' '.join(['gh', *args])} failed: {detail}")
    return proc


_LINK_NEXT = re.compile(r'<([^<>\s]+)>;\s*rel="next"')
_API_ORIGIN = re.compile(r"^https://[^/]+/(api/v3/)?")


def _is_paged_read(args: list[str]) -> bool:
    """Whether a call is the REST `api <endpoint> --paginate --slurp` read the
    babysit scripts make; gh would send its later pages unseen by the guard."""
    return (
        len(args) == 4
        and args[0] == "api"
        and sorted(args[2:]) == ["--paginate", "--slurp"]
        and not args[1].startswith("-")
        and _seam._call_pool(args) != "graphql"
    )


def _run_pages(
    args: list[str],
    *,
    timeout_seconds: float | None,
    env_overrides: Mapping[str, str] | None,
) -> subprocess.CompletedProcess[Any]:
    """`gh api --paginate --slurp` rebuilt from guarded single-page calls
    following `Link: rel="next"`, so each page's headers can stop the next
    page and every later call. Returns the `--slurp` shape, a JSON array of
    the page bodies, or the first failed page's answer. The pages share the
    one timeout a single call would get."""
    total = _seam.gh_timeout_seconds() if timeout_seconds is None else timeout_seconds
    deadline = time.monotonic() + total
    endpoint = args[1]
    bodies: list[Any] = []
    while True:
        left = deadline - time.monotonic()
        if left <= 0:
            raise RuntimeError(f"{' '.join(['gh', *args])} timed out after {total:g}s")
        proc, headers = _send(
            ["api", endpoint],
            timeout_seconds=left,
            env_overrides=env_overrides,
            binary=False,
        )
        if proc.returncode != 0:
            return proc
        try:
            bodies.append(json.loads(proc.stdout))
        except ValueError:
            return subprocess.CompletedProcess(
                proc.args, 1, proc.stdout, f"page {len(bodies) + 1} is not JSON"
            )
        following = _LINK_NEXT.search(headers.get("link", ""))
        if following is None:
            return subprocess.CompletedProcess(
                proc.args, 0, json.dumps(bodies), proc.stderr
            )
        endpoint = _API_ORIGIN.sub("", following[1])


def _send(
    args: list[str],
    *,
    timeout_seconds: float | None,
    env_overrides: Mapping[str, str] | None,
    binary: bool,
) -> tuple[subprocess.CompletedProcess[Any], dict[str, str]]:
    """`_send_once`, sent again while a read answers a transient 5xx, under the
    outage posture's element 1 (docs/conventions/pr-pipeline/README.md): at most
    `_seam.READ_ATTEMPTS`, each wait a full-jitter share of a capped doubling. The
    attempts share the one timeout a call gets, and a retry that would not fit
    in it or in the read phase (`read_deadline`) is not sent: the last answer
    stands, as a single failed read does. An answer with no header block is
    never sent again, since a Retry-After on it cannot be seen, and neither is
    one whose headers hold a Retry-After: `_guard_response` stops the process on
    a value in seconds, and any other form returns as the failed read."""
    left = _seam.gh_timeout_seconds() if timeout_seconds is None else timeout_seconds
    deadline = _seam._retry_clock() + left
    for attempt in range(1, _seam.READ_ATTEMPTS):
        began = _seam._retry_clock()
        proc, headers, status = _send_once(
            args, timeout_seconds=left, env_overrides=env_overrides, binary=binary
        )
        status = _seam._transient_status(args, proc, status, headers, binary=binary)
        if status is None:
            return proc, headers
        wait = random.uniform(  # noqa: S311 - retry jitter, not cryptographic
            0,
            min(_seam.RETRY_CAP_SECONDS, _seam.RETRY_BASE_SECONDS * 2 ** (attempt - 1)),
        )
        now = _seam._retry_clock()
        if min(deadline - now, read_seconds_left()) - wait < now - began:
            return proc, headers
        has_override = bool(env_overrides and "GH_TOKEN" in env_overrides)
        kind = _budget._gh_call_kind(args, has_override=has_override)
        print(
            f"babysit-gh retry: {kind} answered HTTP "
            f"{status} on attempt {attempt} of {_seam.READ_ATTEMPTS}; "
            f"sending again in {wait:.1f}s",
            file=sys.stderr,
            flush=True,
        )
        _seam._retry_sleep(wait)
        left = deadline - _seam._retry_clock()
        if min(left, read_seconds_left()) <= 0:
            return proc, headers
        _seam._increment_read_retries()
    proc, headers, _ = _send_once(
        args, timeout_seconds=left, env_overrides=env_overrides, binary=binary
    )
    return proc, headers


def _send_once(
    args: list[str],
    *,
    timeout_seconds: float | None,
    env_overrides: Mapping[str, str] | None,
    binary: bool,
) -> tuple[subprocess.CompletedProcess[Any], dict[str, str], int | None]:
    guarded = bool(args) and args[0] not in _stops._LOCAL_SUBCOMMANDS
    pool = _seam._call_pool(args)
    limits_pool = _seam._limits_pool(args, env_overrides)
    if guarded:
        _rate_guard._refuse_if_exhausted(pool, limits_pool)
    write = guarded and _seam._is_write(args)
    if write and _rate_guard.writes_paused(limits_pool):
        raise _stops.WritesPaused(
            f"{' '.join(['gh', *args[:2]])} not sent: the {limits_pool} pool "
            "is below its writer-pause share"
        )
    if (
        guarded
        and not write
        and os.environ.get(_stops.READ_FLOOR_STOP_ENV) == "1"
        and _rate_guard.low_headroom(limits_pool)
    ):
        _rate_guard._floored[limits_pool] = _rate_guard._headroom_reset.get(limits_pool)
        raise _stops.ReadsFloored(
            f"{' '.join(['gh', *args[:2]])} not sent: the {limits_pool} pool "
            f"{_stops.READ_FLOOR_REFUSAL}"
        )
    has_override = bool(env_overrides and "GH_TOKEN" in env_overrides)
    kind = _budget._gh_call_kind(args, has_override=has_override)
    _budget._gh_call_counts[kind] = _budget._gh_call_counts.get(kind, 0) + 1
    include = not binary and _budget._includes_headers(args)
    budget_bucket = _budget._api_budget_bucket(has_override)
    traced = guarded and not include and budget_bucket is not None
    seam = _seam._seam_argv() if guarded else None
    env = dict(env_overrides or {})
    if traced:
        env["GH_DEBUG"] = "1"
    if seam:
        env["GHX_TAG"] = os.environ.get("GHX_TAG") or "babysit"
        if os.environ.get("GHX_BIN"):
            env["GHX_BIN"] = _seam._seam_path(_seam._ghx_bin())
    argv = [
        *(seam or [_seam._ghx_bin()]),
        *(["api", "-i", *args[1:]] if include else args),
    ]
    proc = run_command(
        argv,
        CommandOptions(
            allowed_executables=(argv[0],),
            timeout_seconds=(
                timeout_seconds
                if timeout_seconds is not None
                else _seam.gh_timeout_seconds()
            ),
            check=False,
            env_overrides=env or env_overrides,
            binary=binary,
        ),
    )
    if seam and proc.returncode == _seam.SEAM_COOL_DOWN_EXIT:
        until = re.search(r"until epoch (\d{1,12})", proc.stderr or "")
        raise _rate_guard._trip(
            pool or _stops.ALL_POOLS,
            int(until.group(1)) if until else None,
            (proc.stderr or "gh-reads cool-down").strip().splitlines()[0],
        )
    status, headers = None, {}
    if include:
        status, headers, proc.stdout = _budget._split_headers(proc.stdout)
        if budget_bucket and status is not None:
            _budget._api_budget_write(
                budget_bucket, status, headers, _budget.api_route(_seam._endpoint(args))
            )
    elif traced and budget_bucket:
        proc.stderr = _budget._api_budget_trace(budget_bucket, proc.stderr)
    if guarded:
        _rate_guard._guard_response(
            limits_pool,
            args,
            _rate_guard._GuardResponseInput(proc, status, headers, binary=binary),
        )
    return proc, headers, status


def run_gh(args: list[str], *, timeout_seconds: float | None = None) -> str:
    """Run a gh command, raising on timeout or nonzero exit; returns stdout."""
    return _run_gh(args, timeout_seconds=timeout_seconds, check=True).stdout


@overload
def gh_capture(
    args: list[str],
    *,
    timeout_seconds: float | None = ...,
    env_overrides: Mapping[str, str] | None = ...,
    binary: Literal[False] = ...,
) -> subprocess.CompletedProcess[str]: ...


@overload
def gh_capture(
    args: list[str],
    *,
    timeout_seconds: float | None = ...,
    env_overrides: Mapping[str, str] | None = ...,
    binary: Literal[True],
) -> subprocess.CompletedProcess[Any]: ...


def gh_capture(
    args: list[str],
    *,
    timeout_seconds: float | None = None,
    env_overrides: Mapping[str, str] | None = None,
    binary: bool = False,
) -> subprocess.CompletedProcess[Any]:
    """Run a gh command capturing stdout/stderr/returncode without raising on
    nonzero exit -- for callers that inspect the returncode themselves.
    `binary` keeps stdout as bytes."""
    return _run_gh(
        args,
        timeout_seconds=timeout_seconds,
        check=False,
        env_overrides=env_overrides,
        binary=binary,
    )


def gh_api_with_headers(
    args: list[str],
    *,
    timeout_seconds: float | None = None,
    env_overrides: Mapping[str, str] | None = None,
) -> tuple[subprocess.CompletedProcess[str], dict[str, str]]:
    """One `gh api` request, as `gh_capture` sends it, and its response
    headers by lowercase name (none for a call `_includes_headers` sends
    without -i)."""
    return _send(
        args,
        timeout_seconds=timeout_seconds,
        env_overrides=env_overrides,
        binary=False,
    )


def gh_json(args: list[str], env_overrides: Mapping[str, str] | None = None) -> Any:
    text = _run_gh(
        args, timeout_seconds=None, check=True, env_overrides=env_overrides
    ).stdout
    return json.loads(text) if text.strip() else None


def gh_json_graphql(args: list[str], *, label: str) -> Any:
    """Run a GraphQL-backed `gh` command, separating the refusal from a failure.

    Raises `GraphQLUnavailableError` when the session is not served GraphQL at
    all, and re-raises everything else unchanged, so a caller can substitute
    REST for the first without swallowing the second. Routed through `gh_json`
    so this stays the module's one gh-JSON seam.
    """
    try:
        return gh_json(args)
    except RuntimeError as exc:
        if _seam.is_graphql_unavailable(exc):
            raise _seam.GraphQLUnavailableError(
                f"{label}: GitHub's GraphQL API is not served to this session ({exc})"
            ) from exc
        raise


def flatten_paginated_items(
    value: Any, label: str, *, items_key: str | None = None
) -> list[dict[str, Any]]:
    """Flatten `gh api --paginate --slurp` output and reject unknown shapes.

    `--slurp` collects one entry per page and each entry keeps the endpoint's
    own shape: an ARRAY endpoint (`/pulls`, `/issues/{n}/comments`) yields an
    array per page, and an OBJECT endpoint yields an object per page. Most of
    this module's endpoints are the first kind, which the default handles.

    `items_key` names the member carrying the items on the second kind. It is
    required there, because an object page is indistinguishable from a single
    item by shape alone: without it, the check-runs payload
    `{total_count, check_runs: [...]}` is returned AS a check run, one per
    page, each with no name, no status and no conclusion, and every real check
    run on the commit disappears behind it.
    """
    items: list[Any]
    if items_key is not None:
        pages = value if is_json_array(value) else [value]
        if not all(
            is_json_object(page) and is_json_array(page.get(items_key))
            for page in pages
        ):
            raise RuntimeError(f"Unexpected paginated response for {label}")
        items = [item for page in pages for item in page[items_key]]
    elif not is_json_array(value):
        raise RuntimeError(f"Unexpected paginated response for {label}")
    elif value and all(is_json_array(page) for page in value):
        items = [item for page in value for item in page]
    else:
        items = list(value)
    if not all(is_json_object(item) for item in items):
        raise RuntimeError(f"Unexpected paginated response items for {label}")
    return items


def fetch_paginated_api(
    endpoint: str,
    label: str,
    *,
    items_key: str | None = None,
    env_overrides: Mapping[str, str] | None = None,
) -> list[dict[str, Any]]:
    args = ["api", endpoint, "--paginate", "--slurp"]
    data = gh_json(args, env_overrides) if env_overrides else gh_json(args)
    return flatten_paginated_items(data, label, items_key=items_key)


__all__ = (
    "_API_ORIGIN",
    "_LINK_NEXT",
    "_is_paged_read",
    "_run_gh",
    "_run_pages",
    "_send",
    "_send_once",
    "fetch_paginated_api",
    "flatten_paginated_items",
    "gh_api_with_headers",
    "gh_capture",
    "gh_json",
    "gh_json_graphql",
    "run_gh",
)
