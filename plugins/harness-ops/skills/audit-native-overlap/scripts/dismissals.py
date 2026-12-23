"""When a dismissed pair comes back: the fingerprints of both sides' scored text,
and what a resurfaced pair says about the ruling it had.

Python 3.11+, standard library only.
"""

from __future__ import annotations

import hashlib
from typing import Any

REASON_MAX = 300
FINGERPRINT_LEN = 32
RESURFACED = "resurfaced: description changed"


def fingerprint(text: str | None) -> str | None:
    if text is None:
        return None
    normalized = " ".join(text.split())
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()[:FINGERPRINT_LEN]


def dismissal_drift(
    dismissal: dict[str, Any], native_text: str | None, component_text: str | None
) -> list[str]:
    recorded = dismissal.get("fingerprint")
    recorded = recorded if isinstance(recorded, dict) else {}
    drift: list[str] = []
    for side, text in (("native", native_text), ("component", component_text)):
        current = fingerprint(text)
        if current is not None and current != recorded.get(side):
            drift.append(side)
    return drift


def resurfaced_evidence(resurfaced: dict[str, Any] | None) -> list[str]:
    if resurfaced is None:
        return []
    dismissed = resurfaced["dismissed"]
    rebaselined = dismissed.get("native_rebaselined")
    note = (
        f" (native text recorded again from the docs on {rebaselined}, not re-ruled)"
        if rebaselined
        else ""
    )
    return [
        f"{RESURFACED} ({' and '.join(resurfaced['sides'])} side) since the "
        f"dismissal of {dismissed['date']} against {dismissed['as_of']}{note}: "
        f"{str(dismissed['reason'])[:REASON_MAX]}"
    ]
