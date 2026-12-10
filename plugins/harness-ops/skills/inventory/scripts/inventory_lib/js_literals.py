"""JavaScript lexical helpers, literal parsing, and expression evaluation types."""

from __future__ import annotations

import json
import re
from collections.abc import Mapping
from types import MappingProxyType

from inventory_lib.brace_map import (
    _ID_CHARS,
    _REGEX_KEYWORDS,
    _REGEX_PRECEDERS,
    BraceMap,
    _chunk_span,
    _scan_identifier,
    _skip_comment,
    _skip_regex,
)

_IDENT = r"[A-Za-z_$][A-Za-z0-9_$]*"
_STR = r'"((?:[^"\\]|\\.)*)"'
_QUOTES = "\"'`"
_ELLIPSIS = "\u2026"
_ID_START = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_$")
_NON_STRING_WORDS = frozenset(
    {"void", "null", "undefined", "true", "false", "typeof", "new", "await", "this"}
)
_JS_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "b": "\b", "f": "\f", "v": "\v"}
_ESCAPE_RE = re.compile(r"\\(u\{[0-9a-fA-F]+\}|u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|[\s\S])")
_MAX_HOPS = 6
_MAX_COMBINATIONS = 16
_SCAN_LOOKBACK_BYTES = 4096
_FUNC_KEYWORD_LOOKBACK = 200
_CATCH_KEYWORD_LOOKBACK = 16
_FOR_KEYWORD_LOOKBACK = 24
Scope = Mapping[str, list[str] | None]
NO_SCOPE: Scope = MappingProxyType({})
_NONSTRING = object()
_NULLISH_WORDS = ("null", "undefined", "void")
_NUMBER_RE = re.compile(
    r"[-+]?(?:0[xX][0-9a-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+"
    r"|(?:\d[\d_]*(?:\.[\d_]*)?|\.\d[\d_]*)(?:[eE][-+]?\d[\d_]*)?)n?(?![\w$])"
)
_FUNCTION_KEYWORD_RE = re.compile(r"function\s*\*?\s*[\w$]*\s*\Z")
_CATCH_KEYWORD_RE = re.compile(r"(?<![\w$.])catch\s*$")
_FOR_KEYWORD_RE = re.compile(r"(?<![\w$.])for\s*(?:await\s*)?$")
_FOR_DECL_RE = re.compile(r"\s*(?:let|const)(?![\w$])([^;]*)")
_INT_LITERAL_RE = re.compile(r"-?(?:0|[1-9]\d{0,14})")
_RADIX_PREFIX_RE = re.compile(r"[-+]?0[xXoObB]")


def _unescape(raw: str) -> str:
    try:
        return json.loads('"' + raw + '"')
    except Exception:
        return raw


def _open_paren(src: str, close: int) -> int | None:
    depth, k = 0, close
    while k >= 0 and close - k < _SCAN_LOOKBACK_BYTES:
        depth += (src[k] == ")") - (src[k] == "(")
        if depth == 0:
            return k
        k -= 1
    return None


def _close_paren_before(src: str, brace: int) -> int | None:
    j = brace - 1
    while j >= 0 and src[j] in " \t\r\n":
        j -= 1
    return j if j >= 0 and src[j] == ")" else None


def _head_open(src: str, braces: BraceMap, close: int) -> int:
    outer = braces.enclosing(close)
    lo = (
        outer[0] + 1
        if outer
        else max(_chunk_span(src, close)[0], close - _SCAN_LOOKBACK_BYTES)
    )
    k = _open_paren(_mask_strings(src[lo : close + 1]), close - lo)
    if k is None:
        raise ValueError("unmatched parameter list")
    return lo + k


def _param_names(text: str) -> Scope:
    return dict.fromkeys(re.findall(_IDENT, text))


def _params_before(src: str, braces: BraceMap, body_open: int) -> Scope:
    j = _close_paren_before(src, body_open)
    if j is None:
        return NO_SCOPE
    return _param_names(src[_head_open(src, braces, j) + 1 : j])


def _opens_function(src: str, braces: BraceMap, brace: int) -> bool:
    j = _close_paren_before(src, brace)
    if j is None:
        return False
    k = _head_open(src, braces, j)
    return bool(_FUNCTION_KEYWORD_RE.search(src, max(0, k - _FUNC_KEYWORD_LOOKBACK), k))


def _catch_params(src: str, braces: BraceMap, brace: int) -> Scope:
    j = _close_paren_before(src, brace)
    if j is None:
        return NO_SCOPE
    k = _head_open(src, braces, j)
    if not _CATCH_KEYWORD_RE.search(src[max(0, k - _CATCH_KEYWORD_LOOKBACK) : k]):
        return NO_SCOPE
    return _param_names(src[k + 1 : j])


def _for_params(src: str, braces: BraceMap, brace: int) -> Scope:
    j = _close_paren_before(src, brace)
    return NO_SCOPE if j is None else _for_head_names(src, braces, j)


def _for_head_names(src: str, braces: BraceMap, close: int) -> Scope:
    k = _head_open(src, braces, close)
    if not _FOR_KEYWORD_RE.search(src[max(0, k - _FOR_KEYWORD_LOOKBACK) : k]):
        return NO_SCOPE
    decl = _FOR_DECL_RE.match(_mask_strings(src[k + 1 : close]))
    return _param_names(decl.group(1)) if decl else NO_SCOPE


def _mask_strings(text: str) -> str:
    out: list[str] = []
    i, n = 0, len(text)
    while i < n:
        q = text[i]
        if q not in _QUOTES:
            out.append(q)
            i += 1
            continue
        j = i + 1
        out.append(" ")
        while j < n and text[j] != q:
            if text[j] == "\\":
                out.append("  ")
                j += 2
            elif q == "`" and text.startswith("${", j):
                try:
                    end = _skip_substitution(text, j + 2, n)
                except ValueError:
                    end = n
                out.append("  " + _mask_strings(text[j + 2 : end - 1]) + " ")
                j = end
            else:
                out.append(" ")
                j += 1
        out.append(" ")
        i = j + 1
    return "".join(out)[:n]


def _primitive_text(text: str, *, joined: bool) -> str | None:
    text = text.strip()
    if text in ("null", "undefined") or text.startswith("void "):
        return "" if joined else ("null" if text == "null" else "undefined")
    if text in ("true", "false"):
        return text
    if _INT_LITERAL_RE.fullmatch(text):
        return str(int(text))
    return None


def _unparen(text: str) -> str:
    text = text.strip()
    while text.startswith("(") and text.endswith(")"):
        depth = 0
        for k, ch in enumerate(text):
            depth += (ch == "(") - (ch == ")")
            if depth == 0 and k < len(text) - 1:
                return text
        text = text[1:-1].strip()
    return text


def _literal_truthy(text: str) -> bool | None:
    text = _unparen(text)
    if text.startswith("!"):
        inner = _literal_truthy(text[1:])
        return None if inner is None else not inner
    if text == "true":
        return True
    if text == "false" or text.startswith(_NULLISH_WORDS):
        return False
    number = _number_value(text)
    return None if number is None else number != 0


def _literal_nullish(text: str) -> bool | None:
    text = _unparen(text)
    if text.startswith(_NULLISH_WORDS):
        return True
    is_non_nullish = (
        text.startswith("!")
        or text in ("true", "false")
        or _number_value(text) is not None
    )
    return False if is_non_nullish else None


def _number_value(text: str) -> int | float | None:
    if not _NUMBER_RE.fullmatch(text):
        return None
    cleaned = text.replace("_", "").rstrip("n")
    try:
        return int(cleaned, 0) if _RADIX_PREFIX_RE.match(cleaned) else float(cleaned)
    except (ValueError, OverflowError):
        return None


def _js_unescape(raw: str) -> str:
    def sub(match: re.Match[str]) -> str:
        esc = match.group(1)
        if esc.startswith("u{"):
            return chr(int(esc[2:-1], 16))
        if esc[0] in "ux" and len(esc) > 1:
            return chr(int(esc[1:], 16))
        if esc == "\n":
            return ""
        return _JS_ESCAPES.get(esc, esc)

    text = _ESCAPE_RE.sub(sub, raw)
    return text.encode("utf-16", "surrogatepass").decode("utf-16", "replace")


def _read_quoted_literal(src: str, i: int, n: int) -> tuple[str, int, bool]:
    quote = src[i]
    j = i + 1
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 2
            continue
        if ch == quote:
            return _js_unescape(src[i + 1 : j]), j + 1, False
        if ch == "\n":
            break
        j += 1
    raise ValueError("unterminated string")


def _read_literal(src: str, i: int, n: int) -> tuple[str, int, bool]:
    if src[i] != "`":
        return _read_quoted_literal(src, i, n)
    parts: list[str] = []
    seg = j = i + 1
    subst = False
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 2
            continue
        if ch == "`":
            parts.append(_js_unescape(src[seg:j]))
            return "".join(parts), j + 1, subst
        if ch == "$" and src.startswith("{", j + 1):
            parts.append(_js_unescape(src[seg:j]) + _ELLIPSIS)
            subst = True
            j = _skip_substitution(src, j + 2, n)
            seg = j
            continue
        j += 1
    raise ValueError("unterminated template")


def _skip_substitution(src: str, i: int, n: int) -> int:
    depth = 1
    while i < n:
        ch = src[i]
        if ch in _QUOTES:
            i = _read_literal(src, i, n)[1]
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError("unterminated substitution")


def _skip_ws(src: str, i: int, n: int) -> int:
    while i < n and src[i] in " \t\r\n":
        i += 1
    return i


def _ident_end(src: str, i: int) -> int:
    n = len(src)
    while i < n and src[i] in _ID_CHARS:
        i += 1
    return i


def _skip_slash(
    src: str, i: int, n: int, prev_sig: str, prev_word: str
) -> tuple[int, str, str]:
    comment_end = _skip_comment(src, i, n)
    if comment_end is not None:
        return comment_end, prev_sig, prev_word
    if prev_word in _REGEX_KEYWORDS or prev_sig in _REGEX_PRECEDERS:
        return _skip_regex(src, i, n), "/", ""
    return i + 1, "/", ""


def _advance_group_token(
    src: str, braces: BraceMap, i: int, n: int, prev: tuple[str, str]
) -> tuple[int, str, str] | None:
    prev_sig, prev_word = prev
    ch = src[i]
    if ch in " \t\r\n":
        return i + 1, prev_sig, prev_word
    if ch in _QUOTES:
        return _read_literal(src, i, n)[1], ch, ""
    if ch == "/":
        return _skip_slash(src, i, n, prev_sig, prev_word)
    if ch == "{":
        close = braces.pairs.get(i)
        if close is None:
            raise ValueError("unmatched brace")
        return close + 1, "}", ""
    if ch in _ID_CHARS:
        return _scan_identifier(src, i, n, prev_sig, prev_word)
    return None


def _match_close(src: str, braces: BraceMap, i: int, n: int) -> int:
    depth = 0
    prev_sig = "("
    prev_word = ""
    while i < n:
        step = _advance_group_token(src, braces, i, n, (prev_sig, prev_word))
        if step is not None:
            i, prev_sig, prev_word = step
            continue
        ch = src[i]
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
            if depth == 0:
                return i + 1
        prev_sig, prev_word = ch, ""
        i += 1
    raise ValueError("unterminated group")


def _split_args(src: str, braces: BraceMap, i: int) -> list[int]:
    n = len(src)
    starts = [_skip_ws(src, i, n)]
    depth = 0
    prev_sig = "("
    prev_word = ""
    while i < n:
        step = _advance_group_token(src, braces, i, n, (prev_sig, prev_word))
        if step is not None:
            i, prev_sig, prev_word = step
            continue
        ch = src[i]
        if ch in "([":
            depth += 1
        elif ch in ")]":
            if depth == 0:
                return starts
            depth -= 1
        elif ch == "," and depth == 0:
            starts.append(_skip_ws(src, i + 1, n))
        prev_sig, prev_word = ch, ""
        i += 1
    raise ValueError("unterminated call")
