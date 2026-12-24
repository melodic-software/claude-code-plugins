from __future__ import annotations

import re

LITERAL_TEXT_RE = re.compile(
    r"(?P<ticks>`+).+?(?P=ticks)|\"[^\"]*\"|\u201c[^\u201d]*\u201d"
    r"|\]\([^)]*\)|<[^<>]*>|\$\{?\w+\}?",
    re.DOTALL,
)
LITERAL_MARK = "\ue000"
UNPAIRED_RE = re.compile(r"[\"`\u201c\u201d]")
EMPHASIS_RE = re.compile(
    r"(?<![\w*/.:-])(?P<mark>\*{1,3})(?=[^\s*_./])(?P<text>.+?)(?<=[^\s*_/])(?P=mark)(?![\w*/]|[.:-]\w)",
    re.DOTALL,
)
PLAIN_WORD_RE = re.compile(
    r"[(\[{*'\u2018]*(?P<core>[^\W\d_]+(?:['\u2019-][^\W\d_]+)*)[)\]}*'\u2019.,;:!?\u2026]*"
)
WORD_PART_RE = re.compile(r"['\u2019-]")
FENCE_LINE_RE = re.compile(r"^[ \t>]*(?:[-*+][ \t]+|\d+[.)][ \t]+)*(`{3,}|~{3,})(.*)$")


def _plain_word(token: str) -> bool:
    match = PLAIN_WORD_RE.fullmatch(token)
    return match is not None and all(
        part in (part.lower(), part.upper(), part.capitalize())
        for part in WORD_PART_RE.split(match.group("core"))
    )


def _case_free_words(text: str) -> tuple[list[str], list[str]]:
    literals = [match.group(0) for match in LITERAL_TEXT_RE.finditer(text)]
    prose = LITERAL_TEXT_RE.sub(LITERAL_MARK, text)
    unmarked = ""
    while unmarked != prose:
        unmarked, prose = prose, EMPHASIS_RE.sub(r"\g<text>", prose)
    words = [word.lower() if _plain_word(word) else word for word in prose.split()]
    return words, literals


def is_case_or_emphasis_only(old: str, new: str) -> bool:
    return old != new and _case_free_words(old) == _case_free_words(new)


def _wrapped_literal_lines(first: int, lines: list[str]) -> set[int]:
    text = "\n".join(lines)
    if UNPAIRED_RE.search(LITERAL_TEXT_RE.sub("", text)):
        return set(range(first, first + len(lines)))
    found: set[int] = set()
    for match in LITERAL_TEXT_RE.finditer(text):
        if "\n" in match.group(0):
            start = first + text.count("\n", 0, match.start())
            found.update(range(start, start + match.group(0).count("\n") + 1))
    return found


def literal_line_numbers(text: str) -> frozenset[int]:
    lines = text.splitlines()
    found = set(_fenced_line_numbers(text))
    first = 1
    paragraph: list[str] = []
    for number, line in enumerate([*lines, ""], 1):
        if line.strip() and number not in found:
            if not paragraph:
                first = number
            paragraph.append(line)
        elif paragraph:
            found |= _wrapped_literal_lines(first, paragraph)
            paragraph = []
    return frozenset(found)


def _fenced_line_numbers(text: str) -> frozenset[int]:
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
