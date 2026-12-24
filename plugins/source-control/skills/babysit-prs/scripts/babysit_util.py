#!/usr/bin/env python3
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
from typing import Any, TypeGuard

MIN_HEAD_SHA_PREFIX_LENGTH = 12
DEFAULT_COMMAND_TIMEOUT_SECONDS = 60.0

_clock = time.monotonic
_read_deadline: float | None = None


class DeadlineReached(BaseException):
    pass


def deadline_after(seconds: float | None) -> float | None:
    return None if seconds is None else _clock() + seconds


def _reached(at: float | None) -> bool:
    return at is not None and _clock() >= at


def read_seconds_left() -> float:
    return math.inf if _read_deadline is None else _read_deadline - _clock()


@contextmanager
def read_deadline(at: float | None) -> Iterator[None]:
    global _read_deadline
    if _reached(at):
        raise DeadlineReached
    _read_deadline = at
    try:
        yield
    finally:
        _read_deadline = None


def is_json_object(value: Any) -> TypeGuard[dict[Any, Any]]:
    return isinstance(value, dict)


def is_json_array(value: Any) -> TypeGuard[list[Any]]:
    return isinstance(value, list)


def json_object(value: Any) -> dict[str, Any]:
    return dict(value) if is_json_object(value) else {}


def json_array(value: Any) -> list[Any]:
    return list(value) if is_json_array(value) else []


def dig(value: Any, *keys: str) -> Any:
    for key in keys:
        if not is_json_object(value):
            return None
        value = value.get(key)
    return value


def configure_stdio() -> None:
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
    if not raw:
        return set()
    return {part.strip() for part in raw.split(",") if part.strip()}


def parse_allowed_owners(raw: str | None) -> set[str]:
    return {owner.casefold() for owner in parse_csv_set(raw)}


def split_owner(repo: str) -> str:
    return repo.split("/", 1)[0]


@dataclass(frozen=True)
class CommandOptions:
    allowed_executables: Collection[str]
    timeout_seconds: float = DEFAULT_COMMAND_TIMEOUT_SECONDS
    check: bool = True
    cwd: str | Path | None = None
    env_overrides: Mapping[str, str] | None = None
    binary: bool = False


def run_command(
    argv: list[str],
    options: CommandOptions,
) -> subprocess.CompletedProcess[Any]:
    allowed_executables = options.allowed_executables
    timeout_seconds = options.timeout_seconds
    check = options.check
    cwd = options.cwd
    env_overrides = options.env_overrides
    use_binary = options.binary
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
        proc = subprocess.run(  # noqa: S603  # false-positive: no shell, and the caller allowlists the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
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
