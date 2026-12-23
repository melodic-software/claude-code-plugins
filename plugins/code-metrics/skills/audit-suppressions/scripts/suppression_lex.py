# GENERATED from lib/suppression_lex.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Multi-language string and comment lexer for suppression-scan.py."""

from __future__ import annotations

import functools
import re
from dataclasses import dataclass, field


@dataclass
class Segment:
    opener: str
    text: str
    doc: bool = False


def _empty_segments() -> list[Segment]:
    return []


@dataclass
class Line:
    code: str
    segments: list[Segment] = field(default_factory=_empty_segments)


@dataclass
class LexState:
    block: str | None = None
    string: str | None = None
    fence: str | None = None
    doc: bool = False


def _quotes(kind: str) -> tuple[str, ...]:
    if kind == "python":
        return ('"""', "'''", '"', "'")
    if kind in ("clike-js", "go"):
        return ("`", '"', "'")
    if kind == "markdown":
        return ()
    return ('"', "'")


MULTILINE_QUOTES: dict[str, tuple[str, ...]] = {
    "python": ('"""', "'''"),
    "clike-js": ("`",),
    "go": ("`",),
    "ruby": ('"', "'"),
    "powershell": ('"', "'"),
}
HASH_KINDS = ("python", "shell", "ruby", "powershell", "yaml", "hcl", "dockerfile")
SLASH_KINDS = ("clike-js", "csharp", "go", "java", "hcl")
SCALAR_STARTERS = frozenset(":-[{,")


def _opens_string(line: str, i: int, kind: str) -> bool:
    if kind not in ("yaml", "dockerfile"):
        return True
    prefix = line[:i].rstrip()
    return not prefix or prefix[-1] in SCALAR_STARTERS


def _match_quote(line: str, i: int, quotes: tuple[str, ...], kind: str) -> str | None:
    if not _opens_string(line, i, kind):
        return None
    return next((q for q in quotes if line.startswith(q, i)), None)


def _no_escape(kind: str, quote: str) -> bool:
    return (kind, quote) in (("shell", "'"), ("go", "`"), ("yaml", "'"))


def _close_string(line: str, i: int, quote: str, kind: str, out: list[str]) -> int:
    """Index just past the string's closer, or -1 when it stays open.

    The string's contents reach `out` as spaces, so the code keeps the line's
    column positions.
    """
    closer = re.compile(
        re.escape(quote) if _no_escape(kind, quote) else r"\\|" + re.escape(quote)
    )
    while True:
        found = closer.search(line, i)
        if not found:
            out.append(" " * (len(line) - i))
            return -1
        out.append(" " * (found.start() - i))
        if found.group() == "\\":
            escaped = line[found.start() : found.start() + 2]
            out.append(" " * len(escaped))
            i = found.start() + len(escaped)
            continue
        out.append(quote)
        return found.end()


@functools.cache
def _special(kind: str) -> re.Pattern[str]:
    """The characters that can start a string, a comment or an escape."""
    chars = {q[0] for q in _quotes(kind)}
    if kind in SLASH_KINDS:
        chars.add("/")
    if kind in HASH_KINDS:
        chars |= {"#", "\\"}
    if kind == "powershell":
        chars.add("<")
    return re.compile("[" + re.escape("".join(sorted(chars))) + "]")


MARKDOWN_SPECIAL = re.compile(r"`|<!--")


def _markdown_body(line: str, i: int, state: LexState, result: Line) -> Line:
    while i < len(line):
        found = MARKDOWN_SPECIAL.search(line, i)
        if not found:
            result.code += line[i:]
            break
        result.code += line[i : found.start()]
        i = found.start()
        if line[i] == "`":
            run = "`" * (len(line[i:]) - len(line[i:].lstrip("`")))
            close = line.find(run, i + len(run))
            i = len(line) if close < 0 else close + len(run)
            result.code += run
            continue
        end = line.find("-->", i + 4)
        if end < 0:
            result.segments.append(Segment("<!--", line[i + 4 :]))
            state.block = "-->"
            return result
        result.segments.append(Segment("<!--", line[i + 4 : end]))
        i = end + 3
    return result


def _markdown(line: str, state: LexState) -> Line:
    stripped = line.lstrip()
    fence = re.match(r"(`{3,}|~{3,})", stripped)
    if state.fence:
        if (
            fence
            and fence.group(1)[0] == state.fence[0]
            and len(fence.group(1)) >= len(state.fence)
        ):
            state.fence = None
        return Line("")
    if fence:
        state.fence = fence.group(1)
        return Line("")
    result = Line("")
    i = 0
    if state.block:
        end = line.find("-->")
        if end < 0:
            result.segments.append(Segment("", line))
            return result
        result.segments.append(Segment("", line[:end]))
        state.block = None
        i = end + 3
    return _markdown_body(line, i, state, result)


def _resume_state(
    line: str, kind: str, state: LexState, code: list[str], result: Line
) -> int:
    if state.string:
        end = _close_string(line, 0, state.string, kind, code)
        if end < 0:
            return -1
        state.string = None
        return end
    if state.block:
        end = line.find(state.block)
        if end < 0:
            result.segments.append(Segment("", line, state.doc))
            return -1
        result.segments.append(Segment("", line[:end], state.doc))
        pos = end + len(state.block)
        state.block = None
        state.doc = False
        return pos
    return 0


def _lex_block(
    line: str, i: int, state: LexState, result: Line, delims: tuple[str, str]
) -> int:
    opener, closer = delims
    end = line.find(closer, i + len(opener))
    doc = opener == "/*" and line.startswith("/**", i) and end != i + 2
    seg_opener = "#" if opener == "<#" else opener
    if end < 0:
        result.segments.append(Segment(seg_opener, line[i + len(opener) :], doc))
        state.block = closer
        state.doc = doc
        return len(line)
    result.segments.append(Segment(seg_opener, line[i + len(opener) : end], doc))
    return end + len(closer)


JS_LINE_SEPARATOR = re.compile("[" + chr(0x2028) + chr(0x2029) + "]")


def _lex_slash(
    line: str, i: int, kind: str, state: LexState, result: Line
) -> int | None:
    if line.startswith("//", i):
        # U+2028 and U+2029 end a `//` comment in JavaScript, but git counts no line there.
        stop = JS_LINE_SEPARATOR.search(line, i) if kind == "clike-js" else None
        end = stop.start() if stop else len(line)
        # `//nolint:x // reason` is one directive and one reason.
        doc = line.startswith("///", i) and not line.startswith("////", i)
        for part in re.split(r"(?<=\S)\s+//", line[i + 2 : end]):
            result.segments.append(Segment("//", part, doc))
        return end
    if line.startswith("/*", i):
        return _lex_block(line, i, state, result, ("/*", "*/"))
    return None


def _is_midword_hash(line: str, i: int, kind: str) -> bool:
    if kind not in ("shell", "yaml", "dockerfile") or i == 0:
        return False
    prev = line[i - 1]
    return not prev.isspace() and (kind in ("yaml", "dockerfile") or prev not in ";|&(")


def _lex_hash_or_escape(
    line: str, i: int, kind: str, code: list[str], result: Line
) -> int | None:
    ch = line[i]
    if ch == "#":
        if _is_midword_hash(line, i, kind):
            code.append(ch)
            return i + 1
        for part in line[i + 1 :].split("#"):
            result.segments.append(Segment("#", part))
        return len(line)
    if ch == "\\":
        escaped = line[i : i + 2]
        code.append(" " * len(escaped))
        return i + len(escaped)
    return None


def lex(line: str, kind: str, state: LexState) -> Line:
    if kind == "markdown":
        return _markdown(line, state)
    quotes = _quotes(kind)
    code: list[str] = []
    result = Line("")
    i = _resume_state(line, kind, state, code, result)
    if i < 0:
        result.code = "".join(code)
        return result
    special = _special(kind)
    while i < len(line):
        found = special.search(line, i)
        if not found:
            code.append(line[i:])
            break
        code.append(line[i : found.start()])
        i = found.start()
        quote = _match_quote(line, i, quotes, kind)
        if quote:
            code.append(quote)
            end = _close_string(line, i + len(quote), quote, kind, code)
            if end < 0:
                if quote in MULTILINE_QUOTES.get(kind, ()):
                    state.string = quote
                break
            i = end
            continue
        nxt = _lex_slash(line, i, kind, state, result) if kind in SLASH_KINDS else None
        if nxt is None and kind == "powershell" and line.startswith("<#", i):
            nxt = _lex_block(line, i, state, result, ("<#", "#>"))
        if nxt is None and kind in HASH_KINDS:
            nxt = _lex_hash_or_escape(line, i, kind, code, result)
        if nxt is not None:
            i = nxt
            continue
        code.append(line[i])
        i += 1
    result.code = "".join(code)
    return result
