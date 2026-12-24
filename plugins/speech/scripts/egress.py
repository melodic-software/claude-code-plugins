from __future__ import annotations

from collections.abc import Mapping

FLOOR_VAR = "SPEECH_EGRESS_FLOOR"


def egress_floor(env: Mapping[str, str]) -> str:
    value = env.get(FLOOR_VAR, "").strip().lower()
    return "" if value == "any" else value
