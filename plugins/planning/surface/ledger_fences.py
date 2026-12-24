"""Fenced code blocks in an interview ledger, read as scripts/check-open-questions.sh reads them."""

from __future__ import annotations

import re
from collections.abc import Iterator

FENCE_RUN = re.compile(r"^\s*(`{3,}|~{3,})(.*)$")


def fence_after(fence: tuple[str, int] | None, line: str) -> tuple[str, int] | None:
    """The fence open after `line`, as (character, length), or None. One closes as the register
    gate closes it: on a run of its own character at least as long, with nothing after it."""
    run = FENCE_RUN.match(line)
    if not run:
        return fence
    mark, rest = run.groups()
    if fence is None:
        return mark[0], len(mark)
    closes = mark[0] == fence[0] and len(mark) >= fence[1] and not rest.strip()
    return None if closes else fence


def unfenced(lines: list[str]) -> Iterator[tuple[int, str]]:
    """(index, line) of each line outside fenced blocks, the fence lines left out."""
    fence = None
    for i, line in enumerate(lines):
        was, fence = fence, fence_after(fence, line)
        if was is None and fence is None:
            yield i, line
