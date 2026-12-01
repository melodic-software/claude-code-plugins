# -*- coding: utf-8 -*-
"""The audit-sessions store writer: `StoreWriter`, collect.py's consumer of `transcript_run.run`.

- `StoreWriter(store, v1=None, *, purge=True)` writes each source's records, history prompts and
  permission logs under `store/<source>/`, and settles each held record's status (its docstring
  says how status moves).
- `prune(store, cutoff, names, log_cutoff=None)` deletes what ended before the retention.

A record's `friction.permission_log` is split off and written as `PERMISSION_SCHEMA` to
`<source>/permissions/<session>.json`, compact. Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import json
from collections import Counter
from collections.abc import Mapping
from pathlib import Path

import census
import session_record
import transcript_run
from session_record import ORPHANED, RECORD_SCHEMA, _obj, stored_policy
from transcript_sources import SourceEntry
from transcript_values import epoch

V1_RECORD_SCHEMA = "session-record/v1"
PERMISSION_SCHEMA = "permission-log/v1"


class StoreWriter:
    """`transcript_run.run`'s consumer: each source's records and history prompts under `store/<source>/`.

    A record is stamped with its source's provenance from that source's `hello` and status `present`.
    Its permission log is written first; when that write fails the record is not written either, so
    its fingerprint stays unstored and the next collect reads the session again.
    A `carried_over` record from an old store (`v1` maps each source to the old store its reader
    was sent) is stamped the same way with status `carried-over` and `carried_from`, once per
    (source, session): one the source already holds is counted, not written again. A source's
    `listing` marks the held records it names gone `transcript-gone`. After the run, `finish`
    settles every other held record of each source read: one the listing saw on disk becomes
    `present` again; one the reader could not check (its source sent no listing, or its project
    directory could not be listed) becomes `presumed-gone-unverified` once it ended longer ago than
    that source's `cleanupPeriodDays`, and stays as it was before that. A carried-over record keeps
    its status. With `purge` unset nothing is deleted, so a dry run can list what is held.
    """

    def __init__(
        self, store: Path, v1: Mapping[str, str] | None = None, *, purge: bool = True
    ) -> None:
        self.store = store
        self.v1 = dict(v1 or {})
        self.purge = purge
        self.index: dict[str, dict[Path, dict]] = {}
        self.hellos: dict[str, dict] = {}
        self.gone: dict[str, set[Path]] = {}
        self.unlisted: dict[str, set[str]] = {}
        self.failed: list[dict] = []
        self.ingested = self.purged = self.history_written = self.too_long = 0
        self.unknown_types: Counter = Counter()
        self.carried: Counter = Counter()
        self.v1_tallies: dict[str, dict] = {}

    def held(self, name: str) -> dict[Path, dict]:
        """The stored summary of each record of source `name`, by path; orphaned ones are purged first."""
        if name not in self.index:
            entries: dict[Path, dict] = {}
            for path in sorted((self.store / name).glob("p-*/*.json")):
                record = _read(path)
                if record is None or record.get("schema") != RECORD_SCHEMA:
                    continue
                if ORPHANED in path.stem:
                    if not self.purge:
                        continue
                    try:
                        path.unlink(missing_ok=True)
                        self.purged += 1
                    except OSError as exc:
                        self.failed.append(
                            {"session_id": path.stem, "reason": str(exc)}
                        )
                    continue
                entries[path] = _summary(record)
            self.index[name] = entries
        return self.index[name]

    def fingerprints(self, entry: SourceEntry) -> list[dict]:
        held = self.held(entry.name)
        return [
            {
                "project": path.parent.name,
                "session_id": path.stem,
                "fingerprint": s["fingerprint"],
                "policy": s["policy"],
            }
            for path, s in held.items()
        ]

    def __call__(self, entry: SourceEntry, message: dict) -> None:
        kind = message.get("kind")
        if kind == "hello":
            self.hellos[entry.name] = message
            return
        origin = session_record.provenance(
            entry.name, self.hellos.get(entry.name, {}), entry.platform
        )
        if kind == "record":
            target = (
                self.store
                / entry.name
                / message["project"]
                / f"{message['session_id']}.json"
            )
            log = _obj(message["record"].get("friction")).pop("permission_log", None)
            record = session_record.stamp(message["record"], origin, "present")
            if log:
                payload = {
                    "schema": PERMISSION_SCHEMA,
                    "session_id": message["session_id"],
                    "time": {
                        k: _obj(record.get("time")).get(k) for k in ("start", "end")
                    },
                    "provenance": origin,
                    "events": log,
                }
                if not self._write(
                    self.store
                    / entry.name
                    / "permissions"
                    / f"{message['session_id']}.json",
                    json.dumps(payload, separators=(",", ":"), sort_keys=True) + "\n",
                    message["session_id"],
                ):
                    return
            if self._write(target, record, message["session_id"]):
                self.held(entry.name)[target] = _summary(record)
                self.ingested += 1
                self.too_long += int(
                    _obj(record.get("redaction")).get("skipped_too_long") or 0
                )
                self.unknown_types.update(
                    _obj(_obj(record.get("unknown")).get("record_types"))
                )
        elif kind == "carried_over":
            self._carry_over(entry, message, origin)
        elif kind == "v1":
            self.v1_tallies[entry.name] = message
        elif kind == "history_prompt":
            prompt = message["prompt"]
            target = self.store / entry.name / "history" / f"{prompt['key']}.json"
            payload = {**prompt, "provenance": origin}
            if _read(target) != payload and self._write(target, payload, prompt["key"]):
                self.history_written += 1
        elif kind == "listing":
            gone = self.gone.setdefault(entry.name, set())
            self.unlisted[entry.name] = set(message["unlisted"])
            for segment, session_id in message["gone"]:
                path = self.store / entry.name / segment / f"{session_id}.json"
                if path in self.held(entry.name):
                    gone.add(path)
                    self._set_status(entry.name, path, "transcript-gone")

    def _carry_over(self, entry: SourceEntry, message: dict, origin: dict) -> None:
        target = (
            self.store
            / entry.name
            / message["project"]
            / f"{message['session_id']}.json"
        )
        record = message["record"]
        if target in self.held(entry.name):
            self.carried[entry.name] += 1
            return
        if record.get("schema") != V1_RECORD_SCHEMA:
            self.failed.append(
                {
                    "session_id": message["session_id"],
                    "reason": "a carried-over record that is not session-record/v1",
                }
            )
            return
        carried_from = {
            "v1_store": self.v1.get(entry.name),
            "assumed_root": str(Path(entry.config_dir) / "projects"),
            "root_recorded": False,
        }
        record = session_record.stamp(
            {**record, "schema": RECORD_SCHEMA, "carried_from": carried_from},
            origin,
            "carried-over",
        )
        if self._write(target, record, message["session_id"]):
            self.held(entry.name)[target] = _summary(record)
            self.carried[entry.name] += 1

    def finish(self, now: float, cleanup_days: Mapping[str, int]) -> None:
        """Settle each held record's status, judging a source by its `cleanup_days` entry, else the default."""
        for name, held in self.index.items():
            listed = name in self.unlisted
            unlisted = self.unlisted.get(name, set())
            gone = self.gone.get(name, set())
            cutoff = (
                now
                - cleanup_days.get(name, transcript_run.DEFAULT_CLEANUP_DAYS) * 86400
            )
            for path, summary in held.items():
                if path in gone:
                    continue
                if listed and path.parent.name not in unlisted:
                    if summary["status"] in (
                        "transcript-gone",
                        "presumed-gone-unverified",
                    ):
                        self._set_status(name, path, "present")
                elif (
                    summary["status"] == "present"
                    and summary["end"] is not None
                    and summary["end"] < cutoff
                ):
                    self._set_status(name, path, "presumed-gone-unverified")

    def _set_status(self, name: str, path: Path, status: str) -> None:
        summary = self.held(name)[path]
        if summary["status"] in (status, "carried-over"):
            return
        record = _read(path)
        if record is not None and self._write(
            path, {**record, "status": status}, path.stem
        ):
            summary["status"] = status

    def _write(self, target: Path, payload: dict | str, label: str) -> bool:
        try:
            if census.write_atomic(target, payload):
                return True
            reason = "the file stayed locked by a reader"
        except OSError as exc:
            reason = str(exc)
        self.failed.append({"session_id": label, "reason": reason})
        return False


def _read(path: Path) -> dict | None:
    try:
        record = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return record if isinstance(record, dict) else None


def _summary(record: dict) -> dict:
    return {
        "fingerprint": record.get("fingerprint"),
        "policy": stored_policy(record),
        "end": epoch(_obj(record.get("time")).get("end")),
        "status": record.get("status"),
    }


def prune(
    store: Path, cutoff: float, names: list[str], log_cutoff: float | None = None
) -> int:
    """Delete each stored record and history prompt of the sources `names` that ended before `cutoff`,
    and each permission log that ended before the earlier of `cutoff` and `log_cutoff`."""
    pruned = 0
    log_before = cutoff if log_cutoff is None else min(cutoff, log_cutoff)
    for name in names:
        for pattern, before in (
            ("p-*/*.json", cutoff),
            ("history/*.json", cutoff),
            ("permissions/*.json", log_before),
        ):
            for path in (store / name).glob(pattern):
                record = _read(path)
                end = epoch(_obj((record or {}).get("time")).get("end"))
                if end is not None and end < before:
                    path.unlink(missing_ok=True)
                    pruned += 1
    return pruned
