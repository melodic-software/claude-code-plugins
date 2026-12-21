"""Bash command path extraction, segmentation, redirect write detection, and search parsing.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import posixpath
from collections.abc import Sequence

from bash_reads import (
    END_OF_FLAGS,
    NUMBER,
    OWN_PROCESS,
    SHELL_SPLIT,
    UNRESOLVED,
    bash_read_paths,
    bash_sequence_read_parts,
    bash_sequence_reads,
    find_read_paths,
    glob_root,
    is_windows,
    only_reads,
    operand_path,
    plain,
    rooted,
    segment_read_paths,
)
from shell_words import (
    ASSIGNMENT,
    BARE_WORD,
    DEV_NULL,
    EXPANDING,
    GLOBBING,
    NOT_SPLIT,
    PIPE,
    REDIRECT,
    SUBSTITUTION,
    CommandSegment,
    SegmentWord,
    ShellWord,
    assignment,
    inline_assignments,
    shell_tokens,
    shell_words,
)

TRAILING_PIPED = ("head", "tail")
SEARCH_COMMANDS = ("find", "grep", "egrep", "fgrep")
FIND_NAME_TESTS = ("-name", "-iname", "-path", "-ipath", "-wholename", "-iwholename")
FIND_VALUE_TESTS = ("-type", "-maxdepth", "-mindepth")
FIND_NEGATIONS = ("!", "-not")
FIND_CONNECTIVES = ("-a", "-and", "-print", "-xdev")
GREP_SEARCH_FLAGS = "rRIilLnsHhwFEcoqx"

__all__ = [
    "FIND_CONNECTIVES",
    "FIND_NAME_TESTS",
    "FIND_NEGATIONS",
    "FIND_VALUE_TESTS",
    "GREP_SEARCH_FLAGS",
    "SEARCH_COMMANDS",
    "TRAILING_PIPED",
    "bash_paths",
    "bash_read_paths",
    "bash_sequence_read_parts",
    "bash_sequence_reads",
    "command_segments",
    "find_read_paths",
    "find_terms",
    "glob_root",
    "grep_terms",
    "is_windows",
    "only_reads",
    "operand_path",
    "plain",
    "rooted",
    "search_words",
    "segment_read_paths",
    "writes_file",
]


def _drop_nonfile_redirects(words: list[ShellWord]) -> list[ShellWord]:
    kept: list[ShellWord] = []
    skip = False
    for index, (text, lead, simple) in enumerate(words):
        if skip:
            skip = False
            continue
        redirect = REDIRECT.fullmatch(text)
        if redirect and redirect.group(1):
            continue
        if redirect and [w for w, _, _ in words[index + 1 : index + 2]] == [DEV_NULL]:
            skip = True
            continue
        kept.append((text, lead, simple))
    return kept


def bash_paths(command: object) -> tuple[str | None, ...]:
    """The paths a Bash command names, adding None when any target is unresolved,
    cwd-relative, OWN_PROCESS, or unparsable."""
    resolved = inline_assignments(command) if isinstance(command, str) else None
    read = bash_read_paths(command) if resolved and not resolved[0] else None
    if read is not None:
        own = any(OWN_PROCESS.search(posixpath.normpath(v)) for v in read)
        return (*read, None) if own else read
    raw_words = shell_words(command) if isinstance(command, str) else None
    if not raw_words:
        return (None,)
    words = _drop_nonfile_redirects(raw_words)
    if not words:
        return (None,)
    values: list[tuple[str, bool]] = []
    named: dict[int, bool] = {}
    target = False
    for text, lead, simple in words:
        first = lead and not SHELL_SPLIT.match(text)
        pieces = [v for v in SHELL_SPLIT.split(text) if v]
        values += [(v, first and k == 0) for k, v in enumerate(pieces)]
        argument = not (target or REDIRECT.match(text))
        target = REDIRECT.fullmatch(text) is not None
        if simple is not None and not (lead and ASSIGNMENT.match(text)):
            named[simple] = named.get(simple, False) or (
                argument
                and any(rooted(v) for k, v in enumerate(pieces) if k or not first)
            )
    paths: tuple[str, ...] = tuple(v for v, _ in values if rooted(v))
    unresolved = (
        any(UNRESOLVED.search(v) or (not rooted(v) and "/" in v) for v, _ in values)
        or any(not (lead or rooted(v) or v.startswith("-")) for v, lead in values)
        or any(OWN_PROCESS.search(posixpath.normpath(v)) for v in paths)
        or not all(named.values())
    )
    return (*paths, None) if unresolved or not paths else paths


def command_segments(command: object) -> list[CommandSegment] | None:
    tokens = shell_tokens(command) if isinstance(command, str) else None
    words = (
        shell_words(command)
        if tokens is not None and isinstance(command, str)
        else None
    )
    if tokens is None or not words:
        return None
    if any(
        token[1] in NOT_SPLIT
        if token[0] == "op"
        else any(quote != "'" and SUBSTITUTION.search(part) for part, quote in token[1])
        for token in tokens
    ):
        return None
    segments: list[CommandSegment] = []
    current: list[SegmentWord] = []
    assigns, expands = True, False
    texts = iter(words)
    for token in tokens:
        if token[0] == "word":
            text = next(texts)[0]
            current.append(tuple(token[1]) if EXPANDING.search(text) else text)
            assigns = assigns and assignment(token[1]) is not None
            expands = (
                expands
                or "$" in text
                or any(
                    quote is None and GLOBBING.search(part) for part, quote in token[1]
                )
            )
        elif token[1] == PIPE:
            current.append(None)
            assigns = False
        elif current:
            segments.append((tuple(current), assigns, expands))
            current, assigns, expands = [], True, False
    if current:
        segments.append((tuple(current), assigns, expands))
    return segments


def writes_file(words: Sequence[SegmentWord]) -> bool:
    """True when a command's words may redirect into a file (excluding fd
    duplication/close and /dev/null targets)."""
    rendered: tuple[str | None, ...] = tuple(
        "".join(part for part, _ in w) if isinstance(w, tuple) else w for w in words
    )
    for index, word in enumerate(rendered):
        if not isinstance(word, str) or not ("<" in word or ">" in word):
            continue
        full = REDIRECT.fullmatch(word)
        if full and full.group(1):
            continue
        if full and rendered[index + 1 : index + 2] == (DEV_NULL,):
            continue
        return True
    return False


def search_words(command: object) -> list[str] | None:
    segments = command_segments(command)
    if (
        not segments
        or len(segments) != 1
        or segments[0][2]
        or writes_file(segments[0][0])
    ):
        return None
    words: list[str | None] = [
        "".join(part for part, _ in w) if isinstance(w, tuple) else w
        for w in segments[0][0]
    ]
    stages: list[list[str]] = [[]]
    for word in words:
        if word is None:
            stages.append([])
        else:
            stages[-1].append(word)
    if words[0] not in SEARCH_COMMANDS or any(
        not stage
        or stage[0] not in TRAILING_PIPED
        or not all(NUMBER.match(w) or w.startswith("-") for w in stage[1:])
        for stage in stages[1:]
    ):
        return None
    out: list[str] = []
    drop = False
    for word in stages[0]:
        if drop:
            drop = False
            continue
        full = REDIRECT.fullmatch(word)
        if full:
            drop = not full.group(1)
            continue
        out.append(word)
    return out


def find_terms(words: Sequence[str]) -> list[str | None] | None:
    rest = iter(words[1:])
    terms: list[str | None] = []
    started = False
    for word in rest:
        if not started and not word.startswith("-") and word != "!":
            continue
        started = True
        if word in FIND_NEGATIONS:
            if next(rest, None) not in FIND_NAME_TESTS or next(rest, None) is None:
                return None
        elif word in FIND_NAME_TESTS:
            terms.append(next(rest, None))
        elif word in FIND_VALUE_TESTS:
            if not BARE_WORD.match(next(rest, "") or ""):
                return None
        elif word not in FIND_CONNECTIVES:
            return None
    return terms or None


def grep_terms(words: Sequence[str]) -> list[str | None] | None:
    rest = iter(words[1:])
    terms: list[str | None] = []
    operands: list[str | None] = []
    flags = True
    for word in rest:
        if flags and word == END_OF_FLAGS:
            flags = False
        elif flags and word.startswith("-") and word != "-":
            cluster = word[1:]
            for i, flag in enumerate(cluster):
                if flag == "e":
                    terms.append(cluster[i + 1 :] or next(rest, None))
                    break
                if flag not in GREP_SEARCH_FLAGS:
                    return None
        else:
            operands.append(word)
    if not terms:
        terms = operands[:1]
    return terms or None
