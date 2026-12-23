"""The SPEECH_EGRESS_FLOOR policy, parsed once for the backend chain and the standalone ElevenLabs script."""

from __future__ import annotations

from collections.abc import Mapping

FLOOR_VAR = "SPEECH_EGRESS_FLOOR"


def egress_floor(env: Mapping[str, str]) -> str:
    """The normalized floor when it forbids online backends, or '' when they are allowed."""
    value = env.get(FLOOR_VAR, "").strip().lower()
    return "" if value == "any" else value
