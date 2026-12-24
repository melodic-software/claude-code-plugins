from __future__ import annotations

import re
from collections.abc import Callable, Iterable
from typing import NamedTuple

REGION = re.compile(r"^\s*(?:#|//|--|/\*)\s*#?(end)?region\b")


class Regions(NamedTuple):
    markers: dict[int, bool]
    end_of: dict[int, int]
    paired: set[int]


class Base(NamedTuple):
    regions: Regions
    line_of: dict[int, int]


class _Level:
    def __init__(self) -> None:
        self.unclosed: list[int] = []
        self.unopened: list[int] = []
        self.end_of: dict[int, int] = {}

    def add(self, line: int, is_end: bool) -> None:
        if not is_end:
            self.unclosed.append(line)
        elif self.unclosed:
            self.end_of[self.unclosed.pop()] = line
        else:
            self.unopened.append(line)

    def paired(self, is_suspect: Callable[[int], bool]) -> set[int]:
        first_unclosed = min(filter(is_suspect, self.unclosed), default=None)
        last_unopened = max(filter(is_suspect, self.unopened), default=None)
        starts = {
            n for n in self.end_of if first_unclosed is None or n < first_unclosed
        }
        ends = {
            n
            for n in self.end_of.values()
            if last_unopened is None or n > last_unopened
        }
        return starts | ends


def _pairs_left_in_place(markers: dict[int, bool], base: Base) -> dict[int, int]:
    now_at = {old: new for new, old in base.line_of.items() if new in markers}
    return {
        now_at[start]: now_at[end]
        for start, end in base.regions.end_of.items()
        if start in now_at and end in now_at
    }


def pair(comments: Iterable[str], base: Base | None = None) -> Regions:
    """The region markers among <comments>, one text per line, matched by nesting. A pair that
    <base> already had stays a pair. Beside a marker the change leaves without a partner, every
    marker that could trade places with it counts as unpaired too."""
    found = ((n, REGION.match(text)) for n, text in enumerate(comments) if text)
    markers = {n: bool(match.group(1)) for n, match in found if match}
    end_of = _pairs_left_in_place(markers, base) if base else {}
    held_ends = set(end_of.values())
    paired = held_ends.union(end_of)

    def is_suspect(n: int) -> bool:
        if base is None or n not in base.line_of:
            return True
        old = base.line_of[n]
        return old in base.regions.end_of or old in base.regions.end_of.values()

    levels = [_Level()]
    finished: list[_Level] = []
    for n, is_end in markers.items():
        if n in held_ends:
            finished.append(levels.pop())
        elif n in end_of:
            levels.append(_Level())
        else:
            levels[-1].add(n, is_end)
    for level in finished + levels:
        paired |= level.paired(is_suspect)
        end_of |= level.end_of
    return Regions(markers, end_of, paired)
