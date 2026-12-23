"""Language-aware comment span extraction for comment-residue detection.

Reuses comment-census.py's _ShellComments for shell scripts and, when Pygments
is installed, its lexer_for/tokens for JS/TS regex-literal confirmation and
unmapped extensions, with a per-language regex lexer table that works when
Pygments is unavailable.
"""

from __future__ import annotations

import bisect
import importlib.util
import re
from functools import lru_cache
from pathlib import Path
from typing import NamedTuple

SCRIPTS_DIR = Path(__file__).resolve().parents[4] / "scripts"
CENSUS_PATH = SCRIPTS_DIR / "comment-census.py"

_EXT_KIND: dict[str, str] = {
    ".sh": "shell",
    ".bash": "shell",
    ".py": "python",
    ".pyi": "python",
    ".js": "js_ts",
    ".jsx": "js_ts",
    ".mjs": "js_ts",
    ".cjs": "js_ts",
    ".ts": "js_ts",
    ".tsx": "js_ts",
    ".mts": "js_ts",
    ".cts": "js_ts",
    ".rs": "rust",
    ".cs": "csharp",
    ".go": "c_family",
    ".java": "c_family",
    ".c": "c_family",
    ".h": "c_family",
    ".cpp": "c_family",
    ".hpp": "c_family",
    ".cc": "c_family",
    ".kt": "c_family",
    ".scss": "c_family",
    ".jsonc": "c_family",
    ".css": "css",
    ".sql": "sql",
    ".lua": "lua",
    ".html": "html",
    ".htm": "html",
    ".xml": "html",
    ".ps1": "powershell",
    ".psm1": "powershell",
    ".psd1": "powershell",
    ".yaml": "yaml",
    ".yml": "yaml",
    ".toml": "toml",
    ".rb": "ruby",
    ".awk": "awk",
    ".editorconfig": "editorconfig",
}

_C_BASE = r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
_BACKTICK_LITERAL = r"`(?:\\.|[^`\\])*`"
_C_RE = re.compile(f"{_C_BASE}|{_BACKTICK_LITERAL}")
_JS_REGEX_LITERAL = (
    r"[(,=:\[!&|?;]\s*/(?![/*])(?:\\.|\[(?:\\.|[^\]\\\n])*\]|[^/\\\n\[])+/"
)
_JS_RE = re.compile(f"{_C_BASE}|{_JS_REGEX_LITERAL}|{_BACKTICK_LITERAL}")
_JS_STEP_RE = re.compile(
    rf"{_C_BASE}|{_JS_REGEX_LITERAL}|(?P<bt>`)|(?P<ob>\{{)|(?P<cb>\}})"
)
_JS_TPL_RE = re.compile(r"(?s)\\.|(?P<end>`)|(?P<expr>\$\{)")
_CSHARP_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|@"(?:""|[^"])*"|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
)
_RUST_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|r(?P<rhash>#*)"[\s\S]*?"(?P=rhash)|"(?:\\.|[^"\\])*"|\'(?:\\(?:x[0-9a-fA-F]{2}|u\{[0-9a-fA-F_]+\}|.)|[^\'\\\n])\''
)
_PYTHON_RE = re.compile(
    r'(?s)(?P<line>#[^\n]*)|[rRuUbBfF]{0,2}(?:"""(?:[^\\"]|\\.|"(?!""))*"""|\'\'\'(?:[^\\\']|\\.|\'(?!\'\'))*\'\'\'|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\')'
)
_CSS_RE = re.compile(
    r'(?s)(?P<block>/\*.*?\*/)|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
)
_SQL_RE = re.compile(
    r'(?s)(?P<line>--[^\n]*)|(?P<block>/\*.*?\*/)|\'(?:\'\'|[^\'])*\'|"(?:""|[^"])*"'
)
_LUA_RE = re.compile(
    r'(?s)(?P<lblock>--\[(?P<leq>=*)\[.*?\]\2\])|(?P<line>--[^\n]*)|\[(?P<lseq>=*)\[.*?\]\4\]|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
)
_HTML_RE = re.compile(r"(?s)(?P<block><!--.*?-->)")
_PS_RE = re.compile(
    r'(?s)(?P<block><#.*?#>)|(?P<line>#[^\n]*)|@"\r?\n.*?\r?\n"@|@\'\r?\n.*?\r?\n\'@|\'(?:\'\'|[^\'])*\'|"(?:`.|[^"`])*"'
)
_YAML_RE = re.compile(
    r'(?m)(?P<line>(?:^|(?<=[ \t]))#[^\n]*)|(?:^|(?<=[ \t:\[{,]))(?:\'(?:\'\'|[^\'\\\n])*\'|"(?:\\.|[^"\\\n])*")'
)
_TOML_RE = re.compile(
    r'(?s)(?P<line>#[^\n]*)|"""(?:[^\\"]|\\.|"(?!""))*"""|\'\'\'(?:[^\']|\'(?!\'\'))*\'\'\'|"(?:\\.|[^"\\\n])*"|\'[^\'\n]*\''
)
_RUBY_RE = re.compile(r'(?s)(?P<line>#[^\n]*)|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
_AWK_RE = re.compile(r'(?s)(?P<line>#[^\n]*)|"(?:\\.|[^"\\\n])*"|/(?:\\.|[^/\\\n])+/')
_EDITORCONFIG_RE = re.compile(r"(?m)^[ \t]*(?P<line>[#;][^\n]*)")

_REGEX_TABLE: dict[str, tuple[re.Pattern[str], tuple[str, ...]]] = {
    "python": (_PYTHON_RE, ("#",)),
    "js_ts": (_JS_RE, ("/",)),
    "c_family": (_C_RE, ("/",)),
    "csharp": (_CSHARP_RE, ("/",)),
    "rust": (_RUST_RE, ("/",)),
    "css": (_CSS_RE, ("/*",)),
    "sql": (_SQL_RE, ("-", "/*")),
    "lua": (_LUA_RE, ("--",)),
    "html": (_HTML_RE, ("<!--",)),
    "powershell": (_PS_RE, ("#",)),
    "yaml": (_YAML_RE, ("#",)),
    "toml": (_TOML_RE, ("#",)),
    "ruby": (_RUBY_RE, ("#",)),
    "awk": (_AWK_RE, ("#",)),
    "editorconfig": (_EDITORCONFIG_RE, ("",)),
}


@lru_cache(maxsize=1)
def census_module():
    spec = importlib.util.spec_from_file_location("_comment_census", CENSUS_PATH)
    if spec is None or spec.loader is None:
        return None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _line_starts(text: str) -> list[int]:
    return [0, *(m.end() for m in re.finditer("\n", text))]


def _strip_block_line(
    line: str, is_first: bool, is_last: bool, open_len: int, close_len: int
) -> str:
    s = line[open_len:] if is_first else line
    if is_last and close_len:
        s = s[:-close_len] if len(s) >= close_len else ""
    if not is_first:
        stripped = s.lstrip(" \t")
        if stripped.startswith("*"):
            s = stripped[1:]
    return s


class _SpanTarget(NamedTuple):
    text: str
    n_lines: int
    starts: list[int]
    comment_text: dict[int, str]
    comment_only: set[int]


def _new_target(text: str, n_lines: int) -> _SpanTarget:
    return _SpanTarget(text, n_lines, _line_starts(text), {}, set())


class _CommentSpan(NamedTuple):
    start: int
    end: int
    open_len: int
    close_len: int = 0
    is_block: bool = False


def _add_comment_span(target: _SpanTarget, span: _CommentSpan) -> None:
    line_no = bisect.bisect_right(target.starts, span.start)
    parts = target.text[span.start : span.end].split("\n")
    last_idx = len(parts) - 1
    for idx, part in enumerate(parts):
        ln = line_no + idx
        if ln > target.n_lines:
            break
        body = (
            _strip_block_line(
                part, idx == 0, idx == last_idx, span.open_len, span.close_len
            )
            if span.is_block
            else part[span.open_len :]
        )
        if ln not in target.comment_text:
            target.comment_text[ln] = body
        elif body.strip():
            target.comment_text[ln] = target.comment_text[ln] + " " + body

        before = target.text[target.starts[ln - 1] : span.start] if idx == 0 else ""
        after = (
            (
                target.text[span.end : target.starts[ln] - 1]
                if ln < len(target.starts)
                else target.text[span.end :]
            )
            if idx == last_idx
            else ""
        )
        if not before.strip() and not after.strip():
            target.comment_only.add(ln)


def _extract_shell_comments(text: str, n_lines: int) -> tuple[dict[int, str], set[int]]:
    if "#" not in text:
        return {}, set()
    census = census_module()
    if census is None:
        return {}, set()
    spans = census._ShellComments(text).spans_sorted()
    target = _new_target(text, n_lines)
    for kind, start, end in spans:
        if kind != "comment":
            continue
        _add_comment_span(target, _CommentSpan(start, end, 1))
    return target.comment_text, target.comment_only


def _scan_js_template_step(
    text: str, pos: int, tpl_depths: list[int]
) -> tuple[int | None, bool]:
    m = _JS_TPL_RE.search(text, pos)
    if m is None:
        return None, True
    next_pos = m.end()
    if m.group("end") is not None:
        return next_pos, False
    if m.group("expr") is not None:
        tpl_depths.append(1)
        return next_pos, False
    return next_pos, True


def _comment_delimiters(comment: str) -> tuple[int, int, bool]:
    if comment.startswith(("///", "//!")):
        return 3, 0, False
    if comment.startswith(("//", "--")):
        return 2, 0, False
    if comment.startswith("<!--"):
        return 4, 3 if comment.endswith("-->") else 0, True
    if comment.startswith("/*"):
        return 2, 2 if comment.endswith("*/") else 0, True
    if comment.startswith("<#"):
        return 2, 2 if comment.endswith("#>") else 0, True
    if comment.startswith(("#", ";")):
        return 1, 0, False
    return 0, 0, "\n" in comment


def _delimited_span(m: re.Match[str], group: str) -> _CommentSpan:
    return _CommentSpan(*m.span(group), *_comment_delimiters(m[group]))


def _handle_js_step_match(
    m: re.Match[str], target: _SpanTarget, tpl_depths: list[int]
) -> bool:
    for group in ("line", "block"):
        if m[group] is not None:
            _add_comment_span(target, _delimited_span(m, group))
            return False
    if m.group("bt") is not None:
        return True
    if m.group("ob") is not None and tpl_depths:
        tpl_depths[-1] += 1
    elif m.group("cb") is not None and tpl_depths:
        tpl_depths[-1] -= 1
        if tpl_depths[-1] == 0:
            tpl_depths.pop()
            return True
    return False


def _extract_js_ts_comments(text: str, n_lines: int) -> tuple[dict[int, str], set[int]]:
    if "/" not in text:
        return {}, set()
    if "`" not in text or "${" not in text:
        return _extract_regex_comments("js_ts", text, n_lines)
    target = _new_target(text, n_lines)
    pos = 0
    n = len(text)
    tpl_depths: list[int] = []
    in_template = False

    while pos < n:
        if in_template:
            next_pos, in_template = _scan_js_template_step(text, pos, tpl_depths)
            if next_pos is None:
                break
            pos = next_pos
            continue

        m = _JS_STEP_RE.search(text, pos)
        if m is None:
            break
        pos = m.end()
        in_template = _handle_js_step_match(m, target, tpl_depths)

    return target.comment_text, target.comment_only


def extract_pygments_comments(
    path: str, text: str, n_lines: int
) -> tuple[dict[int, str], set[int]] | None:
    census = census_module()
    if census is None or not census.pygments_available():
        return None
    from pygments.token import Comment
    from pygments.util import ClassNotFound

    text = text.replace("\r\n", "\n")
    lexer = census.lexer_for(path, text)
    if lexer is None:
        return None
    try:
        stream = census.tokens(text, lexer)
    except (ImportError, ClassNotFound, ValueError, RuntimeError):
        return None

    target = _new_target(text, n_lines)
    offset = 0
    for tok, tok_text in stream:
        tok_len = len(tok_text)
        if tok in Comment and tok not in (Comment.Hashbang, Comment.Preproc):
            body = tok_text.removesuffix("\n")
            if body:
                _add_comment_span(
                    target,
                    _CommentSpan(
                        offset, offset + len(body), *_comment_delimiters(body)
                    ),
                )
        offset += tok_len
    return target.comment_text, target.comment_only


def _language_kind(path: str, first_line: str) -> str:
    name = Path(path).name
    ext = "." + name.rsplit(".", 1)[1].lower() if "." in name else ""
    if ext in _EXT_KIND:
        return _EXT_KIND[ext]
    if not ext and first_line.startswith("#!"):
        census = census_module()
        if census is not None:
            sb = census.shebang_lexer(first_line)
            return {"bash": "shell", "python": "python", "javascript": "js_ts"}.get(
                sb or "", "unknown"
            )
    return "unknown"


def _extract_regex_comments(
    kind: str, text: str, n_lines: int
) -> tuple[dict[int, str], set[int]]:
    regex, sentinels = _REGEX_TABLE[kind]
    if not any(s in text for s in sentinels):
        return {}, set()
    target = _new_target(text, n_lines)
    for m in regex.finditer(text):
        groups = m.groupdict()
        if groups.get("line") is not None:
            if m.start("line") == 0 and groups["line"].startswith("#!"):
                continue
            _add_comment_span(target, _delimited_span(m, "line"))
        elif groups.get("block") is not None:
            _add_comment_span(target, _delimited_span(m, "block"))
        elif groups.get("lblock") is not None:
            eq_len = len(groups["leq"])
            _add_comment_span(
                target, _CommentSpan(*m.span("lblock"), 4 + eq_len, 2 + eq_len, True)
            )
    return target.comment_text, target.comment_only


def extract_comments(
    path: str, text: str, n_lines: int
) -> tuple[str, dict[int, str], set[int]]:
    first_line = text.split("\n", 1)[0] if text else ""
    kind = _language_kind(path, first_line)
    if kind == "shell":
        spans = _extract_shell_comments(text, n_lines)
    elif kind == "js_ts":
        spans = _extract_js_ts_comments(text, n_lines)
    elif kind == "unknown":
        spans = extract_pygments_comments(path, text, n_lines) or ({}, set())
    else:
        spans = _extract_regex_comments(kind, text, n_lines)
    return kind, *spans
