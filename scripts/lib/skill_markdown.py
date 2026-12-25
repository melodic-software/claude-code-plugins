from __future__ import annotations

import re
from collections.abc import Iterator

TARGET_RE = re.compile(r"(?<![\w/.-])/([a-z0-9-]+):([a-z0-9-]+)")
SECTION_RE = re.compile(r"^## (.+?)[ \t]*$")
FENCE_RE = re.compile(r"^\s*(`{3,}|~{3,})")
IF_ENABLED_RE = re.compile(r"\s*\(if enabled\)")


def body_lines(text: str) -> list[tuple[int, str]]:
    lines = text.splitlines()
    start = 0
    if lines and lines[0].strip() == "---":
        for idx in range(1, len(lines)):
            if lines[idx].strip() == "---":
                start = idx + 1
                break
    return [(n + 1, lines[n]) for n in range(start, len(lines))]


def open_fence(line: str, fence: str) -> str:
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
    for match in TARGET_RE.finditer(line):
        plugin = match.group(1)
        if plugin == own or plugin in declared or plugin not in plugins:
            continue
        end = match.end()
        if match.start() > 0 and line[match.start() - 1] == "`":
            close = line.find("`", end)
            end = end if close == -1 else close + 1
        if not IF_ENABLED_RE.match(line, end):
            yield match.group(0)
