#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
from pathglob import matches as glob_matches
from pathglob import root_relative
from registry_lines import read_registry

MIN_PYTHON = (3, 10)

Entry = tuple[int, str, str, list[str]]


def sanctions_plain(entry: str, paths: list[str]) -> bool:
    suffix = "/" + entry
    if not all(path == entry or path.endswith(suffix) for path in paths):
        return False
    prefixes = ["" if path == entry else path[: -len(suffix)] for path in paths]
    return len(set(prefixes)) == len(prefixes)


def sanctions_cluster(canonical: str, members: list[str], paths: list[str]) -> bool:
    directories = set()
    for path in paths:
        if path != canonical and not any(
            glob_matches(member, path) for member in members
        ):
            return False
        directory = Path(path).parent
        if directory in directories:
            return False
        directories.add(directory)
    return True


def sanctions(entry: Entry, paths: list[str]) -> bool:
    _, _, token, members = entry
    if members:
        return sanctions_cluster(token, members, paths)
    return sanctions_plain(token, paths)


def find_sanction(
    instances: list[dict[str, Any]],
    registries: list[tuple[str, list[Entry]]],
    root: str,
) -> tuple[str, int, str] | None:
    if len(instances) < 2:
        return None
    paths: list[str] = [
        root_relative(str(instance.get("file", "")), root) for instance in instances
    ]
    for registry_path, entries in registries:
        for entry in entries:
            if sanctions(entry, paths):
                return (registry_path, entry[0], entry[1])
    return None


def filter_document(
    document: dict[str, Any],
    registries: list[tuple[str, list[Entry]]],
    root: str,
) -> dict[str, Any]:
    kept: list[dict[str, Any]] = []
    excluded: list[dict[str, Any]] = list(document.get("excluded") or [])
    for row in document.get("measures") or []:
        instances = row.get("instances")
        match = find_sanction(instances, registries, root) if instances else None
        if match:
            excluded.append(
                {
                    "registry": match[0].replace("\\", "/"),
                    "line": match[1],
                    "path": match[2],
                    "instances": instances,
                }
            )
        else:
            kept.append(row)
    document["measures"] = kept
    document["excluded"] = excluded
    return document


def floor_summary(document: dict[str, Any]) -> dict[str, Any]:
    measured = any(
        row.get("measure") == "duplication" and row.get("status") in ("ok", "partial")
        for row in document.get("run") or []
    )
    if measured:
        summary = document.setdefault("summary", {})
        summary.setdefault("duplicated_lines", 0)
        summary.setdefault("clone_groups", 0)
        summary.setdefault("by_language", {})
        summary.setdefault("by_directory", {})
    return document


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="registry-filter.py", add_help=True)
    parser.add_argument("--root", default="")
    parser.add_argument("--registry", action="append", default=[])
    parser.add_argument("--zero-floor", action="store_true")
    args = parser.parse_args(argv)

    registries: list[tuple[str, list[Entry]]] = []
    for path in args.registry:
        if not Path(path).is_file():
            print(f"registry-filter.py: registry not found: {path}", file=sys.stderr)
            return 2
        registries.append((path, read_registry(path)))
    try:
        document = json.load(sys.stdin)
    except ValueError as exc:
        print(
            f"registry-filter.py: stdin is not a JSON document ({exc})", file=sys.stderr
        )
        return 2
    document = filter_document(document, registries, args.root)
    if args.zero_floor:
        document = floor_summary(document)
    print(json.dumps(document, indent=2))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"registry-filter.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
