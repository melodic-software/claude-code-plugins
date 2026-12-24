"""Locate the `.claude.json` state file that belongs to a Claude Code config dir."""

from __future__ import annotations

import os
from collections.abc import Callable, Mapping
from pathlib import Path


def state_file(config_dir: str, resolve_dir: Callable[[Mapping[str, str]], str]) -> str:
    """Inside a relocated config dir, but beside the default one."""
    root = Path(config_dir)
    relocated = os.environ.get("CLAUDE_CONFIG_DIR")
    env_names_root = bool(relocated) and Path(relocated).resolve() == root.resolve()
    default = Path(resolve_dir({**os.environ, "CLAUDE_CONFIG_DIR": ""}))
    if root.resolve() == default.resolve() and not env_names_root:
        root = default.parent
    return str(root / ".claude.json")
