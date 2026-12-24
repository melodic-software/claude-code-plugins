#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import sys
import xml.etree.ElementTree as ElementTree
from pathlib import Path

from parser_paths import norm as _norm
from parser_paths import require_python, to_int

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from entity_free_xml import DeclaredEntityError, parse_entity_free

FORMAT = "cobertura"


def _line_map(element: ElementTree.Element) -> dict[int, int]:
    out: dict[int, int] = {}
    for line in element.iter("line"):
        number = to_int(line.attrib.get("number"))
        hits = to_int(line.attrib.get("hits"))
        if number is None or hits is None:
            continue
        out[number] = max(out.get(number, 0), hits)
    return out


def _sources(root: ElementTree.Element) -> list[str]:
    out = []
    for source in root.iter("source"):
        text = (source.text or "").strip().replace("\\", "/")
        if text and text != ".":
            out.append(text.rstrip("/"))
    return out


def _scan_root() -> str:
    return os.environ.get("CODE_METRICS_SCAN_ROOT") or os.curdir


def _probe(path: str, prefix: str, reported: set[str]) -> bool:
    try:
        Path(path).stat()
    except (FileNotFoundError, NotADirectoryError):
        return False
    except (OSError, ValueError) as exc:
        key = prefix + "\0" + type(exc).__name__
        if key not in reported:
            reported.add(key)
            print(
                f"cobertura.py: source root {prefix} not probed, "
                f"its classes may be attributed to another root: {exc}",
                file=sys.stderr,
            )
        return False
    return True


def _resolve(key: str, prefixes: list[str], scan_root: str, reported: set[str]) -> str:
    if not prefixes or key.startswith("/") or ":" in key[:3]:
        return key
    if len(prefixes) > 1:
        for prefix in prefixes:
            if _probe(str(Path(scan_root) / prefix / key), prefix, reported):
                return prefix + "/" + key
    return prefixes[0] + "/" + key


def _function(method: ElementTree.Element) -> dict:
    region = _line_map(method)
    declared = to_int(method.attrib.get("hits"))
    return {
        "name": method.attrib["name"],
        "start_line": min(region) if region else None,
        "end_line": max(region) if region else None,
        "hit": declared if declared is not None else int(any(region.values())),
        "lines": region or None,
    }


def parse(path: str) -> dict[str, dict]:
    root = parse_entity_free(Path(path).read_bytes())
    prefixes = _sources(root)
    scan_root = _scan_root()
    reported: set[str] = set()
    files: dict[str, dict] = {}
    for klass in root.iter("class"):
        filename = klass.attrib.get("filename") or klass.attrib.get("name")
        if not filename:
            continue
        key = _resolve(_norm(filename), prefixes, scan_root, reported)
        section = files.setdefault(key, {"lines": {}, "functions": None})
        for number, hits in _line_map(klass).items():
            section["lines"][number] = max(section["lines"].get(number, 0), hits)
        functions = [
            _function(method)
            for method in klass.iter("method")
            if method.attrib.get("name")
        ]
        if functions:
            section["functions"] = (section["functions"] or []) + functions
    for section in files.values():
        if section["functions"]:
            section["functions"].sort(
                key=lambda f: (f["start_line"] is None, f["start_line"] or 0)
            )
    return files


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: cobertura.py <artifact>", file=sys.stderr)
        return 2
    try:
        document = parse(argv[0])
    except DeclaredEntityError as exc:
        print(
            f"cobertura.py: refused {argv[0]}: {exc}. A Cobertura report needs none: "
            "generate this file again with an official release of the coverage tool. "
            "Editing the report is not a fix",
            file=sys.stderr,
        )
        return 2
    print(json.dumps(document, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    require_python("cobertura.py")
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, ElementTree.ParseError) as exc:
        print(f"cobertura.py: {exc}", file=sys.stderr)
        sys.exit(2)
