from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple

if TYPE_CHECKING:
    from collections.abc import Iterable, Iterator

LOG_FIELDS = 3


class Report(NamedTuple):
    manifest_path: str
    run_path: str
    branches_path: str
    unregistered_removed: str
    missing_plugin_records: str
    discovery_control_ok: str
    wsl_status: str
    dry_run: str


def read_records(path: str) -> Iterator[dict[str, Any]]:
    for line in Path(path).read_text(encoding="utf-8").split("\n"):
        if line.strip():
            yield json.loads(line)


def read_deleted_branches(path: str) -> list[list[str]]:
    lines = Path(path).read_text(encoding="utf-8").split("\n")
    rows = (line.strip().split("\t") for line in lines)
    return [row[:LOG_FIELDS] for row in rows if len(row) >= LOG_FIELDS]


def main(report: Report) -> None:
    manifest = {record["path"]: record for record in read_records(report.manifest_path)}
    outcomes: dict[str, str | None] = {
        record["path"]: record.get("outcome")
        for record in read_records(report.run_path)
        if record.get("type") == "worktree"
    }
    branches = read_deleted_branches(report.branches_path)

    def select(*wanted: str) -> list[str]:
        return [path for path, outcome in outcomes.items() if outcome in wanted]

    def total(field: str, paths: Iterable[str]) -> int:
        return sum(int(manifest.get(path, {}).get(field) or 0) for path in paths)

    is_dry_run = report.dry_run == "true"
    affected = select("would-remove" if is_dry_run else "removed")
    kept_and_pruned = (
        f"({total('uncommitted', affected)} uncommitted, {total('unpushed', affected)} unpushed), "
        f"kept {len(select('kept'))}, pruned {len(select('pruned', 'would-prune'))}"
    )
    print(f"manifest: {len(manifest)} worktree(s) logged at {report.manifest_path}")
    if is_dry_run:
        print(
            f"summary: would remove {len(affected)} worktree(s) {kept_and_pruned}, "
            f"branches {len(branches)}"
        )
    else:
        failed = select("remove-failed", "husk", "prune-failed")
        print(
            f"summary: removed {len(affected)} worktree(s) {kept_and_pruned}, "
            f"unregistered removed {report.unregistered_removed}, "
            f"branches deleted {len(branches)}, failed {len(failed)}"
        )
    print(
        f"plugin-records: {report.missing_plugin_records} surviving missing-path project record(s)"
    )
    print(
        f"discovery-control: {'ok' if report.discovery_control_ok == 'true' else 'FAILED'}"
    )
    if report.wsl_status:
        print(f"wsl: {report.wsl_status}")
    for repository, branch, head in branches:
        print(f"branch-log: {repository} {branch} {head}")


if __name__ == "__main__":
    main(Report(*sys.argv[1:9]))
