#!/usr/bin/env python3
"""Enumerate the Claude Code ecosystem on this machine.

Emits one JSON document describing what this machine can invoke: the built-in
commands, skills, workflows, tools and subagents the official docs name, and
every installed plugin component.

Two independent evidence sources, never conflated in the output:

  docs  - the commands, tools and subagents pages: names are a floor.
  disk  - settings, marketplaces, and plugin trees under the config dir.
"""

from __future__ import annotations

import sys
from pathlib import Path

_LIB_DIR = Path(__file__).resolve().parents[3] / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

_SCRIPT_DIR = Path(__file__).resolve().parent
if str(_SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPT_DIR))

from inventory_lib.cli import main  # noqa: E402

__all__ = ["main"]

if __name__ == "__main__":
    raise SystemExit(main())
