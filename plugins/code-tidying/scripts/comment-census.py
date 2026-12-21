#!/usr/bin/env python3
"""Count the comment burden of a code tree, with an honest token estimate.

Answers the question a comment-removal pass has to be able to answer before
and after it runs: how many comment lines and bytes are here, what is that in
tokens, and did the last pass move the number.

Two reading layers, each named in the output so a reader knows how the count
was made:

  scc       per-file comment and code LINES plus a complexity estimate, in one
            pass over 300+ languages. No byte counts.
  pygments  per-file comment BYTES and lines from the token stream, so the
            token estimate is real text, not a line-count multiplied by a
            guess. Correct on trailing comments, block comments, and
            documentation strings (`String.Doc`, including Python docstrings).
            Ordinary string literals are not comments. Shell scripts are read
            by POSIX and Bash token rules (`tokens`) in place of pygments'
            Bash lexer, so here-document bodies and a quoted or mid-word '#'
            are not comments.

Both present: lines and complexity from scc, bytes from pygments. Neither
present: exit 3 naming what to install. A line-prefix grep is never used,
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

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any, ClassVar

CODE_EXT_FILE = Path(__file__).with_name("code-extensions.txt")
SHEBANG_FILE = Path(__file__).with_name("code-shebang.ere")
SHEBANG_LEXERS = {"node": "javascript", "python3": "python"}
EXIT_NO_LAYER = 3
EXIT_USAGE = 2
EXIT_NO_EXTENSION_LIST = 4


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


def tracked_files(roots: list[Path], code_ext: set[str] | None = None) -> list[Path]:
    code_ext = code_ext or code_extensions()
    out: list[Path] = []
    for root in roots:
        if root.is_file():
            if is_code_file(root, code_ext):
                out.append(root)
            continue
        try:
            git_exe = shutil.which("git")
            if git_exe is None:
                raise FileNotFoundError("git")
            listing = subprocess.run(  # noqa: S603
                [git_exe, "ls-files", "-z", "--", "."],
                capture_output=True,
                check=True,
                cwd=str(root),
            ).stdout
            names = [n for n in listing.decode(errors="replace").split("\0") if n]
            found = [root / n for n in names]
        except (subprocess.CalledProcessError, FileNotFoundError):
            found = [p for p in root.rglob("*") if p.is_file()]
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
    exe = shutil.which("scc")
    if not exe or not files:
        return None
    proc = subprocess.run(  # noqa: S603
        [
            exe,
            "--by-file",
            "--format",
            "json",
            "--no-cocomo",
            "--",
            *map(argv_safe, files),
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return None
    by_path: dict[Path, dict] = {}
    for lang in json.loads(proc.stdout or "[]"):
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
        import pygments  # noqa: F401
    except ImportError:
        return False
    return True


def scc_available() -> bool:
    return shutil.which("scc") is not None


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


def tokens(text: str, lexer: Any) -> list[Any]:
    """(token type, text) pairs for <text>: pygments' own, except for its Bash lexer.

    pygments' BashLexer ends a here-document at the first place its delimiter
    appears, inside a word included, misses a quoted delimiter (<<"EOF"), and
    takes a '#' inside a word for a comment; each mistake can flip its quote
    state for the rest of the file. Shell files are read by _ShellComments. A template is
    read with its actions blanked, each of its shebang_lines a Comment.Hashbang token and the
    text between them lexed apart.
    """
    if not lexer.options.get("template"):
        return _lexed(text, lexer)
    from pygments.token import Comment

    out, at, blank = [], 0, blank_actions(text)
    for start, line in shebang_lines(text, True):
        out += _lexed(blank[at:start], lexer, ensurenl=False)
        out.append((Comment.Hashbang, line))
        at = start + len(line)
    return out + _lexed(blank[at:], lexer)


def _lexed(text: str, lexer: Any, ensurenl: bool = True) -> list[Any]:
    if lexer.name == "Bash":
        return _ShellComments(text).tokens()
    from pygments import lex
    from pygments.lexers.javascript import JavascriptLexer

    if isinstance(lexer, JavascriptLexer) or not ensurenl:
        base = type(lexer)
        if isinstance(lexer, JavascriptLexer):
            base = _regex_after_arrow(base)
        lexer = base(**{**lexer.options, "ensurenl": ensurenl})
    return list(lex(text, lexer))


_ARROW_LEXERS: dict[type, type] = {}


def _regex_after_arrow(base: type) -> type:
    """<base> with a regular expression literal read after `=>`, where pygments' JavaScript
    lexers read its slashes as division and its `//` as a comment."""
    if base not in _ARROW_LEXERS:
        from pygments.lexer import inherit
        from pygments.token import Punctuation

        _ARROW_LEXERS[base] = type(
            base.__name__,
            (base,),
            {"tokens": {"root": [(r"=>", Punctuation, "slashstartsregex"), inherit]}},
        )
    return _ARROW_LEXERS[base]


NAME_LEXERS = {
    ".mts": "typescript",
    ".cts": "typescript",
    ".jsonc": "json",
    ".psd1": "powershell",
    ".csproj": "xml",
    ".props": "xml",
    ".targets": "xml",
}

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
    """<text> with each {{ }} template action (https://pkg.go.dev/text/template#hdr-Actions),
    delimiters included, turned to spaces and its newlines kept, so every other character
    keeps its line and column. A string or comment in an action may hold }}; an action left
    open runs to the end of the text. An action that renders a value (not SILENT_ACTION) and
    ends against a non-space character other than the next action ends in _ instead, so the
    value stays joined to that character: value={{ .v }}#x renders no comment."""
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
    """(offset, text) of each #! line a render can emit first, the only place a shebang
    counts: line 1, or in a template (actions blanked) its first non-blank line and the first
    one in each branch (after a block's opening action or an {{ else }}) that can open the
    render, since trimmed actions drop the blank lines before it. A branch can open the
    render when its block opens in one that can, before any text outside a nested block
    rendered there; a nested block may render nothing, so it never counts as rendered.
    blocks holds, per open block, [can open the render, has rendered in this branch]."""
    starts = [0]
    if template:
        blanked = blank_actions(text)
        blocks, at = [[True, False]], 0
        for start, end in _action_spans(text):
            if blanked[at:start].strip():
                blocks[-1][1] = True
            at = end
            keyword = BLOCK_ACTION.match(text, start)
            keyword = keyword and keyword.group(1)
            if keyword in ("else", "end") and len(blocks) == 1:
                continue
            if keyword == "else":
                blocks[-1][1] = False
            elif keyword == "end":
                blocks.pop()
                continue
            elif keyword:
                blocks.append([blocks[-1][0] and not blocks[-1][1], False])
            else:
                continue
            if blocks[-1][0]:
                starts.append(end)
        text = blanked
        starts = dict.fromkeys(
            at + len(text[at:]) - len(text[at:].lstrip()) for at in starts
        )
    found: list[tuple[int, str]] = []
    for at in sorted(starts):
        if text.startswith("#!", at) and (
            not found or at > found[-1][0] + len(found[-1][1])
        ):
            found.append((at, text[at:].split("\n", 1)[0].rstrip("\r")))
    return found


def _lexer_for_filename(
    get_lexer: Any,
    not_found: type[BaseException],
    candidate: str,
    options: dict[str, bool],
) -> Any:
    try:
        return get_lexer(candidate, **options)
    except not_found:
        return None


def lexer_for(name: str, text: str) -> Any:
    """The pygments lexer for a file: by its name, then its name in lower case, then the
    lexer NAME_LEXERS names for its suffix, then, for a name with no dot, its shebang
    (shebang_lexer); None when none applies. A .tmpl file is read as the file it renders
    to (template_target), with its actions blanked (blank_actions), when that file is one
    the lint judges by the selectors' rule: its extension is in code-extensions.txt (.tmpl
    aside), or it has no dot and its first shebang_lines entry is a code-shebang.ere line;
    otherwise None. A modify_ template is a script, read by its shebang alone; a symlink_
    template holds a link target and gets None."""
    from pygments.lexers import get_lexer_by_name, get_lexer_for_filename
    from pygments.util import ClassNotFound

    base = name.replace("\\", "/").rsplit("/", 1)[-1]
    template = base.lower().endswith(TEMPLATE_SUFFIX)
    options = {"stripnl": False, "template": template}
    prefixes: set[str] = set()
    if template:
        prefixes, base = chezmoi_source(base)
        name = base
    if "symlink_" in prefixes:
        return None
    first_line = next(iter(shebang_lines(text, template)), (0, ""))[1]
    if "modify_" in prefixes:
        script = shebang_lexer(first_line)
        return None if script is None else get_lexer_by_name(script, **options)
    if (
        template
        and _suffix(base) not in code_extensions() - {TEMPLATE_SUFFIX}
        and ("." in base or shebang_lexer(first_line) is None)
    ):
        return None
    for candidate in dict.fromkeys((name, name.lower())):
        if (
            lexer := _lexer_for_filename(
                get_lexer_for_filename, ClassNotFound, candidate, options
            )
        ) is not None:
            return lexer
    fallback = NAME_LEXERS.get(_suffix(base))
    if fallback is None and "." not in base:
        fallback = shebang_lexer(first_line)
    return None if fallback is None else get_lexer_by_name(fallback, **options)


class _CmdState:
    __slots__ = ("at_command", "cases", "cond", "depth", "in_word", "pattern_next")

    def __init__(self) -> None:
        self.in_word = self.cond = self.pattern_next = False
        self.at_command = True
        self.depth = self.cases = 0


class _ShellComments:
    """Comments and here-document bodies of a shell script, by the shell's own rules.

    POSIX Shell Command Language, 2.3 Token Recognition, 2.4 Reserved Words and
    2.7.4 Here-Document
    (https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html):
    "If the previous character was part of a word, the current character shall
    be appended to that word"; only otherwise does "a '#'" start a comment that
    runs "up to, but excluding, the next <newline>". Quotes, $'...', parameter
    expansion, command substitution and arithmetic expansion belong to the word
    they sit in. A reserved word such as case, esac or [[ counts only as the
    first word of a command. A here-document "begins after the next NEWLINE
    token and continues until there is a line containing only the delimiter",
    the delimiter being the word after quote removal, leading tabs stripped for
    <<-, and several on one line are read in order. Bash additions, per the Bash
    reference manual (https://www.gnu.org/software/bash/manual/bash.html): a
    (( )) arithmetic command, whose << is a shift; [[ ]], where parentheses and
    << belong to the expression; <( ) and >( ) process substitution; $"...";
    and an ANSI-C quoted $'...' delimiter, read after its escapes.

    A construct left open at the end of the text (a quote, an expansion, a
    substitution, a here-document with no delimiter line) or an arithmetic
    expression with an unmatched ')' is one this reader got wrong or the shell
    rejects. It never hides the rest of the file: everything read from its start
    is dropped and reading starts again on the next line (a here-document's on
    its first body line), so the lines after it are read as code and a comment
    there is still found. A reader that searches for a closing character does so
    through _close, which loses the construct at the end of the text, and no
    position passes the end. A scan that still stops short of the end with
    nothing lost raises under STRICT (the tests); otherwise the rest of the text
    from where that scan began is read as plain lines, a line whose first
    non-blank character is '#' being a comment.
    """

    STRICT = False

    OPERATOR = frozenset(";&|<>()")
    COMMAND_BREAK = frozenset(";&|()")
    BLANK = frozenset(" \t")
    KEYWORD_END = frozenset(" \t\n;&|<>()")
    PRE_COMMAND = frozenset(
        ("!", "{", "do", "elif", "else", "if", "then", "time", "until", "while")
    )
    WORD = re.compile(r"[^\s;&|<>()\"'`$\\]*")
    ASSIGNMENT = re.compile(r"[A-Za-z_]\w*\+?=")
    DOUBLE_ESCAPE = re.compile(r'\\(["\\$`])')
    ANSI_ESCAPE = re.compile(r"\\(x[0-9A-Fa-f]{1,2}|[0-7]{1,3}|.)", re.DOTALL)
    ANSI_CHAR: ClassVar[dict[str, str]] = {
        "a": "\a",
        "b": "\b",
        "e": "\x1b",
        "E": "\x1b",
        "f": "\f",
        "n": "\n",
        "r": "\r",
        "t": "\t",
        "v": "\v",
        "\\": "\\",
        "'": "'",
        '"': '"',
        "?": "?",
    }

    def __init__(self, text: str):
        self.s = text
        self.i = 0
        self.n = len(text)
        self.spans: list[tuple[str, int, int]] = []
        self.pending: list[tuple[str, bool]] = []
        self.lost: tuple[int, int] | None = None

    def spans_sorted(self) -> list[tuple[str, int, int]]:
        at = 0
        if self.s.startswith("#!"):
            at = self._line_end(0)
            self.spans.append(("hashbang", 0, at))
        while True:
            self.i, self.pending, self.lost = at, [], None
            self._command(None, at)
            if self.lost is None:
                if self.i != self.n:
                    if self.STRICT:
                        raise RuntimeError(
                            f"shell scanner stopped at {self.i} of {self.n} with nothing lost"
                        )
                    self._line_comments(at)
                break
            start, resume = self.lost
            self.spans = [span for span in self.spans if span[1] < start]
            at = resume if resume > at else min(self._line_end(at) + 1, self.n)
        return sorted(self.spans, key=lambda span: span[1])

    def tokens(self) -> list:
        from pygments.token import Comment, String, Text

        kinds = {
            "hashbang": Comment.Hashbang,
            "comment": Comment.Single,
            "heredoc": String,
        }
        out, at = [], 0
        for kind, start, end in self.spans_sorted():
            if start > at:
                out.append((Text, self.s[at:start]))
            out.append((kinds[kind], self.s[start:end]))
            at = end
        if at < self.n:
            out.append((Text, self.s[at:]))
        return out

    def _line_end(self, at: int) -> int:
        end = self.s.find("\n", at)
        return self.n if end < 0 else end

    def _line_comments(self, at: int) -> None:
        self.spans = [span for span in self.spans if span[1] < at]
        while at < self.n:
            end = self._line_end(at)
            line = self.s[at:end]
            if line.lstrip(" \t").startswith("#"):
                self.spans.append(("comment", end - len(line.lstrip(" \t")), end))
            at = end + 1

    def _lose(self, start: int, resume: int | None = None) -> None:
        if resume is None:
            resume = self._line_end(start) + 1
        resume = min(resume, self.n)
        if self.lost is None or start < self.lost[0]:
            self.lost = (start, resume)
        self.i = self.n

    def _close(self, start: int, at: int, char: str, escapes: bool) -> int | None:
        """The offset past the first `char` from `at` (a backslash escaping the next
        character when `escapes`); at the end of the text, the construct opened at
        `start` is lost and None comes back."""
        while at < self.n:
            c = self.s[at]
            if c == char:
                return at + 1
            at += 2 if escapes and c == "\\" else 1
        self._lose(start)
        return None

    def _skip_escape(self) -> None:
        self.i = min(self.i + 2, self.n)

    def _step_redirect_or_op(self, c: str, state: _CmdState) -> bool:
        s = self.s
        if s.startswith("<<<", self.i):
            self.i, state.in_word = self.i + 3, False
        elif s.startswith(("<(", ">("), self.i):
            self.i += 2
            self._command(")", self.i - 2)
            state.in_word, state.at_command = True, False
        elif s.startswith("<<", self.i) and not state.cond:
            self._heredoc()
            state.in_word = False
        elif s.startswith("((", self.i) and state.at_command and not state.in_word:
            self.i += 2
            self._arithmetic(self.i - 2)
            state.at_command = False
        elif c in self.OPERATOR:
            state.depth += (c == "(") - (c == ")" and state.depth > 0)
            self.i, state.in_word = self.i + 1, False
            state.at_command = state.at_command or c in self.COMMAND_BREAK
        else:
            return False
        return True

    def _step_word(self, close: str | None, state: _CmdState) -> None:
        s = self.s
        if not state.in_word:
            matched = self.WORD.match(s, self.i)
            end = matched.end() if matched is not None else self.i
            word = (
                s[self.i : end] if end >= self.n or s[end] in self.KEYWORD_END else None
            )
            if state.at_command and word == "[[":
                state.cond = True
            elif state.cond and word == "]]":
                state.cond = False
            elif state.cond and word == "=~":
                self.i, state.pattern_next = end, True
                return
            elif state.at_command and close == ")" and word == "case":
                state.cases += 1
            elif state.at_command and state.cases and word == "esac":
                state.cases -= 1
            state.at_command = state.at_command and (
                word in self.PRE_COMMAND or bool(self.ASSIGNMENT.match(s, self.i))
            )
        self._word_part(quoted=False)
        state.in_word = True

    def _command(self, close: str | None, start: int) -> None:
        s, state = self.s, _CmdState()
        while self.i < self.n:
            c = s[self.i]
            if state.pattern_next and c not in self.BLANK:
                state.pattern_next = False
                if c not in "\n#":
                    self._pattern(self.i)
                    state.in_word = True
                    continue
            if c == close and (close == "`" or (state.depth == 0 and state.cases == 0)):
                self.i += 1
                return
            if c == "\n":
                self.i += 1
                state.in_word, state.at_command = False, True
                self._bodies()
            elif c in self.BLANK:
                self.i += 1
                state.in_word = False
            elif c == "#" and not state.in_word:
                end = self._line_end(self.i)
                if close == "`":
                    tick = s.find("`", self.i, end)
                    end = end if tick < 0 else tick
                self.spans.append(("comment", self.i, end))
                self.i = end
            elif c == "\\":
                state.in_word = state.in_word or s[self.i + 1 : self.i + 2] != "\n"
                self._skip_escape()
            elif not self._step_redirect_or_op(c, state):
                self._step_word(close, state)
        if close is not None:
            self._lose(start)

    def _pattern(self, start: int) -> None:
        """The regular expression after =~ in [[ ]]: one word in which ( and | are word
        characters and a parenthesized group, blanks included, runs to its matching )."""
        depth = 0
        while self.i < self.n:
            c = self.s[self.i]
            if depth == 0 and (c in self.BLANK or c in "\n;&<>"):
                return
            if c == "(":
                depth += 1
                self.i += 1
            elif c == ")":
                if depth == 0:
                    return
                depth -= 1
                self.i += 1
            else:
                self._word_part(quoted=False)
        if depth:
            self._lose(start)

    def _word_part(self, quoted: bool) -> None:
        c, start = self.s[self.i], self.i
        if c == "'" and not quoted:
            end = self._close(start, self.i + 1, "'", escapes=False)
            if end is not None:
                self.i = end
        elif c == '"':
            self.i += 1
            self._double(start)
        elif c == "$":
            self._dollar(quoted)
        elif c == "`":
            self.i += 1
            self._command("`", start)
        elif c == "\\":
            self._skip_escape()
        else:
            self.i += 1

    def _double(self, start: int) -> None:
        while self.i < self.n:
            if self.s[self.i] == '"':
                self.i += 1
                return
            self._word_part(quoted=True)
        self._lose(start)

    def _dollar(self, quoted: bool) -> None:
        s, start = self.s, self.i
        if s.startswith("$((", start):
            self.i += 3
            self._arithmetic(start)
        elif s.startswith("$(", start):
            self.i += 2
            self._command(")", start)
        elif s.startswith("${", start):
            self.i += 2
            self._braces(start)
        elif s.startswith("$'", start) and not quoted:
            end = self._close(start, start + 2, "'", escapes=True)
            if end is not None:
                self.i = end
        else:
            self.i += 1

    def _braces(self, start: int) -> None:
        while self.i < self.n:
            if self.s[self.i] == "}":
                self.i += 1
                return
            self._word_part(quoted=False)
        self._lose(start)

    def _arithmetic(self, start: int) -> None:
        depth = 0
        while self.i < self.n:
            if self.s.startswith("))", self.i) and depth == 0:
                self.i += 2
                return
            c = self.s[self.i]
            if c == ")" and depth == 0:
                break
            if c in "()":
                depth += 1 if c == "(" else -1
                self.i += 1
            else:
                self._word_part(quoted=False)
        self._lose(start)

    def _heredoc(self) -> None:
        s, start = self.s, self.i
        self.i += 2
        strip = s.startswith("-", self.i)
        self.i += strip
        while self.i < self.n and s[self.i] in self.BLANK:
            self.i += 1
        word = []
        while self.i < self.n and s[self.i] not in self.KEYWORD_END:
            c = s[self.i]
            if s.startswith('$"', self.i):
                self.i += 1
                continue
            ansi = s.startswith("$'", self.i)
            if ansi or c in "'\"":
                opened = self.i + ansi + 1
                end = self._close(start, opened, s[opened - 1], escapes=c != "'")
                if end is None:
                    return
                body = s[opened : end - 1]
                if ansi:
                    body = self._ansi(body)
                elif c == '"':
                    body = self.DOUBLE_ESCAPE.sub(r"\1", body)
                word.append(body)
                self.i = end
            elif c == "\\":
                word.append(s[self.i + 1 : self.i + 2])
                self._skip_escape()
            else:
                word.append(c)
                self.i += 1
        if word:
            self.pending.append(("".join(word), strip))

    def _ansi(self, body: str) -> str:
        def one(match: re.Match) -> str:
            code = match.group(1)
            if code[0] == "x" and len(code) > 1:
                return chr(int(code[1:], 16))
            if "0" <= code[0] <= "7":
                return chr(int(code, 8))
            return self.ANSI_CHAR.get(code, "\\" + code)

        return self.ANSI_ESCAPE.sub(one, body)

    def _bodies(self) -> None:
        for delimiter, strip in self.pending:
            start = self.i
            while self.i < self.n:
                end = self._line_end(self.i)
                line = self.s[self.i : end]
                self.i = min(end + 1, self.n)
                if (line.lstrip("\t") if strip else line) == delimiter:
                    break
            else:
                self.pending = []
                self._lose(start, start)
                return
            self.spans.append(("heredoc", start, self.i))
        self.pending = []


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
    sources = {"lines": None, "bytes": None, "complexity": None}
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
            sources["lines"] = sources["lines"] or "scc"
            sources["complexity"] = "scc"
        if g and g.get("lexed"):
            rec.setdefault("language", g["language"])
            rec.setdefault("comment_lines", g["comment_lines"])
            rec.setdefault("lines", g["lines"])
            rec["comment_bytes"] = g["comment_bytes"]
            sources["bytes"] = "pygments"
            sources["lines"] = sources["lines"] or "pygments"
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
    if sources["lines"] is None and not have_layer:
        return [], {
            "error": "neither scc nor pygments is available (install scc, or pip install pygments)"
        }
    return records, sources


def totals(records: list[dict], dedupe: bool) -> dict:
    chosen = records
    duplicates = 0
    if dedupe:
        by_hash: dict[str, dict] = {}
        for r in records:
            by_hash.setdefault(r["sha256"], r)
        chosen = list(by_hash.values())
        duplicates = len(records) - len(chosen)
    cl = sum(r.get("comment_lines", 0) for r in chosen)
    lines = sum(r.get("lines", 0) for r in chosen)
    cb = sum(r.get("comment_bytes", 0) for r in chosen)
    return {
        "files": len(chosen),
        "duplicate_copies_collapsed": duplicates,
        "comment_lines": cl,
        "lines": lines,
        "comment_ratio": round(cl / lines, 4) if lines else 0.0,
        "comment_bytes": cb,
        "approx_tokens": cb // 4,
        "unread_files": sum(1 for r in chosen if r.get("unread")),
    }


def by_language(records: list[dict]) -> list[dict]:
    agg: dict[str, dict] = defaultdict(
        lambda: {"files": 0, "comment_lines": 0, "lines": 0, "comment_bytes": 0}
    )
    for r in records:
        a = agg[r.get("language", "?")]
        a["files"] += 1
        a["comment_lines"] += r.get("comment_lines", 0)
        a["lines"] += r.get("lines", 0)
        a["comment_bytes"] += r.get("comment_bytes", 0)
    rows = [
        {
            "language": lang,
            **a,
            "comment_ratio": round(a["comment_lines"] / a["lines"], 4)
            if a["lines"]
            else 0.0,
        }
        for lang, a in agg.items()
    ]
    return sorted(rows, key=lambda r: (-r["comment_lines"], r["language"]))


def render(report: dict, top: int) -> str:
    out = []
    src = report["sources"]
    out.append(
        f"layers: lines={src.get('lines') or 'n/a'} bytes={src.get('bytes') or 'n/a (pip install pygments)'} "
        f"complexity={src.get('complexity') or 'n/a (install scc)'}"
    )
    for key, label in (("raw", "raw   "), ("deduped", "deduped")):
        t = report[key]
        out.append(
            f"{label}: files={t['files']} comment_lines={t['comment_lines']} lines={t['lines']} "
            f"ratio={t['comment_ratio']:.1%} comment_bytes={t['comment_bytes']} approx_tokens={t['approx_tokens']}"
            + (
                f" (collapsed {t['duplicate_copies_collapsed']} byte-identical copies)"
                if key == "deduped"
                else ""
            )
        )
    out.append("tokens are an estimate: comment_bytes / 4")
    unread = report["deduped"].get("unread_files", 0)
    if unread:
        out.append(
            f"NOTE: {unread} file(s) no analyzer could read are counted as 0 comments — "
            "the totals above are a floor, not a measurement, for those files"
        )
    out.append("")
    out.append("language\tfiles\tcomment_lines\tlines\tratio\tcomment_bytes")
    out.extend(
        f"{r['language']}\t{r['files']}\t{r['comment_lines']}\t{r['lines']}\t{r['comment_ratio']:.1%}\t{r['comment_bytes']}"
        for r in report["by_language"]
    )
    if top:
        out.append("")
        out.append(f"top {top} files by comment_lines (deduplicated)")
        seen: set[str] = set()
        shown = 0
        for r in sorted(
            report["files"], key=lambda r: (-r.get("comment_lines", 0), r["path"])
        ):
            if r["sha256"] in seen:
                continue
            seen.add(r["sha256"])
            out.append(f"{r.get('comment_lines', 0)}\t{r.get('lines', 0)}\t{r['path']}")
            shown += 1
            if shown >= top:
                break
    if "delta" in report:
        d = report["delta"]
        out.append("")
        out.append(
            f"delta vs baseline (deduped): comment_lines {d['comment_lines']:+d}, "
            f"comment_bytes {d['comment_bytes']:+d}, approx_tokens {d['approx_tokens']:+d}"
        )
    return "\n".join(out)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument(
        "paths",
        nargs="*",
        type=Path,
        help="files or directories; default: the current directory",
    )
    ap.add_argument(
        "--top", type=int, default=10, help="top-N files by comment lines (0 to omit)"
    )
    ap.add_argument(
        "--json",
        action="store_true",
        help="emit the full report as JSON (usable as a later --baseline)",
    )
    ap.add_argument(
        "--baseline",
        type=Path,
        help="a prior --json report to diff the deduplicated totals against",
    )
    ap.add_argument("--layer", choices=("auto", "scc", "pygments"), default="auto")
    args = ap.parse_args(argv)

    roots = args.paths or [Path()]
    for r in roots:
        if not r.exists():
            print(f"comment-census: no such path {r}", file=sys.stderr)
            return EXIT_USAGE
    try:
        code_ext = code_extensions()
    except (OSError, UnicodeDecodeError):
        print(
            f"comment-census: cannot read the extension list {CODE_EXT_FILE}",
            file=sys.stderr,
        )
        return EXIT_NO_EXTENSION_LIST
    files = tracked_files(roots, code_ext)
    records, sources = census(files, args.layer)
    if "error" in sources:
        print(f"comment-census: UNAVAILABLE: {sources['error']}", file=sys.stderr)
        return EXIT_NO_LAYER
    report = {
        "sources": sources,
        "raw": totals(records, dedupe=False),
        "deduped": totals(records, dedupe=True),
        "by_language": by_language(records),
        "files": records,
        "token_estimate": "comment_bytes / 4",
    }
    if args.baseline:
        try:
            base = json.loads(args.baseline.read_text(encoding="utf-8"))["deduped"]
        except (OSError, ValueError, KeyError) as exc:
            print(f"comment-census: baseline unreadable: {exc}", file=sys.stderr)
            return EXIT_USAGE
        cur = report["deduped"]
        report["delta"] = {
            k: cur[k] - base.get(k, 0)
            for k in ("comment_lines", "comment_bytes", "approx_tokens")
        }
    if args.json:
        print(json.dumps(report, indent=1, sort_keys=True))
    else:
        print(render(report, args.top))
    return 0


if __name__ == "__main__":
    sys.exit(main())
