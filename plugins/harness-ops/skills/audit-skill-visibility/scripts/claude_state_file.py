"""Locate the `.claude.json` state file that belongs to a Claude Code config dir."""

from __future__ import annotations

import os
from collections.abc import Callable, Mapping
from pathlib import Path


def state_file(config_dir: str, resolve_dir: Callable[[Mapping[str, str]], str]) -> str:
    """Inside a relocated config dir, but beside a default one, also of another home."""
    root = Path(config_dir)
    relocated = os.environ.get("CLAUDE_CONFIG_DIR")
    if relocated and Path(relocated).resolve() == root.resolve():
        return str(root / ".claude.json")
    default = Path(resolve_dir({**os.environ, "CLAUDE_CONFIG_DIR": ""}))
    if root.resolve() == default.resolve():
        return str(default.parent / ".claude.json")
    inside = root / ".claude.json"
    named_default = root.name == default.name
    return str(
        root.parent / ".claude.json"
        if named_default and not inside.is_file()
        else inside
    )
