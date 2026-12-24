import json
import os
import sys
from pathlib import Path
from typing import Any, cast

partial = Path(os.environ["AP_PARTIAL"])
epoch = int(os.environ["AP_EPOCH"])
meta_path = os.environ.get("AP_META") or ""
out_dir = Path(os.environ["AP_OUT"])

OWNERSHIP = "audit-pass/report/v1"
SCHEMA_VERSION = "audit-pass/findings/1"

meta: dict[str, Any] = {}
if meta_path:
    with Path(meta_path).open(encoding="utf-8") as fh:
        meta = json.load(fh)

rows: list[dict[str, Any]] = []
with partial.open(encoding="utf-8") as fh:
    for lineno, line in enumerate(fh, 1):
        line = line.strip()
        if not line:
            continue
        try:
            rows.append(json.loads(line))
        except Exception as exc:
            sys.stderr.write(
                f"assemble.sh: {partial} line {lineno} is not well-formed JSON: {exc}\n"
            )
            sys.exit(2)


def attempt_key(row: dict[str, Any]) -> tuple[Any, Any]:
    att: Any = row.get("attempt") or {}
    if isinstance(att, dict):
        by_name = cast("dict[str, Any]", att)
        return (by_name.get("lane"), by_name.get("ordinal"))
    if isinstance(att, list):
        by_place = cast("list[Any]", att)
        if len(by_place) == 2:
            return (by_place[0], by_place[1])
    return (row.get("lane"), None)


terminated: dict[Any, tuple[int, dict[str, Any]]] = {}
for row in rows:
    if row.get("record") != "terminator":
        continue
    lane, ordinal = attempt_key(row)
    if lane is None:
        continue
    ordinal = ordinal if isinstance(ordinal, int) else 0
    prev = terminated.get(lane)
    if prev is None or ordinal > prev[0]:
        terminated[lane] = (ordinal, row)

superseded = [r for r in rows if r.get("record") == "supersession"]

sections: dict[str, list[Any]] = {
    "inventory": [],
    "mechanical": [],
    "behavioral": [],
    "suppressed": [],
    "notes": [],
    "delegated": [],
    "skipped": [],
    "verification": [],
}

TIER_SECTION = {
    "derived": "mechanical",
    "judged": "behavioral",
    "delegated": "delegated",
    "note": "notes",
}

lanes: list[dict[str, Any]] = []
for lane, (ordinal, term) in sorted(terminated.items()):
    state = term.get("state", "complete")
    verification = term.get("verification", "skipped")
    lanes.append(
        {
            "lane": lane,
            "attempt": ordinal,
            "state": state,
            "complete": state not in ("open", "skipped"),
            "verification": verification,
        }
    )
    sections["verification"].append({"lane": lane, "mode": verification})
    for key in ("skipped", "suppressed", "inventory"):
        sections[key].extend(term.get(key) or [])

for row in rows:
    kind = row.get("record")
    if kind not in ("finding", "note"):
        continue
    lane, ordinal = attempt_key(row)
    winner = terminated.get(lane)
    if winner is None:
        continue
    if (ordinal if isinstance(ordinal, int) else 0) != winner[0]:
        continue
    tier = "note" if kind == "note" else row.get("tier", "judged")
    sections[TIER_SECTION.get(tier, "behavioral")].append(row)

doc = {
    "ownership": OWNERSHIP,
    "schemaVersion": SCHEMA_VERSION,
    "run": meta.get("run", {}),
    "target": meta.get("target", "unknown"),
    "epoch": epoch,
    "partialScope": bool(meta.get("partialScope", False)),
    "lanes": lanes,
    "superseded": superseded,
    "gate": meta.get("gate", {"verdict": "unknown"}),
    "comparability": meta.get("comparability", {"verdict": "unknown"}),
    "catalogs": meta.get("catalogs", []),
    "sections": sections,
}

findings_path = out_dir / "findings.json"
with findings_path.open("w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2, sort_keys=True)
    fh.write("\n")

print(findings_path)
