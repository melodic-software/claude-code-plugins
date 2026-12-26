"""Allowlisted JSON settings reader and env precedence resolver for audit-performance."""

from __future__ import annotations

import json
from collections.abc import Mapping
from pathlib import Path
from typing import Any

ALLOWLISTED_READS = (
    "settings.json",
    ".last-cleanup",
    "hooks.json",
    "installed_plugins.json",
)


def read_json(path: Path) -> tuple[dict[str, Any] | None, str | None]:
    if path.name not in ALLOWLISTED_READS:
        raise AssertionError(f"content read outside the allowlist: {path.name}")
    if not path.is_file():
        return None, None
    try:
        parsed: object = json.loads(path.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError, UnicodeDecodeError) as exc:
        return None, f"{path.name}: {exc}"
    return parsed if isinstance(parsed, dict) else None, None


def configured_env(
    name: str, settings_env: Mapping[str, object], env: Mapping[str, str]
) -> tuple[str | None, str | None]:
    if name in settings_env:
        return str(settings_env[name]), "settings.json env"
    if name in env:
        return str(env[name]), "engine process environment"
    return None, None
