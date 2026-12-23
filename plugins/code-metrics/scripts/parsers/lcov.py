#!/usr/bin/env python3
"""Parse an lcov `.info` tracefile into the plugin's coverage-parser shape.

    parse(path) -> {file: {"lines": {line: hits}, "functions": [...] | None}}

Command line: `python3 lcov.py <artifact>` prints that mapping as JSON.

Records read (geninfo(1), verified 2026-09-05):

  SF:<path>                 section header; the path may be absolute
  DA:<line>,<count>[,<md5>] line data; the third checksum field is optional
  FN:<start>[,<end>],<name> function record, lcov 1.x (an end line only in
                            some producers)
  FNDA:<count>,<name>       function execution count, lcov 1.x
  FNL:<index>,<start>[,<end>]   function leader, lcov 2.2 and later
  FNA:<index>,<count>,<name>    function alias, lcov 2.2 and later
  end_of_record             section terminator

Recheck when a geninfo release adds or renames a tracefile record this list
reads.

Every other record is skipped, so an MC/DC tracefile parses without special
handling and a `BRDA` whose `taken` field is the literal `-` is never coerced
to a count. The skipped set: TN, VER, FNF, FNH, BRDA, BRF, BRH, LF, LH, and
the three MC/DC records (MCDC/MCF/MCH).

Why both function forms: LCOV 2.2 replaced the `FN`/`FNDA` name pairing with
the index-based `FNL`/`FNA` pair, so a parser written against the older shape
reports zero function coverage on a modern tracefile. Both are read here and
merged on the name together with the start line, because one file can declare
the same name at two lines; `FNL` is where a function end line can come from at
all. A `FNDA` record carries only a name, so where a name is declared more than
once the nth count belongs to the nth `FN` declaration of it.

The `.info` format has no comment syntax, so the fixtures under
`../fixtures/coverage/lcov-1x.info`, `lcov-2.2.info` and `lcov-absolute-sf.info`
cannot carry a label: they are hand-written to this record set and are
unverified against a live run. `../../reference/collectors/audit-coverage.md`
carries that stamp.

Paths are returned as the tracefile spells them, with backslashes folded to
forward slashes and a leading `./` removed; the join normalizes the rest,
because only the caller knows the repository root and the configured prefixes.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

from parser_paths import norm as _norm
from parser_paths import require_python
from parser_paths import to_int as _int

FORMAT = "lcov"


def _declare(key: tuple, order: list[tuple], declared: dict[str, list[tuple]]) -> None:
    if key not in declared.get(key[0], ()):
        order.append(key)
        declared.setdefault(key[0], []).append(key)


def _finish(
    section: dict[str, Any],
    starts: dict[tuple, int | None],
    ends: dict[tuple, int | None],
    hits: dict[tuple, int],
    order: list[tuple],
) -> None:
    if not order:
        return
    existing = {(f["name"], f["start_line"]): f for f in section["functions"] or []}
    for key in order:
        function = {
            "name": key[0],
            "start_line": starts.get(key, key[1]),
            "end_line": ends.get(key),
            "hit": hits.get(key),
            "lines": None,
        }
        fold_key = (function["name"], function["start_line"])
        previous = existing.get(fold_key)
        if previous is None:
            existing[fold_key] = function
            continue
        if previous["end_line"] is None:
            previous["end_line"] = function["end_line"]
        counts = [h for h in (previous["hit"], function["hit"]) if h is not None]
        previous["hit"] = max(counts, default=None)
    section["functions"] = sorted(
        existing.values(), key=lambda f: (f["start_line"] is None, f["start_line"] or 0)
    )


class _SectionState:
    def __init__(self, section: dict[str, Any]) -> None:
        self.section = section
        self.starts: dict[tuple[Any, ...], int | None] = {}
        self.ends: dict[tuple[Any, ...], int | None] = {}
        self.hits: dict[tuple[Any, ...], int] = {}
        self.order: list[tuple[Any, ...]] = []
        self.leaders: dict[str, list[int | None]] = {}
        self.declared: dict[str, list[tuple[Any, ...]]] = {}
        self.counted: dict[str, int] = {}

    def finish(self) -> None:
        _finish(self.section, self.starts, self.ends, self.hits, self.order)


def _apply_da(section: dict[str, Any], rest: str) -> None:
    fields = rest.split(",")
    if len(fields) < 2:
        return
    number, count = _int(fields[0]), _int(fields[1])
    if number is not None and count is not None:
        previous = section["lines"].get(number, 0)
        section["lines"][number] = max(previous, count)


def _apply_fn(state: _SectionState, rest: str) -> None:
    fields = rest.split(",")
    if len(fields) < 2:
        return
    start = _int(fields[0])
    end = _int(fields[1]) if len(fields) >= 3 else None
    name = ",".join(fields[1 if end is None else 2 :]).strip()
    if not name:
        return
    key = (name, start)
    _declare(key, state.order, state.declared)
    state.starts[key] = start
    state.ends[key] = end


def _apply_fnda(state: _SectionState, rest: str) -> None:
    count, _, name = rest.partition(",")
    name = name.strip()
    value = _int(count)
    if not name or value is None:
        return
    seen = state.declared.get(name)
    if seen:
        index = min(state.counted.get(name, 0), len(seen) - 1)
        state.counted[name] = state.counted.get(name, 0) + 1
        key = seen[index]
    else:
        key = (name, None)
        _declare(key, state.order, state.declared)
    state.hits[key] = max(state.hits.get(key, 0), value)


def _apply_fnl(state: _SectionState, rest: str) -> None:
    fields = rest.split(",")
    if len(fields) < 2:
        return
    index = fields[0].strip()
    state.leaders[index] = [
        _int(fields[1]),
        _int(fields[2]) if len(fields) >= 3 else None,
    ]


def _apply_fna(state: _SectionState, rest: str) -> None:
    fields = rest.split(",", 2)
    if len(fields) < 3:
        return
    index, count, name = fields[0].strip(), _int(fields[1]), fields[2].strip()
    if not name:
        return
    leader = state.leaders.get(index)
    key = (name, leader[0] if leader else None)
    _declare(key, state.order, state.declared)
    if count is not None:
        state.hits[key] = max(state.hits.get(key, 0), count)
    if leader:
        state.starts[key] = leader[0]
        state.ends[key] = leader[1]


def _apply_record(state: _SectionState, record: str, rest: str) -> None:
    if record == "DA":
        _apply_da(state.section, rest)
    elif record == "FN":
        _apply_fn(state, rest)
    elif record == "FNDA":
        _apply_fnda(state, rest)
    elif record == "FNL":
        _apply_fnl(state, rest)
    elif record == "FNA":
        _apply_fna(state, rest)


def parse(path: str) -> dict[str, dict]:
    """Read `path` and return the per-file coverage mapping."""
    files: dict[str, dict] = {}
    state: _SectionState | None = None
    with Path(path).open(encoding="utf-8", errors="replace") as handle:
        for raw in handle:
            line = raw.strip()
            if not line:
                continue
            if line == "end_of_record":
                if state is not None:
                    state.finish()
                state = None
                continue
            record, _, rest = line.partition(":")
            if record == "SF":
                if state is not None:
                    state.finish()
                section = files.setdefault(
                    _norm(rest), {"lines": {}, "functions": None}
                )
                state = _SectionState(section)
                continue
            if state is not None:
                _apply_record(state, record, rest)
    if state is not None:
        state.finish()
    return files


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        print("usage: lcov.py <artifact>", file=sys.stderr)
        return 2
    print(json.dumps(parse(argv[0]), indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    require_python("lcov.py")
    try:
        sys.exit(main(sys.argv[1:]))
    except OSError as exc:
        print(f"lcov.py: {exc}", file=sys.stderr)
        sys.exit(2)
