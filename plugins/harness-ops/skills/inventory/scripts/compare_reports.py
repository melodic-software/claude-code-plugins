#!/usr/bin/env python3
"""Diff two inventory JSON reports and classify every changed value.

Compares two hosts, or one host before and after an update.

Classes, per changed leaf (a JSON pointer, RFC 6901):

  value->value     a value became a different value
  added / removed  the key or list item exists on one side only

Run metadata is ignored: `/host`, and a docs page's cache fields (`age_seconds`,
`stale`, `reason`, `file`) and row count (`rows`) anywhere under `/sources`, and the
`advisories` under `/integrity`, which name a page served stale. A name gained or lost
shows in its lane. A lane's `status` and `problems` are compared.

Allow file: a JSON list of {"pointer": "/a/b", "reason": "..."}. An entry
allows a value->value change at that pointer or under it.

Exit: 0 no disallowed change, 1 a disallowed value->value change, 2 usage or
input error.

Run: python3 compare_reports.py first.json second.json [--allow allow.json] [--json]
"""

from __future__ import annotations

import argparse
import json
import sys
from itertools import zip_longest
from pathlib import Path
from typing import Any

METADATA_KEYS = frozenset({"age_seconds", "stale", "reason", "file", "rows"})
CLASSES = ("value->value", "added", "removed")

_MISSING = object()


def _escape(key: str) -> str:
    return key.replace("~", "~0").replace("/", "~1")


def _ignored(pointer: str, key: str) -> bool:
    if pointer == "" and key == "host":
        return True
    under_integrity = pointer == "/integrity" or pointer.startswith("/integrity/")
    if under_integrity and key == "advisories":
        return True
    under_sources = pointer == "/sources" or pointer.startswith("/sources/")
    return under_sources and key in METADATA_KEYS


def _same_scalars(old: list, new: list) -> bool:
    return len(old) == len(new) and all(
        a == b and type(a) is type(b) for a, b in zip(old, new, strict=True)
    )


def _scalar(value: Any) -> bool:
    return not isinstance(value, (dict, list))


def _diff(old: Any, new: Any, pointer: str, out: list[Any]) -> None:
    if isinstance(old, dict) and isinstance(new, dict):
        for key in sorted(old.keys() | new.keys()):
            if _ignored(pointer, key):
                continue
            child = pointer + "/" + _escape(key)
            a, b = old.get(key, _MISSING), new.get(key, _MISSING)
            if a is _MISSING or b is _MISSING:
                out.append(_change(child, a, b))
            else:
                _diff(a, b, child, out)
        return
    if isinstance(old, list) and isinstance(new, list):
        if all(map(_scalar, old + new)):
            if not _same_scalars(old, new):
                out.append(_change(pointer, old, new))
            return
        for i, (a, b) in enumerate(zip_longest(old, new, fillvalue=_MISSING)):
            child = f"{pointer}/{i}"
            if a is _MISSING or b is _MISSING:
                out.append(_change(child, a, b))
            else:
                _diff(a, b, child, out)
        return
    if old == new and type(old) is type(new):
        return
    out.append(_change(pointer, old, new))


def _change(pointer: str, old: Any, new: Any) -> dict:
    cls = (
        "added" if old is _MISSING else "removed" if new is _MISSING else "value->value"
    )
    rec: dict[str, Any] = {"pointer": pointer, "class": cls}
    if old is not _MISSING:
        rec["old"] = old
    if new is not _MISSING:
        rec["new"] = new
    return rec


def _covers(allowed: str, pointer: str) -> bool:
    # RFC 6901: `/a/` names the empty-key child of `/a`, and `/` is not the
    # whole document, so the entry is matched as written.
    return pointer == allowed or pointer.startswith(allowed + "/")


def compare(
    old: Any, new: Any, allow: list[dict[str, Any]] | None = None
) -> dict[str, Any]:
    """The classified changes from `old` to `new`, with `failed` set when a
    value->value change is not covered by `allow`."""
    changes: list[dict] = []
    _diff(old, new, "", changes)
    allow = allow or []
    used: set[str] = set()
    for rec in changes:
        if rec["class"] != "value->value":
            continue
        covering = [e for e in allow if _covers(e["pointer"], rec["pointer"])]
        if covering:
            rec["allowed"] = covering[0]["reason"]
            used.update(e["pointer"] for e in covering)
    counts = {c: sum(1 for r in changes if r["class"] == c) for c in CLASSES}
    disallowed = [
        r for r in changes if r["class"] == "value->value" and "allowed" not in r
    ]
    return {
        "counts": counts,
        "changes": changes,
        "disallowed": len(disallowed),
        "unused_allow": [e["pointer"] for e in allow if e["pointer"] not in used],
        "failed": bool(disallowed),
    }


def _read_json(path: str) -> Any:
    with Path(path).open(encoding="utf-8") as fh:
        return json.load(fh)


def _load_allow(path: str) -> list[dict]:
    data = _read_json(path)
    if not isinstance(data, list) or not all(
        isinstance(e, dict)
        and isinstance(e.get("pointer"), str)
        and isinstance(e.get("reason"), str)
        and e["reason"].strip()
        for e in data
    ):
        raise ValueError(
            'allow file must be a JSON list of {"pointer": str, "reason": non-empty str}'
        )
    return data


def _short(value: Any) -> str:
    text = json.dumps(value, ensure_ascii=False)
    return text if len(text) <= 120 else text[:117] + "..."


def render(result: dict) -> str:
    lines = ["changes: " + ", ".join(f"{c} {n}" for c, n in result["counts"].items())]
    for cls in CLASSES:
        group = [r for r in result["changes"] if r["class"] == cls]
        if not group:
            continue
        lines.append(f"\n{cls} ({len(group)})")
        for r in group:
            tail = f"  [allowed: {r['allowed']}]" if "allowed" in r else ""
            lines.append(f"  {r['pointer']}{tail}")
            if "old" in r:
                lines.append(f"    - {_short(r['old'])}")
            if "new" in r:
                lines.append(f"    + {_short(r['new'])}")
    lines.extend(
        f"\nwarning: allow entry {p} matched no value->value change"
        for p in result["unused_allow"]
    )
    if result["failed"]:
        n = result["disallowed"]
        lines.append(f"\nFAIL: {n} value->value change(s) not in --allow")
    else:
        lines.append("\nOK: no disallowed value->value change")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(
        description="Classify the value changes between two inventory reports."
    )
    ap.add_argument("before", help="the first report")
    ap.add_argument("after", help="the second report")
    ap.add_argument(
        "--allow", help="JSON list of {pointer, reason} for intended value changes"
    )
    ap.add_argument("--json", action="store_true", help="print the result as JSON")
    args = ap.parse_args(argv)
    try:
        old, new = _read_json(args.before), _read_json(args.after)
        allow = _load_allow(args.allow) if args.allow else []
    except (OSError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    result = compare(old, new, allow)
    if args.json:
        print(json.dumps(result, indent=2, ensure_ascii=False))
    else:
        print(render(result))
    return 1 if result["failed"] else 0


if __name__ == "__main__":
    sys.exit(main())
