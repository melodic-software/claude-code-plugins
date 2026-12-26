from __future__ import annotations

import re
from typing import Any


def natural(qid: str) -> tuple[str, int, str]:
    m = re.match(r"^([A-Za-z]*)([0-9]*)(.*)$", qid)
    if m is None:
        return ("", 0, qid)
    return (m.group(1), int(m.group(2) or 0), m.group(3))


def set_aside(q: dict[str, Any], x: dict[str, Any]) -> bool:
    if "seq" in x and q.get("setAsideSeq") is not None:
        return bool(x["seq"] <= q["setAsideSeq"])
    if "rev" in x and q.get("setAsideRev") is not None:
        return bool(x["rev"] <= q["setAsideRev"])
    return bool(x["updatedAt"] <= (q.get("setAsideAt") or ""))


def newest_decision(
    q: dict[str, Any], responses: dict[str, Any], aside: bool
) -> dict[str, Any] | None:
    cands: list[dict[str, Any]] = [
        x
        for x in (responses.get(q["id"]), q.get("terminal"))
        if x and x.get("updatedAt") and set_aside(q, x) == aside
    ]
    return max(cands, key=lambda x: x["updatedAt"]) if cands else None


def latest_decision(
    q: dict[str, Any], responses: dict[str, Any]
) -> dict[str, Any] | None:
    return newest_decision(q, responses, aside=False)
