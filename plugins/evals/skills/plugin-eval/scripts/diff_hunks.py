from __future__ import annotations

from collections.abc import Sequence
from typing import TYPE_CHECKING, Any, NamedTuple

import case_text
import no_run_text

if TYPE_CHECKING:
    Span = tuple[int, int, int, int]


class CutHunkOptions(NamedTuple):
    skip_old_lines_upto: int = 0
    skip_old_ranges: Sequence[tuple[int, int]] = ()
    allow_heading_renames: bool = False
    comment_style: no_run_text.CommentStyle = None
    literal_lines: frozenset[int] | None = None


DEFAULT_OPTIONS = CutHunkOptions()


class Hunk:
    def __init__(
        self,
        span: Span,
        old_lines: list[str],
        new_lines: list[str],
        may_cut: bool,
        skipped: bool,
    ) -> None:
        self.span = span
        self.old_lines = old_lines
        self.new_lines = new_lines
        self.may_cut = may_cut
        self.skipped = skipped

    def is_cut(self) -> bool:
        if not self.may_cut:
            return False
        old = _words(self.old_lines)
        index = 0
        for line in self.new_lines:
            added: list[str] = []
            kept_here = False
            for word in line.split():
                if index < len(old) and word == old[index]:
                    index += 1
                    kept_here = True
                else:
                    added.append(word)
            if kept_here and any(no_run_text.flips_meaning(word) for word in added):
                return True
        return index != len(old)

    def is_case_edit(self, literal_lines: frozenset[int] | None) -> bool:
        start, count = self.span[:2]
        return (
            literal_lines is not None
            and literal_lines.isdisjoint(range(start, start + count))
            and case_text.is_case_or_emphasis_only(
                "\n".join(self.old_lines), "\n".join(self.new_lines)
            )
        )


def _words(lines: Sequence[str]) -> list[str]:
    return [word for line in lines for word in line.split()]


def _new_hunk(
    match: Any, old_lines: list[str], new_lines: list[str], options: CutHunkOptions
) -> Hunk:
    old_start = int(match.group(1))
    old_count = 1 if match.group(2) is None else int(match.group(2))
    new_count = 1 if match.group(4) is None else int(match.group(4))
    old_end = old_start + old_count - 1
    first = old_start + (old_count == 0)
    skipped = any(lo <= first and old_end <= hi for lo, hi in options.skip_old_ranges)
    return Hunk(
        (old_start, old_count, int(match.group(3)), new_count),
        old_lines,
        new_lines,
        old_count > 0 and old_end > options.skip_old_lines_upto and not skipped,
        skipped,
    )


def _parse_hunks(diff_text: str, options: CutHunkOptions) -> list[Hunk] | None:
    raw_hunks = no_run_text.raw_hunks(diff_text)
    if raw_hunks is None:
        return None
    hunks: list[Hunk] = []
    for header, old_lines, new_lines in raw_hunks:
        hunk = _new_hunk(header, old_lines, new_lines, options)
        if hunk.may_cut and (
            (
                options.allow_heading_renames
                and no_run_text.is_routing_heading_rename(old_lines, new_lines)
            )
            or no_run_text.hunk_is_no_run(
                old_lines, new_lines, options.comment_style, hunk.span[0]
            )
            or hunk.is_case_edit(options.literal_lines)
        ):
            hunk.may_cut = False
            hunk.skipped = True
        hunks.append(hunk)
    return hunks


def cut_hunks(
    diff_text: str, options: CutHunkOptions = DEFAULT_OPTIONS
) -> list[Span] | None:
    hunks = _parse_hunks(diff_text, options)
    return None if hunks is None else [hunk.span for hunk in hunks if hunk.is_cut()]


def adds_words(diff_text: str, options: CutHunkOptions = DEFAULT_OPTIONS) -> bool:
    return any(
        hunk.span[0] + (hunk.span[1] == 0) > options.skip_old_lines_upto
        and not hunk.skipped
        and len(_words(hunk.new_lines)) > len(_words(hunk.old_lines))
        and not hunk.is_cut()
        for hunk in _parse_hunks(diff_text, options) or ()
    )


def has_cut_hunks(diff_text: str, options: CutHunkOptions = DEFAULT_OPTIONS) -> bool:
    cuts = cut_hunks(diff_text, options)
    return cuts is None or bool(cuts)
