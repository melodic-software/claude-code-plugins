"""Read-only Bash command/sequence path readers and root/glob predicates.

Python 3.10+, standard library only.
"""

from __future__ import annotations

import os
import posixpath
import re
import shlex
from collections.abc import Iterator, Sequence
from pathlib import Path, PurePath, PureWindowsPath

from shell_words import (
    BASH_READERS,
    PIPE,
    SEPARATORS,
    UNQUOTED_EXPANSION,
    InlineItem,
    inline_assignments,
    joined,
)

WIDE_READERS: dict[str, tuple[str, str, bool]] = dict(
    BASH_READERS,
    ls=("aAlhRtrSdF1iGgnopsuUcCxXk", "", False),
    tail=("qvfF", "nc", False),
    stat=("Lt", "", False),
    file=("bLiz", "", False),
)
CWD_READERS = ("ls",)
NO_PATH_COMMANDS = ("echo", "true")
FIND = "find"
FIND_OPTIONS = ("-H", "-L", "-P")
FIND_REFUSED = frozenset(
    {"-exec", "-execdir", "-ok", "-okdir", "-delete", "-fprint", "-fprint0"}
    | {"-fprintf", "-fls", "-anewer", "-cnewer", "-samefile", "-files0-from"}
    | {"-f", "-D"}
)
FIND_REFUSED_PREFIXES = ("-newer", "-O")
WIDE_SEQUENCE_OPS = (";", "&&", "||")
GREP_VALUE_FLAGS = {"e": False, "f": True}
GREP_LONG_FLAGS = {"--regexp": "e", "--file": "f"}
END_OF_FLAGS = "--"
SEQUENCE_OPS = (";", "&&")
CD = "cd"
ENV_SENSITIVE = frozenset(
    {"PATH", "IFS", "CDPATH", "HOME", "ENV", "PWD", "OLDPWD", "SHELLOPTS"}
    | {"GLOBIGNORE", "PS4", "POSIXLY_CORRECT", "TMPDIR", "LANG", "LANGUAGE"}
    | {"NLSPATH", "TZ"}
)
ENV_SENSITIVE_PREFIXES = ("LD_", "LC_", "GREP_", "BASH", "DYLD_")
SAFE_LITERAL = re.compile(r"\A[A-Za-z0-9._:,+=@%-]+\Z")
NUMBER = re.compile(r"\A[-+]?\d+\Z")
SED_ADDRESS = r"(?:\d+|\$|/[^/\\]*/)"
SED_PRINT = re.compile(rf"\A{SED_ADDRESS}(?:,{SED_ADDRESS})?p\Z")
BASH_EXEC = re.compile(r"`|\$\(|[\r\n]")
QUOTED_SPAN = re.compile(r"'[^']*'|\"(?:[^\"\\]|\\.)*\"")
GLOB_CHAR = re.compile(r"[*?\[{]")
SHELL_SPLIT = re.compile(r"[<>|;&()'\"=]")
UNRESOLVED = re.compile(r"[$`*?\[{]|^~|[^\w./-]/")
OWN_PROCESS = re.compile(r"^/+(proc/(self|thread-self)|dev/fd)(/|$)")


def is_windows() -> bool:
    return os.sep == "\\"


def rooted(path: str | None, *, windows: bool | None = None) -> bool:
    """True when path starts at a root, including driveless /tmp/x on Windows."""
    use_win = is_windows() if windows is None else windows
    cls: type[PurePath] = PureWindowsPath if use_win else Path
    seps: tuple[str | None, ...] = ("\\", "/") if use_win else (os.sep, os.altsep)
    return cls(path or "").root[:1] in seps


def plain(word: str | None) -> bool:
    return isinstance(word, str) and rooted(word) and not UNRESOLVED.search(word)


def glob_root(pattern: object) -> str | None:
    """The directory a Glob pattern names before its first glob character."""
    if not isinstance(pattern, str):
        return None
    match = GLOB_CHAR.search(pattern)
    if match is None:
        return pattern
    prefix = pattern[: match.start()]
    probe = prefix + "x" if prefix.endswith(("/", "\\")) else prefix
    parent = Path(probe).parent
    return (
        ""
        if str(parent) == "." and not prefix.startswith(("./", ".\\"))
        else str(parent)
    )


def only_reads(command: object) -> bool:
    """True when every command after opening assignments is a read bash_read_paths
    accepts, joined only by ;, newlines, && or ||."""
    if not isinstance(command, str):
        return False
    resolved = inline_assignments(command)
    if resolved is None:
        return False
    segments: list[list[InlineItem]] = []
    current: list[InlineItem] = []
    for kind, text in resolved[1]:
        if kind == "op" and text in SEPARATORS:
            if current:
                segments.append(current)
            current = []
        else:
            current.append((kind, text))
    if current:
        segments.append(current)
    return bool(segments) and all(
        bash_read_paths(joined(s)) is not None for s in segments
    )


def _validate_assignment_paths(names: dict[str, str]) -> list[str] | None:
    if any(n in ENV_SENSITIVE or n.startswith(ENV_SENSITIVE_PREFIXES) for n in names):
        return None
    paths = [v for v in names.values() if "/" in v or v.startswith("~")]
    if not all(plain(v) for v in paths) or not all(
        SAFE_LITERAL.match(v) for v in names.values() if v not in paths
    ):
        return None
    return paths


def _split_sequence_items(
    items: list[InlineItem], wide: bool
) -> tuple[list[list[InlineItem]], str | None] | None:
    """The segments and the operator after the first one (None for a single segment)."""
    allowed = WIDE_SEQUENCE_OPS if wide else SEQUENCE_OPS
    segments: list[list[InlineItem]] = []
    first_op: str | None = None
    current: list[InlineItem] = []
    for kind, text in items:
        if kind == "op" and text != PIPE:
            if text not in allowed or not current:
                return None
            segments.append(current)
            first_op = first_op or text
            current = []
        else:
            current.append((kind, text))
    if not current:
        return None
    segments.append(current)
    return segments, first_op


def _consume_leading_cd(
    segments: list[list[InlineItem]],
    first_op: str | None,
    cwd: str | None,
    wide: bool,
) -> tuple[list[list[InlineItem]], str | None, list[str]] | None:
    first = segments[0]
    if first[0] == ("word", CD):
        if len(first) != 2 or first[1][0] != "word" or not plain(first[1][1]):
            return None
        if wide and first_op != "&&":
            return None
        normed = posixpath.normpath(first[1][1])
        return segments[1:], normed, [first[1][1], normed]
    return segments, (cwd if wide else None), []


def bash_sequence_read_parts(
    command: object, cwd: str | None = None, wide: bool = False
) -> tuple[tuple[str, ...], tuple[str, ...]] | None:
    """Return (all_paths, file_paths) for a read-only Bash sequence, or None."""
    if not isinstance(command, str):
        return None
    resolved = inline_assignments(command, bare_names=True, drop_stderr=wide)
    if resolved is None:
        if wide:
            return None
        files = bash_read_paths(command)
        return None if files is None else (files, files)
    names, items = resolved
    paths = _validate_assignment_paths(names)
    split = _split_sequence_items(items, wide) if paths is not None else None
    if paths is None or split is None:
        return None
    segments, first_op = split
    if len(segments) == 1 and not names and not wide:
        files = bash_read_paths(command)
        return None if files is None else (files, files)
    after_cd = _consume_leading_cd(segments, first_op, cwd, wide)
    if after_cd is None:
        return None
    segments, cwd, cd_paths = after_cd
    paths += cd_paths
    if not segments:
        return None
    file_paths: list[str] = []
    for segment in segments:
        found = bash_read_paths(joined(segment), cwd=cwd, wide=wide)
        if found is None:
            return None
        paths += found
        file_paths += found
    return tuple(paths), tuple(file_paths)


def bash_sequence_reads(
    command: object, cwd: str | None = None, wide: bool = False
) -> tuple[str, ...] | None:
    """Return all paths read or bound in a read-only Bash sequence, or None."""
    parts = bash_sequence_read_parts(command, cwd=cwd, wide=wide)
    return None if parts is None else parts[0]


def bash_read_paths(
    command: object, cwd: str | None = None, wide: bool = False
) -> tuple[str, ...] | None:
    if not isinstance(command, str):
        return None
    resolved = inline_assignments(command)
    if resolved and resolved[0]:
        command = joined(resolved[1])
    if BASH_EXEC.search(command) or UNQUOTED_EXPANSION.search(
        QUOTED_SPAN.sub("", command)
    ):
        return None
    lexer = shlex.shlex(command, posix=True, punctuation_chars=True)
    lexer.whitespace_split, lexer.commenters = True, ""
    try:
        words = list(lexer)
    except ValueError:
        return None
    paths: list[str] = []
    segment: list[str] = []
    for word in [*words, PIPE]:
        if word != PIPE:
            if not word.strip(lexer.punctuation_chars):
                return None
            segment.append(word)
            continue
        found = segment_read_paths(segment, cwd=cwd, wide=wide)
        if found is None:
            return None
        paths += found
        segment = []
    return tuple(paths) if paths or wide else None


def operand_path(word: str | None, cwd: str | None, wide: bool = False) -> str | None:
    """Return word as a plain rooted path or joined to cwd, else None."""
    if cwd and word and not rooted(word) and word != "-" and not word.startswith("~"):
        if wide and ".." in word.split("/"):
            return None
        word = posixpath.join(cwd, word)
    return word if plain(word) else None


def find_read_paths(words: Sequence[str], cwd: str | None) -> list[str] | None:
    """Start paths of a find command (or cwd when none named), else None."""
    if any(w in FIND_REFUSED or w.startswith(FIND_REFUSED_PREFIXES) for w in words):
        return None
    rest = list(words[1:])
    while rest and rest[0] in FIND_OPTIONS:
        rest.pop(0)
    starts: list[str] = []
    while rest and not rest[0].startswith(("-", "(", "!")):
        starts.append(rest.pop(0))
    resolved = [operand_path(w, cwd, wide=True) for w in starts] if starts else [cwd]
    if any(p is None for p in resolved):
        return None
    return [p for p in resolved if p is not None]


def _consume_grep_flag(
    flag: str,
    value: str | None,
    state: tuple[set[str], list[str], str | None, bool],
) -> bool:
    seen, paths, cwd, wide = state
    seen.add(flag)
    if GREP_VALUE_FLAGS[flag] and value is not None:
        value = operand_path(value, cwd, wide)
    if value is None:
        return False
    if GREP_VALUE_FLAGS[flag]:
        paths.append(value)
    return True


def _consume_short_cluster(
    cluster: str,
    rest: Iterator[str],
    spec: tuple[str, str, bool],
    state: tuple[set[str], list[str], str | None, bool],
) -> bool:
    flags, numeric, grep = spec
    seen = state[0]
    if numeric and cluster.isdigit():
        return True
    for i, flag in enumerate(cluster):
        if flag in numeric:
            value = cluster[i + 1 :] or next(rest, "")
            return bool(NUMBER.match(value))
        if grep and flag in GREP_VALUE_FLAGS:
            return _consume_grep_flag(flag, cluster[i + 1 :] or next(rest, None), state)
        if flag not in flags:
            return False
        seen.add(flag)
    return True


def _parse_reader_words(
    words: Sequence[str],
    spec: tuple[str, str, bool],
    state: tuple[set[str], list[str], str | None, bool],
) -> list[str] | None:
    grep = spec[2]
    operands: list[str] = []
    rest = iter(words[1:])
    for word in rest:
        name, glued, value = word.partition("=")
        if grep and word == END_OF_FLAGS:
            operands += rest
        elif grep and name in GREP_LONG_FLAGS:
            arg = value if glued else next(rest, None)
            if not _consume_grep_flag(GREP_LONG_FLAGS[name], arg, state):
                return None
        elif word.startswith("-") and len(word) > 1:
            if not _consume_short_cluster(word[1:], rest, spec, state):
                return None
        else:
            operands.append(word)
    return operands


def segment_read_paths(
    words: Sequence[str], cwd: str | None = None, wide: bool = False
) -> list[str] | None:
    readers = WIDE_READERS if wide else BASH_READERS
    if wide and words and words[0] in NO_PATH_COMMANDS:
        return []
    if wide and words and words[0] == FIND:
        return find_read_paths(words, cwd)
    if not words or words[0] not in readers:
        return None
    flags, numeric, takes_script = readers[words[0]]
    grep = words[0] != "sed" and takes_script
    seen: set[str] = set()
    paths: list[str] = []
    operands = _parse_reader_words(
        words, (flags, numeric, grep), (seen, paths, cwd, wide)
    )
    if operands is None:
        return None
    script = ""
    if takes_script and not (grep and seen & set(GREP_VALUE_FLAGS)):
        if not operands:
            return None
        script, operands = operands[0], operands[1:]
    raw_operands: list[str | None] = (
        [cwd] if wide and words[0] in CWD_READERS and not operands else list(operands)
    )
    resolved_operands = [operand_path(word, cwd, wide) for word in raw_operands]
    if any(p is None for p in resolved_operands):
        return None
    if words[0] == "sed" and ("n" not in seen or not SED_PRINT.match(script)):
        return None
    return paths + [p for p in resolved_operands if p is not None]
