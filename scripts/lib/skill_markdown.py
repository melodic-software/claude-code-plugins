"""SKILL.md patterns and scans shared by the skill link and prose-rule gates."""

from __future__ import annotations

import re
from collections.abc import Iterator

TARGET_RE = re.compile(r"(?<![\w/.-])/([a-z0-9-]+):([a-z0-9-]+)")
SECTION_RE = re.compile(r"^## (.+?)[ \t]*$")
FENCE_RE = re.compile(r"^\s*(`{3,}|~{3,})")
IF_ENABLED_RE = re.compile(r"\s*\(if enabled\)")


def body_lines(text: str) -> list[tuple[int, str]]:
    """Return ``(line number, line)`` pairs for the text after any frontmatter."""
    lines = text.splitlines()
    start = 0
    if lines and lines[0].strip() == "---":
        for idx in range(1, len(lines)):
            if lines[idx].strip() == "---":
                start = idx + 1
                break
    return [(n + 1, lines[n]) for n in range(start, len(lines))]


def open_fence(line: str, fence: str) -> str:
    """Return the code fence open after ``line``, given the one open before it or ""."""
    match = FENCE_RE.match(line)
    if match is None:
        return fence
    run = match.group(1)
    if not fence:
        return run
    closes = run.startswith(fence) and not line[match.end() :].strip()
    return "" if closes else fence


def unguarded_mentions(
    line: str, own: str, plugins: set[str], declared: set[str]
) -> Iterator[str]:
    """Yield each optional-plugin mention in ``line`` that lacks "(if enabled)"."""
    for match in TARGET_RE.finditer(line):
        plugin = match.group(1)
        if plugin == own or plugin in declared or plugin not in plugins:
            continue
        end = match.end()
        if match.start() > 0 and line[match.start() - 1] == "`":
            close = line.find("`", end)
            end = close + 1 if close != -1 else end
        if not IF_ENABLED_RE.match(line, end):
            yield match.group(0)
