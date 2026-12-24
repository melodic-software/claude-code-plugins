# GENERATED from lib/claude_config_dir.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Resolve the Claude Code config directory the way Claude Code does.

Precedence: explicit > CLAUDE_CONFIG_DIR > ~/.claude. A leading `~` is expanded
in an explicit path only: Claude Code uses CLAUDE_CONFIG_DIR as written and
resolves a relative value, `~/x` included, against the working directory.
Stdlib only, Python 3.10+. Vendored via scripts/shared-copies.txt.
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from pathlib import Path


def _home_from_env(env: Mapping[str, str]) -> str:
    return env.get("HOME") or env.get("USERPROFILE") or str(Path.home())


def expand_home(
    raw: str | Path,
    *,
    env: Mapping[str, str] | None = None,
    home: Path | None = None,
) -> Path:
    """Expand a leading `~` using `home`, `env`, or the process home directory."""
    text = str(raw)
    if text == "~" or text.startswith(("~/", "~\\")):
        if home is not None:
            return Path(str(home) + text[1:])
        if env is not None:
            return Path(_home_from_env(env) + text[1:])
        return Path(text).expanduser()
    return Path(text).expanduser()


def resolve_claude_config_dir(
    explicit: str | Path | None = None,
    *,
    env: Mapping[str, str] | None = None,
    home: Path | None = None,
) -> Path:
    """Resolve Claude config dir: explicit > CLAUDE_CONFIG_DIR > ~/.claude."""
    if explicit is not None and str(explicit):
        return expand_home(explicit, env=env, home=home)
    mapping = os.environ if env is None else env
    env_dir = mapping.get("CLAUDE_CONFIG_DIR")
    if env_dir:
        return Path(env_dir).absolute()
    if home is not None:
        base = home
    elif env is not None:
        base = Path(_home_from_env(env))
    else:
        base = Path.home()
    return base / ".claude"
