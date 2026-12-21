#!/usr/bin/env python3
from __future__ import annotations

import argparse
import importlib.util
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import NamedTuple

USAGE = """\
Judge the comments a change adds against a comment posture.

Reads NUL-separated repository paths on stdin. Each path's text is <root>/<path>, and
<ranges> holds the added lines as <path>TAB<first>TAB<last> rows. A comment token of
the pygments lexer for the path's name or shebang (comment-census.py's lexer_for; for a
shell script, a comment by POSIX and Bash token rules, comment-census.py's tokens), on an
added line, passes when it is one of the
allowed shapes or an extended regular expression in <allow> (one per line, matched with
grep -E) matches its text; every other one prints
  <path>:<line>: comment outside the <posture> posture: ...
on stdout. A path with no lexer is skipped with one notice on stderr. Under necessary, a URL
or RFC passes its own paragraph (comment lines with a word character, bounded by any other
line and by a line that passes by its own shape, such as a directive) when that paragraph is at
most <class-c-max-lines> lines (default 2), and a blank comment line (only comment markers)
of the same comment passes with it. A one-line ADR pointer (ADR-0042, or a path into <adr-dir>) passes only when the record exists
under <adr-dir> (default docs/adr; one outside <records> falls back to it) of <records>, the
repository as the change holds it; with no <records> it fails.

With <diff> (git diff -U0 output with a/ and b/ prefixes), a comment on an added code line is
not judged when the base line it replaces carried the same comment text on a code line: paired in
order in a hunk that adds as many lines as it removes, else with the one removed code line of the
hunk holding that comment, when no other added code line of the hunk holds it too. A full-line
comment on an added line is not judged when it rewrites a base comment run without adding comment
lines. In a hunk that adds as many lines as it removes, its run (consecutive comment lines with no
code) has no more lines than the base run on the removed line at the same place. In any other
hunk, the removed lines touch one base run and the added lines one run, and the added lines hold
no more lines of their run than the removed lines hold of the base run. A path that appears in
more than one diff, or whose hunks do not fit its text, pairs no line.

With <keep-opening> (NUL-separated paths), each of those paths' opening comment block is not
judged: the comment lines with no code after an optional shebang (comment-census.py's
shebang_lines: line 1, or each line a template branch can render first) and any blank
or set - lines, up to the first other line.

A path the comment reader fails on is named on stderr and not judged; the others still are.

Exit: 0 judged; 2 usage; 3 pygments is not importable; 4 grep -E rejected an allow pattern;
5 every other path judged, findings printed, but at least one path not judged.
"""

MESSAGE = (
    "comment outside the {} posture: delete it, move the reason into the code or the commit "
    "message, or link the outside constraint; /code-tidying:remove-comments fixes it"
)

DIRECTIVE = re.compile(
    r"""
    \bnoqa\b | \btype:\s*ignore\b | \bpyright:\s*\w | \bpylint:\s*(?:disable|enable|skip-file)
    | \bmypy:\s*\w | \bpragma:\s*no\s*(?:cover|branch) | \bfmt:\s*(?:off|on|skip)\b | \bisort:\s*\w
    | \bruff:\s*(?:noqa|isort) | \bnosec\b | \bnosemgrep\b | \bgitleaks:allow\b
    | \bportability-ok: | ^\s*\#\s*portability-scope:
    | \bshellcheck\s+(?:disable|enable|source|shell|external-sources)=
    | \beslint(?:-disable|-enable)?(?:-next-line|-line)?\b(?=[\s:*]|$) | /\*\s*globals?\s[^*]*\*/
    | \bclang-format\s+(?:off|on)\b | \bcppcheck-suppress\b | \bluacheck:\s*\w | \bstylua:\s*ignore
    | ---@diagnostic\b | \bpragma:\s*allowlist\s+secret\b | \bpyre-(?:ignore|fixme)\b
    | ^\s*\#\s*typed:\s*\w | ^\s*\#:schema\s
    | @ts-(?:ignore|expect-error|nocheck|check)\b | \bprettier-ignore\b | \bbiome-ignore\b
    | \b(?:istanbul|c8|v8)\s+ignore\b | \bdeno-lint-ignore | \bNOLINT | //\s*nolint\b | \bnolint:
    | \brubocop:(?:disable|enable|todo)\b | \bStryker\s+(?:disable|restore)\b | \bNOSONAR\b
    | \bstylelint-(?:disable|enable)(?:-next-line|-line)?\b | [#@]\s*source(?:Mapping)?URL=
    | \bmarkdownlint-(?:disable|enable|capture|restore) | \bspellchecker:\s*(?:on|off|disable|ignore-next-line)
    | \bcspell:\s*\w | \btypos:\s*(?:on|off|ignore) | \bcodespell:\s*ignore | \bzizmor:\s*ignore
    | \bactionlint[:-]ignore(?:-next-line)?(?=\s|$)
    | \bhadolint\s+ignore= | \byamllint\s+(?:disable|enable) | \bcheckov:skip= | \btfsec:ignore
    | \btrivy:ignore | \bdotnet_diagnostic | \bReSharper\s+(?:disable|restore)\b | \bnoinspection\b
    | \b@formatter:(?:off|on)\b | \blgtm\b | \bcoverage:\s*ignore
    | ^\s*//go:\w | ^\s*//\s*\+build\b | ^\s*//line\s | ^\s*///\s*<reference\b
    | ^\s*(?:\#|//|--|/\*)\s*\#?(?:end)?region\b | <editor-fold\b | </editor-fold> | \{\{\{\d*\s*$ | \}\}\}\d*\s*$
    | (?:^|\s)(?:vim?|ex):\s*(?:set?\s|[a-z]+=) | -\*-.*-\*- | \bLocal\s+Variables:
    | \byaml-language-server:\s*\$schema= | \bfrozen_string_literal:\s*(?:true|false) | ^\s*\#\s*syntax=
    """,
    re.VERBOSE,
)
COOKIE = re.compile(r"^[ \t\f]*#.*?coding[:=][ \t]*[-\w.]+")
LICENSE = re.compile(
    r"\bcopyright\b|\bSPDX-License-Identifier\b|\blicen[sc]ed\s+under\b|\ball\s+rights\s+reserved\b|©"
    r"|@license\b|\(c\)\s*\d{4}|\bpermission\s+is\s+hereby\s+granted\b"
    r"|\b(?:GNU\s+(?:Lesser\s+|Affero\s+)?General\s+Public|Apache|MIT|BSD|Mozilla\s+Public)\s+License\b",
    re.IGNORECASE,
)
TRACKED = re.compile(r"\b(?:TODO|FIXME)\((?:[\w.-]+/[\w.-]+)?#\d+\)")
TODO = re.compile(r"\bTODO\((?:[\w.-]+/[\w.-]+)?#\d+\)")
FIXME = re.compile(r"\bFIXME\((?:[\w.-]+/[\w.-]+)?#\d+\)")
PINNED_SHA = re.compile(
    r"^\s*(?:-\s+)?(?:uses:\s*[\"']?[^\s\"'#]+@|ref:\s*[\"']?)[0-9a-fA-F]{40}[\"']?\s*$"
)
WORKFLOW_PATH = re.compile(r"^\.github/workflows/[^/]+\.ya?ml$")
PERMISSIONS_KEY = re.compile(r"^(\s*)permissions:\s*(?:#.*)?$")
PERMISSION = re.compile(r"^(\s*)([a-z][a-z-]*):\s*(read|write|none)\s*(?:#.*)?$")
IGNORE = "remove-comments-ignore"
DISSOLVE = "dissolve-comments-ignore"
LINK = re.compile(r"https?://\S|\bRFC[\s-]?\d+", re.IGNORECASE)
PROSE = re.compile(r"\w")
BLANK = re.compile(r"^\s*(?:#+|//+|/\*+|\*|--|;+|%+|<!--)?\s*(?:\*/|-->)?\s*$")
CLASS_C_MAX_LINES = 2
ADR_DIR = "docs/adr"
ADR_POINTER = re.compile(
    r"^[#/*;!%\s-]*(?:see\s+)?(?:adr[\s-]?(\d+)|([\w.-]*/[\w./-]+))[\s*/]*$",
    re.IGNORECASE,
)
LEADING_NUMBER = re.compile(r"\d+")
EXIT_HEADING = re.compile(
    r"^#+\s*(?:exit(?:\s+codes)?|exits)\s*:?(?:\s+(\d).*)?$", re.IGNORECASE
)
EXIT_ENTRY = re.compile(r"^#+\s+\d+\b[^\w\n]*\w")
HASH_INDENT = re.compile(r"^#+(\s*)")
SET_LINE = re.compile(r"^\s*set\s+-")
PS_HELP = re.compile(
    r"^\s*(?:#\s*)?\.(?:SYNOPSIS|DESCRIPTION|PARAMETER|EXAMPLE|INPUTS|OUTPUTS|NOTES|LINK|COMPONENT"
    r"|ROLE|FUNCTIONALITY|FORWARDHELPTARGETNAME|FORWARDHELPCATEGORY|REMOTEHELPRUNSPACE|EXTERNALHELP)\b",
    re.IGNORECASE,
)
PS_REQUIRES = re.compile(r"^\s*#Requires\s+-", re.IGNORECASE)
PS_SIGNATURE = re.compile(r"^\s*# SIG # ")
GO_EXPORTED = re.compile(r"^(?:func\s+(?:\([^)]*\)\s*)?|type\s+|var\s+|const\s+)[A-Z]")
GO_GROUP = re.compile(
    r"^\s*(?:type\s+\w+(?:\[[^\]]*\])?\s+(?:struct|interface)\s*\{|(?:const|var|type)\s*\()\s*$"
)
GO_MEMBER = re.compile(r"^\s+[A-Z]")
CODE_WAIVER = re.compile(
    r"@SuppressWarnings\b|@Suppress\(|\bSuppressMessage(?:Attribute)?\b|#\s*pragma\s+warning\b"
    r"|\[Diagnostics\.CodeAnalysis\.|\bExcludeFromCodeCoverage\b"
)


def _census():
    here = Path(__file__).resolve().parent
    for candidate in (
        here / "comment-census.py",
        here.parent / "scripts" / "comment-census.py",
    ):
        if candidate.is_file():
            spec = importlib.util.spec_from_file_location("comment_census", candidate)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            return module
    raise FileNotFoundError(
        "comment-census.py is neither beside comment-lint.py nor at ../scripts"
    )


_CENSUS = _census()


def _is_comment(tok) -> bool:
    from pygments.token import Comment

    return (
        _CENSUS.is_comment_token(tok)
        and tok not in Comment.Preproc
        and tok not in Comment.PreprocFile
    )


def _lex(path: str, text: str):
    lexer = _CENSUS.lexer_for(path, text)
    if lexer is None:
        return None, None
    return lexer, _CENSUS.tokens(text, lexer)


class _Line:
    __slots__ = ("code", "comment", "covered", "doc", "shebang")

    def __init__(self):
        self.comment = ""
        self.code = False
        self.covered = False
        self.doc = False
        self.shebang = False


def _layout(tokens, count: int) -> list[_Line]:
    from pygments.token import String

    lines = [_Line() for _ in range(count + 2)]
    line = 1
    for tok, text in tokens:
        parts = text.split("\n")
        comment = _is_comment(tok)
        doc = tok in String.Doc or (
            comment and text.lstrip().startswith(("/**", "///", "//!"))
        )
        for i, part in enumerate(parts):
            n = line + i
            if n >= len(lines):
                break
            if comment and i and i == len(parts) - 1 and not part:
                continue
            if comment:
                lines[n].covered = True
                lines[n].doc |= doc
                if part.strip():
                    lines[n].comment = (lines[n].comment + " " + part.strip()).strip()
            elif part.strip():
                lines[n].code = True
        line += len(parts) - 1
    return lines


def _runs(lines: list[_Line]) -> dict[int, list[int]]:
    run_of: dict[int, list[int]] = {}
    current: list[int] = []
    for n in range(1, len(lines)):
        ln = lines[n]
        if ln.covered and not ln.code:
            current.append(n)
            run_of[n] = current
            continue
        current = []
        if ln.covered:
            run_of[n] = [n]
    return run_of


def _paragraphs(
    lines: list[_Line], run_of: dict[int, list[int]]
) -> dict[int, list[int]]:
    block_of: dict[int, list[int]] = {}
    current: list[int] = []
    last = 0
    for n in range(1, len(lines)):
        run = run_of.get(n)
        if run is None or lines[n].code:
            continue
        if n == run[0] and not (current and n - last == 2 and not lines[n - 1].code):
            current = []
        current.append(n)
        block_of[n] = current
        last = n
    return block_of


def _has_prose(line: _Line) -> bool:
    return bool(PROSE.search(line.comment))


def _own_shape(n: int, line: _Line) -> bool:
    text = line.comment
    return (
        line.shebang
        or (n <= 2 and bool(COOKIE.match(text)))
        or bool(DIRECTIVE.search(text) or TRACKED.search(text))
        or IGNORE in text
        or DISSOLVE in text
    )


def _in_paragraph(m: int, lines: list[_Line]) -> bool:
    return _has_prose(lines[m]) and not _own_shape(m, lines[m])


def _paragraph(n: int, run: list[int], lines: list[_Line]) -> list[int]:
    low = high = run.index(n)
    while low > 0 and _in_paragraph(run[low - 1], lines):
        low -= 1
    while high < len(run) - 1 and _in_paragraph(run[high + 1], lines):
        high += 1
    return run[low : high + 1]


def _linked(n: int, run: list[int], lines: list[_Line], max_lines: int) -> bool:
    if BLANK.match(lines[n].comment):
        return any(
            _in_paragraph(m, lines) and _linked(m, run, lines, max_lines) for m in run
        )
    if not _has_prose(lines[n]):
        return False
    paragraph = _paragraph(n, run, lines)
    return len(paragraph) <= max_lines and any(
        LINK.search(lines[m].comment) for m in paragraph
    )


def _adr_folder(repo: Path, adr_dir: str) -> Path:
    root = repo.resolve()
    folder = (root / adr_dir).resolve()
    if folder == root or not folder.is_relative_to(root):
        return (root / ADR_DIR).resolve()
    return folder


def _adr_pointer(text: str, path: str, repo: Path | None, adr_dir: str) -> bool:
    match = ADR_POINTER.match(text)
    if not match or repo is None:
        return False
    folder = _adr_folder(repo, adr_dir)
    if not folder.is_dir():
        return False
    if match.group(1):
        number = int(match.group(1))
        return any(
            (lead := LEADING_NUMBER.match(f.name)) and int(lead.group()) == number
            for f in folder.iterdir()
        )
    for base in (repo, (repo / path).parent):
        target = (base / match.group(2)).resolve()
        if not target.is_relative_to(folder) or not target.parent.is_dir():
            continue
        if target.is_file() or any(
            f.name.startswith((target.name + "-", target.name + "."))
            for f in target.parent.iterdir()
        ):
            return True
    return False


class _FileLayout(NamedTuple):
    lines: list[_Line]
    run_of: dict[int, list[int]]
    block_of: dict[int, list[int]]
    source: list[str]
    lexer_name: str
    bodies: list[int] | tuple[int, ...] = (1,)


class _PassPolicy(NamedTuple):
    posture: str
    path: str = ""
    repo: Path | None = None
    adr_dir: str = ADR_DIR
    max_lines: int = CLASS_C_MAX_LINES


class _BaseDiff(NamedTuple):
    span_of: dict
    base: list[_Line]
    base_runs: dict


class LintOptions(NamedTuple):
    allow: list[str] | tuple[str, ...] = ()
    repo: Path | None = None
    adr_dir: str = ADR_DIR
    max_lines: int = CLASS_C_MAX_LINES
    hunks: list | None = None
    keep_opening: bool = False


def _passes_language(
    n: int,
    run: list[int],
    run_text: list[str],
    layout: _FileLayout,
) -> bool:
    ln = layout.lines[n]
    text = ln.comment
    if layout.lexer_name == "PowerShell":
        return bool(
            PS_REQUIRES.match(text)
            or any(PS_HELP.match(t) or PS_SIGNATURE.match(t) for t in run_text)
        )
    return layout.lexer_name == "Go" and not ln.code and _go_doc(run, layout.source)


def _passes_necessary(
    n: int,
    run: list[int],
    layout: _FileLayout,
    policy: _PassPolicy,
) -> bool:
    if policy.posture != "necessary":
        return False
    lines = layout.lines
    if _linked(n, run, lines, policy.max_lines):
        return True
    if [m for m in run if _has_prose(lines[m])] == [n] and _adr_pointer(
        lines[n].comment, policy.path, policy.repo, policy.adr_dir
    ):
        return True
    return any(
        n in _exit_doc(_header(lines, layout.run_of, layout.source, body), lines)
        for body in layout.bodies
    )


def _passes_self_or_run(
    n: int,
    run_text: list[str],
    src: str,
    layout: _FileLayout,
    policy: _PassPolicy,
) -> bool:
    ln = layout.lines[n]
    text = ln.comment
    if (
        ln.shebang
        or ln.doc
        or (n <= 2 and COOKIE.match(text))
        or DIRECTIVE.search(text)
        or IGNORE in text
        or DISSOLVE in text
    ):
        return True
    if any(LICENSE.search(t) for t in run_text):
        return True
    if TRACKED.search(text) or (TRACKED.search(run_text[0]) and not ln.code):
        return True
    return bool(
        ln.code
        and (
            PINNED_SHA.match(_code_part(src, text))
            or _permission_reason(n, layout.source, text, policy.path)
            or CODE_WAIVER.search(src)
        )
    )


def _passes(n: int, layout: _FileLayout, policy: _PassPolicy) -> bool:
    lines = layout.lines
    run = layout.run_of.get(n, [n])
    run_text = [lines[m].comment for m in run]
    if any(LICENSE.search(lines[m].comment) for m in layout.block_of.get(n, [])):
        return True
    src = layout.source[n - 1] if n - 1 < len(layout.source) else ""
    nxt = layout.source[n] if n < len(layout.source) else ""
    if (
        _passes_self_or_run(n, run_text, src, layout, policy)
        or _passes_language(n, run, run_text, layout)
        or _passes_necessary(n, run, layout, policy)
    ):
        return True
    prev = lines[n - 1].comment if n > 1 else ""
    if IGNORE in prev or DISSOLVE in prev:
        return True
    following = lines[n + 1].comment if n + 1 < len(lines) else ""
    return bool(DIRECTIVE.search(following) or CODE_WAIVER.search(nxt))


def _header(
    lines: list[_Line], run_of: dict[int, list[int]], source: list[str], start: int
) -> list[int]:
    while start <= len(source) and not source[start - 1].strip():
        start += 1
    if start >= len(lines) or lines[start].code or not lines[start].covered:
        return []
    return run_of.get(start, [])


def _opening(
    lines: list[_Line], run_of: dict[int, list[int]], source: list[str], n: int
) -> set[int]:
    while n <= len(source) and (
        not source[n - 1].strip() or SET_LINE.match(source[n - 1])
    ):
        n += 1
    return set() if n >= len(lines) or lines[n].code else set(run_of.get(n, []))


def _shebangs(text: str, template: bool) -> list[int]:
    """The line of each shebang comment-census.py's shebang_lines finds."""
    return [
        text.count("\n", 0, at) + 1 for at, _ in _CENSUS.shebang_lines(text, template)
    ]


def _hash_indent(comment: str) -> int:
    match = HASH_INDENT.match(comment)
    return len(match.group(1)) if match else -1


def _exit_doc(header: list[int], lines: list[_Line]) -> set[int]:
    passing: set[int] = set()
    listing, entry_indent = False, None
    for m in header:
        text = lines[m].comment
        heading = EXIT_HEADING.match(text)
        if heading:
            listing = True
            entry_indent = None
            if heading.group(1):
                entry_indent = heading.start(1) - (len(text) - len(text.lstrip("#")))
        elif listing and EXIT_ENTRY.match(text):
            entry_indent = _hash_indent(text)
        elif not (
            listing and entry_indent is not None and _hash_indent(text) > entry_indent
        ):
            listing = False
            continue
        passing.add(m)
    return passing


def _code_part(src: str, comment: str) -> str:
    code = src.rstrip()
    return code[: -len(comment)] if comment and code.endswith(comment) else code


def _permission_reason(n: int, source: list[str], comment: str, path: str) -> bool:
    """Whether line n is a scope entry of a workflow permissions block, other than contents: read (zizmor undocumented-permissions)."""
    if not WORKFLOW_PATH.match(path):
        return False
    entry = PERMISSION.match(_code_part(source[n - 1], comment))
    if not entry or entry.group(2, 3) == ("contents", "read"):
        return False
    indent = len(entry.group(1))
    for line in reversed(source[: n - 1]):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        depth = len(line) - len(line.lstrip())
        if depth == indent and not PERMISSION.match(line):
            return False
        if depth < indent:
            return bool(PERMISSIONS_KEY.match(line))
    return False


def _go_doc(run: list[int], source: list[str]) -> bool:
    after = run[-1]
    if after >= len(source):
        return False
    member = source[after]
    if GO_EXPORTED.match(member):
        return True
    if not GO_MEMBER.match(member):
        return False
    indent = len(member) - len(member.lstrip())
    for m in range(run[0] - 2, -1, -1):
        line = source[m]
        if line.strip() and len(line) - len(line.lstrip()) < indent:
            return bool(GO_GROUP.match(line))
    return False


def _inside_word(src: str, comment: str) -> bool:
    at = src.find(comment)
    return at > 0 and not src[at - 1].isspace()


def _allowed(texts: list[str], allow: list[str]) -> set[int]:
    if not allow or not texts:
        return set()
    grep_bin = shutil.which("grep") or "grep"
    args = [grep_bin, "-E", "-n"]
    for pattern in allow:
        args += ["-e", pattern]
    proc = subprocess.run(  # noqa: S603  # fixed grep -E matching configured allowlist patterns
        args, input="\n".join(texts) + "\n", capture_output=True, text=True, check=False
    )
    if proc.returncode > 1:
        raise ValueError(
            proc.stderr.strip() or "grep -E exited " + str(proc.returncode)
        )
    return {int(row.split(":", 1)[0]) - 1 for row in proc.stdout.splitlines() if row}


def _hunks(diff: Path | None) -> dict[str, list | None]:
    """Each path's -U0 hunks as (old start, removed lines, new start, added count); None for a path in more than one diff."""
    out: dict[str, list | None] = {}
    if diff is None:
        return out
    path, hunk, left, right = None, None, 0, 0
    for row in diff.read_text(encoding="utf-8", errors="replace").split("\n"):
        if left > 0 or right > 0:
            if row.startswith(" "):
                left, right = left - 1, right - 1
            elif row.startswith("-"):
                left -= 1
                if hunk is not None:
                    hunk[1].append(row[1:])
            elif row.startswith("+"):
                right -= 1
            continue
        if row.startswith("+++ "):
            name = row[4:].removesuffix("\t")
            path, hunk = (name[2:] if name.startswith("b/") else None), None
            if path is not None:
                out[path] = None if path in out else []
        elif row.startswith("@@ "):
            old, new = row.split(" ")[1:3]
            a, _, b = old[1:].partition(",")
            c, _, d = new[1:].partition(",")
            left, right = (int(b) if b else 1), (int(d) if d else 1)
            hunk = None
            if path is not None and out[path] is not None:
                hunk = (int(a), [], int(c), right)
                out[path].append(hunk)
    return out


def _base(
    source: list[str], hunks: list
) -> tuple[list[str], dict[int, tuple[int, int, int, int]]] | None:
    """The base text the hunks were taken from, and each added line's hunk as (new start, added, old start, removed); None when the hunks do not fit."""
    old: list[str] = []
    span_of: dict[int, tuple[int, int, int, int]] = {}
    at = 1
    for a, removed, c, d in hunks:
        stop = c if d == 0 else c - 1
        if stop < at - 1 or stop > len(source):
            return None
        old.extend(source[at - 1 : stop])
        if removed and len(old) + 1 != a:
            return None
        span = (c, d, len(old) + 1, len(removed))
        span_of.update((c + i, span) for i in range(d))
        old.extend(removed)
        at = stop + 1 + d
    old.extend(source[at - 1 :])
    return old, span_of


def _same_trailing(
    n: int, lines: list[_Line], span_of: dict, base: list[_Line]
) -> bool:
    """Whether line n's trailing comment is the one its base line already carried (pairing: USAGE)."""
    span = span_of.get(n)
    if span is None or not lines[n].code:
        return False
    c, d, a, k = span
    text = lines[n].comment
    if k == d:
        m = a + n - c
        return m < len(base) and base[m].code and base[m].comment == text
    olds = [
        m
        for m in range(a, min(a + k, len(base)))
        if base[m].code and base[m].comment == text
    ]
    news = [
        x
        for x in range(c, min(c + d, len(lines)))
        if lines[x].code and lines[x].comment == text
    ]
    return len(olds) == 1 and news == [n]


def _comment_runs(
    lines: list[_Line], run_of: dict[int, list[int]], first: int, stop: int
) -> list[list[int]]:
    runs: list[list[int]] = []
    for m in range(first, min(stop, len(lines))):
        run = run_of.get(m)
        if run is not None and not lines[m].code and run not in runs:
            runs.append(run)
    return runs


def _reworded(
    n: int,
    lines: list[_Line],
    run_of: dict,
    diff: _BaseDiff,
) -> bool:
    """Whether line n's full-line comment run rewrites one base comment run of its hunk without growing (pairing: USAGE)."""
    span = diff.span_of.get(n)
    if span is None or lines[n].code:
        return False
    c, d, a, k = span
    if k == d:
        olds = _comment_runs(diff.base, diff.base_runs, a + n - c, a + n - c + 1)
        return len(olds) == 1 and len(run_of[n]) <= len(olds[0])
    olds = _comment_runs(diff.base, diff.base_runs, a, a + k)
    news = _comment_runs(lines, run_of, c, c + d)
    if len(olds) != 1 or len(news) != 1:
        return False
    return sum(c <= x < c + d for x in news[0]) <= sum(a <= m < a + k for m in olds[0])


def findings(
    path: str,
    text: str,
    added,
    posture: str,
    options: LintOptions | None = None,
):
    """The finding lines for the comments on <added> lines of <path>; None when no lexer reads it."""
    opts = options or LintOptions()
    lexer, tokens = _lex(path, text)
    if lexer is None:
        return None
    template = lexer.options.get("template", False)
    source = (_CENSUS.blank_actions(text) if template else text).split("\n")
    lines = _layout(tokens, len(source))
    shebangs = [n for n in _shebangs(text, template) if n < len(lines)]
    for n in shebangs:
        lines[n].shebang = lines[n].comment.startswith("#!")
    bodies = [n + 1 for n in shebangs] or [1]
    run_of = _runs(lines)
    block_of = _paragraphs(lines, run_of)
    span_of, base, base_runs = {}, [], {}
    found = _base(text.split("\n"), opts.hunks) if opts.hunks else None
    if found:
        old, span_of = found
        base = _layout(_CENSUS.tokens("\n".join(old), lexer), len(old))
        base_runs = _runs(base)
    diff = _BaseDiff(span_of=span_of, base=base, base_runs=base_runs)
    layout = _FileLayout(
        lines=lines,
        run_of=run_of,
        block_of=block_of,
        source=source,
        lexer_name=lexer.name,
        bodies=bodies,
    )
    policy = _PassPolicy(
        posture=posture,
        path=path,
        repo=opts.repo,
        adr_dir=opts.adr_dir,
        max_lines=opts.max_lines,
    )
    opening = (
        set().union(*(_opening(lines, run_of, source, body) for body in bodies))
        if opts.keep_opening
        else set()
    )
    candidates = []
    for first, last in added:
        for n in range(max(first, 1), min(last, len(lines) - 1) + 1):
            if (
                not lines[n].comment
                or n in opening
                or _same_trailing(n, lines, span_of, base)
                or _reworded(n, lines, run_of, diff)
            ):
                continue
            if lexer.name == "PowerShell" and _inside_word(
                source[n - 1] if n - 1 < len(source) else "", lines[n].comment
            ):
                continue
            if not _passes(n, layout, policy):
                candidates.append(n)
    candidates = sorted(set(candidates))
    kept = _allowed([lines[n].comment for n in candidates], list(opts.allow))
    return [
        f"{path}:{n}: {MESSAGE.format(posture)}"
        for i, n in enumerate(candidates)
        if i not in kept
    ]


def _ranges(path: Path) -> dict[str, list[tuple[int, int]]]:
    out: dict[str, list[tuple[int, int]]] = {}
    for row in path.read_text(encoding="utf-8", errors="surrogateescape").splitlines():
        parts = row.split("\t")
        if len(parts) == 3 and parts[1].isdigit() and parts[2].isdigit():
            out.setdefault(parts[0], []).append((int(parts[1]), int(parts[2])))
    return out


def _paths(raw: bytes) -> list[str]:
    return [p for p in raw.decode("utf-8", "surrogateescape").split("\0") if p]


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        prog="comment-lint.py",
        description=USAGE,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--posture", required=True, choices=("necessary", "none"))
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--ranges", required=True, type=Path)
    parser.add_argument("--allow", type=Path)
    parser.add_argument("--records", type=Path)
    parser.add_argument("--adr-dir", default=ADR_DIR)
    parser.add_argument("--class-c-max-lines", type=int, default=CLASS_C_MAX_LINES)
    parser.add_argument("--diff", type=Path)
    parser.add_argument("--keep-opening", type=Path)
    args = parser.parse_args(argv)
    try:
        import pygments  # noqa: F401
    except ImportError:
        print(
            "comment-lint: pygments is not importable by " + sys.executable,
            file=sys.stderr,
        )
        return 3
    allow = []
    if args.allow:
        allow = [p for p in args.allow.read_text(encoding="utf-8").splitlines() if p]
    ranges = _ranges(args.ranges)
    hunks = _hunks(args.diff)
    paths = _paths(sys.stdin.buffer.read())
    keep = set(_paths(args.keep_opening.read_bytes())) if args.keep_opening else set()
    out, unjudged = [], False
    for path in paths:
        text = (args.root / path).read_text(encoding="utf-8", errors="replace")
        try:
            got = findings(
                path,
                text,
                ranges.get(path, []),
                args.posture,
                LintOptions(
                    allow=allow,
                    repo=args.records,
                    adr_dir=args.adr_dir,
                    max_lines=args.class_c_max_lines,
                    hunks=hunks.get(path),
                    keep_opening=path in keep,
                ),
            )
        except ValueError as err:
            print(
                f"comment-lint: grep -E rejected a comment_lint_allow pattern: {err}",
                file=sys.stderr,
            )
            return 4
        except Exception as err:
            print(
                f"comment-lint: {path}: not judged, the comment reader failed: {err}",
                file=sys.stderr,
            )
            unjudged = True
            continue
        if got is None:
            print(
                f"comment-lint: {path}: no pygments lexer for this name, skipped",
                file=sys.stderr,
            )
            continue
        out.extend(got)
    if out:
        sys.stdout.write("\n".join(out) + "\n")
    return 5 if unjudged else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
