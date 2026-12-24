#!/usr/bin/env python3
from __future__ import annotations

import re
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence

    Entry = tuple[str, str | None]
    Sections = frozenset[str] | None
    Groups = list[tuple[str, frozenset[str]]] | None
    Hunk = tuple[int, int, int, int]

MIN_PYTHON = (3, 10)

COVERS_FILE = "covers.txt"
COVER_ROOT = "skills/"
HEADING_RE = re.compile(r"^(#{1,6})[ \t]+(.+?)[ \t]*$")
FENCE_RE = re.compile(r"^[ \t]{0,3}(`{3,}|~{3,})(.*)$")
CLOSING_HASHES_RE = re.compile(r"[ \t]+#+$")
WHOLE = None

NO_SECTIONS: frozenset[str] = frozenset()


def parse_covers(text: str) -> list[Entry]:
    entries: list[Entry] = []
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        path, sep, heading = line.partition("#")
        path = path.strip()
        heading = heading.strip()
        if sep and not heading:
            raise ValueError(f"line {number}: '#' names no heading")
        if (
            not path.startswith(COVER_ROOT)
            or "\\" in path
            or ":" in path
            or ".." in path.split("/")
            or len(path.split("/")) < 3
        ):
            raise ValueError(
                f"line {number}: {path!r} is not a plugin-relative path under {COVER_ROOT}<skill>/"
            )
        entries.append((path, heading or None))
    if not entries:
        raise ValueError("no entry; delete the file to cover everything")
    return entries


def read_covers(case_dir: str) -> list[Entry] | None:
    path = Path(case_dir) / COVERS_FILE
    if not path.is_file():
        return None
    return parse_covers(path.read_text(encoding="utf-8"))


def _heading_text(raw: str) -> str:
    return CLOSING_HASHES_RE.sub("", raw).strip()


def _outline(text: str) -> tuple[list[int], list[tuple[int, str]]]:
    owners: list[int] = []
    found: list[tuple[int, str]] = []
    lines = text.splitlines()
    start = 0
    if lines and lines[0].strip() == "---":
        end = next((i for i in range(1, len(lines)) if lines[i].strip() == "---"), None)
        if end is not None:
            owners.extend(-1 for _ in range(end + 1))
            start = end + 1
    fence: str | None = None
    for line in lines[start:]:
        fence_match = FENCE_RE.match(line)
        if fence is not None:
            if (
                fence_match
                and fence_match.group(1)[0] == fence[0]
                and len(fence_match.group(1)) >= len(fence)
                and not fence_match.group(2).strip()
            ):
                fence = None
        elif fence_match and not (
            fence_match.group(1)[0] == "`" and "`" in fence_match.group(2)
        ):
            fence = fence_match.group(1)
        else:
            match = HEADING_RE.match(line)
            if match:
                found.append((len(match.group(1)), _heading_text(match.group(2))))
        owners.append(len(found) - 1)
    return owners, found


def affected_sections(text: str) -> list[frozenset[str]]:
    return _sections_per_line(*_outline(text))


def _sections_per_line(
    owners: list[int], found: list[tuple[int, str]]
) -> list[frozenset[str]]:
    by_heading: list[frozenset[str]] = []
    for index, (level, _) in enumerate(found):
        names = {found[index][1]}
        after = index + 1
        while after < len(found) and found[after][0] > level:
            names.add(found[after][1])
            after += 1
        before = level
        for prior in range(index - 1, -1, -1):
            if found[prior][0] < before:
                names.add(found[prior][1])
                before = found[prior][0]
        by_heading.append(frozenset(names))
    return [
        by_heading[owner] if owner >= 0 and found[owner][0] > 1 else NO_SECTIONS
        for owner in owners
    ]


def headings(text: str) -> frozenset[str]:
    return frozenset(name for _, name in _outline(text)[1])


def cut_groups(
    base_text: str | None, head_text: str | None, hunks: Sequence[Hunk]
) -> Groups:
    found: dict[tuple[int, int], tuple[str, set[str]]] = {}
    for text, offset in ((base_text or "", 0), (head_text or "", 2)):
        owners, outline = _outline(text)
        per_line = _sections_per_line(owners, outline)
        for hunk in hunks:
            start, count = hunk[offset], hunk[offset + 1]
            for index in range(start - 1, start - 1 + count):
                names = per_line[index] if 0 <= index < len(per_line) else NO_SECTIONS
                if not names:
                    return WHOLE
                owner = owners[index]
                found.setdefault((offset, owner), (outline[owner][1], set()))[1].update(
                    names
                )
    return [(section, frozenset(names)) for section, names in found.values()]


def merge_groups(groups: Groups) -> Sections:
    if groups is None:
        return WHOLE
    return frozenset(name for _, names in groups for name in names)


def covers_change(
    entries: Sequence[Entry] | None, skill: str, changes: Mapping[str, Sections]
) -> bool:
    prefix = f"{COVER_ROOT}{skill}/"
    hub = prefix + "SKILL.md"
    if (
        entries is None
        or not changes
        or (hub in changes and changes[hub] is None)
        or any(not path.startswith(prefix) for path in changes)
        or not any(path.startswith(prefix) for path, _ in entries)
    ):
        return True
    for path, heading in entries:
        if path not in changes:
            continue
        sections = changes[path]
        if sections is None or heading is None or heading in sections:
            return True
    return False
