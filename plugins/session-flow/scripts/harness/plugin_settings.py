from __future__ import annotations

from pathlib import Path
from typing import Any

PLUGIN_ROOT = Path(__file__).resolve().parents[2]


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
) -> dict[str, Any]:
    merged: dict[str, Any] = dict(enabled_plugins or {})
    disabled = False
    for key in list(merged):
        if key == "session-flow" or key.startswith("session-flow@"):
            merged[key] = False
            disabled = True
    target_id = installed_plugin_id(plugin_root)
    if target_id:
        merged[target_id] = False
        disabled = True
    if not disabled:
        merged["session-flow"] = False
    return merged
