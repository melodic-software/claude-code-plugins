#!/usr/bin/env python3
"""case_covers - read an eval case's `covers.txt` and match it against cut sections.

Shared between `validate-cases.py` and `select-cases.py`. A case directory may hold a
`covers.txt`: one entry per line, `#` lines and blank lines ignored. An entry is a path
relative to the plugin root, under `skills/<skill>/`, optionally followed by
`#<heading text>` to name one Markdown section of that file:

    skills/interview/SKILL.md#Step 2. Drive the rounds of ready questions
    skills/interview/context/replies.md

A section covers its subsections. The list narrows only cuts to a skill it names a file
of; a case with no `covers.txt` covers everything, as does any cut outside those skills.

Python 3.10+, standard library only.
"""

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
    """Return the (path, heading or None) entries of a covers.txt text, in order.

    Raises ValueError naming the first malformed line."""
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
    """The case's entries, or None when it has no covers.txt. Raises ValueError or OSError."""
    path = Path(case_dir) / COVERS_FILE
    if not path.is_file():
        return None
    return parse_covers(path.read_text(encoding="utf-8"))


def _heading_text(raw: str) -> str:
    return CLOSING_HASHES_RE.sub("", raw).strip()


def _outline(text: str) -> tuple[list[int], list[tuple[int, str]]]:
    """Per line (0-based), the index of its innermost heading in the returned heading list
    (-1 before the first heading), and that list of (level, text). Lines inside fenced code
    blocks are never headings, and a leading YAML frontmatter block sits before them all."""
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
    """Per line (0-based), the heading texts a change to that line touches: every enclosing
    section, and every subsection of the innermost one, whose own text governs them. Empty
    before the first subsection: a file's title and preamble govern all of it."""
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
    """Every heading text in a Markdown text."""
    return frozenset(name for _, name in _outline(text)[1])


def cut_groups(
    base_text: str | None, head_text: str | None, hunks: Sequence[Hunk]
) -> Groups:
    """One (innermost heading text, heading texts reached) pair per section a line
    `hunks` touch sits in (see `affected_sections`), so two sections sharing a heading
    text stay apart; WHOLE when a touched line sits in the file's title or preamble.
    `hunks` are `(old_start, old_count, new_start, new_count)`."""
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
    """Every heading text `groups` (as `cut_groups` returns them) reach, or WHOLE."""
    if groups is None:
        return WHOLE
    return frozenset(name for _, names in groups for name in names)


def covers_change(
    entries: Sequence[Entry] | None, skill: str, changes: Mapping[str, Sections]
) -> bool:
    """True when a case with `entries` (None: no covers.txt) covers the cuts `changes` make
    to `skill`: a mapping of plugin-relative path to the set of cut heading texts or WHOLE.

    A cut to a path outside `skills/<skill>/`, a whole-file cut to its SKILL.md, or a list
    naming no file of `skill`, covers."""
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
