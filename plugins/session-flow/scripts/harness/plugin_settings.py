from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any, TypeGuard

PLUGIN_ROOT = Path(__file__).resolve().parents[2]


def _is_json_dict(value: Any) -> TypeGuard[dict[str, Any]]:
    return isinstance(value, dict)


def _default_config_dir() -> Path:
    env_dir = os.environ.get("CLAUDE_CONFIG_DIR")
    return Path(env_dir) if env_dir else Path.home() / ".claude"


def _read_json_dict(path: Path) -> dict[str, Any]:
    try:
        data: Any = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return data if _is_json_dict(data) else {}


def _user_session_flow_keys(config_dir: Path) -> set[str]:
    keys: set[str] = set()
    settings = _read_json_dict(config_dir / "settings.json")
    enabled: Any = settings.get("enabledPlugins")
    if _is_json_dict(enabled):
        for key in enabled:
            if key.startswith("session-flow@"):
                keys.add(key)
    installed = _read_json_dict(config_dir / "plugins" / "installed_plugins.json")
    plugins: Any = installed.get("plugins")
    sources: tuple[dict[str, Any], ...] = (
        (plugins, installed) if _is_json_dict(plugins) else (installed,)
    )
    for mapping in sources:
        for key in mapping:
            if key.startswith("session-flow@"):
                keys.add(key)
    return keys


def installed_plugin_id(plugin_root: Path | None = None) -> str | None:
    root = (plugin_root or PLUGIN_ROOT).as_posix().rstrip("/")
    parts = root.split("/")
    at = len(parts) - 1 - parts[::-1].index("cache") if "cache" in parts else -1
    if (
        at > 0
        and parts[at - 1] == "plugins"
        and len(parts) - at == 4
        and all(parts[at + 1 :])
    ):
        return f"{parts[at + 2]}@{parts[at + 1]}"
    return None


def disabled_session_flow_plugins(
    enabled_plugins: dict[str, Any] | None = None,
    plugin_root: Path | None = None,
    config_dir: Path | None = None,
) -> dict[str, Any]:
    merged: dict[str, Any] = dict(enabled_plugins or {})
    for key in list(merged):
        if key == "session-flow" or key.startswith("session-flow@"):
            merged[key] = False
    target_id = installed_plugin_id(plugin_root)
    if target_id:
        merged[target_id] = False
    for key in sorted(_user_session_flow_keys(config_dir or _default_config_dir())):
        merged[key] = False
    return merged
