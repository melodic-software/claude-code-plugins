from __future__ import annotations

import json
import os
import re
import stat
import sys
from pathlib import Path
from typing import Any, NamedTuple, cast

NAME = re.compile(r"^audit-duplication-(\d{8}T\d{6}Z)(?:-(\d+))?\.json$")
STAMP = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z")
MAX_BYTES = 5 * 1024 * 1024
MAX_COUNT = 10**9


class RejectedDocumentError(Exception):
    pass


class CloneClass(NamedTuple):
    keys: list[tuple[str, int]]
    lines: int | None


class Baseline(NamedTuple):
    path: Path
    stamp: str
    clone_groups: int
    copies: dict[tuple[str, int], int]


UNREADABLE = (RejectedDocumentError, OSError, ValueError, RecursionError)


def is_natural(value: object) -> bool:
    return (
        isinstance(value, int)
        and not isinstance(value, bool)
        and 0 <= value <= MAX_COUNT
    )


def natural(value: Any) -> int:
    if not is_natural(value):
        raise RejectedDocumentError("not an integer from 0 to MAX_COUNT")
    return value


def mapping(value: object) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise RejectedDocumentError("not an object")
    return cast("dict[str, Any]", value)


def clone_group_count(document: dict[str, Any]) -> int:
    summary = mapping(document.get("summary", {}))
    if document.get("status") == "empty" or "duplicated_lines" not in summary:
        raise RejectedDocumentError("measured nothing")
    return natural(summary.get("clone_groups", 0))


def scope_mode(document: dict[str, Any]) -> object:
    return mapping(document.get("scope", {})).get("mode")


def instance_key(instance: object) -> tuple[str, int]:
    place = mapping(instance)
    name = place.get("file")
    if not isinstance(name, str) or "\n" in name or "\r" in name:
        raise RejectedDocumentError("instance file is not a one-line string")
    return name, natural(place.get("start_line"))


def sequence(value: object, name: str) -> list[object]:
    if not isinstance(value, list):
        raise RejectedDocumentError(f"{name} is not a list")
    return cast("list[object]", value)


def clone_classes(document: dict[str, Any]) -> list[CloneClass]:
    found: list[CloneClass] = []
    for item in sequence(document.get("measures", []), "measures"):
        row = mapping(item)
        if row.get("instances") is None:
            continue
        instances = sequence(row["instances"], "instances")
        if not instances:
            raise RejectedDocumentError("instances is empty")
        keys = sorted(instance_key(instance) for instance in instances)
        lines = mapping(row.get("values", {})).get("lines")
        found.append(CloneClass(keys, lines if is_natural(lines) else None))
    return found


def load_document(path: Path) -> dict[str, Any]:
    flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_NOFOLLOW", 0)
    with os.fdopen(os.open(path, flags), "rb") as handle:
        info = os.fstat(handle.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_BYTES:
            raise RejectedDocumentError("not a regular file under the size cap")
        data = handle.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise RejectedDocumentError("over the size cap")
    return mapping(json.loads(data.decode("utf-8")))


def list_earlier_reports(directory: str) -> list[Path]:
    reports: list[tuple[tuple[str, int], Path]] = []
    for path in Path(directory).iterdir():
        match = NAME.match(path.name)
        if match:
            reports.append(((match.group(1), int(match.group(2) or 0)), path))
    return [path for _, path in sorted(reports, reverse=True)]


def parse_baseline(path: Path, mode: object, schema: object) -> Baseline:
    previous = load_document(path)
    stamp = previous.get("generated_at")
    if not isinstance(stamp, str) or not STAMP.fullmatch(stamp):
        raise RejectedDocumentError("generated_at is not a timestamp")
    if scope_mode(previous) != mode or previous.get("schema") != schema:
        raise RejectedDocumentError("measured another scope or schema")
    copies: dict[tuple[str, int], int] = {}
    count = clone_group_count(previous)
    for clone_class in clone_classes(previous):
        for key in clone_class.keys:
            copies[key] = max(len(clone_class.keys), copies.get(key, 0))
    return Baseline(path, stamp, count, copies)


def read_baseline(path: Path, mode: object, schema: object) -> Baseline | None:
    try:
        return parse_baseline(path, mode, schema)
    except UNREADABLE:
        return None


def find_baseline(directory: str, mode: object, schema: object) -> Baseline | None:
    baselines = (
        read_baseline(path, mode, schema) for path in list_earlier_reports(directory)
    )
    return next(filter(None, baselines), None)


def compare_classes(
    classes: list[CloneClass], copies_before: dict[tuple[str, int], int]
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    new_classes: list[dict[str, Any]] = []
    grown_classes: list[dict[str, Any]] = []
    for keys, lines in classes:
        copies = len(keys)
        name, start_line = keys[0]
        entry: dict[str, Any] = {
            "file": name,
            "start_line": start_line,
            "copies": copies,
            "lines": lines,
        }
        previous_copies = max((copies_before.get(key, 0) for key in keys), default=0)
        if not previous_copies:
            new_classes.append(entry)
        elif previous_copies < copies:
            grown_classes.append({**entry, "previous_copies": previous_copies})
    return new_classes, grown_classes


def main(directory: str, current_path: str, line_path: str) -> int:
    current = json.loads(Path(current_path).read_text(encoding="utf-8"))
    try:
        count = clone_group_count(current)
        classes = clone_classes(current)
        mode = scope_mode(current)
    except UNREADABLE:
        return 1
    baseline = find_baseline(directory, mode, current.get("schema"))
    if baseline is None:
        return 1
    delta = count - baseline.clone_groups
    new_classes, grown_classes = compare_classes(classes, baseline.copies)
    current["trend"] = {
        "clone_groups": count,
        "previous_clone_groups": baseline.clone_groups,
        "delta": delta,
        "previous_generated_at": baseline.stamp,
        "previous_document": str(baseline.path),
        "new_classes": new_classes,
        "grown_classes": grown_classes,
    }
    Path(current_path).write_text(
        json.dumps(current, indent=2) + "\n", encoding="utf-8"
    )
    Path(line_path).write_text(
        f"Clone trend: {count} clone class(es) now, {baseline.clone_groups} in the previous run "
        f"({baseline.stamp}), delta {delta:+d}; {len(new_classes)} class(es) new since then, "
        f"{len(grown_classes)} with more copies.\n",
        encoding="utf-8",
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main(*sys.argv[1:]))
