#!/usr/bin/env python3
"""Count the comment burden of a code tree, with an honest token estimate.

Answers the question a comment-removal pass has to be able to answer before
and after it runs: how many comment lines and bytes are here, what is that in
tokens, and did the last pass move the number.

Two reading layers. The output names the layer behind each number (scc+pygments
when some files were read by one and some by the other):

  scc       per-file comment, code and total LINES plus a complexity estimate,
            in one pass over 300+ languages. No byte counts.
  pygments  per-file comment BYTES and lines from the token stream, so the
            token estimate is real text, not a line-count multiplied by a
            guess. Correct on trailing comments, block comments, and
            documentation strings (`String.Doc`, including Python docstrings).
            Ordinary string literals are not comments. Shell scripts are read
            by POSIX and Bash token rules (`tokens`) in place of pygments'
            Bash lexer, so here-document bodies and a quoted or mid-word '#'
            are not comments.

Both present: comment lines and bytes from pygments, code lines, total lines
and complexity from scc; scc also gives the comment lines of a file pygments has
no lexer for. Neither present: exit 3 naming what to install. A line-prefix grep is never used,
because it counts heredoc bodies and string data as comments.

Byte-identical files count once in the deduplicated totals: a vendored copy
kept in sync by a gate is one authored file, however many times it is
instantiated. Both totals are printed because they answer different
questions (authoring effort versus what an agent pays to read).

Tokens are estimated as bytes / 4 and labeled as an estimate throughout.

Usage: comment-census.py [PATH ...] [--top N] [--json] [--baseline FILE]
                         [--layer auto|scc|pygments]
Code files are those whose extension is in code-extensions.txt beside this
script, the list the code-tidying scoping scripts share, and files with no
extension whose first line matches code-shebang.ere beside it.

Exit: 0 counted; 3 no reading layer available; 2 usage; 4 the extension list
cannot be read (its path is named on stderr).
"""

from __future__ import annotations

import contextlib
import functools
import hashlib
import importlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from pygments.lexer import Lexer

Token = tuple[Any, str]

CODE_EXT_FILE = Path(__file__).with_name("code-extensions.txt")
SHEBANG_FILE = Path(__file__).with_name("code-shebang.ere")
SHEBANG_LEXERS = {"node": "javascript", "python3": "python"}
EXIT_NO_LAYER = 3
EXIT_USAGE = 2
EXIT_NO_EXTENSION_LIST = 4


def _sibling(name: str):
    folder = str(Path(__file__).resolve().parent)
    if folder not in sys.path:
        sys.path.append(folder)
    return importlib.import_module(name)


_SHELL = _sibling("shell_comments")
_ShellComments = _SHELL.ShellComments


def code_extensions() -> set[str]:
    exts = {
        "." + line.strip().lower()
        for line in CODE_EXT_FILE.read_text(encoding="utf-8").splitlines()
        if line.strip()
    }
    if not exts:
        raise OSError(f"{CODE_EXT_FILE} lists no extension")
    return exts


def _suffix(name: str) -> str:
    return "." + name.rsplit(".", 1)[1].lower() if "." in name else ""


def shebang_lexer(first_line: str) -> str | None:
    """The pygments lexer name for a first line code-shebang.ere admits, else None."""
    pattern = SHEBANG_FILE.read_text(encoding="utf-8").strip()
    for posix, chars in (("[:blank:]", " \\t"), ("[:space:]", "\\s")):
        pattern = pattern.replace(posix, chars)
    if not re.match(pattern, first_line):
        return None
    if not first_line.startswith("#!"):
        return "bash"
    words = first_line[2:].split()
    if words[0].rsplit("/", 1)[-1] == "env":
        words = [w for w in words[1:] if not w.startswith("-")]
    return SHEBANG_LEXERS.get(words[0].rsplit("/", 1)[-1], "bash")


def is_code_file(path: Path, code_ext: set[str]) -> bool:
    if _suffix(path.name) in code_ext:
        return True
    if "." in path.name or not path.is_file():
        return False
    with path.open(encoding="utf-8", errors="replace") as handle:
        return shebang_lexer(handle.readline()) is not None


def _tool_output(tool: str, *args: str, cwd: Path | None = None) -> bytes | None:
    exe = shutil.which(tool)
    if not exe:
        return None
    with contextlib.suppress(FileNotFoundError):
        proc = subprocess.run(  # noqa: S603  # false-positive: the tool's own path, no shell, file names only after --
            [exe, *args], capture_output=True, check=False, cwd=cwd
        )
        if proc.returncode == 0:
            return proc.stdout
    return None


def tracked_files(roots: list[Path], code_ext: set[str] | None = None) -> list[Path]:
    code_ext = code_ext or code_extensions()
    out: list[Path] = []
    for root in roots:
        if root.is_file():
            if is_code_file(root, code_ext):
                out.append(root)
            continue
        listing = _tool_output("git", "ls-files", "-z", "--", ".", cwd=root)
        if listing is None:
            found = [p for p in root.rglob("*") if p.is_file()]
        else:
            names = [n for n in listing.decode(errors="replace").split("\0") if n]
            found = [root / n for n in names]
        out.extend(p for p in found if p.is_file() and is_code_file(p, code_ext))
    seen: set[Path] = set()
    uniq = []
    for p in out:
        rp = p.resolve()
        if rp not in seen:
            seen.add(rp)
            uniq.append(p)
    return sorted(uniq, key=lambda p: str(p))


def argv_safe(path: Path) -> str:
    """A path spelling no flag parser can mistake for an option."""
    return str(path) if path.is_absolute() else f".{os.sep}{path}"


def scc_counts(files: list[Path]) -> dict[Path, dict] | None:
    if not files:
        return None
    listing = _tool_output(
        "scc",
        "--by-file",
        "--format",
        "json",
        "--no-cocomo",
        "--",
        *map(argv_safe, files),
    )
    if listing is None:
        return None
    by_path: dict[Path, dict] = {}
    for lang in json.loads(listing or b"[]"):
        for f in lang.get("Files", []):
            by_path[Path(f["Location"]).resolve()] = {
                "language": lang.get("Name", f.get("Language", "?")),
                "comment_lines": f.get("Comment", 0),
                "code_lines": f.get("Code", 0),
                "lines": f.get("Lines", 0),
                "complexity": f.get("Complexity", 0),
            }
    return by_path


def pygments_available() -> bool:
    try:
        importlib.import_module("pygments")
    except ImportError:
        return False
    return True


def scc_available() -> bool:
    return shutil.which("scc") is not None


@functools.cache
def is_comment_token(tok: Any) -> bool:
    """True for pygments tokens the census counts as comment burden.

    Comment subtypes except Hashbang and Preproc, plus String.Doc (documentation
    strings, including Python docstrings). Ordinary String / String.Double /
    String.Single tokens are data. rank-comment-targets.comment_line_numbers
    uses this same predicate so drift extraction cannot drift from the census.
    """
    from pygments.token import Comment, String

    if tok in Comment and tok not in (Comment.Hashbang, Comment.Preproc):
        return True
    return tok in String.Doc


def tokens(text: str, lexer: Lexer) -> list[Token]:
    """(token type, text) pairs for <text>: pygments' own, except for its Bash lexer.

    Shell files are read by _ShellComments, because BashLexer misreads here-documents and a
    '#' inside a word. A template is read with its actions blanked; each of its shebang_lines is
    one Comment.Hashbang token and each of its long_template_comments one Comment.Template token.
    """
    if not lexer.options.get("template"):
        return _lexed(text, lexer)
    text = text.removeprefix("\ufeff").replace("\r\n", "\n").replace("\r", "\n")
    return _with_comments(
        _template_tokens(text, lexer), text, long_template_comments(text)
    )


def _template_tokens(text: str, lexer: Lexer) -> list[Token]:
    from pygments.token import Comment

    out: list[Token] = []
    at, blank = 0, blank_actions(text)
    for start, line in shebang_lines(text, True):
        out += _lexed(blank[at:start], lexer, ensurenl=False)
        out.append((Comment.Hashbang, line))
        at = start + len(line)
    return out + _lexed(blank[at:], lexer)


def _with_comments(
    stream: list[Token], text: str, spans: list[tuple[int, int]]
) -> list[Token]:
    from pygments.token import Comment

    out: list[Token] = []
    at, waiting = 0, iter(spans)
    span = next(waiting, None)
    for tok, value in stream:
        done, stop = at, at + len(value)
        while span and done < stop and span[0] < stop:
            start, end = span
            if start >= done:
                out += [(tok, value[done - at : start - at])] if start > done else []
                out.append((Comment.Template, text[start:end]))
            done = min(stop, end)
            if end <= stop:
                span = next(waiting, None)
        if done < stop:
            out.append((tok, value[done - at :]))
        at = stop
    return out


def _lexed(text: str, lexer: Lexer, ensurenl: bool = True) -> list[Token]:
    if lexer.name == "Bash":
        reader = _SHELL.ZshComments if lexer.options.get("zsh") else _ShellComments
        return reader(text).tokens()
    from pygments import lex

    base = type(lexer)
    corrected = _corrected(base)
    if corrected is not base or not ensurenl:
        lexer = corrected(**{**lexer.options, "ensurenl": ensurenl})
    return list(lex(text, lexer))


@functools.cache
def _corrected(base: type) -> type:
    from pygments.lexers.dotnet import CSharpLexer
    from pygments.lexers.javascript import JavascriptLexer

    if issubclass(base, JavascriptLexer):
        return _regex_after_arrow(base)
    if issubclass(base, CSharpLexer):
        return _collections_and_raw_strings(base)
    return base


def _regex_after_arrow(base: type) -> type:
    from pygments import lexer, token

    after_arrow = (r"=>", token.Punctuation, "slashstartsregex")
    root = [after_arrow, lexer.inherit]
    return type(base.__name__, (base,), {"tokens": {"root": root}})


def _collections_and_raw_strings(base: Any) -> type:
    from pygments import lexer, token

    raw_string = (r'\$*("{3,})[\s\S]*?\1', token.String)
    bracket = (r"^(\s*)(\[)", lexer.bygroups(token.Whitespace, token.Punctuation))
    levels = {
        level: {**states, "root": [raw_string, bracket, *states["root"]]}
        for level, states in base.tokens.items()
    }
    return type(base.__name__, (base,), {"tokens": levels})


NAME_LEXERS = {
    ".mts": "typescript",
    ".cts": "typescript",
    ".jsonc": "json",
    ".psd1": "powershell",
    ".csproj": "xml",
    ".props": "xml",
    ".targets": "xml",
    ".globalconfig": "ini",
    ".winget": "yaml",
    ".fragments": "yaml",
    ".hujson": "json",
    ".zshenv": "bash",
    ".zprofile": "bash",
}
ZSH_SUFFIXES = {".zsh", ".zshrc", ".zshenv", ".zprofile"}
ZSH_SHEBANG = re.compile(r"#!(?:.*[/\s])?zsh(?:\s|$)")
OWN_LEXERS = {".jq": "JqLexer", ".user-data": "CloudConfigLexer"}

TEMPLATE_SUFFIX = ".tmpl"
CHEZMOI_DROPPED_PREFIXES = (
    "create_",
    "encrypted_",
    "private_",
    "executable_",
    "readonly_",
    "empty_",
    "modify_",
    "symlink_",
    "run_",
    "once_",
    "onchange_",
    "before_",
    "after_",
)
ACTION_PART = re.compile(
    r'"(?:\\.|[^"\\])*"|`[^`]*`|\'(?:\\.|[^\'\\])*\'|/\*.*?\*/|\}\}', re.DOTALL
)
BLOCK_ACTION = re.compile(r"\{\{-?\s*(else|end|if|with|range|block|define)\b")
TEMPLATE_COMMENT = re.compile(r"\{\{-?\s*(/\*.*?\*/)", re.DOTALL)
SILENT_ACTION = re.compile(
    r"\{\{-?\s*(?:(?:else|end|if|with|range|block|define|break|continue)\b|/\*|\$\w*\s*:?=)"
)


def template_target(base: str) -> str:
    """The name a template file <base> renders to (chezmoi_source)."""
    return chezmoi_source(base)[1]


def chezmoi_source(base: str) -> tuple[set[str], str]:
    """The chezmoi source prefixes (https://www.chezmoi.io/reference/source-state-attributes/)
    of template file <base> and the name it renders to: its .tmpl suffix dropped, dot_ mapped
    to a leading dot, literal_ dropped with the mapping stopped, the others dropped."""
    name, prefixes = base[: -len(TEMPLATE_SUFFIX)], set()
    while name.startswith(CHEZMOI_DROPPED_PREFIXES):
        prefix, name = name.split("_", 1)
        prefixes.add(prefix + "_")
    if name.startswith("literal_"):
        return prefixes, name[len("literal_") :]
    return prefixes, "." + name[len("dot_") :] if name.startswith("dot_") else name


def blank_actions(text: str) -> str:
    """<text> with each template action turned to spaces, newlines kept, so every other
    character keeps its line and column: https://pkg.go.dev/text/template#hdr-Actions

    An action that renders a value and touches the text after it ends in _ instead, so that
    value={{ .v }}#x shows no comment.
    """
    out, at = [], 0
    for start, end in _action_spans(text):
        blank = re.sub(r"[^\n]", " ", text[start:end])
        if (
            text[end : end + 1].strip()
            and not text.startswith("{{", end)
            and not SILENT_ACTION.match(text, start)
            and blank.endswith(" ")
        ):
            blank = blank[:-1] + "_"
        out += [text[at:start], blank]
        at = end
    return "".join(out) + text[at:]


def long_template_comments(text: str) -> list[tuple[int, int]]:
    """The span of each {{/* */}} comment of <text> that runs over more than one line."""
    found = (TEMPLATE_COMMENT.match(text, *span) for span in _action_spans(text))
    return [m.span(1) for m in found if m and "\n" in m.group(1)]


def template_text(text: str) -> str:
    """blank_actions(<text>) with its long_template_comments kept."""
    out = blank_actions(text)
    for start, end in long_template_comments(text):
        out = out[:start] + text[start:end] + out[end:]
    return out


def _action_spans(text: str):
    at = 0
    while (start := text.find("{{", at)) >= 0:
        at = next(
            (
                m.end()
                for m in ACTION_PART.finditer(text, start + 2)
                if m.group() == "}}"
            ),
            len(text),
        )
        yield start, at


def shebang_lines(text: str, template: bool) -> list[tuple[int, str]]:
    """(offset, text) of each #! line a render can emit first, the only place one counts.

    That is line 1, or in a template (actions blanked) its first non-blank line and the first
    one in each branch that can open the render: no text comes before it outside a nested
    block, which may render nothing.
    """
    text, starts = _render_starts(text, template)
    found: list[tuple[int, str]] = []
    for at in starts:
        if text.startswith("#!", at) and (
            not found or at > found[-1][0] + len(found[-1][1])
        ):
            found.append((at, _line_at(text, at)))
    return found


def _script_line(text: str, template: bool) -> str:
    text, starts = _render_starts(text, template)
    lines = [_line_at(text, at) for at in starts]
    shebangs = [line for line in lines if line.startswith("#!")]
    return next(filter(shebang_lexer, lines), [*shebangs, *lines][0])


def _line_at(text: str, at: int) -> str:
    return text[at:].split("\n", 1)[0].rstrip("\r")


class _Block:
    def __init__(self, can_open_render: bool):
        self.can_open_render = can_open_render
        self.branch_rendered = False


def _render_starts(text: str, template: bool) -> tuple[str, list[int]]:
    starts = [0]
    if template:
        blanked = blank_actions(text)
        blocks, at = [_Block(True)], 0
        for start, end in _action_spans(text):
            if blanked[at:start].strip():
                blocks[-1].branch_rendered = True
            at = end
            keyword = BLOCK_ACTION.match(text, start)
            keyword = keyword and keyword.group(1)
            if keyword in ("else", "end") and len(blocks) == 1:
                continue
            if keyword == "else":
                blocks[-1].branch_rendered = False
            elif keyword == "end":
                blocks.pop()
                continue
            elif keyword:
                outer = blocks[-1]
                blocks.append(
                    _Block(outer.can_open_render and not outer.branch_rendered)
                )
            else:
                continue
            if blocks[-1].can_open_render:
                starts.append(end)
        text = blanked
        starts = sorted(
            {at + len(text[at:]) - len(text[at:].lstrip()) for at in starts}
        )
    return text, starts


def lexer_for(name: str, text: str) -> Lexer | None:
    """The pygments lexer for a file, by its suffix, name or first line; None when none applies.

    A .tmpl file is read as the file it renders to, and gets None when the lint does not judge
    that file. A template that gets None and has long_template_comments is read for those alone.
    """
    lexer = _file_lexer(name, text)
    if (
        lexer is None
        and name.lower().endswith(TEMPLATE_SUFFIX)
        and long_template_comments(text)
    ):
        from pygments.lexers.special import TextLexer

        return TextLexer(stripnl=False, template=True)
    return lexer


def _file_lexer(name: str, text: str) -> Lexer | None:
    from pygments.lexers import get_lexer_by_name, get_lexer_for_filename
    from pygments.util import ClassNotFound

    base = name.replace("\\", "/").rsplit("/", 1)[-1]
    template = base.lower().endswith(TEMPLATE_SUFFIX)
    options: dict[str, Any] = {"stripnl": False, "template": template}
    prefixes: set[str] = set()
    if template:
        prefixes, base = chezmoi_source(base)
        name = base
    if "symlink_" in prefixes:
        return None
    first_line = _script_line(text, template)
    options["zsh"] = _suffix(base) in ZSH_SUFFIXES or bool(
        ZSH_SHEBANG.match(first_line)
    )
    if "modify_" in prefixes:
        script = shebang_lexer(first_line)
        return None if script is None else get_lexer_by_name(script, **options)
    if (
        template
        and _suffix(base) not in code_extensions() - {TEMPLATE_SUFFIX}
        and ("." in base or shebang_lexer(first_line) is None)
    ):
        return None
    own = OWN_LEXERS.get(_suffix(base))
    if own:
        return getattr(_sibling("comment_lexers"), own)(**options)
    for candidate in dict.fromkeys((name, name.lower())):
        with contextlib.suppress(ClassNotFound):
            return get_lexer_for_filename(candidate, **options)
    fallback = NAME_LEXERS.get(_suffix(base))
    if fallback is None and "." not in base:
        fallback = shebang_lexer(first_line)
    return None if fallback is None else get_lexer_by_name(fallback, **options)


def pygments_counts(path: Path) -> dict | None:
    if not pygments_available():
        return None
    src = path.read_text(encoding="utf-8", errors="replace")
    lexer = lexer_for(str(path), src)
    if lexer is None:
        return {
            "language": "?",
            "comment_lines": 0,
            "comment_bytes": 0,
            "lines": 0,
            "lexed": False,
        }
    line = 1
    comment_lines: set[int] = set()
    comment_bytes = 0
    try:
        stream = tokens(src, lexer)
    except Exception as err:
        print(
            f"comment-census: {path}: not counted, the comment reader failed: {err}",
            file=sys.stderr,
        )
        return {
            "language": lexer.name,
            "comment_lines": 0,
            "comment_bytes": 0,
            "lines": 0,
            "lexed": False,
        }
    for tok, text in stream:
        if is_comment_token(tok):
            body = text.strip("\n")
            if body.strip():
                comment_bytes += len(body.encode("utf-8"))
                for i, part in enumerate(text.split("\n")):
                    if part.strip():
                        comment_lines.add(line + i)
        line += text.count("\n")
    return {
        "language": lexer.name,
        "comment_lines": len(comment_lines),
        "comment_bytes": comment_bytes,
        "lines": src.count("\n") + (0 if src.endswith("\n") or not src else 1),
        "lexed": True,
    }


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def census(files: list[Path], layer: str) -> tuple[list[dict], dict]:
    use_scc = layer in ("auto", "scc")
    scc = scc_counts(files) if use_scc else None
    use_pygments = layer in ("auto", "pygments")
    records = []
    used: dict[str, set[str]] = {
        field: set() for field in ("comment_lines", "lines", "bytes", "complexity")
    }
    for p in files:
        rec = {"path": str(p), "sha256": sha256_of(p), "size": p.stat().st_size}
        s = scc.get(p.resolve()) if scc else None
        g = pygments_counts(p) if use_pygments else None
        if g is None and layer == "pygments":
            return [], {"error": "pygments is not installed (pip install pygments)"}
        if s:
            rec.update(
                language=s["language"],
                comment_lines=s["comment_lines"],
                code_lines=s["code_lines"],
                lines=s["lines"],
                complexity=s["complexity"],
            )
            used["lines"].add("scc")
            used["complexity"].add("scc")
        if g and g.get("lexed"):
            rec.setdefault("language", g["language"])
            rec.setdefault("lines", g["lines"])
            rec["comment_lines"] = g["comment_lines"]
            rec["comment_bytes"] = g["comment_bytes"]
            used["comment_lines"].add("pygments")
            used["bytes"].add("pygments")
            if not s:
                used["lines"].add("pygments")
        elif s:
            used["comment_lines"].add("scc")
        if "comment_lines" not in rec:
            rec.update(
                language=(g or {}).get("language", "?"),
                comment_lines=0,
                lines=0,
                unread=True,
            )
        records.append(rec)
    have_layer = (use_scc and scc_available()) or (
        use_pygments and pygments_available()
    )
    if not used["lines"] and not have_layer:
        return [], {
            "error": "neither scc nor pygments is available (install scc, or pip install pygments)"
        }
    return records, {
        field: "+".join(layer for layer in ("scc", "pygments") if layer in layers)
        or None
        for field, layers in used.items()
    }


def totals(records: list[dict], dedupe: bool) -> dict:
    return _sibling("comment_census_report").totals(records, dedupe)


def by_language(records: list[dict]) -> list[dict]:
    return _sibling("comment_census_report").by_language(records)


def render(report: dict, top: int) -> str:
    return _sibling("comment_census_report").render(report, top)


def main(argv: list[str] | None = None) -> int:
    mod = _sibling("comment_census_report")
    return mod.run_cli(
        argv,
        mod.CliConfig(
            description=(__doc__ or "").split("\n\n")[0],
            code_ext_file=CODE_EXT_FILE,
            exit_usage=EXIT_USAGE,
            exit_no_layer=EXIT_NO_LAYER,
            exit_no_extension_list=EXIT_NO_EXTENSION_LIST,
            code_extensions=code_extensions,
            tracked_files=tracked_files,
            census=census,
        ),
    )


if __name__ == "__main__":
    sys.exit(main())
