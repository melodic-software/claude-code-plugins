"""Census aggregate and drift classifier over the audit-sessions store.

Reads stored `session-record/v2` files only, never a transcript, so `collect.py` (the `census`
and `drift` subcommands) and `sweep.py` share it. The store is partitioned by transcript source:
`store_dir(data_dir)/<source>/p-<project>/<session>.json`, with that source's history-only
prompts (`history-prompt/v1`, read by `load_history` alone, so no census, drift or friction
figure counts them) under `<source>/history/`. Each record carries its session's census:
`census["<version>|<model or *>"]["<section>:<key>"] = count`. The aggregate sums those rows;
the classifier compares Claude Code versions:

- `new`: a key at `min_count` or more in the newest version, absent from every earlier version
  of a model already seen before it.
- `vanished`: a key at `min_count` or more over the baseline versions and absent in each of the
  last `versions` versions in which its model has `min_count` records.
- `canary-lost`: a canary from `reference/canaries.json` missing from the newest version (or,
  with `expect: absent`, counted `min_count` times or more in it) while that version holds
  `min_count` records of the canary's population (default `record_type:<record_type>`) across
  at least `session_floor` sessions.
- `unknown-record-type`: a record type the collector's reader does not know, with its count.

Only versions holding `min_count` records take part, and the `unknown` version bucket (records
without a `version`) never does. The drift defaults, `session_class` (a record's stored
`entrypoints` read as automated, interactive or unknown), `write_atomic` and the `_positive`
argparse type live here too, with `epoch` and `version_key` from `transcript_values`, so both
scripts share one store layer without `sweep.py` importing `collect.py` and its reader.
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import argparse
import json
import os
import tempfile
import time
from collections import Counter
from pathlib import Path
from typing import Any

from transcript_values import AUTOMATED_ENTRYPOINTS, UNKNOWN_ENTRYPOINT, version_key
from transcript_values import epoch as epoch

RECORD_SCHEMA = "session-record/v2"
HISTORY_SCHEMA = "history-prompt/v1"
RECORD_GLOB = "*/p-*/*.json"
HISTORY_GLOB = "*/history/*.json"
CANARY_SCHEMA = "audit-sessions.canaries/v1"
BUNDLED_CANARIES = Path(__file__).resolve().parents[1] / "reference" / "canaries.json"
CLASSES = ("new", "vanished", "canary-lost", "unknown-record-type")
SECTIONS = frozenset(
    {
        "record_type",
        "key_path",
        "system_subtype",
        "attachment_type",
        "usage_key",
        "effort_value",
        "assistant_error",
        "denial_kind",
        "invariant",
    }
)
UNKNOWN_VERSION = "unknown"
DEFAULT_MIN_COUNT = 20
DEFAULT_VERSIONS = 3
DEFAULT_SESSION_FLOOR = 3


def store_dir(data_dir: Path) -> Path:
    return data_dir / "audit-sessions" / "store" / "v2"


def _positive(value: str) -> int:
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("must be 1 or more")
    return number


def write_atomic(path: Path, payload: dict | str) -> bool:
    """Write JSON (a dict) or text via a unique temp file and os.replace; False when a reader lock
    outlasts the retries."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            if isinstance(payload, str):
                handle.write(payload)
            else:
                json.dump(payload, handle, indent=2, sort_keys=True)
                handle.write("\n")
        tmp_path = Path(tmp)
        for _ in range(20):
            if _try_replace(tmp_path, path):
                return True
            time.sleep(0.05)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise
    Path(tmp).unlink(missing_ok=True)
    return False


def _try_replace(tmp: Path, path: Path) -> bool:
    try:
        tmp.replace(path)
    except PermissionError:
        return False
    return True


def load_records(data_dir: Path) -> tuple[list[dict], int]:
    """Stored session records of every source, plus the count of unreadable or wrong-schema files skipped."""
    return _load(data_dir, RECORD_GLOB, RECORD_SCHEMA)


def load_history(data_dir: Path) -> tuple[list[dict], int]:
    """Stored history-only prompts of every source, plus the count of files skipped."""
    return _load(data_dir, HISTORY_GLOB, HISTORY_SCHEMA)


def _load(data_dir: Path, pattern: str, schema: str) -> tuple[list[dict], int]:
    store = store_dir(data_dir)
    if not store.is_dir():
        raise FileNotFoundError(
            f"no audit-sessions store under {data_dir}; run collect first"
        )
    records, skipped = [], 0
    for path in sorted(store.glob(pattern)):
        try:
            record = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            record = None
        if isinstance(record, dict) and record.get("schema") == schema:
            records.append(record)
        else:
            skipped += 1
    return records, skipped


def session_class(record: dict) -> str:
    """`automated` when every stored entrypoint is an SDK one, `unknown` when none is known, else `interactive`.

    A session resumed interactively after a headless start carries both and counts as interactive.
    """
    values = record.get("entrypoints")
    known = (
        [v for v in values if isinstance(v, str) and v != UNKNOWN_ENTRYPOINT]
        if isinstance(values, list)
        else []
    )
    if not known:
        return "unknown"
    return (
        "automated" if all(v in AUTOMATED_ENTRYPOINTS for v in known) else "interactive"
    )


def load_canaries(path: Path) -> dict:
    canaries = json.loads(Path(path).read_text(encoding="utf-8"))
    if not isinstance(canaries, dict) or canaries.get("schema") != CANARY_SCHEMA:
        raise ValueError(f"{path}: not an {CANARY_SCHEMA} file")
    entries = canaries.get("canaries", [])
    if not isinstance(entries, list) or not all(_valid_canary(c) for c in entries):
        raise ValueError(
            f"{path}: each canary needs string key and record_type and a list of feeds"
        )
    return canaries


def _valid_canary(canary: object) -> bool:
    return (
        isinstance(canary, dict)
        and all(isinstance(canary.get(f), str) for f in ("key", "record_type"))
        and isinstance(canary.get("feeds"), list)
        and all(isinstance(f, str) for f in canary["feeds"])
        and isinstance(canary.get("population", ""), str)
        and canary.get("expect", "present") in ("present", "absent")
    )


def _counts(value: object) -> dict[str, int]:
    if not isinstance(value, dict):
        return {}
    return {
        k: n for k, n in value.items() if isinstance(n, int) and not isinstance(n, bool)
    }


def _rows(record: dict) -> dict[str, dict]:
    rows = record.get("census")
    return (
        {b: r for b, r in rows.items() if isinstance(r, dict)}
        if isinstance(rows, dict)
        else {}
    )


def aggregate(
    records: list[dict], version: str | None = None, model: str | None = None
) -> dict:
    """`{"<version>|<model>": {records, sessions, keys}}` summed over records."""
    out: dict[str, dict] = {}
    for record in records:
        for bucket, keys in _rows(record).items():
            bucket_version, _, bucket_model = bucket.partition("|")
            if (version is not None and bucket_version != version) or (
                model is not None and bucket_model != model
            ):
                continue
            row = out.setdefault(
                bucket, {"records": 0, "sessions": 0, "keys": Counter()}
            )
            row["sessions"] += 1
            row["keys"].update(_counts(keys))
    for row in out.values():
        row["records"] = sum(
            n for k, n in row["keys"].items() if k.startswith("record_type:")
        )
        row["keys"] = dict(row["keys"])
    return out


def _drift_series_changes(
    by_version: dict[str, dict[str, dict[str, Any]]],
    ordered: list[str],
    window: list[str],
    min_count: int,
    versions: int,
) -> list[dict[str, Any]]:
    def count(version: str, model: str, key: str) -> int:
        return by_version[version].get(model, {}).get("keys", {}).get(key, 0)

    def model_records(version: str, model: str) -> int:
        return by_version[version].get(model, {}).get("records", 0)

    newest = window[-1]
    earlier = ordered[: ordered.index(newest)]
    series = sorted(
        {
            (m, k)
            for v in ordered
            for m, row in by_version[v].items()
            for k in row["keys"]
            if not k.startswith("invariant:")
        }
    )
    changes: list[dict[str, Any]] = []
    for model, key in series:
        newest_count = count(newest, model, key)
        if (
            newest_count >= min_count
            and any(model in by_version[v] for v in earlier)
            and not any(count(v, model, key) for v in earlier)
        ):
            changes.append(
                {
                    "class": "new",
                    "key": key,
                    "model": model,
                    "count": newest_count,
                    "first_seen_version": newest,
                }
            )
    for model, key in series:
        model_window = [v for v in window if model_records(v, model) >= min_count]
        model_recent, model_baseline = (
            model_window[-versions:],
            model_window[:-versions],
        )
        if not model_baseline:
            continue
        seen = sum(count(v, model, key) for v in model_baseline)
        since_window = ordered[ordered.index(model_recent[0]) :]
        if seen >= min_count and not any(count(v, model, key) for v in since_window):
            last = max((v for v in ordered if count(v, model, key)), key=version_key)
            changes.append(
                {
                    "class": "vanished",
                    "key": key,
                    "model": model,
                    "count": seen,
                    "last_seen_version": last,
                }
            )
    return changes


def _drift_canary_changes(
    records: list[dict[str, Any]],
    by_version_newest: dict[str, dict[str, Any]],
    newest: str,
    canaries: list[dict[str, Any]],
    thresholds: tuple[int, int],
) -> list[dict[str, Any]]:
    min_count, session_floor = thresholds
    changes: list[dict[str, Any]] = []
    for canary in canaries:
        population = canary.get("population") or f"record_type:{canary['record_type']}"
        pool = sum(row["keys"].get(population, 0) for row in by_version_newest.values())
        sessions = sum(
            1
            for r in records
            if any(
                b.partition("|")[0] == newest and _counts(keys).get(population)
                for b, keys in _rows(r).items()
            )
        )
        if pool < min_count or sessions < session_floor:
            continue
        found = sum(
            row["keys"].get(canary["key"], 0) for row in by_version_newest.values()
        )
        absent_expected = canary.get("expect", "present") == "absent"
        if (found >= min_count) if absent_expected else (found == 0):
            changes.append(
                {
                    "class": "canary-lost",
                    "key": canary["key"],
                    "model": None,
                    "count": found,
                    "feeds": list(canary["feeds"]),
                }
            )
    return changes


def drift(
    records: list[dict[str, Any]],
    canaries: list[dict[str, Any]],
    *,
    min_count: int,
    versions: int,
    session_floor: int,
) -> dict[str, Any]:
    by_version: dict[str, dict[str, dict[str, Any]]] = {}
    for bucket, row in aggregate(records).items():
        version, _, model = bucket.partition("|")
        if version != UNKNOWN_VERSION:
            by_version.setdefault(version, {})[model] = row
    ordered = sorted(by_version, key=version_key)
    window = [
        v
        for v in ordered
        if sum(r["records"] for r in by_version[v].values()) >= min_count
    ]
    baseline = window[:-versions]
    newest = window[-1] if window else None

    def count(version: str, model: str, key: str) -> int:
        return by_version[version].get(model, {}).get("keys", {}).get(key, 0)

    changes: list[dict] = []
    if newest is not None:
        changes.extend(
            _drift_series_changes(by_version, ordered, window, min_count, versions)
        )
        changes.extend(
            _drift_canary_changes(
                records,
                by_version[newest],
                newest,
                canaries,
                (min_count, session_floor),
            )
        )
    unknown: Counter = Counter()
    for record in records:
        unknown_block = record.get("unknown")
        unknown.update(
            _counts(
                unknown_block.get("record_types")
                if isinstance(unknown_block, dict)
                else None
            )
        )
    for kind, total in sorted(unknown.items()):
        seen_in = [
            v
            for v in ordered
            if any(count(v, m, f"record_type:{kind}") for m in by_version[v])
        ]
        changes.append(
            {
                "class": "unknown-record-type",
                "key": kind,
                "model": None,
                "count": total,
                "last_seen_version": max(seen_in, key=version_key) if seen_in else None,
            }
        )
    return {
        "window": {
            "newest_version": newest,
            "baseline_versions": baseline,
            "min_count": min_count,
            "versions_n": versions,
        },
        "counts": {cls: sum(c["class"] == cls for c in changes) for cls in CLASSES},
        "changes": changes,
        "degraded_metrics": sorted(
            {m for c in changes if c["class"] == "canary-lost" for m in c["feeds"]}
        ),
    }
