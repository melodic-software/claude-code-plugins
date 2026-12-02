"""Language-aware comment span extraction for comment-residue detection.

Reuses comment-census.py's _ShellComments for shell scripts and, when Pygments
is installed, its lexer_for/tokens for JS/TS regex-literal confirmation and
unmapped extensions, with a per-language regex lexer table that works when
Pygments is unavailable.
"""

from __future__ import annotations

import importlib.util
import os
import re
from functools import lru_cache
from pathlib import Path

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

_C_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`(?:\\.|[^`\\])*`'
)
_JS_REGEX_LITERAL = (
    r"[(,=:\[!&|?;]\s*/(?![/*])(?:\\.|\[(?:\\.|[^\]\\\n])*\]|[^/\\\n\[])+/"
)
_JS_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|'
    + _JS_REGEX_LITERAL
    + r"|`(?:\\.|[^`\\])*`"
)
_JS_STEP_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|'
    + _JS_REGEX_LITERAL
    + r"|(?P<bt>`)|(?P<ob>\{)|(?P<cb>\})"
)
_JS_TPL_RE = re.compile(r"(?s)\\.|(?P<end>`)|(?P<expr>\$\{)")
_CSHARP_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|@"(?:""|[^"])*"|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\''
)
_RUST_RE = re.compile(
    r'(?s)(?P<line>//[^\n]*)|(?P<block>/\*.*?\*/)|r(?P<rhash>#*)"[\s\S]*?"(?P=rhash)|"(?:\\.|[^"\\])*"|\'(?:\\(?:x[0-9a-fA-F]{2}|u\{[0-9a-fA-F_]+\}|.)|[^\'\\\n])\''
)
_PYTHON_RE = re.compile(
    r'(?s)(?P<line>#[^\n]*)|[rRuUbBfF]{0,2}(?:"""(?:\\.|(?!""").)*"""|\'\'\'(?:\\.|(?!\'\'\').)*\'\'\'|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\')'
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
    r'(?s)(?P<line>#[^\n]*)|"""(?:\\.|(?!""").)*"""|\'\'\'(?:(?!\'\'\').)*\'\'\'|"(?:\\.|[^"\\\n])*"|\'[^\'\n]*\''
)
_RUBY_RE = re.compile(r'(?s)(?P<line>#[^\n]*)|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
_AWK_RE = re.compile(r'(?s)(?P<line>#[^\n]*)|"(?:\\.|[^"\\\n])*"|/(?:\\.|[^/\\\n])+/')
_EDITORCONFIG_RE = re.compile(r"(?m)^[ \t]*(?P<line>[#;][^\n]*)")

_REGEX_TABLE: dict[str, tuple[re.Pattern[str], str]] = {
    "python": (_PYTHON_RE, "#"),
    "js_ts": (_JS_RE, "/"),
    "c_family": (_C_RE, "/"),
    "csharp": (_CSHARP_RE, "/"),
    "rust": (_RUST_RE, "/"),
    "css": (_CSS_RE, "/*"),
    "sql": (_SQL_RE, "-"),
    "lua": (_LUA_RE, "--"),
    "html": (_HTML_RE, "<!--"),
    "powershell": (_PS_RE, "#"),
    "yaml": (_YAML_RE, "#"),
    "toml": (_TOML_RE, "#"),
    "ruby": (_RUBY_RE, "#"),
    "awk": (_AWK_RE, "#"),
    "editorconfig": (_EDITORCONFIG_RE, ""),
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
    starts = [0]
    pos = 0
    while True:
        nl = text.find("\n", pos)
        if nl == -1:
            break
        starts.append(nl + 1)
        pos = nl + 1
    return starts


def _offset_to_line(starts: list[int], offset: int) -> int:
    lo, hi = 0, len(starts) - 1
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if starts[mid] <= offset:
            lo = mid
        else:
            hi = mid - 1
    return lo + 1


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


def _add_comment_span(
    text: str,
    n_lines: int,
    starts: list[int],
    start: int,
    end: int,
    open_len: int,
    close_len: int,
    is_block: bool,
    comment_text: dict[int, str],
    comment_only: set[int],
) -> None:
    line_no = _offset_to_line(starts, start)
    parts = text[start:end].split("\n")
    last_idx = len(parts) - 1
    for idx, part in enumerate(parts):
        ln = line_no + idx
        if ln > n_lines:
            break
        body = (
            _strip_block_line(part, idx == 0, idx == last_idx, open_len, close_len)
            if is_block
            else part[open_len:]
        )
        if ln not in comment_text:
            comment_text[ln] = body
        elif body.strip():
            comment_text[ln] = comment_text[ln] + " " + body

        before = text[starts[ln - 1] : start] if idx == 0 else ""
        after = (
            (text[end : starts[ln] - 1] if ln < len(starts) else text[end:])
            if idx == last_idx
            else ""
        )
        if not before.strip() and not after.strip():
            comment_only.add(ln)


def _extract_shell_comments(text: str, n_lines: int) -> tuple[dict[int, str], set[int]]:
    if "#" not in text:
        return {}, set()
    census = census_module()
    if census is None:
        return {}, set()
    spans = census._ShellComments(text).spans_sorted()
    starts = _line_starts(text)
    comment_text: dict[int, str] = {}
    comment_only: set[int] = set()
    for kind, start, end in spans:
        if kind != "comment":
            continue
        _add_comment_span(
            text, n_lines, starts, start, end, 1, 0, False, comment_text, comment_only
        )
    return comment_text, comment_only


def _extract_js_ts_comments(text: str, n_lines: int) -> tuple[dict[int, str], set[int]]:
    if "/" not in text:
        return {}, set()
    if "`" not in text or "${" not in text:
        return _extract_regex_comments("js_ts", text, n_lines)
    starts = _line_starts(text)
    comment_text: dict[int, str] = {}
    comment_only: set[int] = set()
    pos = 0
    n = len(text)
    tpl_depths: list[int] = []
    in_template = False

    while pos < n:
        if in_template:
            m = _JS_TPL_RE.search(text, pos)
            if m is None:
                break
            pos = m.end()
            if m.group("end") is not None:
                in_template = False
            elif m.group("expr") is not None:
                tpl_depths.append(1)
                in_template = False
            continue

        m = _JS_STEP_RE.search(text, pos)
        if m is None:
            break
        pos = m.end()
        line_grp = m.group("line")
        if line_grp is not None:
            start, end = m.span("line")
            open_len = 3 if line_grp.startswith(("///", "//!")) else 2
            _add_comment_span(
                text,
                n_lines,
                starts,
                start,
                end,
                open_len,
                0,
                False,
                comment_text,
                comment_only,
            )
        elif m.group("block") is not None:
            start, end = m.span("block")
            _add_comment_span(
                text,
                n_lines,
                starts,
                start,
                end,
                2,
                2,
                True,
                comment_text,
                comment_only,
            )
        elif m.group("bt") is not None:
            in_template = True
        elif m.group("ob") is not None and tpl_depths:
            tpl_depths[-1] += 1
        elif m.group("cb") is not None and tpl_depths:
            tpl_depths[-1] -= 1
            if tpl_depths[-1] == 0:
                tpl_depths.pop()
                in_template = True

    return comment_text, comment_only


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

    starts = _line_starts(text)
    comment_text: dict[int, str] = {}
    comment_only: set[int] = set()
    offset = 0
    for tok, tok_text in stream:
        tok_len = len(tok_text)
        if tok in Comment and tok not in (Comment.Hashbang, Comment.Preproc):
            start = offset
            end = offset + tok_len - (1 if tok_text.endswith("\n") else 0)
            body_raw = tok_text[:-1] if tok_text.endswith("\n") else tok_text
            if body_raw.startswith(("///", "//!")):
                open_len, close_len, is_block = 3, 0, False
            elif body_raw.startswith(("//", "--")):
                open_len, close_len, is_block = 2, 0, False
            elif body_raw.startswith("<!--"):
                open_len, close_len, is_block = (
                    4,
                    3 if body_raw.endswith("-->") else 0,
                    True,
                )
            elif body_raw.startswith("/*"):
                open_len, close_len, is_block = (
                    2,
                    2 if body_raw.endswith("*/") else 0,
                    True,
                )
            elif body_raw.startswith("<#"):
                open_len, close_len, is_block = (
                    2,
                    2 if body_raw.endswith("#>") else 0,
                    True,
                )
            elif body_raw.startswith(("#", ";")):
                open_len, close_len, is_block = 1, 0, False
            else:
                open_len, close_len, is_block = 0, 0, "\n" in body_raw
            if end > start:
                _add_comment_span(
                    text,
                    n_lines,
                    starts,
                    start,
                    end,
                    open_len,
                    close_len,
                    is_block,
                    comment_text,
                    comment_only,
                )
        offset += tok_len
    return comment_text, comment_only


def _language_kind(path: str, first_line: str) -> str:
    name = os.path.basename(path)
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
    regex, sentinel = _REGEX_TABLE[kind]
    if sentinel and sentinel not in text and not (kind == "sql" and "/*" in text):
        return {}, set()
    starts = _line_starts(text)
    comment_text: dict[int, str] = {}
    comment_only: set[int] = set()
    for m in regex.finditer(text):
        gd = m.groupdict()
        line_grp = gd.get("line")
        block_grp = gd.get("block")
        lblock_grp = gd.get("lblock")
        if line_grp is not None:
            start, end = m.span("line")
            if start == 0 and line_grp.startswith("#!"):
                continue
            if kind in ("js_ts", "c_family", "csharp", "rust"):
                open_len = 3 if line_grp.startswith(("///", "//!")) else 2
            elif kind in ("sql", "lua"):
                open_len = 2
            else:
                open_len = 1
            _add_comment_span(
                text,
                n_lines,
                starts,
                start,
                end,
                open_len,
                0,
                False,
                comment_text,
                comment_only,
            )
        elif block_grp is not None:
            start, end = m.span("block")
            open_len, close_len = (4, 3) if kind == "html" else (2, 2)
            _add_comment_span(
                text,
                n_lines,
                starts,
                start,
                end,
                open_len,
                close_len,
                True,
                comment_text,
                comment_only,
            )
        elif lblock_grp is not None:
            start, end = m.span("lblock")
            eq = gd.get("leq") or ""
            _add_comment_span(
                text,
                n_lines,
                starts,
                start,
                end,
                4 + len(eq),
                2 + len(eq),
                True,
                comment_text,
                comment_only,
            )
    return comment_text, comment_only


def extract_comments(
    path: str, text: str, n_lines: int
) -> tuple[str, dict[int, str], set[int]]:
    first_line = text.split("\n", 1)[0] if text else ""
    kind = _language_kind(path, first_line)
    if kind == "shell":
        ct, co = _extract_shell_comments(text, n_lines)
        return kind, ct, co
    if kind == "js_ts":
        ct, co = _extract_js_ts_comments(text, n_lines)
        return kind, ct, co
    if kind == "unknown":
        pyg = extract_pygments_comments(path, text, n_lines)
        if pyg is not None:
            return kind, pyg[0], pyg[1]
        return kind, {}, set()
    ct, co = _extract_regex_comments(kind, text, n_lines)
    return kind, ct, co
