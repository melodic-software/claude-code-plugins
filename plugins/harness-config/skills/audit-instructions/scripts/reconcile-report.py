#!/usr/bin/env python3
"""Compute deterministic report counts over per-lane extracted rows and verify no row was dropped in Phase D.

Usage:
  reconcile-report.py --extracted <rows.jsonl>... [--report <report.md|->] [--json]

Each extracted JSONL line represents one candidate finding after Phase C verdicts:
  {"finding_id": "...", "check": "I6", "surface": "CLAUDE.md:10", "verdict": "keep|demote|drop", "tier": "mechanical|behavioral", "section": "findings|conflicts|out-of-catalog|i33"}

When --report <report.md|-> is given (pass - to read from stdin), verifies that every
kept/demoted finding_id appears in the report's markdown table(s) with matching
multiplicity and exits 1 naming every dropped (missing) or unexpected row.

Exit 0 reconciled/counted cleanly, 1 dropped or mismatched rows detected, 2 usage/input error.
"""

from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path
from typing import Any, cast

VALID_VERDICTS = frozenset({"keep", "demote", "drop"})
TABLE_ROW_RE = re.compile(r"^\|\s*\d+\s*\|([^|]+)\|")


class UsageError(Exception):
    pass


def load_extracted(paths: list[Path]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for path in paths:
        if not path.is_file():
            raise UsageError(f"extracted file not found: {path}")
        for lineno, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            stripped = raw.strip()
            if not stripped:
                continue
            try:
                raw_obj: Any = json.loads(stripped)
            except ValueError as exc:
                raise UsageError(f"{path}:{lineno}: invalid JSON: {exc}") from exc
            if not isinstance(raw_obj, dict):
                raise UsageError(f"{path}:{lineno}: expected JSON object")
            obj = cast(dict[str, Any], raw_obj)
            fid = str(obj.get("finding_id") or "").strip()
            verdict = str(obj.get("verdict") or "keep").strip().lower()
            if not fid:
                raise UsageError(f"{path}:{lineno}: missing finding_id")
            if verdict not in VALID_VERDICTS:
                raise UsageError(f"{path}:{lineno}: invalid verdict {verdict!r}")
            rows.append(
                {
                    "finding_id": fid,
                    "check": str(obj.get("check") or "unknown").strip(),
                    "surface": str(obj.get("surface") or "").strip(),
                    "verdict": verdict,
                    "tier": str(obj.get("tier") or "mechanical").strip(),
                    "section": str(obj.get("section") or "findings").strip(),
                }
            )
    return rows


def extract_report_ids(report_text: str) -> list[str]:
    ids: list[str] = []
    for line in report_text.splitlines():
        match = TABLE_ROW_RE.match(line.strip())
        if match:
            cell = match.group(1).strip()
            while len(cell) >= 2 and cell.startswith("`") and cell.endswith("`"):
                cell = cell[1:-1].strip()
            if cell:
                ids.append(cell)
    return ids


def reconcile(rows: list[dict[str, Any]], report_text: str | None) -> dict[str, Any]:
    verdict_counts = Counter(r["verdict"] for r in rows)
    surviving = [r for r in rows if r["verdict"] in ("keep", "demote")]
    section_counts = Counter(r["section"] for r in surviving)
    tier_counts = Counter(r["tier"] for r in surviving)
    check_counts = Counter(r["check"] for r in surviving)

    result: dict[str, Any] = {
        "total_extracted": len(rows),
        "kept": verdict_counts["keep"],
        "demoted": verdict_counts["demote"],
        "dropped_by_verifier": verdict_counts["drop"],
        "expected_rows": len(surviving),
        "by_section": dict(sorted(section_counts.items())),
        "by_tier": dict(sorted(tier_counts.items())),
        "by_check": dict(sorted(check_counts.items())),
        "reconciled": True,
        "missing_from_report": [],
        "extra_in_report": [],
    }

    if report_text is not None:
        expected_counts = Counter(r["finding_id"] for r in surviving)
        report_ids = extract_report_ids(report_text)
        report_counts = Counter(report_ids)
        missing = sorted((expected_counts - report_counts).elements())
        extra = sorted((report_counts - expected_counts).elements())
        result["report_row_count"] = len(report_ids)
        result["missing_from_report"] = missing
        result["extra_in_report"] = extra
        result["reconciled"] = not missing and not extra
    return result


def parse_args(argv: list[str]) -> dict[str, Any]:
    opts: dict[str, Any] = {
        "extracted": [],
        "report": None,
        "json": False,
        "help": False,
    }
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("-h", "--help"):
            opts["help"] = True
        elif arg == "--json":
            opts["json"] = True
        elif arg == "--extracted":
            count = 0
            while i + 1 < len(argv) and argv[i + 1] and not argv[i + 1].startswith("-"):
                opts["extracted"].append(Path(argv[i + 1]))
                i += 1
                count += 1
            if count == 0:
                raise UsageError("--extracted requires at least one file path")
        elif arg == "--report":
            if i + 1 >= len(argv) or not argv[i + 1]:
                raise UsageError("--report requires a file path or '-'")
            opts["report"] = argv[i + 1]
            i += 1
        else:
            raise UsageError(f"unknown argument: {arg}")
        i += 1
    return opts


def main(argv: list[str]) -> int:
    try:
        opts = parse_args(argv)
        if opts["help"]:
            print((__doc__ or "").strip())
            return 0
        if not opts["extracted"]:
            raise UsageError("at least one --extracted <file> is required")
        rows = load_extracted(opts["extracted"])
        report_text = None
        if opts["report"] is not None:
            if opts["report"] == "-":
                report_text = sys.stdin.read()
            else:
                report_path = Path(opts["report"])
                if not report_path.is_file():
                    raise UsageError(f"report file not found: {report_path}")
                report_text = report_path.read_text(encoding="utf-8")
        result = reconcile(rows, report_text)
    except UsageError as exc:
        print(f"reconcile-report.py: {exc}", file=sys.stderr)
        return 2

    if opts["json"]:
        print(json.dumps(result, indent=2))
    else:
        print(
            f"extracted={result['total_extracted']} kept={result['kept']} "
            f"demoted={result['demoted']} dropped_by_verifier={result['dropped_by_verifier']} "
            f"expected_rows={result['expected_rows']} reconciled={str(result['reconciled']).lower()}"
        )
        if result["missing_from_report"]:
            print(
                f"MISSING_ROWS: {', '.join(result['missing_from_report'])}",
                file=sys.stderr,
            )
        if result["extra_in_report"]:
            print(
                f"EXTRA_ROWS: {', '.join(result['extra_in_report'])}", file=sys.stderr
            )
    return 0 if result["reconciled"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
