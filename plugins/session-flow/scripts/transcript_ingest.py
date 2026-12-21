# GENERATED from lib/transcript_ingest.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Transcript ingest, listing, and v1 store carry-over for `transcript_run`.

`transcript_run` re-exports every name here and documents them; the reading child loads this
module before it (`transcript_run.MODULES`). Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import json
import math
import os
import re
import stat
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, TypeGuard, cast

import redact
import session_record
import transcript_reader
from transcript_limits import CeilingReached, DeadlineReached
from transcript_values import epoch

_redact: Any = redact
_session_record: Any = session_record
_transcript_reader: Any = transcript_reader
_epoch: Any = epoch

RULES_ENTRY = "gitleaks-rules.json"
STATE_KEY_ENTRY = "state-key.sh"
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


def _safe_session_id(value: object) -> bool:
    return (
        isinstance(value, str)
        and SESSION_ID.fullmatch(value) is not None
        and ".." not in value
    )


def _safe_segment(value: object) -> bool:
    return isinstance(value, str) and SEGMENT.fullmatch(value) is not None


class _ShippedFile:
    """A data entry read where `redact.load_redactor` expects a path."""

    def __init__(self, name: str, data: bytes) -> None:
        self.name = name
        self._data = data

    def read_text(self, encoding: str = "utf-8") -> str:
        return self._data.decode(encoding)


def _emit(message: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(message) + "\n")
    sys.stdout.flush()


def _is_days(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 1


def _count_arg(args: dict[str, Any], key: str) -> int:
    """A non-negative count the caller sets; 0, which stores no excerpt and flags no turn, when unset."""
    value = args.get(key)
    return (
        value
        if isinstance(value, int) and not isinstance(value, bool) and value >= 0
        else 0
    )


def _epoch_arg(args: dict[str, Any], key: str) -> float | None:
    value = args.get(key)
    return (
        float(value)
        if isinstance(value, (int, float)) and not isinstance(value, bool)
        else None
    )


def floored_cutoff(args: dict[str, Any], cleanup_days: object) -> float | None:
    """The `cutoff`, moved back to this source's own `cleanupPeriodDays` when `retention_floor` is set."""
    cutoff = _epoch_arg(args, "cutoff")
    if cutoff is None or not args.get("retention_floor") or not _is_days(cleanup_days):
        return cutoff
    return min(cutoff, time.time() - cleanup_days * 86400)


@dataclass(frozen=True)
class Window:
    """Which transcripts an ingest reads: none modified before `cutoff` or `since`, and only `sessions` when set."""

    cutoff: float | None
    since: float | None
    sessions: set[str]

    def expires(self, main: Path) -> bool:
        return self.cutoff is not None and _mtime(main) < self.cutoff

    def passes_over(self, main: Path) -> bool:
        return (bool(self.sessions) and main.stem not in self.sessions) or (
            self.since is not None and _mtime(main) < self.since
        )


@dataclass(frozen=True)
class IngestState:
    args: dict[str, Any]
    config_dir: Path
    data: dict[str, bytes]
    known: dict[tuple[str, str], Any]
    counts: dict[str, Any]
    meter: Any
    timeout_s: float


@dataclass(frozen=True)
class _IngestPolicy:
    redactor: Any
    identity: Any
    digest: str
    excerpt_chars: int
    excerpt_words: int
    window: Window
    floor: float | None
    policy: Any


@dataclass(frozen=True)
class _CarryContext:
    mains: dict[tuple[str, str], Path]
    known: set[tuple[str, str]]
    unlisted: set[str]
    window: Window
    meter: Any


def _mtime(path: Path) -> float:
    try:
        return path.stat().st_mtime
    except OSError:
        return math.inf


def _stopped(
    stop: Exception, meter: Any, counts: dict[str, Any], timeout_s: float
) -> None:
    if isinstance(stop, CeilingReached):
        detail = (
            f"stopped at {stop.rss} bytes resident, over the {meter.ceiling}-byte memory ceiling, "
            f"after {counts['ingested']} sessions"
        )
    else:
        detail = f"stopped at its own {timeout_s:g} s read time limit, after {counts['ingested']} sessions"
    _emit({"kind": "gap", "gap": "partial", "detail": detail})


def _count(counts: dict[str, Any], fp: dict[str, Any], record: dict[str, Any]) -> None:
    parse: dict[str, Any] = record.get("parse") or {}
    counts["ingested"] += 1
    counts["files"] += int(parse.get("files", 0))
    counts["bytes"] += sum(
        int(fp.get(key, 0)) for key in ("main_size", "sub_size", "wf_size")
    )
    for key in DRIFT_KEYS:
        counts["drift"][key] += int(parse.get(key, 0))


def _emit_warning(message: str) -> None:
    _emit({"kind": "diag", "event": "warning", "message": message})


def _build_policy(state: IngestState) -> _IngestPolicy:
    rules = state.data.get(RULES_ENTRY)
    redactor = (
        _redact.load_redactor(cast(Path, _ShippedFile(RULES_ENTRY, rules)))
        if rules is not None
        else _redact.Redactor((), {RULES_ENTRY: "not shipped"})
    )
    identity = _session_record.RepoIdentity(
        script=state.data.get(STATE_KEY_ENTRY, b"").decode("utf-8"),
        on_warn=_emit_warning,
    )
    digest = str(state.args.get("collector_digest", ""))
    excerpt_chars = _count_arg(state.args, "excerpt_chars")
    excerpt_words = _count_arg(state.args, "excerpt_words")
    since = _epoch_arg(state.args, "since")
    cutoff = _epoch_arg(state.args, "cutoff")
    floor = max((t for t in (since, cutoff) if t is not None), default=None)
    wanted = {str(s) for s in state.args.get("sessions") or ()}
    policy = _session_record.record_policy(
        digest, excerpt_chars, excerpt_words, redactor.fail_closed
    )
    return _IngestPolicy(
        redactor=redactor,
        identity=identity,
        digest=digest,
        excerpt_chars=excerpt_chars,
        excerpt_words=excerpt_words,
        window=Window(cutoff, since, wanted),
        floor=floor,
        policy=policy,
    )


def _ingest_one(
    main: Path, segment: str, state: IngestState, cfg: _IngestPolicy
) -> None:
    state.meter.check_deadline()
    mtime = main.stat().st_mtime
    if cfg.window.since is not None and mtime < cfg.window.since:
        return
    state.counts["scanned"] += 1
    if cfg.window.cutoff is not None and mtime < cfg.window.cutoff:
        state.counts["skipped_expired"] += 1
        return
    subagents = list(_transcript_reader.iter_subagents(main))
    workflow_agents = list(_transcript_reader.iter_workflow_agents(main))
    fp = _session_record.fingerprint(
        main, [s.path for s in subagents], [w.path for w in workflow_agents]
    )
    force = state.args.get("force") is True
    if not force and _session_record.is_unchanged(
        state.known.get((segment, main.stem)), fp, cfg.policy
    ):
        state.counts["skipped_unchanged"] += 1
        return
    record = _session_record.build_record(
        main,
        subagents,
        fp,
        workflow_agents=workflow_agents,
        version=str(state.args.get("collector_version", "unknown")),
        digest=cfg.digest,
        redactor=cfg.redactor,
        identity=cfg.identity,
        excerpt_chars=cfg.excerpt_chars,
        excerpt_words=cfg.excerpt_words,
        meter=state.meter,
    )
    end = _epoch(record["time"]["end"])
    if cfg.window.cutoff is not None and end is not None and end < cfg.window.cutoff:
        state.counts["skipped_expired"] += 1
        return
    _count(state.counts, fp, record)
    _emit(
        {
            "kind": "record",
            "project": segment,
            "session_id": main.stem,
            "record": record,
        }
    )


def _ingest_mains(mains: list[Path], state: IngestState, cfg: _IngestPolicy) -> bool:
    for main in mains:
        if _session_record.ORPHANED in main.stem:
            state.counts["skipped_orphaned"] += 1
            continue
        segment = str(_session_record.project_segment(main.parent.name))
        if cfg.window.sessions and main.stem not in cfg.window.sessions:
            continue
        try:
            _ingest_one(main, segment, state, cfg)
        except (CeilingReached, DeadlineReached) as stop:
            _stopped(stop, state.meter, state.counts, state.timeout_s)
            return False
        except MemoryError:
            raise
        except Exception as exc:
            _emit(
                {
                    "kind": "gap",
                    "gap": "unreadable",
                    "detail": f"a session could not be read ({type(exc).__name__})",
                }
            )
    return True


def _ingest_history(
    present: set[tuple[str, str]],
    unlisted: set[str],
    state: IngestState,
    cfg: _IngestPolicy,
) -> None:
    if not state.args.get("history"):
        return
    if unlisted:
        _emit(
            {
                "kind": "diag",
                "event": "warning",
                "message": "history prompts skipped: a project directory could not be listed",
            }
        )
        return
    scrub = _session_record.Scrubber(cfg.redactor, cfg.excerpt_chars)
    sessions = {session for _, session in present}
    try:
        for prompt in _session_record.history_prompts(
            state.config_dir,
            sessions,
            scrub=scrub,
            excerpt_chars=cfg.excerpt_chars,
            since=cfg.floor,
            meter=state.meter,
        ):
            state.counts["history_prompts"] += 1
            _emit({"kind": "history_prompt", "prompt": prompt})
    except (CeilingReached, DeadlineReached) as stop:
        _stopped(stop, state.meter, state.counts, state.timeout_s)


def ingest(state: IngestState) -> None:
    cfg = _build_policy(state)
    listed = _list_transcripts(state.config_dir / "projects")
    if listed is None:
        _emit(
            {
                "kind": "gap",
                "gap": "unreadable",
                "detail": "the source's projects directory cannot be read",
            }
        )
        return
    mains, unlisted = listed
    for _ in unlisted:
        _emit(
            {
                "kind": "gap",
                "gap": "unreadable",
                "detail": "a project directory could not be listed",
            }
        )
    by_key = {
        (str(_session_record.project_segment(main.parent.name)), main.stem): main
        for main in mains
        if _session_record.ORPHANED not in main.stem
    }
    present = set(by_key)
    gone = sorted(key for key in set(state.known) - present if key[0] not in unlisted)
    _emit(
        {
            "kind": "listing",
            "gone": [list(key) for key in gone],
            "unlisted": sorted(unlisted),
        }
    )
    v1 = state.args.get("v1")
    try:
        if isinstance(v1, dict):
            _carry_over(
                cast(dict[str, Any], v1),
                _CarryContext(
                    by_key, set(state.known), unlisted, cfg.window, state.meter
                ),
            )
    except (CeilingReached, DeadlineReached) as stop:
        _stopped(stop, state.meter, state.counts, state.timeout_s)
        return
    if state.args.get("list_only"):
        return
    if not _ingest_mains(mains, state, cfg):
        return
    _ingest_history(present, unlisted, state, cfg)


def _read_v1_record(
    path: Path, schema: object, tally: dict[str, int]
) -> dict[str, Any] | None:
    try:
        record: object = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        tally["unreadable"] += 1
        return None
    if not isinstance(record, dict):
        tally["unreadable"] += 1
        return None
    record_dict = cast(dict[str, Any], record)
    if record_dict.get("schema") != schema:
        tally["other_schema"] += 1
        return None
    return record_dict


def _carry_v1_entry(
    key: tuple[str, str],
    record: dict[str, Any],
    ctx: _CarryContext,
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
        _emit(
            {
                "kind": "carried_over",
                "project": key[0],
                "session_id": key[1],
                "record": record,
            }
        )


def _carry_over(v1: dict[str, Any], ctx: _CarryContext) -> None:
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
        _emit({"kind": "diag", "event": "info", "message": V1_PENDING})
    tally: dict[str, int] = dict.fromkeys(V1_TALLY, 0)
    rebuild: list[list[str]] = []
    if linked:
        tally["unrecognized"] = 1
        _emit({"kind": "v1", **tally, "rebuild_keys": rebuild, "entries": []})
        return
    entries = v1_entries(store)
    for rel, kind in entries:
        ctx.meter.tick()
        path = store / rel
        parts = Path(rel).parts
        if kind == "dir" and len(parts) == 1 and _safe_segment(parts[0]):
            continue
        plain = kind == "file" and len(parts) == 2 and path.suffix == ".json"
        key = (parts[0], path.stem) if plain else ("", "")
        if not (_safe_segment(key[0]) and _safe_session_id(key[1])):
            tally["unrecognized"] += 1
            continue
        if _session_record.ORPHANED in key[1]:
            tally["set_aside"] += 1
            continue
        record = _read_v1_record(path, v1.get("schema"), tally)
        if record is not None:
            _carry_v1_entry(key, record, ctx, tally, rebuild)
    tally["rebuild"] = len(rebuild)
    _emit(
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
    listed is also an `unlistable` entry."""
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


def _list_transcripts(projects: Path) -> tuple[list[Path], set[str]] | None:
    """Every `<project>/<session>.jsonl` under `projects`, in path order, and the segments of project
    directories that could not be listed; None when `projects` itself cannot be read."""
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
        found_mains = _scan_project_mains(project.path)
        if found_mains is None:
            unlisted.add(str(_session_record.project_segment(project.name)))
        else:
            mains.extend(found_mains)
    return sorted(mains), unlisted


def _scan_project_mains(project_path: str) -> list[Path] | None:
    try:
        with os.scandir(project_path) as entries:
            return [
                Path(entry.path)
                for entry in entries
                if entry.name.endswith(".jsonl")
                and not entry.name.startswith(".")
                and entry.is_file()
            ]
    except OSError:
        return None
