"""Reads `git diff -U0` text into hunks and tells a cut from an edit that keeps every old word.
Shared by `select_mapping.py`. Python 3.8+, standard library only.
"""

from __future__ import annotations

import sys
from collections.abc import Sequence
from importlib import util
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple

HERE = Path(__file__).resolve().parent


def _load_module(name: str, path: Path) -> Any:
    if name in sys.modules:
        return sys.modules[name]
    spec = util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load {path}")
    module = util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


no_run_text = _load_module("evals_no_run_text", HERE / "no_run_text.py")
case_text = _load_module("evals_case_text", HERE / "case_text.py")

if TYPE_CHECKING:
    Span = tuple[int, int, int, int]


class CutHunkOptions(NamedTuple):
    skip_old_lines_upto: int = 0
    skip_old_ranges: Sequence[tuple[int, int]] = ()
    allow_heading_renames: bool = False
    pairs: Sequence[tuple[str, str]] = ()
    comment_style: str | None = None
    literal_lines: frozenset[int] | None = None


DEFAULT_OPTIONS = CutHunkOptions()


class Hunk:
    """One `-U0` hunk. `may_cut` is false when no line it changes counts; `skipped` is true when it
    lies in a skipped range or only makes an edit no rule runs a case for."""

    def __init__(self, span: Span, may_cut: bool, skipped: bool) -> None:
        self.span = span
        self.may_cut = may_cut
        self.skipped = skipped
        self.old_lines: list[str] = []
        self.new_lines: list[str] = []

    def is_cut(self) -> bool:
        """Old words must survive in order; a flip word inserted into a line that keeps old words
        is a cut, while a wholly new line stays additive."""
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
        """Only letter case, emphasis marks or wrapping changes, on no line in `literal_lines` (a
        Markdown file's frontmatter, fenced code and wrapped literals); None allows none."""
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


def _new_hunk(match: Any, options: CutHunkOptions) -> Hunk:
    """`git diff -U0` places an insertion after `old_start`, so a range it opens starts one below."""
    old_start = int(match.group(1))
    old_count = 1 if match.group(2) is None else int(match.group(2))
    new_count = 1 if match.group(4) is None else int(match.group(4))
    old_end = old_start + old_count - 1
    first = old_start + (old_count == 0)
    skipped = any(lo <= first and old_end <= hi for lo, hi in options.skip_old_ranges)
    return Hunk(
        (old_start, old_count, int(match.group(3)), new_count),
        old_count > 0 and old_end > options.skip_old_lines_upto and not skipped,
        skipped,
    )


def _parse_hunks(diff_text: str, options: CutHunkOptions) -> list[Hunk] | None:
    """Each `-U0` hunk, or None for a binary diff."""
    hunks: list[Hunk] = []
    for line in diff_text.splitlines():
        if line.startswith("Binary files "):
            return None
        match = no_run_text.HUNK_HEADER_RE.match(line)
        if match:
            hunks.append(_new_hunk(match, options))
        elif hunks and line.startswith("-") and not line.startswith("---"):
            hunks[-1].old_lines.append(line[1:])
        elif hunks and line.startswith("+") and not line.startswith("+++"):
            hunks[-1].new_lines.append(line[1:])
    for hunk in hunks:
        if hunk.may_cut and (
            (
                options.allow_heading_renames
                and no_run_text._is_routing_heading_rename(
                    hunk.old_lines, hunk.new_lines
                )
            )
            or no_run_text._hunk_is_no_run(
                hunk.old_lines,
                hunk.new_lines,
                options.pairs,
                options.comment_style,
                hunk.span[0],
            )
            or hunk.is_case_edit(options.literal_lines)
        ):
            hunk.may_cut = False
            hunk.skipped = True
    return hunks


def cut_hunks(
    diff_text: str, options: CutHunkOptions = DEFAULT_OPTIONS
) -> list[Span] | None:
    """`(old_start, old_count, new_start, new_count)` of each cut hunk, or None for a binary diff.

    A hunk that edits an existing line is a cut unless every old word survives, in order, in
    its new lines and no inserted word flips their meaning: a re-wrap or a pure insertion. A hunk
    whose old lines all sit inside one of `options.skip_old_ranges` (inclusive line pairs) is not a
    cut, nor one that only swaps glossary-decided terms (`options.pairs`), only changes letter
    case or emphasis outside `options.literal_lines`, or only deletes whole comment lines
    (`options.comment_style`), nor, with `options.allow_heading_renames`, one that only renames
    routing headings."""
    hunks = _parse_hunks(diff_text, options)
    return None if hunks is None else [hunk.span for hunk in hunks if hunk.is_cut()]


def adds_words(diff_text: str, options: CutHunkOptions = DEFAULT_OPTIONS) -> bool:
    """True when a hunk past the skipped prefix, outside the skipped ranges and not a cut puts
    new words in the file."""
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
