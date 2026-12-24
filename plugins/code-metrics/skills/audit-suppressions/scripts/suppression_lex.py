# GENERATED from lib/suppression_lex.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Comment syntax for suppression-scan.py: a multi-language lexer, and each tool's directives."""

from __future__ import annotations

import functools
import re
from collections.abc import Iterator
from dataclasses import dataclass, field


@dataclass
class Segment:
    text: str
    doc: bool = False
    is_open: bool = False


def _empty_segments() -> list[Segment]:
    return []


@dataclass
class Line:
    code: str
    segments: list[Segment] = field(default_factory=_empty_segments)


@dataclass(frozen=True)
class Quote:
    opener: str
    closer: str
    escape: str = "\\"
    multiline: bool = False
    code_start: str = ""
    code_marks: str = ""

    @functools.cached_property
    def stops(self) -> re.Pattern[str]:
        """What ends a run of string text: the closer, the start of embedded code or an escape."""
        stops = [f"(?P<closer>{re.escape(self.closer)})"]
        if self.code_start:
            stops.append(f"(?P<code>{self.code_start})")
        if self.escape:
            stops.append(f"{re.escape(self.escape)}.?")
        return re.compile("|".join(stops))


def _quote(mark: str, escape: str = "\\", multiline: bool = False) -> Quote:
    return Quote(mark, mark, escape, multiline)


@dataclass(frozen=True)
class LineComment:
    mark: str
    separator: re.Pattern[str]
    preceded_by: re.Pattern[str] | None = None


def _any_of(chars: set[str]) -> re.Pattern[str]:
    return re.compile("[" + re.escape("".join(sorted(chars))) + "]")


@dataclass(frozen=True)
class Language:
    quotes: tuple[Quote, ...]
    comments: tuple[LineComment, ...]
    block: re.Pattern[str] | None = None
    long_string: re.Pattern[str] | None = None
    code_escape: str = ""
    comment_stop: re.Pattern[str] | None = None
    quotes_start_scalars: bool = False
    has_regex_literals: bool = False
    has_heredocs: bool = False

    def _token_chars(self) -> set[str]:
        chars = {quote.opener[0] for quote in self.quotes}
        chars.update(comment.mark[0] for comment in self.comments)
        if self.block is not None:
            chars.add(self.block.pattern[0])
        if self.long_string is not None:
            chars.add("[")
        if self.code_escape:
            chars.add(self.code_escape)
        return chars

    @functools.cached_property
    def token_starts(self) -> re.Pattern[str]:
        """The characters that can start a string, a comment, an escape or a regex literal."""
        return _any_of(self._token_chars())

    @functools.cached_property
    def nested_token_starts(self) -> re.Pattern[str]:
        """The same characters, with those that open or close code embedded in a string."""
        return _any_of(
            self._token_chars().union(*(quote.code_marks for quote in self.quotes))
        )


@dataclass
class LexState:
    block: str | None = None
    string: Quote | None = None
    fence: str | None = None
    doc: bool = False
    nested: list[tuple[Quote, int]] = field(default_factory=list[tuple[Quote, int]])


HASH = LineComment("#", re.compile("#"))
SPACED_HASH = LineComment("#", re.compile("#"), re.compile(r"\s"))
SHELL_HASH = LineComment("#", re.compile("#"), re.compile(r"[\s;|&(]"))
SLASH = LineComment("//", re.compile(r"(?<=\S)\s+//"))
DASH = LineComment("--", re.compile(r"(?<=\S)\s+--"))
C_BLOCK = re.compile(r"/\*")
DOUBLE = _quote('"')
SINGLE = _quote("'")
RAW_SINGLE = _quote("'", escape="")
TRIPLE_DOUBLE = _quote('"""', multiline=True)
TRIPLE = (TRIPLE_DOUBLE, _quote("'''", multiline=True))
RAW_TRIPLE = _quote("'''", escape="", multiline=True)
TEMPLATE = Quote("`", "`", multiline=True, code_start=r"\$\{", code_marks="{}")
SUBSTITUTION = r"(?!(?<=')\$\((?='))\$\("
C_FAMILY = Language((DOUBLE, SINGLE), (SLASH,), C_BLOCK)
LANGUAGES = {
    "clike-js": Language(
        (TEMPLATE, DOUBLE, SINGLE),
        (SLASH,),
        C_BLOCK,
        comment_stop=re.compile("[" + chr(0x2028) + chr(0x2029) + "]"),
        has_regex_literals=True,
    ),
    "python": Language((*TRIPLE, DOUBLE, SINGLE), (HASH,)),
    "shell": Language(
        (
            Quote("$'", "'", multiline=True),
            Quote('"', '"', multiline=True, code_start=SUBSTITUTION, code_marks="()"),
            _quote("'", escape="", multiline=True),
        ),
        (SHELL_HASH,),
        code_escape="\\",
        has_heredocs=True,
    ),
    "csharp": C_FAMILY,
    "java": C_FAMILY,
    "go": Language(
        (_quote("`", escape="", multiline=True), DOUBLE, SINGLE), (SLASH,), C_BLOCK
    ),
    "powershell": Language(
        (
            Quote('@"', '"@', escape="", multiline=True),
            Quote("@'", "'@", escape="", multiline=True),
            _quote('"', escape="`", multiline=True),
            _quote("'", escape="", multiline=True),
        ),
        (HASH,),
        re.compile("<#"),
        code_escape="`",
    ),
    "ruby": Language(
        (_quote('"', multiline=True), _quote("'", multiline=True)),
        (HASH,),
        code_escape="\\",
    ),
    "lua": Language(
        (DOUBLE, SINGLE),
        (DASH,),
        re.compile(r"--\[(?P<level>=*)\["),
        long_string=re.compile(r"\[(?P<level>=*)\["),
    ),
    "yaml": Language((DOUBLE, RAW_SINGLE), (SPACED_HASH,), quotes_start_scalars=True),
    "toml": Language((TRIPLE_DOUBLE, RAW_TRIPLE, DOUBLE, RAW_SINGLE), (HASH,)),
    "hcl": Language((DOUBLE,), (HASH, SLASH), C_BLOCK),
    "dockerfile": Language((DOUBLE, SINGLE), (SPACED_HASH,), quotes_start_scalars=True),
}
SCALAR_STARTERS = frozenset(":-[{,")
REGEX_CONTEXT = 32
REGEX_PRECEDER = re.compile(r"(?:^|=>|[(\[,=:!?&|;{}~+-]|\b(?:return|throw|case))\s*$")
REGEX_LITERAL = re.compile(r"/(?:\\.|\[(?:\\.|[^\]\\])*\]|[^/\\\[])+/")
HEREDOC = re.compile(
    r"(?<!<)<<(?P<dash>-?)[ \t]*"
    r"""(?:'(?P<single>[^']+)'|"(?P<double>[^"]+)"|(?P<bare>[^\s;&|<>()"'`]+))"""
)
MARKDOWN_SPECIAL = re.compile(r"`|<!--")


def _block_closer(opened: re.Match[str]) -> str:
    if opened.group() == "/*":
        return "*/"
    return "#>" if opened.group() == "<#" else f"]{opened['level']}]"


class _LineLexer:
    def __init__(self, line: str, language: Language, state: LexState) -> None:
        self.line = line
        self.language = language
        self.state = state
        self.at = 0
        self.code: list[str] = []
        self.segments: list[Segment] = []
        self.has_unclosed_regex = False

    def read(self) -> Line:
        self._resume()
        while self.at < len(self.line):
            starts = (
                self.language.nested_token_starts
                if self.state.nested
                else self.language.token_starts
            )
            found = starts.search(self.line, self.at)
            start = found.start() if found else len(self.line)
            self.code.append(self.line[self.at : start])
            self.at = start
            if found and not self._read_token():
                self.code.append(self.line[start])
                self.at += 1
        return Line("".join(self.code), self.segments)

    def _resume(self) -> None:
        if self.state.block:
            self._read_block(self.state.block, 0)
        elif self.state.string:
            quote, self.state.string = self.state.string, None
            self._read_string(quote)

    def _read_token(self) -> bool:
        return (
            self._leave_nested_code()
            or self._skip_escape()
            or self._start_block()
            or self._start_line_comment()
            or self._start_long_string()
            or self._start_string()
            or self._skip_regex_literal()
        )

    def _read_string(self, quote: Quote) -> None:
        start = self.at
        found = next(
            (m for m in quote.stops.finditer(self.line, start) if m.lastgroup), None
        )
        if found is None:
            self.code.append(" " * (len(self.line) - start))
            self.at = len(self.line)
            if quote.multiline:
                self.state.string = quote
            return
        self.code.append(" " * (found.start() - start) + found.group())
        self.at = found.end()
        if found.lastgroup == "code":
            self.state.nested.append((quote, 0))

    def _leave_nested_code(self) -> bool:
        if not self.state.nested:
            return False
        quote, depth = self.state.nested[-1]
        char = self.line[self.at]
        if char not in quote.code_marks:
            return False
        self.code.append(char)
        self.at += 1
        depth += 1 if char == quote.code_marks[0] else -1
        if depth >= 0:
            self.state.nested[-1] = (quote, depth)
        else:
            self.state.nested.pop()
            self._read_string(quote)
        return True

    def _skip_escape(self) -> bool:
        if self.line[self.at] != self.language.code_escape:
            return False
        escaped = self.line[self.at : self.at + 2]
        self.code.append(" " * len(escaped))
        self.at += len(escaped)
        return True

    def _start_block(self) -> bool:
        block = self.language.block
        opened = block.match(self.line, self.at) if block else None
        if opened is None:
            return False
        closer = _block_closer(opened)
        self.state.doc = self.line.startswith("/**", self.at) and (
            not self.line.startswith("/**/", self.at)
        )
        self._read_block(closer, opened.end())
        return True

    def _read_block(self, closer: str, start: int) -> None:
        end = self.line.find(closer, start)
        text = self.line[start:] if end < 0 else self.line[start:end]
        self.segments.append(Segment(text, self.state.doc))
        self.state.block = closer if end < 0 else None
        self.at = len(self.line) if end < 0 else end + len(closer)
        if end >= 0:
            self.state.doc = False

    def _start_line_comment(self) -> bool:
        comment = next(
            (
                c
                for c in self.language.comments
                if self.line.startswith(c.mark, self.at)
                and (
                    c.preceded_by is None
                    or self.at == 0
                    or c.preceded_by.match(self.line[self.at - 1])
                )
            ),
            None,
        )
        if comment is None:
            return False
        comment_stop = self.language.comment_stop
        stop = comment_stop.search(self.line, self.at) if comment_stop else None
        end = stop.start() if stop else len(self.line)
        doc = self.line.startswith("///", self.at) and (
            not self.line.startswith("////", self.at)
        )
        text = self.line[self.at + len(comment.mark) : end]
        self.segments.extend(
            Segment(part, doc) for part in comment.separator.split(text)
        )
        self.at = end
        return True

    def _start_long_string(self) -> bool:
        long_string = self.language.long_string
        opened = long_string.match(self.line, self.at) if long_string else None
        if opened is None:
            return False
        self.code.append(opened.group())
        self.at = opened.end()
        self._read_string(
            Quote(opened.group(), _block_closer(opened), escape="", multiline=True)
        )
        return True

    def _start_string(self) -> bool:
        quote = next(
            (
                q
                for q in self.language.quotes
                if self.line.startswith(q.opener, self.at)
            ),
            None,
        )
        if quote is None or (
            self.language.quotes_start_scalars and not self._is_at_scalar_start()
        ):
            return False
        self.code.append(quote.opener)
        self.at += len(quote.opener)
        self._read_string(quote)
        return True

    def _is_at_scalar_start(self) -> bool:
        before = self.at - 1
        while before >= 0 and self.line[before].isspace():
            before -= 1
        return before < 0 or self.line[before] in SCALAR_STARTERS

    def _skip_regex_literal(self) -> bool:
        if (
            not self.language.has_regex_literals
            or self.line[self.at] != "/"
            or self.has_unclosed_regex
        ):
            return False
        before = self.line[max(self.at - REGEX_CONTEXT, 0) : self.at]
        if not REGEX_PRECEDER.search(before):
            return False
        literal = REGEX_LITERAL.match(self.line, self.at)
        if literal is None:
            self.has_unclosed_regex = True
            return False
        self.code.append(" " * len(literal.group()))
        self.at = literal.end()
        return True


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
            i = (i if close < 0 else close) + len(run)
            result.code += run
            continue
        end = line.find("-->", i + 4)
        if end < 0:
            result.segments.append(Segment(line[i + 4 :], is_open=True))
            state.block = "-->"
            return result
        result.segments.append(Segment(line[i + 4 : end]))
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
    if fence and not state.block:
        state.fence = fence.group(1)
        return Line("")
    result = Line("")
    i = 0
    if state.block:
        end = line.find("-->")
        if end < 0:
            result.segments.append(Segment(line, is_open=True))
            return result
        result.segments.append(Segment(line[:end]))
        state.block = None
        i = end + 3
    return _markdown_body(line, i, state, result)


def _last_heredoc_line(lines: list[str], index: int, code: str) -> int:
    last = index
    for opened in HEREDOC.finditer(lines[index]):
        if not code.startswith("<<", opened.start()):
            continue
        word = opened["single"] or opened["double"] or opened["bare"].replace("\\", "")
        for at in range(last + 1, len(lines)):
            text = lines[at].lstrip("\t") if opened["dash"] else lines[at]
            if text == word:
                last = at
                break
    return last


def lex_lines(lines: list[str], kind: str) -> Iterator[Line]:
    """Each line's code, with string contents blanked in place, and its comments."""
    state = LexState()
    language = LANGUAGES.get(kind)
    heredoc_end = -1
    for index, line in enumerate(lines):
        if index <= heredoc_end:
            yield Line(line)
            continue
        if language is None:
            yield _markdown(line, state)
            continue
        lexed = _LineLexer(line, language, state).read()
        if language.has_heredocs and "<<" in lexed.code:
            heredoc_end = _last_heredoc_line(lines, index, lexed.code)
        yield lexed


JS = ("clike-js",)
PYTHON = ("python",)
LUA = ("lua",)
YAML = ("yaml",)
IAC_KINDS = ("yaml", "hcl", "dockerfile")
ANALYZED_KINDS = (
    *JS,
    *PYTHON,
    *LUA,
    *IAC_KINDS,
    "shell",
    "csharp",
    "go",
    "java",
    "ruby",
    "powershell",
)
TEXT_KINDS = (*ANALYZED_KINDS, "toml", "markdown")

LEAD = r"/?[\s*#]*"
RULE = r"[\w./-]+"
RULES = rf"{RULE}(?:\s*,\s*{RULE})*"
BRACKET_RULES = r"\s*\[(?P<r>[^\]]*)\]"
EQUALS_RULES = rf"\s*=\s*(?P<r>{RULES})"
COLON_RULES = rf"\s*:\s*(?P<r>{RULES})"
EXPIRING_RULES = rf"{COLON_RULES}(?::exp:[0-9-]+)?"
NOQA = "[Nn][Oo][Qq][Aa]"
NOQA_RULES = r"\s*:\s*(?P<r>[A-Z]+[0-9]+(?:[\s,]+[A-Z]+[0-9]+)*)"
NO_RULES = "(?!)"
SHELL_WORD = r"""(?:"[^"]*"|'[^']*'|[^\s"'])*"""
BIOME_RULE = r"[\w/-]+(?:\([^)]*\))?"
MARKDOWNLINT_RULE = r"(?!--)[\w-]+(?![\w:-])"


@dataclass(frozen=True)
class CommentMarker:
    """A directive that heads a comment.

    `literal` is lower-case text in every spelling of it. `rule_list` is None when the tool's
    syntax cannot name a rule; `rule` picks each rule out of the text `rule_list` matched. A tool
    with `reads_whole_comment` takes words after the directive as part of it.
    """

    tool: str
    kinds: tuple[str, ...]
    literal: str
    directive: str
    rule_list: str | None = None
    lead: str = LEAD
    rule: str = r"[^\s,]+"
    reads_whole_comment: bool = False

    @functools.cached_property
    def pattern(self) -> re.Pattern[str]:
        return re.compile(rf"{self.lead}(?:{self.directive})(?![\w-])")

    def split(self, text: str) -> tuple[list[str], str]:
        """The rule ids at the start of `text`, and the text after them."""
        found = re.match(self.rule_list, text) if self.rule_list else None
        if found is None:
            return [], text
        lists: list[str] = re.findall(self.rule, found["r"])
        names = [name for names in lists for name in re.split(r"[\s,]+", names) if name]
        return names, text[found.end() :]


COMMENT_MARKERS = (
    CommentMarker(
        "eslint",
        JS,
        "eslint-disable",
        r"eslint-disable(?:-next-line|-line)?",
        r"\s+(?P<r>(?!--)[^\s,]+(?:\s*,\s*[^\s,]+)*?)(?=\s+--|\s*$)",
    ),
    CommentMarker("typescript", JS, "@ts-", r"@ts-(?:ignore|expect-error|nocheck)"),
    CommentMarker(
        "biome",
        JS,
        "biome-ignore",
        r"biome-ignore(?:-all|-start)?",
        rf"\s+(?P<r>{BIOME_RULE}(?:\s+{BIOME_RULE})*)(?=\s*(?::|$))",
    ),
    CommentMarker(
        "istanbul", JS, "istanbul", r"istanbul\s+ignore\s+(?:if|else|next|file)"
    ),
    CommentMarker("c8", JS, "c8", r"c8\s+ignore\s+(?:next|start)"),
    CommentMarker(
        "stryker",
        JS,
        "stryker",
        r"Stryker\s+disable(?:\s+next-line)?",
        r"\s+(?P<r>\w+(?:\s*,\s*\w+)*)",
    ),
    CommentMarker("ruff", PYTHON, "ruff", rf"ruff\s*:\s*{NOQA}", NOQA_RULES),
    CommentMarker(
        "ruff",
        PYTHON,
        "ruff",
        r"ruff\s*:\s*(?:file-ignore|ignore|disable)",
        BRACKET_RULES,
    ),
    CommentMarker("flake8", PYTHON, "flake8", rf"flake8\s*:\s*{NOQA}", NOQA_RULES),
    CommentMarker("noqa", PYTHON, "noqa", NOQA, NOQA_RULES),
    CommentMarker("mypy", PYTHON, "ignore", r"type\s*:\s*ignore", BRACKET_RULES),
    CommentMarker(
        "mypy",
        PYTHON,
        "mypy",
        r"mypy\s*:\s*ignore-errors",
        NO_RULES,
        reads_whole_comment=True,
    ),
    CommentMarker(
        "mypy",
        PYTHON,
        "mypy",
        r"mypy\s*:\s*disable-error-code",
        rf'\s*=\s*"?(?P<r>{RULES})"?',
        reads_whole_comment=True,
    ),
    CommentMarker("ty", PYTHON, "ignore", r"ty\s*:\s*ignore", BRACKET_RULES),
    CommentMarker("pyright", PYTHON, "pyright", r"pyright\s*:\s*ignore", BRACKET_RULES),
    CommentMarker(
        "pylint",
        PYTHON,
        "pylint",
        r"pylint\s*:\s*(?:disable(?:-next|-line)?|skip-file)",
        EQUALS_RULES,
    ),
    CommentMarker(
        "coverage.py",
        PYTHON,
        "pragma",
        r"(?:pragma|PRAGMA)[:\s]?\s*(?:no|NO)\s*(?:cover|COVER|branch|BRANCH)\w*",
    ),
    CommentMarker(
        "bandit", PYTHON, "nosec", "nosec", r":?\s*(?P<r>B[0-9]+(?:\s*,\s*B[0-9]+)*)"
    ),
    CommentMarker(
        "gosec", ("go",), "nosec", "nosec", r"\s*(?P<r>G[0-9]+(?:[\s,]+G[0-9]+)*)"
    ),
    CommentMarker(
        "shellcheck",
        ("shell",),
        "shellcheck",
        rf"shellcheck(?=(?:\s+[\w-]+={SHELL_WORD})*?\s+disable\s*=)",
        rf"(?P<r>(?:\s+[\w-]+\s*=\s*(?:{RULES}|{SHELL_WORD}))+)",
        rule=rf"\sdisable\s*=\s*[\"']?({RULES})",
    ),
    CommentMarker(
        "golangci-lint",
        ("go",),
        "nolint",
        "nolint",
        r":(?P<r>[\w-]+(?:,[\w-]+)*)",
        lead="",
    ),
    CommentMarker(
        "selene",
        LUA,
        "selene",
        r"#?\s*selene\s*:\s*allow",
        r"\s*\((?P<r>[^)]*)\)",
        lead=r"\s*",
    ),
    CommentMarker(
        "stylua",
        LUA,
        "stylua",
        r"stylua: ignore(?: start)?(?=\s*$)",
        lead=r"\s*",
        reads_whole_comment=True,
    ),
    CommentMarker(
        "markdownlint",
        ("markdown",),
        "markdownlint-disable",
        r"(?i:markdownlint-disable(?:-line|-next-line|-file)?)",
        rf"\s+(?P<r>{MARKDOWNLINT_RULE}(?:\s+{MARKDOWNLINT_RULE})*)",
    ),
    CommentMarker(
        "rubocop",
        ("ruby",),
        "rubocop",
        r"rubocop\s*:\s*(?:disable|todo)",
        rf"\s+(?P<r>{RULES})",
    ),
    CommentMarker(
        "yamllint",
        YAML,
        "yamllint",
        r"yamllint\s+disable(?:-line|-file)?",
        r"(?P<r>(?:\s+rule:[\w-]+)+)",
        rule=r"rule:([\w-]+)",
        reads_whole_comment=True,
    ),
    CommentMarker("zizmor", YAML, "zizmor", r"zizmor\s*:\s*ignore", BRACKET_RULES),
    CommentMarker(
        "hadolint",
        ("dockerfile",),
        "hadolint",
        r"hadolint\s+(?:global\s+)?ignore",
        EQUALS_RULES,
    ),
    CommentMarker("checkov", IAC_KINDS, "checkov", r"checkov\s*:\s*skip", EQUALS_RULES),
    CommentMarker("trivy", IAC_KINDS, "trivy", r"trivy\s*:\s*ignore", EXPIRING_RULES),
    CommentMarker(
        "tfsec", ("hcl", "yaml"), "tfsec", r"tfsec\s*:\s*ignore", EXPIRING_RULES
    ),
    CommentMarker("semgrep", ANALYZED_KINDS, "nosemgrep", "nosemgrep", COLON_RULES),
    CommentMarker(
        "ast-grep", ANALYZED_KINDS, "ast-grep-ignore", "ast-grep-ignore", COLON_RULES
    ),
    CommentMarker(
        "typos",
        TEXT_KINDS,
        "spellchecker:",
        r"spellchecker:(?:off|disable-line|ignore-next-line)",
        reads_whole_comment=True,
    ),
    CommentMarker(
        "editorconfig-checker",
        TEXT_KINDS,
        "editorconfig-checker-disable",
        r"editorconfig-checker-disable(?:-line|-next-line|-file)?",
    ),
)
KIND_MARKERS = {
    kind: tuple(m for m in COMMENT_MARKERS if kind in m.kinds) for kind in TEXT_KINDS
}

EVERY_RULE = re.compile(
    r"all|default|(?:SC)?\d+-(?:SC)?\d+|(?:lint|assist)(?:/\w+)?", re.IGNORECASE
)

TOOL_COMMENT = re.compile(
    rf"{LEAD}(?:"
    r"shellcheck\s+[\w-]+="
    r"|eslint-(?:enable|env)\b|eslint\s+[\w/@-]+\s*:"
    r"|@ts-\w"
    r"|prettier-ignore|biome-ignore"
    r"|(?:pylint|rubocop|isort|cspell|spellchecker|pyright|mypy|ruff|flake8|ty|selene|stylua)\s*:"
    r"|fmt\s*:\s*(?:off|on|skip)\b"
    r"|typed?\s*:"
    r"|go:\w|\+build\b"
    r"|markdownlint-|editorconfig-checker-"
    r"|yamllint\s+enable\b"
    r"|Stryker\s+restore\b"
    r"|(?:istanbul|c8)\s+ignore\b"
    r"|frozen_string_literal\s*:"
    r"|-\*-|vim?\s*:"
    r"|(?:file)?(?:en)?coding\s*[:=]\s*[-\w.]+"
    r")"
)
