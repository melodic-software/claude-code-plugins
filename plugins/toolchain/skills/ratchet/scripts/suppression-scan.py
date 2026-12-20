# GENERATED from lib/suppression-scan.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Find lint, type-checker, coverage, mutation-testing and security-scanner suppressions in source files and say which carry a reason.

Usage:
  suppression-scan.py [options] [--] [<path>...]

With no option the output is a JSON array, one object per suppression, sorted
by file then line: `file`, `line`, `tool`, `rules` (the rule ids the line
names), `justified` and `reason` (the reason text, or null).

A suppression is justified when it carries a reason and, for a tool
whose syntax can name a rule, at least one rule id. TypeScript's directives
cannot name an error, so a reason alone justifies them. Where the tool has no
reason slot of its own (TypeScript, markdownlint, Java annotations, and most
comment pragmas), a further comment on the same line is the reason. A
directive with no reason on its line (a comment directive, a C# `#pragma` or a
C# or Java attribute) takes the comment lines directly above it as its reason:
an unbroken run of comment-only lines that holds no directive, ending on the
line before it. A blank line, a code line, a directive line, a shebang,
another tool's instruction comment (`# shellcheck source=...`,
`# -*- coding: ... -*-`) or, in C# and Java, a documentation comment line
(`///`, or a `/** ... */` block) ends the run, and a documentation comment is
never a reason: it documents the member, not the suppression.

Options:
  --diff <base>              report only lines that `git diff <base>...HEAD` adds,
                             read from HEAD; renames are followed, so a renamed
                             file's existing lines are not reported
  --count                    print `suppressions=<n>` and `unjustified=<n>`
                             (plus `correctness=<n>` with --correctness-rules)
                             instead of the JSON array
  --correctness-rules <file> one rule id per line (`#` comments and blank lines
                             ignored); each record gains `correctness`, true when
                             it names a listed rule (compared case-insensitively)
  --paths-from <file>        read paths from <file>, one per line, in addition
                             to any on the command line
  --exclude <glob>           skip every file the gitignore-style glob matches,
                             compared with its repository-relative path; repeat
                             the option for more globs
  --exclude-from <file>      read globs from <file>, one per line (blank lines
                             ignored), in addition to any --exclude
  --unread-to <file>         write to <file>, one per line and sorted, each text
                             file in scope whose language the scanner has no
                             kind for, so a caller can name what was not read;
                             a binary file is not listed. Stdout is unchanged
  --help                     print this text

Globs: `*` and `?` stay within one path segment, `**` as a whole segment spans
any number of them, `[...]` is a character class; a glob with no `/` matches
the basename at any depth, one with a `/` is anchored at the root, and a
trailing `/` names a directory and everything under it. Globs are matched
against the paths reported, so a caller that freezes a count passes its resolved
paths and its `scope.exclude` globs, and the scanner reads no configuration.

Paths: a file is scanned; a directory is expanded through `git ls-files`
(tracked plus untracked files that are not ignored) inside a repository, or
walked outside one. With no path, the whole repository is scanned, or the
working directory outside one. Under --diff, paths only narrow the changed
files. Inside a repository every reported path is relative to its top level.

The scanner is read-only: it reads git and the files it is given, and nothing
else. A file name is only ever passed to git as one argument after `--`, with
pathspec magic turned off.

Exit 0 on success; 2 for a usage error or an input that cannot be read, with
nothing printed on stdout.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from concurrent.futures.process import BrokenProcessPool
from dataclasses import dataclass, field
from typing import Any

MIN_PYTHON = (3, 11)


EXTENSIONS = {
    ext: kind
    for spec in (
        "clike-js:js,jsx,mjs,cjs,ts,tsx,mts,cts,vue,svelte python:py,pyi"
        " shell:sh,bash,ksh,bats csharp:cs go:go powershell:ps1,psm1,psd1"
        " markdown:md,markdown ruby:rb,rake,gemspec java:java"
        " yaml:yml,yaml hcl:tf,tfvars,hcl dockerfile:dockerfile"
    ).split()
    for kind, exts in (spec.split(":"),)
    for ext in exts.split(",")
}
BASENAMES = {"Gemfile": "ruby", "Rakefile": "ruby", "Dockerfile": "dockerfile"}
SHEBANGS = (
    (re.compile(r"\b(?:bash|ksh|sh)\b"), "shell"),
    (re.compile(r"\bpython[0-9.]*\b"), "python"),
    (re.compile(r"\bpwsh\b"), "powershell"),
    (re.compile(r"\bruby\b"), "ruby"),
    (re.compile(r"\bnode\b"), "clike-js"),
)


def kind_by_name(path: str) -> tuple[bool, str | None]:
    name = os.path.basename(path)
    if name in BASENAMES:
        return True, BASENAMES[name]
    if name.startswith("Dockerfile."):
        return True, "dockerfile"
    stem, dot, ext = name.rpartition(".")
    if dot and stem:
        return True, EXTENSIONS.get(ext.lower())
    return False, None


def kind_of(path: str, first_line: str) -> str | None:
    decided, kind = kind_by_name(path)
    if decided:
        return kind
    if first_line.startswith("#!"):
        for pattern, kind in SHEBANGS:
            if pattern.search(first_line):
                return kind
    return None


@dataclass
class Segment:
    opener: str
    text: str
    doc: bool = False


@dataclass
class Line:
    code: str
    segments: list[Segment] = field(default_factory=list)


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


MULTILINE_QUOTES = {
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


SPECIAL: dict[str, re.Pattern[str]] = {}
MARKDOWN_SPECIAL = re.compile(r"`|<!--")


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
        if line.startswith("<!--", i):
            end = line.find("-->", i + 4)
            if end < 0:
                result.segments.append(Segment("<!--", line[i + 4 :]))
                state.block = "-->"
                return result
            result.segments.append(Segment("<!--", line[i + 4 : end]))
            i = end + 3
    return result


def lex(line: str, kind: str, state: LexState) -> Line:
    if kind == "markdown":
        return _markdown(line, state)
    quotes = _quotes(kind)
    code: list[str] = []
    result = Line("")
    i = 0
    if state.string:
        end = _close_string(line, 0, state.string, kind, code)
        if end < 0:
            return Line("".join(code))
        state.string = None
        i = end
    if state.block:
        end = line.find(state.block)
        if end < 0:
            result.segments.append(Segment("", line, state.doc))
            return result
        result.segments.append(Segment("", line[:end], state.doc))
        i = end + len(state.block)
        state.block = None
        state.doc = False
    special = SPECIAL.get(kind) or SPECIAL.setdefault(kind, _special(kind))
    while i < len(line):
        found = special.search(line, i)
        if not found:
            code.append(line[i:])
            break
        code.append(line[i : found.start()])
        i = found.start()
        ch = line[i]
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
        if kind in SLASH_KINDS and line.startswith("//", i):
            # `//nolint:x // reason` is one directive and one reason.
            doc = line.startswith("///", i) and not line.startswith("////", i)
            for part in re.split(r"(?<=\S)\s+//", line[i + 2 :]):
                result.segments.append(Segment("//", part, doc))
            break
        if kind in SLASH_KINDS and line.startswith("/*", i):
            end = line.find("*/", i + 2)
            doc = line.startswith("/**", i) and end != i + 2
            if end < 0:
                result.segments.append(Segment("/*", line[i + 2 :], doc))
                state.block = "*/"
                state.doc = doc
                break
            result.segments.append(Segment("/*", line[i + 2 : end], doc))
            i = end + 2
            continue
        if kind == "powershell" and line.startswith("<#", i):
            end = line.find("#>", i + 2)
            if end < 0:
                result.segments.append(Segment("#", line[i + 2 :]))
                state.block = "#>"
                break
            result.segments.append(Segment("#", line[i + 2 : end]))
            i = end + 2
            continue
        if kind in HASH_KINDS and ch == "#":
            if (
                kind in ("shell", "yaml", "dockerfile")
                and i > 0
                and not line[i - 1].isspace()
                and (kind in ("yaml", "dockerfile") or line[i - 1] not in ";|&(")
            ):
                code.append(ch)
                i += 1
                continue
            for part in line[i + 1 :].split("#"):
                result.segments.append(Segment("#", part))
            break
        if kind in HASH_KINDS and ch == "\\":
            escaped = line[i : i + 2]
            code.append(" " * len(escaped))
            i += len(escaped)
            continue
        code.append(ch)
        i += 1
    result.code = "".join(code)
    return result


RULE_LIST = r"[^\s,]+(?:\s*,\s*[^\s,]+)*"


@dataclass(frozen=True)
class CommentMarker:
    tool: str
    kinds: tuple[str, ...]
    pattern: re.Pattern[str]
    names_rules: bool
    rules: re.Pattern[str] | None
    token: re.Pattern[str] | None = None


def _m(
    tool: str,
    kinds: tuple[str, ...],
    pattern: str,
    rules: str | None = None,
    **options: Any,
) -> CommentMarker:
    unknown = set(options) - {"names_rules", "lead", "anywhere"}
    if unknown:
        raise TypeError(
            f"_m() got unexpected keyword arguments: {', '.join(sorted(unknown))}"
        )
    return CommentMarker(
        tool,
        kinds,
        re.compile(options.get("lead", r"\s*\*?\s*") + pattern),
        options.get("names_rules", True),
        re.compile(rules) if rules else None,
        re.compile(pattern) if options.get("anywhere", False) else None,
    )


SEMGREP_KINDS = tuple(
    "clike-js python shell csharp go java ruby powershell yaml hcl dockerfile".split()
)
ALL_COMMENT_KINDS = (*SEMGREP_KINDS, "markdown")
IAC_KINDS = ("yaml", "hcl", "dockerfile")
IAC_RULES = r"[A-Za-z0-9_.\-]+(?:\s*,\s*[A-Za-z0-9_.\-]+)*"

COMMENT_MARKERS = (
    _m(
        "eslint",
        ("clike-js",),
        r"eslint-disable(?:-next-line|-line)?\b",
        r"\s+(?P<r>[^\s,]+(?:\s*,\s*[^\s,]+)*?)(?=\s+--|\s*$)",
    ),
    _m(
        "typescript",
        ("clike-js",),
        r"@ts-(?:ignore|expect-error|nocheck)\b",
        names_rules=False,
    ),
    _m(
        "ruff",
        ("python",),
        r"ruff\s*:\s*noqa\b",
        r"\s*:\s*(?P<r>[A-Z]+[0-9]+(?:\s*,\s*[A-Z]+[0-9]+)*)",
    ),
    _m(
        "noqa",
        ("python",),
        r"noqa\b",
        r"\s*:\s*(?P<r>[A-Z]+[0-9]+(?:[\s,]+[A-Z]+[0-9]+)*)",
    ),
    _m("mypy", ("python",), r"type\s*:\s*ignore\b", r"\[(?P<r>[^\]]*)\]"),
    _m("pyright", ("python",), r"pyright\s*:\s*ignore\b", r"\[(?P<r>[^\]]*)\]"),
    _m(
        "pylint",
        ("python",),
        r"pylint\s*:\s*disable(?:-next|-line)?\b",
        r"\s*=\s*(?P<r>[\w-]+(?:\s*,\s*[\w-]+)*)",
    ),
    _m(
        "shellcheck",
        ("shell",),
        r"shellcheck\s+disable\b",
        r"\s*=\s*(?P<r>[\w-]+(?:\s*,\s*[\w-]+)*)",
    ),
    _m("golangci-lint", ("go",), r"nolint\b", r":(?P<r>[\w-]+(?:,[\w-]+)*)", lead=""),
    _m(
        "markdownlint",
        ("markdown",),
        r"markdownlint-disable(?:-line|-next-line|-file)?\b",
        r"\s+(?P<r>[\w-]+(?:\s+(?!--)[\w-]+)*)",
    ),
    _m(
        "rubocop",
        ("ruby",),
        r"rubocop\s*:\s*(?:disable|todo)\b",
        r"\s+(?P<r>[\w/]+(?:\s*,\s*[\w/]+)*)",
    ),
    _m(
        "istanbul",
        ("clike-js",),
        r"istanbul\s+ignore\s+(?:if|else|next|file)\b",
        names_rules=False,
    ),
    _m("c8", ("clike-js",), r"c8\s+ignore\s+(?:next|start)\b", names_rules=False),
    _m(
        "coverage.py",
        ("python",),
        r"(?:pragma|PRAGMA)[:\s]?\s*(?:no|NO)\s*(?:cover|COVER|branch|BRANCH)",
        names_rules=False,
    ),
    _m(
        "stryker",
        ("clike-js",),
        r"Stryker\s+disable(?:\s+next-line)?\b",
        r"\s+(?P<r>\w+(?:\s*,\s*\w+)*)",
    ),
    _m(
        "bandit",
        ("python",),
        r"nosec\b",
        r":?\s*(?P<r>B[0-9]+(?:\s*,\s*B[0-9]+)*)",
    ),
    _m(
        "semgrep",
        (*SEMGREP_KINDS,),
        r"nosemgrep\b",
        r"\s*:\s*(?P<r>[\w.\-]+(?:\s*,\s*[\w.\-]+)*)",
    ),
    _m(
        "gitleaks",
        ALL_COMMENT_KINDS,
        r"gitleaks:allow",
        names_rules=False,
        anywhere=True,
    ),
    _m("zizmor", ("yaml",), r"zizmor\s*:\s*ignore\b", r"\s*\[(?P<r>[^\]]*)\]"),
    _m("checkov", IAC_KINDS, r"checkov\s*:\s*skip\b", rf"\s*=\s*(?P<r>{IAC_RULES})"),
    _m(
        "trivy",
        IAC_KINDS,
        r"trivy\s*:\s*ignore\b",
        rf"\s*:\s*(?P<r>{IAC_RULES})(?::exp:[0-9-]+)?",
    ),
    _m(
        "tfsec",
        ("hcl", "yaml"),
        r"tfsec\s*:\s*ignore\b",
        rf"\s*:\s*(?P<r>{IAC_RULES})(?::exp:[0-9-]+)?",
    ),
)

PRAGMA = re.compile(r"^\s*#\s*pragma\s+warning\s+disable\b")
CS_ATTRIBUTE = re.compile(r"\b(?:Unconditional)?SuppressMessage(?:Attribute)?\s*\(")
PS_ATTRIBUTE = re.compile(r"\bSuppressMessage(?:Attribute)?\s*\(", re.IGNORECASE)
JAVA_ANNOTATION = re.compile(r"@(?:java\.lang\.)?SuppressWarnings\s*\(")
CODE_MARKERS = {
    "csharp": CS_ATTRIBUTE,
    "powershell": PS_ATTRIBUTE,
    "java": JAVA_ANNOTATION,
}
STRING_LITERAL = re.compile(r'"((?:[^"\\]|\\.)*)"|\'((?:[^\'\\]|\\.)*)\'')
JUSTIFICATION = re.compile(
    r"\bJustification\s*=\s*(?:\"((?:[^\"\\]|\\.)*)\"|'([^']*)')", re.IGNORECASE
)
SEPARATORS = " \t:-/#*,;.>" + chr(0x2013) + chr(0x2014)
ANY_MARKER = re.compile(
    r"eslint-disable|@ts-|noqa|(?:type|pyright)\s*:\s*ignore|pylint\s*:"
    r"|shellcheck\s+disable|pragma\s+warning|SuppressMessage|nolint"
    r"|markdownlint-disable|rubocop\s*:|SuppressWarnings"
    r"|(?:istanbul|c8)\s+ignore|pragma[:\s]?\s*no\s*(?:cover|branch)|Stryker\s+disable|nosec|nosemgrep"
    r"|gitleaks:allow|zizmor\s*:\s*ignore|checkov\s*:\s*skip|(?:trivy|tfsec)\s*:\s*ignore",
    re.IGNORECASE,
)
MARKER_LITERALS = {
    k: tuple(v.split("|"))
    for pair in (
        "eslint=eslint-disable typescript=@ts- ruff=noqa noqa=noqa mypy=ignore"
        " pyright=ignore pylint=pylint shellcheck=shellcheck golangci-lint=nolint"
        " markdownlint=markdownlint-disable rubocop=rubocop istanbul=ignore"
        " c8=ignore coverage.py=pragma|PRAGMA stryker=Stryker bandit=nosec"
        " semgrep=nosemgrep gitleaks=gitleaks:allow zizmor=zizmor"
        " checkov=checkov trivy=trivy tfsec=tfsec"
    ).split()
    for k, v in (pair.split("="),)
}
CODE_LITERALS = {"csharp": ("pragma", "SuppressMessage"), "java": ("SuppressWarnings",)}


def _kind_literals(kind: str) -> tuple[str, ...] | None:
    if kind == "powershell":
        return None
    found = {
        literal
        for m in COMMENT_MARKERS
        if kind in m.kinds
        for literal in MARKER_LITERALS[m.tool]
    }
    found.update(CODE_LITERALS.get(kind, ()))
    return tuple(sorted(found))


KIND_LITERALS = {kind: _kind_literals(kind) for kind in set(EXTENSIONS.values())}


TOOL_COMMENT = re.compile(
    r"\s*\*?\s*(?:"
    r"shellcheck\s+[\w-]+="
    r"|eslint-(?:enable|env)\b|eslint\s+[\w/@-]+\s*:"
    r"|@ts-\w"
    r"|prettier-ignore"
    r"|(?:pylint|rubocop|isort|cspell|spellchecker|pyright|mypy)\s*:"
    r"|fmt\s*:\s*(?:off|on|skip)\b"
    r"|typed?\s*:"
    r"|go:\w|\+build\b"
    r"|markdownlint-"
    r"|Stryker\s+restore\b"
    r"|(?:istanbul|c8)\s+ignore\b"
    r"|frozen_string_literal\s*:"
    r"|-\*-|vim?\s*:"
    r"|(?:file)?(?:en)?coding\s*[:=]\s*[-\w.]+"
    r")"
)


def _may_suppress(text: str, kind: str) -> bool:
    literals = KIND_LITERALS[kind]
    if literals is not None and not any(literal in text for literal in literals):
        return False
    return ANY_MARKER.search(text) is not None


def _reason(text: str) -> str | None:
    text = text.strip().strip(SEPARATORS).strip()
    return text if re.search(r"[^\W\d_]", text) else None


def _split_rules(text: str) -> list[str]:
    return [r for r in re.split(r"[\s,]+", text.strip()) if r]


@dataclass
class Record:
    line: int
    tool: str
    rules: list[str]
    names_rules: bool
    reason: str | None


def _comment_records(lineno: int, kind: str, segments: list[Segment]) -> list[Record]:
    records: list[Record] = []
    trailing: list[str] = []
    anywhere = [(m, m.token) for m in COMMENT_MARKERS if kind in m.kinds and m.token]
    headed = [m for m in COMMENT_MARKERS if kind in m.kinds and not m.token]
    for segment in segments:
        text = segment.text
        found_anywhere = [(m, tok) for m, tok in anywhere if tok.search(text)]
        scrubbed = text
        for _, tok in found_anywhere:
            scrubbed = tok.sub(" ", scrubbed)
        hit_m = next(
            ((m, mt) for m in headed if (mt := m.pattern.match(scrubbed))), None
        )
        if hit_m is None and not found_anywhere:
            reason = None if _is_doc(kind, segment) else _reason(text)
            if reason:
                trailing.append(reason)
            continue
        shared = None
        if hit_m is not None:
            marker, matched = hit_m
            rest = scrubbed[matched.end() :]
            rules: list[str] = []
            if marker.rules:
                found = marker.rules.match(rest)
                if found:
                    rules = _split_rules(found.group("r"))
                    rest = rest[found.end() :]
            shared = _reason(rest)
            records.append(
                Record(lineno, marker.tool, rules, marker.names_rules, shared)
            )
        for m, tok in found_anywhere:
            reason = shared
            if hit_m is None and (hit := tok.search(text)):
                reason = _reason(text[hit.end() :]) or _reason(text[: hit.start()])
            records.append(Record(lineno, m.tool, [], m.names_rules, reason))
    if trailing:
        for record in records:
            if record.reason is None:
                record.reason = "; ".join(trailing)
    return records


def _call_text(lines: list[str], index: int, start: int) -> str:
    """The attribute's text from its opening parenthesis to the balancing one."""
    text = lines[index][start:]
    for extra in lines[index + 1 : index + 10]:
        if text.count("(") <= text.count(")"):
            break
        text += " " + extra.strip()
    return text


DOC_KINDS = ("csharp", "java")


def _is_doc(kind: str, segment: Segment) -> bool:
    """A C# or Java doc comment: it documents the member, not a suppression."""
    return kind in DOC_KINDS and segment.doc


def _code_records(
    lineno: int, kind: str, lexed: Line, lines: list[str]
) -> list[Record]:
    comment_reason = (
        "; ".join(
            r
            for r in (_reason(s.text) for s in lexed.segments if not _is_doc(kind, s))
            if r
        )
        or None
    )
    if kind == "csharp" and (pragma := PRAGMA.match(lexed.code)):
        rest = lexed.code[pragma.end() :]
        return [Record(lineno, "csharp", _split_rules(rest), True, comment_reason)]
    pattern = CODE_MARKERS.get(kind)
    found = pattern.search(lexed.code) if pattern else None
    if not found:
        return []
    call = _call_text(lines, lineno - 1, found.start())
    justification = JUSTIFICATION.search(call)
    args = JUSTIFICATION.sub("", call)
    strings = [a or b for a, b in STRING_LITERAL.findall(args)]
    if kind == "java":
        rules = [s for s in strings if s]
        reason = comment_reason
    else:
        ids = strings[1:2] if kind == "csharp" else strings[:1]
        rules = [s.split(":", 1)[0].strip() for s in ids if s.strip()]
        reason = None
        if justification:
            reason = _reason(justification.group(1) or justification.group(2) or "")
        reason = reason or comment_reason
    return [Record(lineno, kind, rules, True, reason)]


FIRST_LINE = re.compile(
    "[^\n\r\x0b\x0c\x1c\x1d\x1e\x85" + chr(0x2028) + chr(0x2029) + "]*"
)


def kind_of_text(path: str, text: str) -> str | None:
    return kind_of(path, m.group() if (m := FIRST_LINE.match(text)) else "")


def scan_text(text: str, kind: str | None) -> list[Record]:
    """The suppressions in `text`, read as `kind` (from kind_of_text)."""
    if kind is None or not _may_suppress(text, kind):
        return []
    lines = text.splitlines()
    state = LexState()
    records: list[Record] = []
    above: list[str] = []
    for index, line in enumerate(lines):
        lexed = lex(line, kind, state)
        found = _comment_records(index + 1, kind, lexed.segments)
        if kind in CODE_MARKERS:
            found.extend(_code_records(index + 1, kind, lexed, lines))
        if above:
            for record in found:
                if record.reason is None:
                    record.reason = " ".join(above)
        records.extend(found)
        if (
            found
            or not lexed.segments
            or lexed.code.strip()
            or (index == 0 and line.startswith("#!"))
            or any(
                TOOL_COMMENT.match(s.text) or _is_doc(kind, s) for s in lexed.segments
            )
        ):
            above = []
        else:
            above.extend(r for r in (_reason(s.text) for s in lexed.segments) if r)
    return records


class UsageError(Exception):
    pass


def git(args: list[str], cwd: str | None = None) -> bytes:
    command = ["git", "--literal-pathspecs", "-c", "core.quotePath=false", *args]
    try:
        done = subprocess.run(command, cwd=cwd, capture_output=True, check=False)
    except OSError as exc:
        raise UsageError(f"cannot run git: {exc}") from exc
    if done.returncode != 0:
        message = done.stderr.decode("utf-8", "replace").strip().splitlines()
        raise UsageError(
            f"git {args[0]} failed: {message[0] if message else 'no message'}"
        )
    return done.stdout


def repo_top() -> str | None:
    try:
        done = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"], capture_output=True, check=False
        )
    except OSError:
        return None
    top = done.stdout.decode("utf-8", "replace").strip()
    return top if done.returncode == 0 and top else None


def decode(data: bytes) -> str | None:
    if b"\0" in data[:8192]:
        return None
    return data.decode("utf-8", "replace")


def display(path: str, top: str | None) -> str:
    """Root-relative inside a repository, else the normalized path as given."""
    if top:
        path = os.path.relpath(os.path.abspath(path), top)
    return os.path.normpath(path).replace(os.sep, "/")


def expand(paths: list[str], top: str | None) -> list[str]:
    files: list[str] = []
    for path in paths:
        if os.path.isfile(path):
            files.append(path)
        elif os.path.isdir(path):
            if top:
                listing = git(
                    [
                        "ls-files",
                        "-z",
                        "--cached",
                        "--others",
                        "--exclude-standard",
                        "--",
                        path,
                    ]
                )
                files.extend(
                    p
                    for p in listing.decode("utf-8", "surrogateescape").split("\0")
                    if p
                )
            else:
                for root, dirs, names in os.walk(path):
                    dirs[:] = sorted(d for d in dirs if d != ".git")
                    files.extend(os.path.join(root, n) for n in sorted(names))
        else:
            raise UsageError(f"path does not exist: {path}")
    return files


def glob_regex(glob: str) -> re.Pattern[str]:
    """An anchored regex for a gitignore-style glob."""
    pattern = glob.replace("\\", "/")
    while pattern.startswith("./"):
        pattern = pattern[2:]
    if pattern.endswith("/") and pattern.rstrip("/"):
        pattern = pattern.rstrip("/") + "/**"
    pattern = pattern.rstrip("/")
    anchored = "/" in pattern
    segments = pattern.removeprefix("/").split("/")
    body = ""
    for index, segment in enumerate(segments):
        last = index == len(segments) - 1
        if segment == "**":
            body += ".*" if last else "(?:.*/)?"
            continue
        piece = ""
        i = 0
        while i < len(segment):
            ch = segment[i]
            close = segment.find("]", i + 1) if ch == "[" else -1
            if ch == "*":
                piece += "[^/]*"
            elif ch == "?":
                piece += "[^/]"
            elif close > 0:
                chars = segment[i + 1 : close]
                if chars.startswith("!"):
                    chars = "^" + chars[1:]
                piece += "[" + chars.replace("\\", "\\\\") + "]"
                i = close
            else:
                piece += re.escape(ch)
            i += 1
        body += piece + ("" if last else "/")
    try:
        return re.compile(("^" if anchored else "^(?:.*/)?") + body + "$")
    except re.error as exc:
        raise UsageError(f"--exclude: {glob!r} is not a usable glob: {exc}") from exc


def exclusion_matcher(globs: list[str]):
    regexes = [glob_regex(g) for g in globs]
    return lambda shown: any(r.match(shown) for r in regexes)


BINARY_PROBE = 8192
FILES_PER_WORKER = 500
WINDOWS_MAX_WORKERS = 61


def scan_file(job: tuple[str, str]) -> tuple[bool, list[Record]]:
    path, shown = job
    decided, kind = kind_by_name(shown)
    try:
        with open(path, "rb") as handle:
            data = handle.read(BINARY_PROBE if decided and kind is None else -1)
    except OSError as exc:
        raise UsageError(f"cannot read {path}: {exc.strerror}") from exc
    text = decode(data)
    if text is None:
        return False, []
    if not decided:
        kind = kind_of_text(shown, text)
    return kind is None, scan_text(text, kind)


def scan_files(jobs: list[tuple[str, str]]) -> list[tuple[bool, list[Record]]]:
    cpus = getattr(os, "process_cpu_count", os.cpu_count)() or 1
    workers = min(cpus, len(jobs) // FILES_PER_WORKER)
    if sys.platform == "win32":
        workers = min(workers, WINDOWS_MAX_WORKERS)
    if workers > 1:
        try:
            with ProcessPoolExecutor(workers) as pool:
                chunk = max(1, len(jobs) // (workers * 4))
                return list(pool.map(scan_file, jobs, chunksize=chunk))
        except (OSError, NotImplementedError, BrokenProcessPool):
            pass
    return [scan_file(job) for job in jobs]


def inventory(
    paths: list[str], excluded=lambda shown: False, unread: list[str] | None = None
) -> list[tuple[str, Record]]:
    top = repo_top()
    if not paths:
        paths = [top or "."]
    jobs: list[tuple[str, str]] = []
    seen: set[str] = set()
    for path in expand(paths, top):
        if not os.path.isfile(path):
            continue
        shown = display(path, top)
        if shown in seen:
            continue
        seen.add(shown)
        if not excluded(shown):
            jobs.append((path, shown))
    found: list[tuple[str, Record]] = []
    for (_, shown), (no_kind, records) in zip(jobs, scan_files(jobs), strict=True):
        if unread is not None and no_kind:
            unread.append(shown)
        found.extend((shown, r) for r in records)
    return found


HUNK = re.compile(rb"^@@ -[0-9,]+ \+([0-9]+)(?:,([0-9]+))? @@")
DIFF = ["diff", "--no-ext-diff", "--no-textconv", "-M"]


def added_lines(base: str, paths: tuple[str, ...], top: str) -> set[int]:
    out = git([*DIFF, "--no-color", "-U0", f"{base}...HEAD", "--", *paths], cwd=top)
    lines: set[int] = set()
    for raw in out.split(b"\n"):
        hunk = HUNK.match(raw)
        if hunk:
            start, count = int(hunk.group(1)), int(hunk.group(2) or b"1")
            lines.update(range(start, start + count))
    return lines


def changed(
    base: str,
    paths: list[str],
    excluded=lambda shown: False,
    unread: list[str] | None = None,
) -> list[tuple[str, Record]]:
    top = repo_top()
    if top is None:
        raise UsageError("--diff needs a git repository")
    if base.startswith("-"):
        raise UsageError(f"--diff base must not start with '-': {base}")
    git(
        ["rev-parse", "--verify", "--quiet", "--end-of-options", f"{base}^{{commit}}"],
        cwd=top,
    )
    wanted = [display(p, top) for p in paths]
    status = git(
        [*DIFF, "--name-status", "-z", "--diff-filter=AMR", f"{base}...HEAD"], cwd=top
    )
    fields = status.decode("utf-8", "surrogateescape").split("\0")
    entries: list[tuple[str, tuple[str, ...]]] = []
    i = 0
    while i < len(fields) and fields[i]:
        letter = fields[i][:1]
        if letter == "R":
            entries.append((fields[i + 2], (fields[i + 1], fields[i + 2])))
            i += 3
        else:
            entries.append((fields[i + 1], (fields[i + 1],)))
            i += 2
    found: list[tuple[str, Record]] = []
    for path, pathspec in entries:
        if excluded(path):
            continue
        if wanted and not any(
            path == w or w in (".", "") or path.startswith(w.rstrip("/") + "/")
            for w in wanted
        ):
            continue
        lines = added_lines(base, pathspec, top)
        if not lines:
            continue
        text = decode(git(["cat-file", "blob", f"HEAD:{path}"], cwd=top))
        if text is None:
            continue
        kind = kind_of_text(path, text)
        if unread is not None and kind is None:
            unread.append(path)
        found.extend((path, r) for r in scan_text(text, kind) if r.line in lines)
    return found


def read_list(path: str, comments: bool) -> list[str]:
    try:
        with open(path, encoding="utf-8") as handle:
            lines = handle.read().splitlines()
    except (OSError, UnicodeDecodeError) as exc:
        raise UsageError(f"cannot read {path}: {exc}") from exc
    if comments:
        lines = [line.split("#", 1)[0].strip() for line in lines]
    return [line for line in lines if line]


def parse(argv: list[str]) -> dict:
    options = {
        "diff": None,
        "count": False,
        "rules": None,
        "paths_from": None,
        "exclude_from": None,
        "exclude": [],
        "unread_to": None,
        "paths": [],
    }
    takes_value = {
        "--diff": "diff",
        "--correctness-rules": "rules",
        "--paths-from": "paths_from",
        "--exclude-from": "exclude_from",
        "--exclude": "exclude",
        "--unread-to": "unread_to",
    }
    i = 0
    while i < len(argv):
        arg = argv[i]
        name, eq, value = arg.partition("=")
        if arg == "--":
            options["paths"].extend(argv[i + 1 :])
            break
        if arg in ("--help", "-h"):
            options["help"] = True
        elif arg == "--count":
            options["count"] = True
        elif name in takes_value:
            if not eq:
                if i + 1 >= len(argv):
                    raise UsageError(f"{name} needs a value")
                i += 1
                value = argv[i]
            if name == "--exclude":
                options["exclude"].append(value)
            else:
                options[takes_value[name]] = value
        elif arg.startswith("-") and arg != "-":
            raise UsageError(f"unknown option: {arg}")
        else:
            options["paths"].append(arg)
        i += 1
    return options


def _emit_output(
    found: list[tuple[str, Record]], listed: set[str] | None, count: bool
) -> None:
    found.sort(key=lambda item: (item[0], item[1].line, item[1].tool))
    records = []
    for path, r in found:
        record = {
            "file": path,
            "line": r.line,
            "tool": r.tool,
            "rules": r.rules,
            "justified": r.reason is not None and (bool(r.rules) or not r.names_rules),
            "reason": r.reason,
        }
        if listed is not None:
            record["correctness"] = any(rule.casefold() in listed for rule in r.rules)
        records.append(record)
    if count:
        print(f"suppressions={len(records)}")
        print(f"unjustified={sum(1 for r in records if not r['justified'])}")
        if listed is not None:
            print(f"correctness={sum(1 for r in records if r['correctness'])}")
    else:
        print(json.dumps(records, indent=2))


def main(argv: list[str]) -> int:
    try:
        options = parse(argv)
        if options.get("help"):
            print(__doc__.strip())
            return 0
        paths = list(options["paths"])
        if options["paths_from"]:
            paths.extend(read_list(options["paths_from"], comments=False))
        globs = list(options["exclude"])
        if options["exclude_from"]:
            globs.extend(read_list(options["exclude_from"], comments=False))
        excluded = exclusion_matcher(globs)
        listed = None
        if options["rules"] is not None:
            listed = {r.casefold() for r in read_list(options["rules"], comments=True)}
        unread: list[str] | None = None if options["unread_to"] is None else []
        if options["diff"] is not None:
            found = changed(options["diff"], paths, excluded, unread)
        else:
            found = inventory(paths, excluded, unread)
        if unread is not None:
            try:
                with open(
                    options["unread_to"], "w", encoding="utf-8", newline="\n"
                ) as handle:
                    handle.write("".join(f"{path}\n" for path in sorted(unread)))
            except OSError as exc:
                raise UsageError(
                    f"cannot write {options['unread_to']}: {exc.strerror}"
                ) from exc
    except UsageError as exc:
        print(f"suppression-scan.py: {exc}", file=sys.stderr)
        return 2
    _emit_output(found, listed, bool(options["count"]))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            "suppression-scan.py needs Python %d.%d or later" % MIN_PYTHON,
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
