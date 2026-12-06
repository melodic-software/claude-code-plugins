"""JavaScript chunk boundaries and lexical brace-pair indexing."""

from __future__ import annotations

import bisect
import functools
from dataclasses import dataclass, field

_CHUNK_MARKER = "\n// @bun"
_ID_CHARS = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$")
_REGEX_PRECEDERS = set("(,=:[!&|?{};+-*%^~<>") | {"\n"}
_REGEX_KEYWORDS = {
    "return",
    "typeof",
    "instanceof",
    "in",
    "of",
    "new",
    "delete",
    "void",
    "case",
    "do",
    "else",
    "yield",
    "await",
}
_REGEX_FLAGS = "gimsuyvd"
_WHITESPACE_CHARS = " \t\r\n"


@functools.lru_cache(maxsize=4)
def _chunk_starts(src: str) -> tuple[int, ...]:
    """Return module start offsets split on each `// @bun` header."""
    starts, i = [0], src.find(_CHUNK_MARKER)
    while i >= 0:
        starts.append(i + 1)
        i = src.find(_CHUNK_MARKER, i + 1)
    return tuple(starts)


def _chunk_span(src: str, at: int) -> tuple[int, int]:
    """Return the `(start, end)` module span containing offset `at`."""
    starts = _chunk_starts(src)
    k = bisect.bisect_right(starts, at) - 1
    return starts[k], starts[k + 1] if k + 1 < len(starts) else len(src)


@dataclass
class BraceMap:
    """Positions of every matched {...} pair in the source."""

    pairs: dict[int, int] = field(default_factory=dict)
    opens: list[int] = field(default_factory=list)

    def enclosing(self, pos: int) -> tuple[int, int] | None:
        k = bisect.bisect_right(self.opens, pos) - 1
        while k >= 0:
            open_pos = self.opens[k]
            if self.pairs[open_pos] > pos:
                return open_pos, self.pairs[open_pos]
            k -= 1
        return None


def build_brace_map(s: str) -> BraceMap:
    """Match braces while skipping strings, templates, regex literals, comments."""
    pairs: dict[int, int] = {}
    starts = _chunk_starts(s)
    for k, lo in enumerate(starts):
        hi = starts[k + 1] if k + 1 < len(starts) else len(s)
        _brace_pairs(s, lo, hi, pairs)
    return BraceMap(pairs=pairs, opens=sorted(pairs))


def _skip_comment(s: str, i: int, n: int) -> int | None:
    if s[i] != "/" or i + 1 >= n:
        return None
    nxt = s[i + 1]
    if nxt == "/":
        end = s.find("\n", i, n)
        return n if end < 0 else end + 1
    if nxt == "*":
        end = s.find("*/", i + 2, n)
        return n if end < 0 else end + 2
    return None


def _skip_quoted_string(s: str, i: int, n: int) -> int:
    quote = s[i]
    i += 1
    while i < n:
        if s[i] == "\\":
            i += 2
            continue
        if s[i] == quote:
            return i + 1
        i += 1
    return i


def _scan_identifier(
    s: str, i: int, n: int, prev_sig: str, prev_word: str
) -> tuple[int, str, str]:
    j = i
    while j < n and s[j] in _ID_CHARS:
        j += 1
    word = s[i:j]
    of_follows_non_subject = not (
        prev_sig in ("]", "}") or (prev_word and prev_word not in _REGEX_KEYWORDS)
    )
    of_is_ident = word == "of" and of_follows_non_subject
    next_word = "" if of_is_ident else word
    return j, s[j - 1], next_word


def _advance_template(
    s: str,
    i: int,
    n: int,
    stack: list[int],
    templates: list[int],
) -> tuple[int, str, str]:
    if s[i] == "}":
        templates.pop()
    i, opened = _scan_template_text(s, i + 1, n)
    if opened:
        templates.append(len(stack))
        return i, "{", ""
    return i, "`", ""


def _record_brace(ch: str, i: int, stack: list[int], pairs: dict[int, int]) -> None:
    if ch == "{":
        stack.append(i)
    elif ch == "}" and stack:
        pairs[stack.pop()] = i


def _brace_pairs(s: str, lo: int, n: int, pairs: dict[int, int]) -> None:
    stack: list[int] = []
    templates: list[int] = []
    i = lo
    prev_sig = "\n"
    prev_word = ""

    while i < n:
        ch = s[i]
        if ch in _WHITESPACE_CHARS:
            i += 1
            continue
        comment_end = _skip_comment(s, i, n)
        if comment_end is not None:
            i = comment_end
            continue
        if ch in "\"'":
            i, prev_sig, prev_word = _skip_quoted_string(s, i, n), ch, ""
            continue
        resumes_template = ch == "}" and bool(templates) and templates[-1] == len(stack)
        if ch == "`" or resumes_template:
            i, prev_sig, prev_word = _advance_template(s, i, n, stack, templates)
            continue
        if ch == "/":
            starts_regex = prev_word in _REGEX_KEYWORDS or prev_sig in _REGEX_PRECEDERS
            i = _skip_regex(s, i, n) if starts_regex else i + 1
            prev_sig, prev_word = "/", ""
            continue
        if s.startswith("...", i):
            i, prev_sig, prev_word = i + 3, "(", ""
            continue
        if ch in _ID_CHARS:
            i, prev_sig, prev_word = _scan_identifier(s, i, n, prev_sig, prev_word)
            continue
        _record_brace(ch, i, stack, pairs)
        prev_sig, prev_word = ch, ""
        i += 1


def _scan_template_text(s: str, i: int, n: int) -> tuple[int, bool]:
    while i < n:
        if s[i] == "\\":
            i += 2
            continue
        if s[i] == "`":
            return i + 1, False
        if s[i] == "$" and i + 1 < n and s[i + 1] == "{":
            return i + 2, True
        i += 1
    return i, False


def _skip_regex(s: str, i: int, n: int) -> int:
    i += 1
    in_class = False
    while i < n:
        if s[i] == "\\":
            i += 2
            continue
        if s[i] == "[":
            in_class = True
        elif s[i] == "]":
            in_class = False
        elif s[i] == "/" and not in_class:
            i += 1
            break
        elif s[i] == "\n":
            break
        i += 1
    while i < n and s[i] in _REGEX_FLAGS:
        i += 1
    return i
