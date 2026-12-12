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

Python 3.8+, standard library only.
"""

import os
import re
from typing import FrozenSet, List, Mapping, Optional, Sequence, Set, Tuple

MIN_PYTHON = (3, 8)

COVERS_FILE = "covers.txt"
COVER_ROOT = "skills/"
HEADING_RE = re.compile(r"^(#{1,6})[ \t]+(.+?)[ \t]*$")
FENCE_RE = re.compile(r"^[ \t]{0,3}(```|~~~)")
CLOSING_HASHES_RE = re.compile(r"[ \t]+#+$")
WHOLE = None

Entry = Tuple[str, Optional[str]]
Sections = Optional[FrozenSet[str]]
Hunk = Tuple[int, int, int, int]
EMPTY: Tuple[str, ...] = ()


def parse_covers(text: str) -> List[Entry]:
    """Return the (path, heading or None) entries of a covers.txt text, in order.

    Raises ValueError naming the first malformed line."""
    entries: List[Entry] = []
    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        path, sep, heading = line.partition("#")
        path = path.strip()
        heading = heading.strip()
        if sep and not heading:
            raise ValueError("line %d: '#' names no heading" % number)
        if (
            not path
            or path.startswith("/")
            or "\\" in path
            or ".." in path.split("/")
            or not path.startswith(COVER_ROOT)
            or len(path.split("/")) < 3
        ):
            raise ValueError(
                "line %d: %r is not a plugin-relative path under %s<skill>/"
                % (number, path, COVER_ROOT)
            )
        entries.append((path, heading or None))
    if not entries:
        raise ValueError("no entry; delete the file to cover everything")
    return entries


def read_covers(case_dir: str) -> Optional[List[Entry]]:
    """The case's entries, or None when it has no covers.txt. Raises ValueError or OSError."""
    path = os.path.join(case_dir, COVERS_FILE)
    if not os.path.isfile(path):
        return None
    with open(path, "r", encoding="utf-8") as handle:
        return parse_covers(handle.read())


def _heading_text(raw: str) -> str:
    return CLOSING_HASHES_RE.sub("", raw).strip()


def section_chains(text: str) -> List[Tuple[str, ...]]:
    """Per line (0-based), the tuple of enclosing heading texts, outermost first.

    A heading line belongs to its own section. Lines inside fenced code blocks are never
    headings, and a leading YAML frontmatter block sits before every heading."""
    chains: List[Tuple[str, ...]] = []
    stack: List[Tuple[int, str]] = []
    fence: Optional[str] = None
    lines = text.splitlines()
    start = 0
    if lines and lines[0].strip() == "---":
        end = next((i for i in range(1, len(lines)) if lines[i].strip() == "---"), None)
        if end is not None:
            chains.extend(EMPTY for _ in range(end + 1))
            start = end + 1
    for line in lines[start:]:
        fence_match = FENCE_RE.match(line)
        if fence is not None:
            if fence_match and fence_match.group(1) == fence:
                fence = None
        elif fence_match:
            fence = fence_match.group(1)
        else:
            match = HEADING_RE.match(line)
            if match:
                level = len(match.group(1))
                stack = [item for item in stack if item[0] < level]
                stack.append((level, _heading_text(match.group(2))))
        chains.append(tuple(name for _, name in stack))
    return chains


def headings(text: str) -> FrozenSet[str]:
    """Every heading text in a Markdown text."""
    return frozenset(name for chain in section_chains(text) for name in chain)


def cut_sections(
    base_text: Optional[str], head_text: Optional[str], hunks: Sequence[Hunk]
) -> Sections:
    """The heading texts enclosing every line `hunks` touch, or WHOLE when a touched line sits
    before the first heading. `hunks` are `(old_start, old_count, new_start, new_count)`."""
    sides = (
        (section_chains(base_text or ""), 0),
        (section_chains(head_text or ""), 2),
    )
    found: Set[str] = set()
    for hunk in hunks:
        for chains, offset in sides:
            start, count = hunk[offset], hunk[offset + 1]
            for index in range(start - 1, start - 1 + count):
                chain = chains[index] if 0 <= index < len(chains) else EMPTY
                if not chain:
                    return WHOLE
                found.update(chain)
    return frozenset(found)


def covers_change(
    entries: Optional[Sequence[Entry]], skill: str, changes: Mapping[str, Sections]
) -> bool:
    """True when a case with `entries` (None: no covers.txt) covers the cuts `changes` make
    to `skill`: a mapping of plugin-relative path to the set of cut heading texts or WHOLE.

    A cut to a path outside `skills/<skill>/`, or a list naming no file of `skill`, covers."""
    prefix = "%s%s/" % (COVER_ROOT, skill)
    if (
        entries is None
        or not changes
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
