# GENERATED from lib/transcript_ingest.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# -*- coding: utf-8 -*-
"""Transcript ingest helpers: v1 carry-over, store listing, and diagnostics history.

The reading child loads this module after `transcript_limits` (`transcript_run.MODULES`).
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import json
import math
import os
import re
import stat
import sys
import time
from collections.abc import Callable, Iterable, Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, TypeGuard, cast

import session_record
import transcript_sources
from transcript_limits import LOCK_NAME, CeilingReached, Meter
from transcript_sources import DEFAULT_CLEANUP_DAYS, Gap, SourceEntry

__all__ = [
    "COUNT_KEYS",
    "DRIFT_KEYS",
    "SEGMENT",
    "SESSION_ID",
    "V1_BLOCKERS",
    "V1_PENDING",
    "V1_TALLY",
    "CarryOverContext",
    "RemoteRead",
    "RemoteReadConfig",
    "RunConfig",
    "RunResult",
    "ShippedFile",
    "SourceDiagInput",
    "Window",
    "carry_over",
    "cleanup_days",
    "cleanup_period_days",
    "count_arg",
    "count_record",
    "emit",
    "epoch_arg",
    "floored_cutoff",
    "is_count",
    "is_days",
    "last_cleanup_days",
    "list_transcripts",
    "mtime",
    "prior_peaks",
    "prior_sources",
    "safe_segment",
    "safe_session_id",
    "source_diag",
    "stopped",
    "v1_entries",
]

V1_TALLY = (
    "records",
    "held",
    "orphans",
    "aged",
    "carried",
    "rebuild",
    "filtered",
    "unverified",
    "unreadable",
    "other_schema",
    "unrecognized",
    "set_aside",
)
V1_BLOCKERS = ("unverified", "unreadable", "other_schema", "unrecognized")
V1_PENDING = "old store pending local migration"
SEGMENT = re.compile(r"p-[0-9a-f]{12}")
SESSION_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,199}")
DRIFT_KEYS = ("bad_lines", "incomplete", "unknown")
COUNT_KEYS = (
    "scanned",
    "ingested",
    "skipped_unchanged",
    "skipped_expired",
    "skipped_orphaned",
    "history_prompts",
    "files",
    "bytes",
    "drift",
)


@dataclass(frozen=True)
class RunResult:
    gaps: tuple[Gap, ...]
    diagnostics_path: Path | None
    sources_done: tuple[str, ...]

    @property
    def exit_code(self) -> int:
        return 1 if self.gaps else 0


def _empty_dict_list() -> list[dict[str, Any]]:
    return []


def _empty_key_list() -> list[tuple[str, str]]:
    return []


def _empty_gap_list() -> list[Gap]:
    return []


@dataclass
class RemoteRead:
    hello: dict[str, Any] | None = None
    records: list[dict[str, Any]] = field(default_factory=_empty_dict_list)
    gone: list[tuple[str, str]] = field(default_factory=_empty_key_list)
    diags: list[dict[str, Any]] = field(default_factory=_empty_dict_list)
    gaps: list[Gap] = field(default_factory=_empty_gap_list)
    end: dict[str, Any] | None = None
    v1: dict[str, Any] | None = None
    returncode: int | None = None


@dataclass(frozen=True)
class RemoteReadConfig:
    fingerprints: Iterable[dict[str, Any]] = ()
    options: dict[str, Any] | None = None
    data_dir: str | None = None
    timeout_s: float | None = None
    on_message: Callable[[dict[str, Any]], None] | None = None


@dataclass(frozen=True)
class RunConfig:
    store_dir: str | Path
    retry_argv: Sequence[str]
    retention_days: float
    kind: str = "ingest"
    only: Iterable[str] | None = None
    fingerprints: Callable[[SourceEntry], Iterable[dict[str, Any]]] | None = None
    options: dict[str, Any] | None = None
    source_options: Callable[[SourceEntry], dict[str, Any]] | None = None
    data_dir: str | Path | None = None
    lock_name: str = LOCK_NAME


def cleanup_period_days(config_dir: Path) -> int | None:
    """The configured `cleanupPeriodDays`, the default when unset, None when settings.json cannot be read."""
    try:
        settings: object = json.loads(
            (config_dir / "settings.json").read_text(encoding="utf-8")
        )
    except FileNotFoundError:
        return DEFAULT_CLEANUP_DAYS
    except (OSError, ValueError):
        return None
    if not isinstance(settings, dict):
        return DEFAULT_CLEANUP_DAYS
    mapping = cast(dict[str, object], settings)
    if "cleanupPeriodDays" not in mapping:
        return DEFAULT_CLEANUP_DAYS
    days = mapping["cleanupPeriodDays"]
    return (
        days
        if isinstance(days, int) and not isinstance(days, bool) and days >= 1
        else None
    )


def safe_session_id(value: object) -> bool:
    return (
        isinstance(value, str)
        and SESSION_ID.fullmatch(value) is not None
        and ".." not in value
    )


def safe_segment(value: object) -> bool:
    return isinstance(value, str) and SEGMENT.fullmatch(value) is not None


class ShippedFile:
    """A data entry read where `redact.load_redactor` expects a path."""

    def __init__(self, name: str, data: bytes) -> None:
        self.name = name
        self._data = data

    def read_text(self, encoding: str = "utf-8") -> str:
        return self._data.decode(encoding)


def emit(message: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(message) + "\n")
    sys.stdout.flush()


def is_count(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 0


def is_days(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 1


def count_arg(args: dict[str, Any], key: str) -> int:
    """A non-negative count the caller sets; 0, which stores no excerpt and flags no turn, when unset."""
    value = args.get(key)
    return (
        value
        if isinstance(value, int) and not isinstance(value, bool) and value >= 0
        else 0
    )


def epoch_arg(args: dict[str, Any], key: str) -> float | None:
    value = args.get(key)
    return (
        float(value)
        if isinstance(value, (int, float)) and not isinstance(value, bool)
        else None
    )


def floored_cutoff(args: dict[str, Any], cleanup_days_val: object) -> float | None:
    """The `cutoff`, moved back to this source's own `cleanupPeriodDays` when `retention_floor` is set."""
    cutoff = epoch_arg(args, "cutoff")
    if (
        cutoff is None
        or not args.get("retention_floor")
        or not is_days(cleanup_days_val)
    ):
        return cutoff
    return min(cutoff, time.time() - cleanup_days_val * 86400)


def mtime(path: Path) -> float:
    try:
        return path.stat().st_mtime
    except OSError:
        return math.inf


@dataclass(frozen=True)
class Window:
    """Which transcripts an ingest reads: none modified before `cutoff` or `since`, and only `sessions` when set."""

    cutoff: float | None
    since: float | None
    sessions: set[str]

    def expires(self, main: Path) -> bool:
        return self.cutoff is not None and mtime(main) < self.cutoff

    def passes_over(self, main: Path) -> bool:
        return (bool(self.sessions) and main.stem not in self.sessions) or (
            self.since is not None and mtime(main) < self.since
        )


@dataclass(frozen=True)
class CarryOverContext:
    mains: dict[tuple[str, str], Path]
    known: set[tuple[str, str]]
    unlisted: set[str]
    window: Window
    meter: Meter


def _carry_over_record(
    key: tuple[str, str],
    record: dict[str, Any],
    ctx: CarryOverContext,
    tally: dict[str, int],
    rebuild: list[list[str]],
) -> None:
    tally["records"] += 1
    main = ctx.mains.get(key)
    if key in ctx.known:
        tally["held"] += 1
    elif main is None and key[0] in ctx.unlisted:
        tally["unverified"] += 1
    elif main is not None and not ctx.window.expires(main):
        rebuild.append(list(key))
        tally["filtered"] += int(ctx.window.passes_over(main))
    else:
        tally["orphans" if main is None else "aged"] += 1
        tally["carried"] += 1
        emit(
            {
                "kind": "carried_over",
                "project": key[0],
                "session_id": key[1],
                "record": record,
            }
        )


def _carry_over_entry(
    entry: tuple[str, str],
    store: Path,
    schema: object,
    ctx: CarryOverContext,
    out: tuple[dict[str, int], list[list[str]]],
) -> None:
    rel, kind = entry
    tally, rebuild = out
    ctx.meter.tick()
    path = store / rel
    parts = Path(rel).parts
    if kind == "dir" and len(parts) == 1 and safe_segment(parts[0]):
        return
    plain = kind == "file" and len(parts) == 2 and path.suffix == ".json"
    key = (parts[0], path.stem) if plain else ("", "")
    if not (safe_segment(key[0]) and safe_session_id(key[1])):
        tally["unrecognized"] += 1
        return
    if session_record.ORPHANED in key[1]:
        tally["set_aside"] += 1
        return
    try:
        raw_record = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        tally["unreadable"] += 1
        return
    if not isinstance(raw_record, dict):
        tally["unreadable"] += 1
        return
    record = cast(dict[str, Any], raw_record)
    if record.get("schema") != schema:
        tally["other_schema"] += 1
        return
    _carry_over_record(key, record, ctx, tally, rebuild)


def carry_over(v1: dict[str, Any], ctx: CarryOverContext) -> None:
    """Account for every file of the old store at `v1["store"]`, reading only, and send what the caller must keep.

    The one rule for old records: each readable record of `v1["schema"]` the caller does not hold is
    sent as `carried_over` when its transcript is gone (`orphans`) or older than the window
    (`aged`; the caller's retention then prunes it), and is otherwise to be rebuilt from its
    transcript (`rebuild_keys`; `filtered` counts those this ingest passes over by `since` or
    `sessions`). Every other file is counted: `unreadable`, `other_schema`, `unrecognized` (not
    `p-<12 hex>/<session>.json`, any symlink, which is never followed, any directory but a
    `p-<12 hex>` project directory directly under the store, and any directory that could not be
    listed), `unverified` (its project could not be listed), `set_aside` (a record of a
    set-aside transcript, which no collector keeps). A store that is itself a symlink, or whose
    parent (the old store's root) is one, is read no further and counts as one `unrecognized`
    file. The tally goes out as one `v1` line with the `v1_entries` listing it was made from, so the
    caller can tell whether the store changed since; an old store that is not the caller's own
    (`own` unset) also adds the `V1_PENDING` info line.
    """
    store = Path(str(v1.get("store", ""))).expanduser()
    linked = store.is_symlink() or store.parent.is_symlink()
    if not (linked or store.is_dir()):
        return
    if not v1.get("own"):
        emit({"kind": "diag", "event": "info", "message": V1_PENDING})
    tally: dict[str, int] = dict.fromkeys(V1_TALLY, 0)
    rebuild: list[list[str]] = []
    if linked:
        tally["unrecognized"] = 1
        emit({"kind": "v1", **tally, "rebuild_keys": rebuild, "entries": []})
        return
    entries = v1_entries(store)
    schema = v1.get("schema")
    for entry in entries:
        _carry_over_entry(entry, store, schema, ctx, (tally, rebuild))
    tally["rebuild"] = len(rebuild)
    emit(
        {
            "kind": "v1",
            **tally,
            "rebuild_keys": rebuild,
            "entries": [list(entry) for entry in entries],
        }
    )


def v1_entries(store: Path) -> list[tuple[str, str]]:
    """Every entry under `store`, sorted: its POSIX path relative to `store` and its lstat type, `file`,
    `dir`, `link` (to a file or a directory, never followed) or `other`; a directory that cannot be
    listed is also an `unlistable` entry.
    """
    found: list[tuple[str, str]] = []

    def unlistable(exc: OSError) -> None:
        found.append(
            (Path(str(exc.filename)).relative_to(store).as_posix(), "unlistable")
        )

    for top, dirs, files in os.walk(store, onerror=unlistable, followlinks=False):
        base = Path(top)
        for name in (*files, *dirs):
            path = base / name
            try:
                mode = path.lstat().st_mode
            except OSError:
                continue
            kind = (
                "link"
                if stat.S_ISLNK(mode)
                else "file"
                if stat.S_ISREG(mode)
                else "dir"
                if stat.S_ISDIR(mode)
                else "other"
            )
            found.append((path.relative_to(store).as_posix(), kind))
    return sorted(found)


def list_transcripts(projects: Path) -> tuple[list[Path], set[str]] | None:
    """Every `<project>/<session>.jsonl` under `projects`, in path order, and the segments of project
    directories that could not be listed; None when `projects` itself cannot be read.
    """
    try:
        with os.scandir(projects) as entries:
            dirs = [
                entry
                for entry in entries
                if not entry.name.startswith(".") and entry.is_dir()
            ]
    except OSError:
        return None
    mains: list[Path] = []
    unlisted: set[str] = set()
    for project in dirs:
        try:
            with os.scandir(project.path) as entries:
                mains.extend(
                    Path(entry.path)
                    for entry in entries
                    if entry.name.endswith(".jsonl")
                    and not entry.name.startswith(".")
                    and entry.is_file()
                )
        except OSError:
            unlisted.add(session_record.project_segment(project.name))
    return sorted(mains), unlisted


def stopped(
    stop: Exception, meter: Meter, counts: dict[str, Any], timeout_s: float
) -> None:
    if isinstance(stop, CeilingReached):
        detail = (
            f"stopped at {stop.rss} bytes resident, over the {meter.ceiling}-byte memory ceiling, "
            f"after {counts['ingested']} sessions"
        )
    else:
        detail = f"stopped at its own {timeout_s:g} s read time limit, after {counts['ingested']} sessions"
    emit({"kind": "gap", "gap": "partial", "detail": detail})


def count_record(
    counts: dict[str, Any], fp: dict[str, Any], record: dict[str, Any]
) -> None:
    parse = cast(dict[str, Any], record.get("parse") or {})
    counts["ingested"] += 1
    counts["files"] += int(parse.get("files", 0))
    counts["bytes"] += sum(
        int(fp.get(key, 0)) for key in ("main_size", "sub_size", "wf_size")
    )
    for key in DRIFT_KEYS:
        counts["drift"][key] += int(parse.get(key, 0))


def cleanup_days(read: RemoteRead, last_cleanup: int | None) -> tuple[int, str]:
    """A source's `cleanupPeriodDays` and its basis: its reader's hello, else `last_cleanup` (its latest in
    the retained diagnostics), else `DEFAULT_CLEANUP_DAYS`.
    """
    reported = (read.hello or {}).get("cleanup_period_days")
    if is_days(reported):
        return reported, "hello"
    if last_cleanup is not None:
        return last_cleanup, "prior-diagnostics"
    return DEFAULT_CLEANUP_DAYS, "default"


@dataclass(frozen=True)
class SourceDiagInput:
    entry: SourceEntry
    read: RemoteRead
    elapsed: float
    gap_count: int
    last_cleanup: int | None
    hello_keys: Sequence[str]


def source_diag(spec: SourceDiagInput) -> dict[str, Any]:
    """One source's diagnostics; the reader's own figures are data from that host, kept as sent.

    `reported` is the reader's own hello, `provenance` what its records are stamped with, and
    `drift.platform_mismatch` is 1 when that stamped platform is not the source's declared one.
    `cleanup_period_days` is the hello's, else `last_cleanup` (the source's latest reported value in
    the retained diagnostics), else `DEFAULT_CLEANUP_DAYS`, with `cleanup_period_days_basis` naming which.
    """
    entry = spec.entry
    read = spec.read
    end = read.end or {}
    cleanup, basis = cleanup_days(read, spec.last_cleanup)
    empty_limits: dict[str, Any] = {}
    limits = next((d for d in read.diags if d.get("event") == "limits"), empty_limits)
    hello = read.hello or {}
    stamped: dict[str, Any] | None = (
        cast(
            dict[str, Any],
            cast(Any, session_record).provenance(entry.name, hello, entry.platform),
        )
        if read.hello is not None
        else None
    )
    drift = end.get("drift")
    if isinstance(drift, dict):
        drift = {
            **cast(dict[str, Any], drift),
            "platform_mismatch": int(
                stamped is not None and stamped["platform"] != entry.platform
            ),
        }
    return {
        "name": entry.name,
        "host": entry.host,
        "platform": entry.platform,
        "remote": entry.via is not None,
        "reported": {
            key: hello.get(key) for key in (*spec.hello_keys, "mounted_platform")
        },
        "provenance": stamped,
        "duration_s": round(spec.elapsed, 3),
        "lock": end.get("lock"),
        **{key: end.get(key) for key in COUNT_KEYS},
        "drift": drift,
        "peak_rss": end.get("peak_rss_bytes"),
        "limits_applied": limits.get("applied", {}),
        "limits_missing": limits.get("missing", {}),
        "warnings": [
            str(d.get("message")) for d in read.diags if d.get("event") == "warning"
        ],
        "info": [str(d.get("message")) for d in read.diags if d.get("event") == "info"],
        "v1": {key: read.v1[key] for key in V1_TALLY} if read.v1 else None,
        "cleanup_period_days": cleanup,
        "cleanup_period_days_basis": basis,
        "gaps": spec.gap_count,
    }


def prior_sources(diagnostics_dir: Path) -> Iterable[tuple[str, dict[str, Any]]]:
    """(started_at, source) for each named source entry of each retained diagnostics record."""
    reader: Any = cast(Any, transcript_sources).read_diagnostics
    for _path, raw_record in reader(diagnostics_dir):
        record = cast(dict[str, Any], raw_record)
        sources = record.get("sources")
        for raw_source in (
            cast(list[object], sources) if isinstance(sources, list) else ()
        ):
            if isinstance(raw_source, dict):
                source = cast(dict[str, Any], raw_source)
                if isinstance(source.get("name"), str):
                    yield str(record.get("started_at") or ""), source


def prior_peaks(diagnostics_dir: Path) -> dict[str, int]:
    """The highest `peak_rss` each source reached in the retained diagnostics records."""
    peaks: dict[str, int] = {}
    for _started, source in prior_sources(diagnostics_dir):
        name, peak = str(source["name"]), source.get("peak_rss")
        if isinstance(peak, int) and not isinstance(peak, bool) and peak > 0:
            peaks[name] = max(peaks.get(name, 0), peak)
    return peaks


def last_cleanup_days(diagnostics_dir: str | Path) -> dict[str, int]:
    """Each source's `cleanupPeriodDays` as its own reader last reported it in the retained diagnostics records."""
    latest: dict[str, tuple[str, int]] = {}
    for started, source in prior_sources(Path(diagnostics_dir)):
        reported = source.get("reported")
        days = (
            cast(dict[str, Any], reported).get("cleanup_period_days")
            if isinstance(reported, dict)
            else None
        )
        name = str(source["name"])
        if is_days(days) and started >= latest.get(name, ("", 0))[0]:
            latest[name] = (started, days)
    return {name: days for name, (_started, days) in latest.items()}
