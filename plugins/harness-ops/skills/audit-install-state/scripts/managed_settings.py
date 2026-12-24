#!/usr/bin/env python3
from __future__ import annotations

import dataclasses
import json
import os
import platform
from collections.abc import Mapping
from pathlib import Path

BASE_FILENAME = "managed-settings.json"
DROPIN_DIRNAME = "managed-settings.d"


@dataclasses.dataclass(frozen=True)
class ManagedSettingsEntry:
    path: Path
    data: object | None
    error: str | None


def base_file(
    override: str | os.PathLike | None = None,
    *,
    system: str | None = None,
    env: Mapping[str, str] | None = None,
) -> Path:
    if override:
        return Path(override)
    sys_name = platform.system() if system is None else system
    env_map = os.environ if env is None else env
    if sys_name == "Darwin":
        return Path("/Library/Application Support/ClaudeCode") / BASE_FILENAME
    if sys_name == "Windows":
        program_files = (
            env_map.get("PROGRAMFILES")
            or env_map.get("ProgramFiles")
            or r"C:\Program Files"
        )
        return Path(program_files) / "ClaudeCode" / BASE_FILENAME
    return Path("/etc/claude-code") / BASE_FILENAME


def dropin_dir(
    override: str | os.PathLike | None = None,
    *,
    system: str | None = None,
    env: Mapping[str, str] | None = None,
) -> Path:
    base = base_file(override, system=system, env=env)
    return base.parent / DROPIN_DIRNAME


def enumerate_files(base: Path) -> list[Path]:
    files: list[Path] = []
    if base.is_file():
        files.append(base)
    dropins = base.parent / DROPIN_DIRNAME
    if dropins.is_dir():
        try:
            children = sorted(dropins.iterdir(), key=lambda p: p.name)
        except OSError:
            children = []
        files.extend(
            child
            for child in children
            if not child.name.startswith(".")
            and child.name.endswith(".json")
            and child.is_file()
        )
    return files


def _load_one(path: Path) -> ManagedSettingsEntry:
    try:
        data = json.loads(path.read_text(encoding="utf-8", errors="strict"))
        return ManagedSettingsEntry(path=path, data=data, error=None)
    except (OSError, ValueError) as exc:
        return ManagedSettingsEntry(
            path=path,
            data=None,
            error=f"{type(exc).__name__}: {exc}",
        )


def load_managed_settings(base: Path) -> list[ManagedSettingsEntry]:
    return [_load_one(path) for path in enumerate_files(base)]
