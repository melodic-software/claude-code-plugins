from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

MAX_ROWS = 200
MAX_UNREAD_NAMES = 50
JUSTIFIED_ROWS_SHOWN = 20


def cell(value: object) -> str:
    return str(value).replace("\\", "\\\\").replace("|", "\\|").replace("`", "\\`")


def code_list(values: list[str]) -> str:
    return ", ".join(f"`{cell(value)}`" for value in values)


def yes_no(value: object) -> str:
    return "yes" if value else "no"


def print_summary(document: dict[str, Any]) -> None:
    scope, counts, listed = (
        document["scope"],
        document["counts"],
        document["correctness_rules"],
    )
    where = {
        "change": f"lines added since {scope['base']}",
        "all": "the whole tree",
        "paths": "the named paths",
    }[scope["mode"]]
    print(f"# Suppressions: {where} ({scope['files']} files in scope)\n")
    summary = (
        f"{counts['suppressions']} suppressions, {counts['unjustified']} without a reason"
        " (or without a rule id where the tool can name one)"
    )
    if listed["rules"]:
        print(f"{summary}, {counts['correctness']} naming a correctness rule.\n")
        print(f"Correctness rules ({listed['layer']}): {code_list(listed['rules'])}\n")
    else:
        print(f"{summary}.\n")
        print("Correctness rules: none listed (`suppressions.correctness_rules`).\n")


def urgency(row: dict[str, Any]) -> tuple[bool, bool, str, int]:
    return (not row.get("correctness"), row["justified"], row["file"], row["line"])


def print_suppressions(rows: list[dict[str, Any]]) -> int:
    urgent = sum(1 for row in rows if row.get("correctness") or not row["justified"])
    limit = min(urgent + JUSTIFIED_ROWS_SHOWN, MAX_ROWS)
    if not rows:
        return 0
    print("| File | Line | Tool | Rules | Justified | Correctness | Reason |")
    print("|---|---|---|---|---|---|---|")
    for row in sorted(rows, key=urgency)[:limit]:
        rules = cell(", ".join(row["rules"] + row["wildcards"]) or "-")
        print(
            f"| {cell(row['file'])} | {row['line']} | {row['tool']} | {rules}"
            f" | {yes_no(row['justified'])} | {yes_no(row.get('correctness'))}"
            f" | {cell(row['reason'] or '-')} |"
        )
    hidden = max(len(rows) - limit, 0)
    if hidden:
        reason = ", each with a reason," if limit < MAX_ROWS else ""
        print(f"\n{hidden} more rows{reason} are in the document.")
    return hidden


def print_config_exclusions(rows: list[dict[str, Any]], counts: dict[str, int]) -> None:
    total = counts.get("config_exclusions", 0)
    unjustified = counts.get("config_exclusions_unjustified", 0)
    print(f"\n## Config exclusions ({total} total, {unjustified} without a reason)\n")
    if not rows:
        return
    print("| File | Line | Tool | Kind | Rules | Target | Justified | Reason |")
    print("|---|---|---|---|---|---|---|---|")
    for row in rows[:MAX_ROWS]:
        print(
            f"| {cell(row['file'])} | {row['line']} | {row['tool']} | {row['kind']}"
            f" | {cell(', '.join(row['rules']) or '-')} | {cell(row.get('target') or '-')}"
            f" | {yes_no(row['justified'])} | {cell(row.get('reason') or '-')} |"
        )


def print_unread(unread: list[str]) -> None:
    hidden = len(unread) - MAX_UNREAD_NAMES
    more = f" and {hidden} more in the document" if hidden > 0 else ""
    print(
        "\nNot read (the scanner has no file kind for them): "
        f"{len(unread)} files: {code_list(unread[:MAX_UNREAD_NAMES])}{more}."
    )


def main(document_path: str, kept_path: str) -> None:
    document: dict[str, Any] = json.loads(
        Path(document_path).read_text(encoding="utf-8")
    )
    print_summary(document)
    hidden = print_suppressions(document["suppressions"])
    if document.get("config_exclusions") is not None:
        print_config_exclusions(document["config_exclusions"], document["counts"])
    if document.get("unread"):
        print_unread(document["unread"])
    if kept_path:
        print(f"\nDocument: {kept_path}")
    elif hidden:
        print("\nRe-run with --json for every row.")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
