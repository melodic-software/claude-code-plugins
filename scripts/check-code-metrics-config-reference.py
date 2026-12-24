#!/usr/bin/env python3
"""Bind the code-metrics config reference table to the bundled defaults file.

Exit codes: 0 clean, 1 the two surfaces disagree, 2 the gate could not run.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

MIN_PYTHON = (3, 12)

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DEFAULTS = (
    REPO_ROOT / "plugins" / "code-metrics" / "scripts" / "config-defaults.json"
)
DEFAULT_DOC = REPO_ROOT / "plugins" / "code-metrics" / "reference" / "config.md"

RESERVED_PREFIX = "_"
RESERVED_KEYS = frozenset({"thresholds"})

SECTION_HEADING = "## Keys"
NO_DEFAULT = "absent"

WILDCARD = re.compile(r"^<[A-Za-z_][A-Za-z0-9_]*>$")

CELL_SPLIT = re.compile(r"(?<!\\)\|")

CODE_SPAN = re.compile(r"^(?P<fence>`+)(?P<body>.*)(?P=fence)$", re.DOTALL)


class GateError(Exception):
    pass


class UnrepresentableError(Exception):
    pass


def leaves(node, prefix: str = ""):
    if isinstance(node, dict):
        for key, value in node.items():
            yield from leaves(value, f"{prefix}{key}.")
    else:
        yield prefix[:-1], node


def default_leaves(defaults: dict) -> dict[str, object]:
    return {
        path: leaf
        for key, value in defaults.items()
        if key not in RESERVED_KEYS and not key.startswith(RESERVED_PREFIX)
        for path, leaf in leaves(value, f"{key}.")
    }


def render_default(value) -> str:
    text = value if isinstance(value, str) else json.dumps(value)
    if "\n" in text or "\r" in text:
        raise UnrepresentableError(text)
    escaped = text.replace("|", "\\|")
    longest = max((len(run) for run in re.findall(r"`+", escaped)), default=0)
    fence = "`" * (longest + 1)
    pad = " " if escaped.startswith("`") or escaped.endswith("`") else ""
    return f"{fence}{pad}{escaped}{pad}{fence}"


def read_code_span(cell: str) -> str | None:
    match = CODE_SPAN.match(cell.strip())
    if match is None or not match.group("body"):
        return None
    body = match.group("body")
    if body.startswith(" ") and body.endswith(" ") and body.strip():
        body = body[1:-1]
    return body.replace("\\|", "|")


def split_row(line: str) -> list[str]:
    cells = CELL_SPLIT.split(line.strip())
    if cells and not cells[0].strip():
        cells = cells[1:]
    if cells and not cells[-1].strip():
        cells = cells[:-1]
    return [cell.strip() for cell in cells]


def key_table(doc_text: str) -> list[tuple[int, list[str]]]:
    lines = doc_text.splitlines()
    start = next(
        (
            index + 1
            for index, line in enumerate(lines)
            if line.strip() == SECTION_HEADING
        ),
        None,
    )
    if start is None:
        raise GateError(f"no {SECTION_HEADING!r} heading in the reference document")

    rows: list[tuple[int, list[str]]] = []
    seen_table = False
    for index in range(start, len(lines)):
        line = lines[index]
        if line.startswith("## "):
            break
        if not line.strip().startswith("|"):
            if seen_table:
                break
            continue
        seen_table = True
        cells = split_row(line)
        if cells and all(re.fullmatch(r":?-{2,}:?", cell) for cell in cells):
            continue
        rows.append((index + 1, cells))

    if not rows:
        raise GateError(f"no table under {SECTION_HEADING!r} in the reference document")
    header = rows[0][1]
    if not header or read_code_span(header[0]) is not None:
        raise GateError(
            f"the first row under {SECTION_HEADING!r} is not a header row: {header!r}"
        )
    return rows[1:]


def matches(pattern: str, path: str) -> bool:
    want = pattern.split(".")
    have = path.split(".")
    if len(want) != len(have):
        return False
    return all(WILDCARD.match(w) or w == h for w, h in zip(want, have, strict=True))


def _check_row(
    lineno: int,
    cells: list[str],
    expected: dict[str, object],
    documented: dict[str, list[str]],
    doc_name: str,
) -> str | None:
    if len(cells) < 2:
        return f"{doc_name}:{lineno}: table row has fewer than two cells"
    key = read_code_span(cells[0])
    if key is None:
        return (
            f"{doc_name}:{lineno}: the key cell {cells[0]!r} is not a code span; "
            "every documented key is written as `a.b.c`"
        )
    cell = cells[1]
    hits = [path for path in expected if matches(key, path)]
    for path in hits:
        documented[path].append(key)

    if not hits:
        if cell != NO_DEFAULT:
            return (
                f"{doc_name}:{lineno}: `{key}` is documented here but the defaults file "
                "defines no such key. Remove the row, or write its default cell as the "
                f"bare word `{NO_DEFAULT}` if the key deliberately has no bundled default."
            )
        return None
    if cell == NO_DEFAULT:
        return (
            f"{doc_name}:{lineno}: `{key}` is documented as having no default, but the "
            f"defaults file now defines it ({', '.join(sorted(hits))}). "
            "State the default instead."
        )

    distinct = {json.dumps(expected[path], sort_keys=True) for path in hits}
    if len(distinct) > 1:
        return (
            f"{doc_name}:{lineno}: `{key}` covers {', '.join(sorted(hits))}, which no "
            "longer share one default, so a single row cannot state it. Split the row."
        )
    try:
        want = render_default(expected[hits[0]])
    except UnrepresentableError:
        return (
            f"{doc_name}:{lineno}: the default for `{key}` contains a line break, which "
            "no markdown table cell can carry. Give the key a single-line default, or "
            "move the key out of this table."
        )
    if cell != want:
        return (
            f"{doc_name}:{lineno}: `{key}` documents its default as {cell} but the "
            f"defaults file says {want}."
        )
    return None


def check(defaults: dict, doc_text: str, doc_name: str) -> list[str]:
    problems: list[str] = []
    expected = default_leaves(defaults)
    rows = key_table(doc_text)

    documented: dict[str, list[str]] = {path: [] for path in expected}
    for lineno, cells in rows:
        problem = _check_row(lineno, cells, expected, documented, doc_name)
        if problem is not None:
            problems.append(problem)

    for path in sorted(expected):
        rows_for_path = documented[path]
        if not rows_for_path:
            problems.append(
                f"{doc_name}: the defaults file defines `{path}` and no row under "
                f"{SECTION_HEADING!r} documents it. Add a row for it."
            )
        elif len(rows_for_path) > 1:
            named = ", ".join(f"`{row}`" for row in rows_for_path)
            problems.append(
                f"{doc_name}: `{path}` is documented by more than one row ({named}), so "
                "which row states its default is ambiguous."
            )
    return problems


def cannot_run(path: Path, error: object) -> int:
    print(f"CANNOT RUN: {path}: {error}", file=sys.stderr)
    return 2


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--defaults", type=Path, default=DEFAULT_DEFAULTS)
    parser.add_argument("--doc", type=Path, default=DEFAULT_DOC)
    args = parser.parse_args(argv)

    try:
        defaults_text = args.defaults.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        return cannot_run(args.defaults, error)
    try:
        doc_text = args.doc.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as error:
        return cannot_run(args.doc, error)
    try:
        defaults = json.loads(defaults_text)
    except json.JSONDecodeError as error:
        return cannot_run(args.defaults, error)
    if not isinstance(defaults, dict):
        return cannot_run(args.defaults, "top level is not a JSON object")

    try:
        problems = check(defaults, doc_text, args.doc.name)
    except GateError as error:
        return cannot_run(args.doc, error)

    if problems:
        for problem in problems:
            print(f"CONFIG REFERENCE DRIFT: {problem}", file=sys.stderr)
        print(
            f"{len(problems)} disagreement(s) between {args.defaults.name} and "
            f"{args.doc.name}. The defaults file is the source of truth; the reference "
            "table follows it.",
            file=sys.stderr,
        )
        return 1

    count = len(default_leaves(defaults))
    print(f"{args.doc.name} documents all {count} key(s) in {args.defaults.name}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
