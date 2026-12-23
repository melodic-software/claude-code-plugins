"""Text checks for letter-case and emphasis edits, which run no eval case. LITERAL_TEXT_RE matches
text whose exact form a reader can copy or run: code spans, double-quoted text, link targets,
angle-bracket placeholders and `$` references. Shared by `diff_hunks.py` and `select_mapping.py`.
Python 3.8+, standard library only.
"""

from __future__ import annotations

import re

LITERAL_TEXT_RE = re.compile(
    r"(?P<ticks>`+).+?(?P=ticks)|\"[^\"]*\"|\]\([^)]*\)|<[^<>]*>|\$\{?\w+\}?", re.DOTALL
)
LITERAL_MARK = "\ue000"
EMPHASIS_RE = re.compile(
    r"(?<![\w*/])(?P<mark>\*{1,3}|_{1,3})(?=[^\s*_./])(?P<text>.+?)(?<=[^\s*_/])(?P=mark)(?![\w*/])",
    re.DOTALL,
)
PLAIN_WORD_RE = re.compile(r"[^\w]*[^\W\d_]+(?:['\u2019-][^\W\d_]+)*[^\w]*")
FENCE_LINE_RE = re.compile(r"^[ \t>]*(?:[-*+][ \t]+|\d+[.)][ \t]+)*(`{3,}|~{3,})(.*)$")


def _case_free_words(text: str) -> tuple[list[str], list[str]]:
    """The words of `text` with emphasis marks dropped and plain words lowercased, then its
    literals (LITERAL_TEXT_RE) and every token that is not a plain word byte for byte."""
    literals = [match.group(0) for match in LITERAL_TEXT_RE.finditer(text)]
    prose = LITERAL_TEXT_RE.sub(LITERAL_MARK, text)
    unmarked = ""
    while unmarked != prose:
        unmarked, prose = prose, EMPHASIS_RE.sub(r"\g<text>", prose)
    words = [
        word.lower() if PLAIN_WORD_RE.fullmatch(word) else word
        for word in prose.split()
    ]
    return words, literals


def is_case_or_emphasis_only(old: str, new: str) -> bool:
    """True when the texts differ only in the letter case of plain words, in `*` or `_` emphasis
    marks, or in wrapping. A code span, quoted text, link target, placeholder, path or
    identifier must stay byte for byte."""
    return old != new and _case_free_words(old) == _case_free_words(new)


def fenced_line_numbers(text: str) -> frozenset[int]:
    """1-based numbers of the lines in a fenced code block, its fence lines included."""
    found: set[int] = set()
    fence: str | None = None
    for number, line in enumerate(text.splitlines(), 1):
        match = FENCE_LINE_RE.match(line)
        if fence is None:
            if match:
                fence = match.group(1)
                found.add(number)
            continue
        found.add(number)
        if match and match.group(1).startswith(fence) and not match.group(2).strip():
            fence = None
    return frozenset(found)
