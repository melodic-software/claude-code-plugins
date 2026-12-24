from __future__ import annotations

import re
from collections.abc import Iterable, Iterator
from re import Match, Pattern
from typing import Any, AnyStr

INDENT_ANY = "any"
INDENT_SPACES_TABS = "spaces-tabs"
INDENT_COMMONMARK = "commonmark"

_FENCE_INDENT = {
    INDENT_ANY: r"\s*",
    INDENT_SPACES_TABS: r"[ \t]*",
    INDENT_COMMONMARK: r" {0,3}",
}

TRAIL_BLANK = "blank"
TRAIL_CLOSING = "closing"
TRAIL_WHITESPACE = "whitespace"

_ATX_TRAIL = {
    TRAIL_BLANK: r"[ \t]*",
    TRAIL_CLOSING: r"[ \t]*#*[ \t]*",
    TRAIL_WHITESPACE: r"\s*",
}


def _compile(pattern: str, binary: bool, flags: int = 0) -> Pattern:
    return re.compile(pattern.encode("ascii") if binary else pattern, flags)


def atx_heading(
    *,
    level: int | None = None,
    max_indent: int = 3,
    title_required: bool = False,
    trail: str = TRAIL_BLANK,
    binary: bool = False,
) -> Pattern:
    hashes = "#{1,6}" if level is None else "#" * level
    indent = f" {{0,{max_indent}}}" if max_indent else ""
    text = r"[ \t]+(.+?)" if title_required else r"(?:[ \t]+(.*?))?"
    return _compile(f"^{indent}({hashes})(?!#){text}{_ATX_TRAIL[trail]}$", binary)


def closing_sequence(*, binary: bool = False) -> Pattern:
    return _compile(r"[ \t]+#+[ \t]*$", binary)


def setext_underline(*, binary: bool = False) -> Pattern:
    return _compile(r"^ {0,3}(=+|-+)[ \t]*$", binary)


def html_heading(
    *, line_start: bool = False, require_id: bool = False, binary: bool = False
) -> Pattern:
    attrs = r"\s[^>]*(?<![\w-])id\s*=[^>]*" if require_id else r"(?:\s[^>]*)?"
    pattern = f"<h([1-6]){attrs}>"
    if line_start:
        pattern = rf"^\s*{pattern}(.*)$"
    return _compile(pattern, binary, re.IGNORECASE)


def fence(
    *, chars: str = "`~", indent: str = INDENT_ANY, binary: bool = False
) -> Pattern[Any]:
    runs = "|".join(f"{re.escape(c)}{{3,}}" for c in chars)
    return _compile(f"^{_FENCE_INDENT[indent]}({runs})(.*)$", binary)


def closes_fence(
    match: Match[AnyStr] | None,
    opener: AnyStr,
    *,
    blank: str | bytes | None = None,
) -> bool:
    if match is None:
        return False
    run = match.group(1)
    return (
        run[:1] == opener[:1]
        and len(run) >= len(opener)
        and not match.group(2).strip(blank)
    )


def outside_fences(
    lines: Iterable[AnyStr],
    fence_pattern: Pattern[AnyStr],
    *,
    blank: str | bytes | None = None,
    unclosed: str | None = None,
) -> Iterator[tuple[int, AnyStr]]:
    opener = None
    for index, line in enumerate(lines):
        match = fence_pattern.match(line)
        if opener is not None:
            if closes_fence(match, opener, blank=blank):
                opener = None
        elif match:
            opener = match.group(1)
        else:
            yield index, line
    if opener is not None and unclosed is not None:
        raise ValueError(unclosed)
