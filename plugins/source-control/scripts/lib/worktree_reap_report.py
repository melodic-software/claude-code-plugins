from __future__ import annotations

import json
import sys
from collections import Counter
from collections.abc import Iterable, Mapping
from pathlib import Path
from typing import Any

Row = dict[str, Any]

RECOVERY_KEYS = (
    "refs",
    "refs_kib",
    "archives",
    "archives_kib",
    "expired_refs",
    "expired_archives",
)
KIB_PER_GIB = 1024 * 1024


def join_pairs(pairs: Iterable[tuple[str, Any]], suffix: str = "") -> str:
    return " ".join(f"{key}={value}{suffix}" for key, value in pairs)


def sorted_pairs(counts: Mapping[str, Any] | None) -> str:
    return join_pairs(sorted((counts or {}).items())) or "none"


def count_by(rows: Iterable[Row], key: str) -> str:
    return sorted_pairs(Counter(row[key] for row in rows))


def describe_lane(lane: Row) -> str:
    return (
        f"review lane: judged {lane.get('judged')} (release {lane.get('release')}, "
        f"keep {lane.get('keep')}, published {lane.get('published', 0)}, "
        f"publish deferred {lane.get('publish_deferred', 0)}, "
        f"outside the schema {lane.get('schema_invalid')}); "
        f"skipped {sorted_pairs(lane.get('skipped'))}; errors {sorted_pairs(lane.get('errors'))}; "
        f"stopped on {lane.get('stopped_on') or 'nothing'}; "
        f"keep verdicts by reason {sorted_pairs(lane.get('keeps'))}"
    )


def describe_memory(run: Row) -> str:
    cgroup = run.get("memory_cgroup") or "unknown"
    scope = ""
    if cgroup != "unknown":
        foreign = (
            "" if cgroup.endswith(".service") else ", not the reap service own scope"
        )
        scope = f" (cgroup {cgroup}{foreign})"
    return f"memory peak: {run.get('memory_peak', 'unknown')} bytes{scope}"


def describe_recovery(run: Row) -> str:
    recovery: Row = run.get("recovery") or {}
    refs, refs_kib, archives, archives_kib, old_refs, old_archives = (
        recovery.get(key, 0) for key in RECOVERY_KEYS
    )
    return (
        f"recovery: {refs} ref(s) {refs_kib} KiB, {archives} archive(s) {archives_kib} KiB; "
        f"expired {old_refs} ref(s), {old_archives} archive(s)"
    )


def describe_total(run: Row, worktrees: list[Row]) -> str:
    skipped = count_by((row for row in worktrees if row["outcome"] == "kept"), "reason")
    end = run.get("end")
    calls = f"gh calls {run.get('gh_calls')}"
    if run.get("mode") == "dry-run":
        gib = run.get("would_kib", 0) // KIB_PER_GIB
        return (
            f"{end} total: would remove {run.get('would')} worktrees, "
            f"{run.get('would_kib')} KiB ({gib} GiB); {calls}; skipped: {skipped}"
        )
    failed = sum(row["outcome"] in ("remove-failed", "husk") for row in worktrees)
    gib = run.get("removed_kib", 0) // KIB_PER_GIB
    return (
        f"{end} total: removed {run.get('removed')} worktrees, "
        f"{run.get('removed_kib')} KiB by du ({gib} GiB); "
        f"free space on {run.get('root')} went {run.get('avail_before')} -> "
        f"{run.get('avail_after')} KiB; {failed} failed; {calls}; skipped: {skipped}"
    )


def is_consumed_release(row: Row) -> bool:
    return row["reason"] == "released" and row["outcome"] in ("removed", "would-remove")


def report_lines(rows: list[Row]) -> list[str]:
    worktrees = [row for row in rows if row.get("type") == "worktree"]
    run = next((row for row in reversed(rows) if row.get("type") == "run"), Row())
    lane = next((row for row in reversed(rows) if row.get("type") == "lane"), None)
    stale: list[Row] = run.get("stale_work") or []
    phases: Row = run.get("phases_ms") or {}
    return [
        f"verdicts: {count_by(worktrees, 'verdict')}",
        f"phases: {join_pairs(phases.items(), 'ms')}",
        f"cached verdicts: {run.get('cached', 0)} of {len(worktrees)}",
        f"lane releases consumed: {sum(map(is_consumed_release, worktrees))}",
        *([describe_lane(lane)] if lane else []),
        describe_memory(run),
        f"stale .work: {len(stale)} item(s), {sum(item['kib'] for item in stale)} KiB",
        describe_recovery(run),
        *(f"  {item['kib']} KiB {item['path']}" for item in stale),
        describe_total(run, worktrees),
    ]


def main() -> None:
    with Path(sys.argv[1]).open(encoding="utf-8") as run_file:
        rows = [json.loads(line) for line in run_file]
    print("\n".join(report_lines(rows)))


if __name__ == "__main__":
    main()
