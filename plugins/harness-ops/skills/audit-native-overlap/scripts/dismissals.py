"""When a dismissed pair comes back: the fingerprints of both sides' scored text,
and what a resurfaced pair says about the ruling it had.

Python 3.11+, standard library only.
"""

from __future__ import annotations

import hashlib
import re
from typing import Any, cast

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
    found = dismissal.get("fingerprint")
    recorded = cast("dict[str, Any]", found) if isinstance(found, dict) else {}
    drift: list[str] = []
    for side, text in (("native", native_text), ("component", component_text)):
        current = fingerprint(text)
        if current is not None and current != recorded.get(side):
            drift.append(side)
    return drift


def rebaseline_problems(dismissal: dict[str, Any], label: str) -> list[str]:
    """`native_rebaselined` is the date a native fingerprint was recomputed from
    docs text with no new ruling."""
    date = dismissal.get("native_rebaselined")
    if date is None or re.fullmatch(r"\d{4}-\d{2}-\d{2}", str(date)):
        return []
    return [f"{label}: `native_rebaselined` must be YYYY-MM-DD"]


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
