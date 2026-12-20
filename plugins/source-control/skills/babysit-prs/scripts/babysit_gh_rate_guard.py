"""Process-level GitHub API rate-limit guard, headroom tracking, and exit hooks."""

from __future__ import annotations

import atexit
import contextlib
import importlib
import json
import math
import os
import re
import subprocess
import sys
import time
from collections.abc import Iterable, Mapping
from dataclasses import KW_ONLY, dataclass
from typing import Any

import babysit_gh_budget as _budget
import babysit_gh_rate_stops as _stops
import babysit_gh_seam as _seam
from babysit_gh_rate_stops import (
    _SUBCOMMAND_POOLS,
    ALL_POOLS,
    FALLBACK_RESET_SECONDS,
    GRAPHQL_RATE_LIMITED,
    LIMITS_FIELDS,
    MAX_RESET,
    NO_MARGINS,
    PRIMARY_FALLBACK_SECONDS,
    RATE_LIMIT_MESSAGE,
    RATE_LIMIT_STATUSES,
    READ_FLOOR_WAIT_ENV,
    RESOURCE_RE,
    SECONDARY_MESSAGE,
    URL_POOLS,
    RateLimitExhausted,
    _body_and_errors,
    _int_header,
    server_error_hold,
)
from babysit_util import dig, is_json_object, json_object


def read_floor_wait_seconds() -> int:
    """`READ_FLOOR_WAIT_ENV` as whole seconds; 0 when unset or not one."""
    value = os.environ.get(READ_FLOOR_WAIT_ENV, "")
    return int(value) if re.fullmatch(r"[0-9]{1,5}", value) else 0


def read_floor_refusals() -> dict[str, int | None]:
    """Each pool a read was refused for below its read floor, with the reset
    its last reading named (None when it named none)."""
    return dict(_floored)


def forget_read_floor(pools: Iterable[str]) -> None:
    """Drop the readings and refusals of `pools`, once their reset has passed:
    the next read goes out and reads the pool again."""
    for pool in pools:
        _headroom.pop(pool, None)
        _headroom_reset.pop(pool, None)
        _floored.pop(pool, None)


_tripped: dict[str, RateLimitExhausted] = {}
_headroom: dict[str, tuple[int, int]] = {}
_headroom_reset: dict[str, int] = {}
_floored: dict[str, int | None] = {}
_limits: dict[str, dict[str, float]] = {}
_trip_reported = False


def reset_rate_guard() -> None:
    """Forget every trip, reading, loaded share, job stop and sent retry (tests)."""
    global _trip_reported
    _tripped.clear()
    _headroom.clear()
    _headroom_reset.clear()
    _floored.clear()
    _limits.clear()
    _trip_reported = False
    _stops.reset_job_stops()
    _seam._reset_read_retries()


@dataclass(frozen=True)
class _RateEvalRequest:
    _: KW_ONLY
    url: str
    status: int | None
    headers: Mapping[str, Any]
    body: Any
    now: float
    read_floor: float


def evaluate_rate_response(**kwargs: Any) -> dict[str, Any]:
    """One response against the decision table: `latched`, `low`, `pool`,
    `reset` (epoch seconds) and `reset_source`. `headers` are lowercase.
    `low` measures the header's remaining against `read_floor` of its limit."""
    req = _RateEvalRequest(**kwargs)
    url, status, headers = req.url, req.status, req.headers
    body, now, read_floor = req.body, req.now, req.read_floor
    remaining = _int_header(headers, "x-ratelimit-remaining")
    limit = _int_header(headers, "x-ratelimit-limit")
    reset_header = _int_header(headers, "x-ratelimit-reset")
    ra = _int_header(headers, "retry-after")
    body, errors = _body_and_errors(body)
    graphql = any(r.search(url) for r, p in URL_POOLS if p == "graphql")
    messages = [body.get("message")]
    if graphql:
        messages += [error.get("message") for error in errors]
    texts = [str(text if text is not None else "") for text in messages]
    signaled = status in RATE_LIMIT_STATUSES or graphql
    msg = signaled and any(RATE_LIMIT_MESSAGE.search(text) for text in texts)
    secondary = signaled and any(SECONDARY_MESSAGE.search(text) for text in texts)
    gql = any(error.get("type") == GRAPHQL_RATE_LIMITED for error in errors)
    too_many = status == 429
    latched = remaining == 0 or ra is not None or msg or gql or too_many
    low = bool(limit) and remaining is not None and remaining < read_floor * limit
    result: dict[str, Any] = {
        "latched": latched,
        "low": low,
        "pool": None,
        "reset": None,
        "reset_source": None,
    }
    if not latched:
        return result
    if ra is not None or secondary or ((msg or too_many) and remaining != 0):
        pool = ALL_POOLS
    else:
        resource = str(headers.get("x-ratelimit-resource") or "")
        pool = resource if RESOURCE_RE.fullmatch(resource) else None
        pool = pool or next((p for r, p in URL_POOLS if r.search(url)), "core")
    candidates: list[tuple[int, int, str]] = []
    now = math.floor(now)
    if ra is not None:
        candidates.append((now + ra, 1, "retry-after"))
    if remaining == 0 and reset_header is not None:
        candidates.append((reset_header, 0, "x-ratelimit-reset"))
    best = max(candidates, default=None)
    if best is not None and best[0] > now:
        reset, _, source = best
    else:
        wait = FALLBACK_RESET_SECONDS if best or secondary else PRIMARY_FALLBACK_SECONDS
        reset, source = now + wait, "fallback"
    result.update(pool=pool, reset=min(reset, MAX_RESET), reset_source=source)
    return result


def pool_limits(pool: str) -> dict[str, float] | str:
    """`limits.api.<pool>`'s shares, unset ones from rate-limits.json, or why
    they cannot be read. Read through the pipeline config's own reader;
    only a read that succeeded is kept, so a failure is read again next call."""
    limits = _limits.get(pool) or _read_pool_limits(pool)
    if not isinstance(limits, str):
        _limits[pool] = limits
    return limits


def warm_rate_guard() -> None:
    """Read every `limits.api` pool rate-limits.json names now, before a test
    fakes the subprocess seam the reader runs through."""
    if _stops.LIMITS_DEFAULTS is None:
        return
    try:
        defaults = json.loads(_stops.LIMITS_DEFAULTS.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return
    for pool in json_object(defaults):
        pool_limits(str(pool))


def _read_pool_limits(pool: str) -> dict[str, float] | str:
    if (
        _stops.LIMITS_CONFIG is None
        or _stops.LIMITS_DEFAULTS is None
        or not _stops.LIMITS_CONFIG.exists()
    ):
        return dict(NO_MARGINS)
    importlib.import_module("babysit_merge_policy")
    import babysit_merge_policy_types as policy_types  # noqa: PLC0415 - imports this module
    import babysit_merge_policy_yaml as policy_yaml  # noqa: PLC0415 - imports this module

    try:
        defaults = json.loads(_stops.LIMITS_DEFAULTS.read_text(encoding="utf-8"))
        text = _stops.LIMITS_CONFIG.read_text(encoding="utf-8")
        keys = [(f"limits.api.{pool}.{name}", False) for name in LIMITS_FIELDS]
        values = policy_yaml._concern_values(text, keys, _stops._reader_run)
    except (OSError, ValueError, policy_types.PolicyReadError) as exc:
        return f"limits.api unreadable: {exc}"
    if values is None:
        return f"{_stops.LIMITS_CONFIG.name} does not parse"
    shares: dict[str, float] = {}
    for name, (key, _) in zip(LIMITS_FIELDS, keys, strict=True):
        raw = values[key][0] if values[key] else dig(defaults, pool, name)
        try:
            share = float(raw)
        except (TypeError, ValueError):
            share = math.nan
        typed = bool(values[key]) or isinstance(raw, (int, float))
        if isinstance(raw, bool) or not typed or not 0 <= share <= 1:
            return f"limits.api.{pool}.{name} is not a share: {raw!r}"
        shares[name] = share
    return shares


def _refuse_if_exhausted(pool: str | None, limits_pool: str) -> None:
    pools = _SUBCOMMAND_POOLS if pool is None else (pool,)
    for name in (*pools, ALL_POOLS):
        trip = _tripped.get(name)
        if trip is None:
            continue
        if trip.reset is not None and time.time() >= trip.reset:
            del _tripped[name]
            continue
        raise RateLimitExhausted(trip.pool, trip.reset, trip.reason, trip.server_status)
    for name in pools:
        at = _stops.stopped_until(name)
        if at is not None:
            held = name if (_stops._job_stops or {}).get(name) == at else ALL_POOLS
            raise _trip(
                held,
                at,
                _stops._job_stops_error or "a stop this job recorded",
                _stops.stop_server_status(name),
            )
    limits = pool_limits(limits_pool)
    if isinstance(limits, str):
        raise RateLimitExhausted(ALL_POOLS, None, f"fail closed: {limits}")


def _trip(
    pool: str, reset: float | None, reason: str, server_status: int | None = None
) -> RateLimitExhausted:
    trip = RateLimitExhausted(pool, reset, reason, server_status)
    _tripped[pool] = trip
    return trip


@dataclass(frozen=True)
class _GuardResponseRequest:
    limits_pool: str
    args: list[str]
    proc: subprocess.CompletedProcess[Any]
    status: int | None
    headers: Mapping[str, str]
    _: KW_ONLY
    binary: bool


def _guard_response(*args: Any, **kwargs: Any) -> None:
    """Record the response's headroom and trip the latch when it shows its
    pool exhausted. A rate-limited failure raises now; a success that spent
    the pool returns its answer, and the next call to the pool raises. Either
    way the process exits `RATE_LIMIT_EXIT` (`_exit_red_if_tripped`): the merge
    workflow's shell steps after it read no stop file, only that exit code.

    A non-`api` subcommand prints no headers, only gh's message: one naming a
    rate limit reads as a 403 carrying it, which latches every pool."""
    req = _GuardResponseRequest(*args, **kwargs)
    limits_pool, args_list, proc = req.limits_pool, req.args, req.proc
    status, headers, binary = req.status, req.headers, req.binary
    limits = pool_limits(limits_pool)
    if isinstance(limits, str):
        raise RateLimitExhausted(ALL_POOLS, None, f"fail closed: {limits}")
    url, body = _seam._endpoint(args_list), None
    if proc.returncode != 0:
        text = "" if binary else proc.stdout
        try:
            body = json.loads(text)
        except ValueError:
            body = None
        if not is_json_object(body):
            body = {"message": proc.stderr}
        if status is None:
            status = _seam.gh_http_status(proc.stderr)
        if not url and RATE_LIMIT_MESSAGE.search(proc.stderr or ""):
            status = status or 403
    reading = evaluate_rate_response(
        url=url,
        status=status,
        headers=headers,
        body=body,
        now=time.time(),
        read_floor=limits["read-floor"],
    )
    remaining = _int_header(headers, "x-ratelimit-remaining")
    limit = _int_header(headers, "x-ratelimit-limit")
    resource = headers.get("x-ratelimit-resource")
    if remaining is not None and limit and resource in (None, "core", "graphql"):
        _headroom[limits_pool] = (remaining, limit)
        reset = _int_header(headers, "x-ratelimit-reset")
        if reset is None:
            _headroom_reset.pop(limits_pool, None)
        else:
            _headroom_reset[limits_pool] = reset
    if not reading["latched"]:
        return
    server = server_error_hold(status=status, headers=headers, body=body)
    status_label = status if status is not None else "error"
    trip = _trip(
        reading["pool"],
        reading["reset"],
        f"{reading['reset_source']} reset, HTTP {status_label}",
        status if server else None,
    )
    _stops._record_stop(reading["pool"], reading["reset"], trip.server_status)
    if proc.returncode != 0:
        raise trip


def _below(pool: str | None, field: str) -> bool:
    pools = list(_headroom) if pool is None else [pool]
    for name in pools:
        limits = pool_limits(name)
        if isinstance(limits, str):
            return True
        reading = _headroom.get(name)
        if not reading:
            continue
        remaining, limit = reading
        if remaining < limits[field] * limit:
            return True
    return False


def low_headroom(pool: str | None = None) -> bool:
    """Whether `pool` (any pool read so far, when None) last read below its
    `read-floor` share of the header's limit, or its limits are unreadable.
    Report-only reads are skipped then."""
    return _below(pool, "read-floor")


def writes_paused(pool: str | None = None) -> bool:
    """Whether `pool` (any pool read so far, when None) last read below its
    `writer-pause` share, or its limits are unreadable. `_run_gh` sends no
    write then."""
    return _below(pool, "writer-pause")


RATE_LIMIT_EXIT = 75


def _report_trip(exc: RateLimitExhausted) -> None:
    global _trip_reported
    if not _trip_reported:
        _trip_reported = True
        print(exc.error_line(), file=sys.stderr, flush=True)


def _rate_limit_excepthook(kind: Any, value: Any, traceback: Any) -> None:
    if isinstance(value, RateLimitExhausted):
        _report_trip(value)
        return
    _previous_excepthook(kind, value, traceback)


def _exit_red_if_tripped() -> None:
    """A process the guard stopped exits `RATE_LIMIT_EXIT`, whether the trip
    reached the top or a handler swallowed it."""
    if _tripped or _trip_reported:
        if _tripped:
            _report_trip(next(iter(_tripped.values())))
        with contextlib.suppress(OSError, ValueError):
            _budget._emit_gh_call_summary()
        with contextlib.suppress(OSError, ValueError):
            sys.stdout.flush()
        os._exit(RATE_LIMIT_EXIT)


_previous_excepthook = sys.excepthook
sys.excepthook = _rate_limit_excepthook
atexit.register(_exit_red_if_tripped)


__all__ = (
    "RATE_LIMIT_EXIT",
    "_below",
    "_exit_red_if_tripped",
    "_floored",
    "_guard_response",
    "_headroom",
    "_headroom_reset",
    "_limits",
    "_previous_excepthook",
    "_rate_limit_excepthook",
    "_read_pool_limits",
    "_refuse_if_exhausted",
    "_report_trip",
    "_trip",
    "_trip_reported",
    "_tripped",
    "evaluate_rate_response",
    "forget_read_floor",
    "low_headroom",
    "pool_limits",
    "read_floor_refusals",
    "read_floor_wait_seconds",
    "reset_rate_guard",
    "warm_rate_guard",
    "writes_paused",
)
