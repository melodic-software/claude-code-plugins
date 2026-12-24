#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

from registry_lines import read_registry

MIN_PYTHON = (3, 10)
LABEL = "replicated"


def root_relative(path: str, prefix: str) -> str:
    text = (prefix or "").replace("\\", "/") + (path or "").replace("\\", "/")
    kept: list[str] = []
    for segment in text.split("/"):
        if segment in ("", "."):
            continue
        if segment == ".." and kept and kept[-1] != "..":
            kept.pop()
            continue
        kept.append(segment)
    return "/".join(kept)


def carrier(rootrel: str, entry: str) -> str | None:
    if rootrel == entry:
        return ""
    if rootrel.endswith("/" + entry):
        return rootrel[: -(len(entry) + 1)]
    return None


def registry_match(
    rootrel: str, registries: list[tuple[str, list[tuple[int, str]]]]
) -> tuple[str, int, str, str] | None:
    for registry_path, entries in registries:
        for number, entry in entries:
            where = carrier(rootrel, entry)
            if where is not None:
                return registry_path, number, entry, where
    return None


def collapse(
    document: dict[str, Any],
    registries: list[tuple[str, list[tuple[int, str]]]],
    prefix: str,
) -> dict[str, Any]:
    groups: dict[tuple[Any, ...], list[tuple[str, dict[str, Any]]]] = {}
    matches: dict[str, tuple[str, int, str, str] | None] = {}
    for index, row in enumerate(document.get("measures") or []):
        match = None
        if not row.get("instances") and row.get("file"):
            path = str(row["file"])
            if path not in matches:
                matches[path] = registry_match(root_relative(path, prefix), registries)
            match = matches[path]
        if not match:
            groups[(index,)] = [("", row)]
            continue
        registry_path, number, entry, where = match
        key = (
            registry_path,
            number,
            entry,
            row.get("function"),
            row.get("start_line"),
            row.get("end_line"),
            row.get("collector"),
            row.get("language"),
            json.dumps(row.get("values") or {}, sort_keys=True),
        )
        groups.setdefault(key, []).append((where, row))

    rows: list[dict[str, Any]] = []
    for key, members in groups.items():
        prefixes = {where for where, _ in members}
        if len(members) < 2 or len(prefixes) != len(members):
            rows.extend(row for _, row in members)
            continue
        members.sort(key=lambda item: str(item[1].get("file")))
        survivor = dict(members[0][1])
        labels = list(survivor.get("labels") or [])
        if LABEL not in labels:
            labels.append(LABEL)
        survivor["labels"] = labels
        survivor["replicas"] = {
            "count": len(members),
            "registry": key[0].replace("\\", "/"),
            "line": key[1],
            "path": key[2],
            "files": [str(row.get("file")) for _, row in members],
        }
        rows.append(survivor)

    document["measures"] = rows
    return document


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="replica-collapse.py", add_help=True)
    parser.add_argument("--prefix", default="")
    parser.add_argument("--registry", action="append", default=[])
    args = parser.parse_args(argv)

    registries: list[tuple[str, list[tuple[int, str]]]] = []
    for path in args.registry:
        if not Path(path).is_file():
            print(f"replica-collapse.py: registry not found: {path}", file=sys.stderr)
            return 2
        plain = [
            (number, entry)
            for number, _, entry, members in read_registry(path)
            if not members
        ]
        registries.append((path, plain))
    try:
        document = json.load(sys.stdin)
    except ValueError as exc:
        print(
            f"replica-collapse.py: stdin is not a JSON document ({exc})",
            file=sys.stderr,
        )
        return 2
    print(json.dumps(collapse(document, registries, args.prefix), indent=2))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"replica-collapse.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
