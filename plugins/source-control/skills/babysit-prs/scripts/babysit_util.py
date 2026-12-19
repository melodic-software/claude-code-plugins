#!/usr/bin/env python3
"""Shared low-level primitives for the babysit-prs engine and CLIs.

Deliberately small mixed-utility module: stdio configuration, JSON narrowing
helpers, timestamp parsing, comma-separated option parsing, the head-SHA pin
floor, and the single subprocess core every script funnels through. Splitting
these tiny concerns into separate modules would cost more coupling than it buys
cohesion.
"""

from __future__ import annotations

import math
import os
import shutil
import subprocess
import sys
import time
from collections.abc import Collection, Iterator, Mapping
from contextlib import contextmanager, suppress
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, Literal, TypeGuard, overload

MIN_HEAD_SHA_PREFIX_LENGTH = 12
DEFAULT_COMMAND_TIMEOUT_SECONDS = 60.0

_clock = time.monotonic
_read_deadline: float | None = None


class DeadlineReached(BaseException):
    """A read phase reached its deadline before its next command started.

    A BaseException, so no `except Exception` (or narrower) handler on the way
    up turns it into a verdict."""


def deadline_after(seconds: float | None) -> float | None:
    """The deadline `seconds` from now, for `read_deadline`; None for None."""
    return None if seconds is None else _clock() + seconds


def _reached(at: float | None) -> bool:
    return at is not None and _clock() >= at


def read_seconds_left() -> float:
    """The seconds before the current read phase's deadline; infinite outside
    a phase (`read_deadline`)."""
    return math.inf if _read_deadline is None else _read_deadline - _clock()


@contextmanager
def read_deadline(at: float | None) -> Iterator[None]:
    """Bound a phase that only reads: past `at` (from `deadline_after`),
    entering it or starting any command inside it raises `DeadlineReached`.
    Outside the phase nothing is bounded, so a write is never cut short; a
    command already running finishes under its own timeout. `None` bounds
    nothing."""
    global _read_deadline
    if _reached(at):
        raise DeadlineReached
    _read_deadline = at
    try:
        yield
    finally:
        _read_deadline = None


def is_json_object(value: Any) -> TypeGuard[dict[Any, Any]]:
    """True when a decoded JSON value is an object.

    Narrows to `dict[Any, Any]`, not `dict[str, Any]`: the check never
    inspects the keys, so it cannot promise they are strings.
    """
    return isinstance(value, dict)


def is_json_array(value: Any) -> TypeGuard[list[Any]]:
    """True when a decoded JSON value is an array.

    Narrows to `list[Any]`: the check establishes the container and inspects no
    element, which is precisely what `Any` element type asserts.
    """
    return isinstance(value, list)


def json_object(value: Any) -> dict[str, Any]:
    """Return a shallow copy of a JSON object, or an empty object."""
    return dict(value) if is_json_object(value) else {}


def json_array(value: Any) -> list[Any]:
    """Return a shallow copy of a JSON array, or an empty array."""
    return list(value) if is_json_array(value) else []


def dig(value: Any, *keys: str) -> Any:
    """Walk nested dict keys, returning None if any level is absent or not a dict.

    Lets callers narrow untyped JSON without inline type-ignore suppressions.
    """
    for key in keys:
        if not is_json_object(value):
            return None
        value = value.get(key)
    return value


def configure_stdio() -> None:
    """Force UTF-8 text output so non-cp1252 characters survive the console.

    PR titles and bot-feedback previews carry arbitrary Unicode (`->`, em dash,
    box drawing). On Windows the interpreter defaults stdout/stderr to the ANSI
    code page (cp1252), so printing such text raises UnicodeEncodeError. Calling
    `reconfigure` at runtime overrides that inherited encoding without requiring
    the caller to set PEP 540 UTF-8 mode or PYTHONIOENCODING, and is the fix the
    CPython docs point to (https://docs.python.org/3/library/io.html#io.TextIOWrapper.reconfigure,
    https://peps.python.org/pep-0540/). `errors="replace"` keeps a truly
    un-encodable stream from crashing. Guarded for streams that lack
    `reconfigure` (an in-test StringIO, a redirected pipe, or `None` under
    pythonw) so it never masks an unrelated failure.
    """
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if reconfigure is None:
            continue
        with suppress(ValueError, OSError):
            reconfigure(encoding="utf-8", errors="replace")


def parse_timestamp(value: Any) -> datetime | None:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=UTC)
    return parsed.astimezone(UTC)


def parse_csv_set(raw: str | None) -> set[str]:
    """Split a comma-separated option value into its non-empty trimmed tokens."""
    if not raw:
        return set()
    return {part.strip() for part in raw.split(",") if part.strip()}


def parse_allowed_owners(raw: str | None) -> set[str]:
    """Casefolded owner allowlist parsed from a comma-separated option value.

    Owner comparison is case-insensitive everywhere the guarded CLIs test scope,
    so the allowlist is folded once here rather than at each membership test.
    """
    return {owner.casefold() for owner in parse_csv_set(raw)}


def split_owner(repo: str) -> str:
    """The owner half of an `owner/repo` pair."""
    return repo.split("/", 1)[0]


@dataclass(frozen=True)
class CommandOptions:
    allowed_executables: Collection[str]
    timeout_seconds: float = DEFAULT_COMMAND_TIMEOUT_SECONDS
    check: bool = True
    cwd: str | Path | None = None
    env_overrides: Mapping[str, str] | None = None
    binary: bool = False


_LEGACY_COMMAND_KWARGS = frozenset(
    {"allowed_executables", "timeout_seconds", "check", "cwd", "env_overrides"}
)


def _resolve_command_options(
    options: CommandOptions | None,
    binary: bool | None,
    legacy_kwargs: dict[str, Any],
) -> CommandOptions:
    if options is not None:
        if binary is not None or legacy_kwargs:
            raise TypeError(
                "run_command() takes no extra keyword arguments when given CommandOptions"
            )
        return options
    unknown = set(legacy_kwargs) - _LEGACY_COMMAND_KWARGS
    if unknown:
        name = sorted(unknown)[0]
        raise TypeError(f"run_command() got an unexpected keyword argument {name!r}")
    if "allowed_executables" not in legacy_kwargs:
        raise TypeError(
            "run_command() missing required keyword-only argument: 'allowed_executables'"
        )
    return CommandOptions(
        allowed_executables=legacy_kwargs["allowed_executables"],
        timeout_seconds=legacy_kwargs.get(
            "timeout_seconds", DEFAULT_COMMAND_TIMEOUT_SECONDS
        ),
        check=legacy_kwargs.get("check", True),
        cwd=legacy_kwargs.get("cwd"),
        env_overrides=legacy_kwargs.get("env_overrides"),
        binary=False if binary is None else binary,
    )


@overload
def run_command(
    argv: list[str],
    options: CommandOptions | None = ...,
    *,
    binary: Literal[False] = ...,
    **legacy_kwargs: Any,
) -> subprocess.CompletedProcess[str]: ...


@overload
def run_command(
    argv: list[str],
    options: CommandOptions | None = ...,
    *,
    binary: Literal[True],
    **legacy_kwargs: Any,
) -> subprocess.CompletedProcess[Any]: ...


def run_command(
    argv: list[str],
    options: CommandOptions | None = None,
    *,
    binary: bool | None = None,
    **legacy_kwargs: Any,
) -> subprocess.CompletedProcess[Any]:
    """Run one allowlisted executable and capture its output.

    The single subprocess seam for every babysit script: argv is never a shell
    command, the executable must be named in `allowed_executables` and resolve
    on PATH, and a timeout always raises. With `check` (the default) a nonzero
    exit raises with the captured stderr; callers that inspect the returncode
    themselves pass `check=False`.

    `env_overrides` layers onto the inherited environment for this call only --
    the seam a caller uses to pin a child's locale when it must read a decision
    out of that child's human-readable output, which is otherwise translated.
    `binary` keeps stdout as bytes, for a payload such as a zip archive; stderr
    is still text.
    """
    opts = _resolve_command_options(options, binary, legacy_kwargs)
    allowed_executables = opts.allowed_executables
    timeout_seconds = opts.timeout_seconds
    check = opts.check
    cwd = opts.cwd
    env_overrides = opts.env_overrides
    use_binary = opts.binary
    if not argv:
        raise ValueError("argv must name an executable")
    if _reached(_read_deadline):
        raise DeadlineReached
    name = argv[0]
    if name not in allowed_executables:
        raise ValueError(f"executable {name!r} is not in the caller's allowlist")
    executable = shutil.which(name)
    if executable is None:
        raise RuntimeError(f"{name} executable not found on PATH")
    try:
        proc = subprocess.run(
            [executable, *argv[1:]],
            check=False,
            text=not use_binary,
            capture_output=True,
            encoding=None if use_binary else "utf-8",
            timeout=timeout_seconds,
            cwd=str(cwd) if cwd is not None else None,
            env=({**os.environ, **env_overrides} if env_overrides else None),
        )
    except subprocess.TimeoutExpired as exc:
        raise RuntimeError(
            f"{' '.join(argv)} timed out after {timeout_seconds:g}s"
        ) from exc
    if use_binary:
        proc.stderr = proc.stderr.decode("utf-8", "replace")
    if check and proc.returncode != 0:
        detail = proc.stderr.strip() or proc.stdout.strip()
        raise RuntimeError(f"{' '.join(argv)} failed: {detail}")
    return proc
