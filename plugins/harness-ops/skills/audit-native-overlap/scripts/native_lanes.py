"""The inventory's built-in lanes, and which lanes could show a native surface."""

from __future__ import annotations

from typing import Any

LANE_ORDER = (
    "builtin_commands",
    "bundled_skills",
    "bundled_workflows",
    "builtin_agents",
    "builtin_tools",
)
LANE_OF_CLASS = {
    "builtin-command": "builtin_commands",
    "bundled-skill": "bundled_skills",
    "bundled-workflow": "bundled_workflows",
    "builtin-agent": "builtin_agents",
    "builtin-tool": "builtin_tools",
}
CLASS_OF_LANE = {lane: klass for klass, lane in LANE_OF_CLASS.items()}


def lane_of(seen: dict[str, Any]) -> str | None:
    return seen.get("lane") or LANE_OF_CLASS.get(str(seen.get("class")))


def is_builtin_mod(name: Any, klass: Any) -> bool:
    return klass == "plugin-backed-builtin" and str(name).startswith("cc-plugin-")


def lanes_of_surface(name: Any, klass: Any) -> set[str]:
    if is_builtin_mod(name, klass):
        return set()
    if klass == "plugin-backed-builtin":
        return {"builtin_commands", "bundled_skills"}
    return {lane for lane, c in CLASS_OF_LANE.items() if c == klass}
