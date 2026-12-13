"""Harness-agnostic shell parsing, relevance, and read-only Bash rules for disk-hygiene."""

from __future__ import annotations

import functools
import os
import re
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol

import guard_powershell_rules

ENGINE_MARKER = "hygiene.py"

SHELL_EXPANSION_OR_OPERATOR_CHARS = frozenset("{}$*?[]~`()<>;|&\r\n\t!#")
_WHOLE_WORD_QUOTED = re.compile(r"(?<![^ ])(?P<q>['\"])[^'\"]*(?P=q)(?= |$)")
_BRACES = str.maketrans("", "", "{}")

OPERATOR_LABELS: dict[str, str] = {
    char: label
    for chars, label in (
        ("|", "a pipe"),
        ("<>", "a redirect"),
        (";", "a ';'"),
        ("&", "an '&'"),
        ("$`(){}", "a substitution or expansion"),
        ("*?[]~", "a glob or tilde"),
        ("\r\n\t", "a newline or tab"),
        ("!#", "a '!' or '#'"),
    )
    for char in chars
}

_MARKER_TOKEN_SPLIT = re.compile(r"[^A-Za-z0-9._\-/\\:]+")
_MARKER_TOKEN = re.compile(r"[A-Za-z0-9._\-/\\:]+")
_LINE_CONTINUATION = re.compile(r"\\\r?\n")
_PATH_SEPARATOR = re.compile(r"[/\\:]")
_COARSE_TOKEN = re.compile(r"(?:'[^']*'|\"[^\"]*\"|[^\s'\"])+")
_QUOTE_STRIP = str.maketrans("", "", "'\"")

LAUNCHER_WRAPPERS = guard_powershell_rules.LAUNCHER_WRAPPERS
display_text = guard_powershell_rules.display_text
owner_run_tail = guard_powershell_rules.owner_run_tail
powershell_decision = guard_powershell_rules.powershell_decision
powershell_literal_paths = guard_powershell_rules.powershell_literal_paths
powershell_mutation_verdict = guard_powershell_rules.powershell_mutation_verdict
powershell_without_string_data = guard_powershell_rules.powershell_without_string_data

_BASH_CODE_CHARS = frozenset("$`\\#;&|<>(){}\r\n")
_BASH_READERS = frozenset({"cat", "head", "tail", "wc", "grep", "rg", "git", "gh"})
_BASH_READER_SUBCOMMANDS: dict[str, frozenset[str]] = {
    "git": frozenset({"show", "log", "diff", "grep"}),
    "gh": frozenset({"issue", "pr"}),
}
_BASH_QUOTE_STRIP = str.maketrans("", "", "'\"")
_BASH_QUOTED_HEREDOC = re.compile(
    r"<<-?[ \t]*(['\"])([A-Za-z0-9_]+)\1(?=[ \t\n;&|<>()]|$)"
)
_SED_PRINT_OPTIONS = re.compile(r"-[nErsuz]+")
_SED_LINE_RANGE_PRINT = re.compile(r"\d+(?:,\d+)?p")

READONLY_SUPPORTING_BASH_HEADS = frozenset(
    {
        "ls",
        "test",
        "stat",
        "du",
        "pwd",
        "basename",
        "dirname",
        "find",
        "file",
    }
)
_FIND_SIDE_EFFECT_PRIMARIES = frozenset(
    {
        "-delete",
        "-exec",
        "-execdir",
        "-ok",
        "-okdir",
        "-fprint",
        "-fprint0",
        "-fprintf",
        "-fls",
    }
)
_TRUSTED_READONLY_BIN_PREFIXES = (
    "/bin/",
    "/usr/bin/",
    "/usr/local/bin/",
    "/sbin/",
    "/usr/sbin/",
    # Ubuntu 25.10+ uutils: /usr/bin/<tool> is a symlink into /usr/lib/cargo/bin/coreutils/.
    # https://bugs.launchpad.net/bugs/2127231
    "/usr/lib/cargo/bin/coreutils/",
    "/mingw64/bin/",
)
_NT_GIT_TRUSTED_BIN_SUBDIRS = (
    ("usr", "bin"),
    ("mingw64", "bin"),
    ("mingw32", "bin"),
)
_NT_SYSTEM_TRUSTED_BIN_SUBDIRS = (
    ("System32",),
    ("SysWOW64",),
)


class PathOps(Protocol):
    """Minimal path-operation seam matching ``os.path`` for host-portable probes."""

    def samefile(
        self, f1: str | os.PathLike[str], f2: str | os.PathLike[str]
    ) -> bool: ...
    def isabs(self, s: str | os.PathLike[str]) -> bool: ...
    def join(self, a: str | os.PathLike[str], *p: str | os.PathLike[str]) -> str: ...
    def splitdrive(self, p: str | os.PathLike[str]) -> tuple[str, str]: ...


class _PathlibPathOps:
    """Default ``pathlib.Path`` implementation with zero ``os.path`` imports."""

    def samefile(self, f1: str | os.PathLike[str], f2: str | os.PathLike[str]) -> bool:
        return Path(f1).samefile(Path(f2))

    def isabs(self, s: str | os.PathLike[str]) -> bool:
        return Path(s).is_absolute()

    def join(self, a: str | os.PathLike[str], *p: str | os.PathLike[str]) -> str:
        return os.fspath(Path(a).joinpath(*p))

    def splitdrive(self, p: str | os.PathLike[str]) -> tuple[str, str]:
        path = Path(p)
        drive = path.drive
        text = os.fspath(p)
        if drive and text.casefold().startswith(drive.casefold()):
            return text[: len(drive)], text[len(drive) :]
        return "", text


DEFAULT_PATH_OPS: PathOps = _PathlibPathOps()


@dataclass(frozen=True)
class RelevanceOptions:
    """Explicit inputs for engine-gate relevance classification."""

    engine_script: Path
    within_cache_family: Callable[[str], bool] | None = None
    cwd: Path | None = None
    path_ops: PathOps = DEFAULT_PATH_OPS


@dataclass(frozen=True)
class ReadonlyHeadOptions:
    """Explicit Windows root resolvers for read-only supporting command checks."""

    nt_git_roots_fn: Callable[[], tuple[Path, ...]] | None = None
    nt_trusted_roots_fn: Callable[[], tuple[Path, ...]] | None = None
    trusted_head_fn: Callable[[str], bool] | None = None


def normalize_case(value: str) -> str:
    if os.name == "nt":
        return value.replace("/", "\\").lower()
    return value


def script_path_key(value: str, *, cwd: Path | None = None) -> str | None:
    candidate = Path(value)
    if cwd is not None and not candidate.is_absolute():
        candidate = cwd / candidate
    try:
        resolved = candidate.resolve(strict=True)
    except OSError:
        return None
    return normalize_case(os.fspath(resolved))


def without_quoted_braces(command: str) -> str:
    return _WHOLE_WORD_QUOTED.sub(lambda m: m.group().translate(_BRACES), command)


def _read_quoted_word(
    command: str, index: int, *, allow_backslash: bool
) -> tuple[str, int] | None:
    quote = command[index]
    end = command.find(quote, index + 1)
    if end < 0:
        return None
    word = command[index + 1 : end]
    if not word or "'" in word or '"' in word:
        return None
    if quote == '"' and "\\\\" in word and not allow_backslash:
        return None
    next_index = end + 1
    if next_index < len(command) and command[next_index] != " ":
        return None
    return word, next_index


def _read_unquoted_word(
    command: str, index: int, *, allow_backslash: bool
) -> tuple[str, int] | None:
    end = command.find(" ", index)
    if end < 0:
        end = len(command)
    word = command[index:end]
    if (
        not word
        or ("\\" in word and not allow_backslash)
        or "'" in word
        or '"' in word
        or any(value.isspace() for value in word)
    ):
        return None
    return word, end


def literal_shell_words(
    command: str, *, allow_backslash: bool = False
) -> list[str] | None:
    if not command or any(
        value in SHELL_EXPANSION_OR_OPERATOR_CHARS
        for value in without_quoted_braces(command)
    ):
        return None
    words: list[str] = []
    index = 0
    while index < len(command):
        if command[index] == " ":
            index += 1
            continue
        parsed = (
            _read_quoted_word(command, index, allow_backslash=allow_backslash)
            if command[index] in {"'", '"'}
            else _read_unquoted_word(command, index, allow_backslash=allow_backslash)
        )
        if parsed is None:
            return None
        word, index = parsed
        words.append(word)
    return words


def unparsable_reason(command: str) -> str:
    for char in without_quoted_braces(command):
        if char in OPERATOR_LABELS:
            culprit = f"{OPERATOR_LABELS[char]} ({char!r})"
            break
    else:
        culprit = (
            "a backslash"
            if "\\" in command
            else "a quote that does not wrap a whole word, or a non-space whitespace character"
        )
    return f"The command contains {culprit}, so it is not one plain literal invocation."


def marker_tokens(command: str) -> list[str]:
    unfolded = _LINE_CONTINUATION.sub("", command)
    return [token for token in _MARKER_TOKEN_SPLIT.split(unfolded) if token]


def marker_tokens_with_words(command: str) -> list[tuple[str, str]]:
    unfolded = _LINE_CONTINUATION.sub("", command)
    words = [
        (match.start(), match.end(), match.group().translate(_QUOTE_STRIP))
        for match in _COARSE_TOKEN.finditer(unfolded)
    ]
    pairs: list[tuple[str, str]] = []
    for match in _MARKER_TOKEN.finditer(unfolded):
        owner = next(
            (
                text
                for start, end, text in words
                if start <= match.start() and match.end() <= end
            ),
            match.group(),
        )
        pairs.append((match.group(), owner))
    return pairs


def carries_marker(word: str) -> bool:
    name = _PATH_SEPARATOR.split(word.casefold().rstrip("/\\"))[-1]
    return name == ENGINE_MARKER


def is_interpreter(word: str) -> bool:
    base = Path(word.casefold()).name
    return base.startswith("python") or base in {"py", "py.exe"}


def reads_as_engine_payload(word: str) -> bool:
    folded = word.casefold()
    if carries_marker(word) or ENGINE_MARKER not in folded:
        return False
    if " " in word:
        first_token = folded.split()[0]
        if carries_marker(first_token) or is_interpreter(first_token):
            return True
    return "python" in folded


def _bash_reader_option_runs_program(reader: str, word: str) -> bool:
    if reader == "rg":
        return word.startswith(("--pre", "--hostname-bin"))
    if reader != "git" or not word.startswith("-"):
        return False
    if word.startswith("--"):
        name = word.split("=", 1)[0]
        return len(name) > 2 and (
            "--open-files-in-pager".startswith(name) or "--output".startswith(name)
        )
    return "c" in word or "O" in word


def _strip_bash_strings(command: str) -> str | None:
    out: list[str] = []
    index = 0
    while index < len(command):
        char = command[index]
        if char in {"'", '"'}:
            end = command.find(char, index + 1)
            if end < 0:
                return None
            if char == '"' and ("$" in command[index:end] or "`" in command[index:end]):
                return None
            out.append("_")
            index = end + 1
            continue
        if char in _BASH_CODE_CHARS:
            return None
        out.append(char)
        index += 1
    return "".join(out)


def bash_without_string_data(command: str) -> str | None:
    if "\\" in command:
        return None
    stripped = _strip_bash_strings(command)
    if stripped is None:
        return None
    words = stripped.split()
    if not words or command.lstrip(" \t")[:1] in {"'", '"'}:
        return None
    if words[0] not in _BASH_READERS:
        return None
    subcommands = _BASH_READER_SUBCOMMANDS.get(words[0])
    if subcommands is not None and (len(words) < 2 or words[1] not in subcommands):
        return None
    if any(
        _bash_reader_option_runs_program(words[0], word)
        for word in command.translate(_BASH_QUOTE_STRIP).split()[1:]
    ):
        return None
    return stripped


def _heredoc_body_end(
    command: str, index: int, delimiter: str, *, strip_tabs: bool
) -> int:
    while True:
        newline = command.find("\n", index)
        end = len(command) if newline < 0 else newline
        line = command[index:end]
        if (line.lstrip("\t") if strip_tabs else line) == delimiter:
            return end if newline < 0 else end + 1
        if newline < 0:
            return -1
        index = newline + 1


def _consume_heredocs(
    command: str, index: int, heredocs: list[tuple[str, bool]]
) -> int:
    for delimiter, strip_tabs in heredocs:
        index = _heredoc_body_end(command, index, delimiter, strip_tabs=strip_tabs)
        if index < 0:
            return -1
    return index


def _read_bash_quoted(command: str, index: int) -> tuple[str, int] | None:
    char = command[index]
    end = command.find(char, index + 1)
    if end < 0 or "\\" in command[index:end]:
        return None
    return command[index : end + 1], end + 1


def _separator_width(command: str, index: int) -> int:
    char = command[index]
    if command.startswith(("&&", "||"), index):
        return 2
    if char in {";", "|"}:
        return 1
    return 0


def _read_bash_heredoc(command: str, index: int) -> tuple[tuple[str, bool], int] | None:
    match = _BASH_QUOTED_HEREDOC.match(command, index)
    if match is None:
        return None
    return (match.group(2), match.group().startswith("<<-")), match.end()


def _advance_bash_segment(
    command: str,
    index: int,
    heredocs: list[tuple[str, bool]],
) -> tuple[bool, int] | None:
    if command[index] == "\n":
        next_index = _consume_heredocs(command, index + 1, heredocs)
        if next_index < 0:
            return None
        heredocs.clear()
        return True, next_index
    sep_width = _separator_width(command, index)
    if sep_width:
        return True, index + sep_width
    return False, index


def bash_list_segments(command: str) -> list[str] | None:
    segments: list[str] = []
    current: list[str] = []
    heredocs: list[tuple[str, bool]] = []
    index = 0
    while index < len(command):
        char = command[index]
        if char == "\\":
            return None
        if char in {"'", '"'}:
            quoted = _read_bash_quoted(command, index)
            if quoted is None:
                return None
            chunk, index = quoted
            current.append(chunk)
            continue
        if command.startswith("<<", index):
            heredoc = _read_bash_heredoc(command, index)
            if heredoc is None:
                return None
            spec, index = heredoc
            heredocs.append(spec)
            continue
        step = _advance_bash_segment(command, index, heredocs)
        if step is None:
            return None
        flushed, next_index = step
        if flushed:
            segments.append("".join(current))
            current = []
            index = next_index
            continue
        current.append(char)
        index += 1
    if heredocs:
        return None
    segments.append("".join(current))
    return [segment for segment in segments if segment.strip()]


def sed_prints_lines(segment: str) -> bool:
    words = literal_shell_words(segment.strip())
    if not words or words[0] != "sed":
        return False
    rest = words[1:]
    while rest and rest[0].startswith("-"):
        if _SED_PRINT_OPTIONS.fullmatch(rest[0]) is None:
            return False
        rest = rest[1:]
    return (
        len(rest) >= 2
        and _SED_LINE_RANGE_PRINT.fullmatch(rest[0]) is not None
        and not any(word.startswith("-") for word in rest[1:])
    )


def bash_reads_only(command: str) -> bool:
    segments = bash_list_segments(command)
    return bool(segments) and all(
        bash_without_string_data(segment) is not None or sed_prints_lines(segment)
        for segment in segments
    )


class _EngineMatcher:
    """Path-identity probes bound to one bundled engine script and working directory."""

    def __init__(self, options: RelevanceOptions) -> None:
        self.bundled = options.engine_script
        self.cwd = options.cwd
        self.path_ops = options.path_ops
        self._within_family = options.within_cache_family
        self.engine_drive = self.path_ops.splitdrive(self.bundled.parent)[0].casefold()

    def _resolve_written(self, word: str) -> str:
        if self.cwd is not None and word and not self.path_ops.isabs(word):
            return self.path_ops.join(self.cwd, word)
        return word

    def samefile(self, word: str) -> bool:
        try:
            return self.path_ops.samefile(self._resolve_written(word), self.bundled)
        except (OSError, ValueError):
            return False

    def in_engine_dir(self, word: str) -> bool:
        try:
            return self.path_ops.samefile(
                self.path_ops.join(self.bundled.parent, word), self.bundled
            )
        except (OSError, ValueError):
            return False

    def same_file_as_bundled(self, word: str) -> bool:
        return self.samefile(word) or (
            not self.path_ops.isabs(word) and self.in_engine_dir(word)
        )

    def names_engine(self, candidate: str) -> bool:
        return self.samefile(candidate) or (
            bool(candidate)
            and not self.path_ops.isabs(candidate)
            and self.path_ops.splitdrive(candidate)[0].casefold()
            in {"", self.engine_drive}
            and self.in_engine_dir(candidate)
        )

    def within_family(self, candidate: str) -> bool:
        if self._within_family is None:
            return False
        return self._within_family(self._resolve_written(candidate))

    def any_pair_hits_engine_or_family(self, command: str) -> bool:
        return any(
            self.samefile(candidate)
            or (carries_marker(token) and self.within_family(candidate))
            for token, word in marker_tokens_with_words(command)
            for candidate in (token, word)
        )

    def provably_other_file(self, token: str, word: str) -> bool:
        return any(
            self.path_ops.isabs(candidate)
            and script_path_key(candidate, cwd=self.cwd) is not None
            and not self.samefile(candidate)
            and not self.within_family(candidate)
            for candidate in (token, word)
        )


def _powershell_data_free_relevant(
    command: str, matcher: _EngineMatcher
) -> tuple[bool, str]:
    if matcher.any_pair_hits_engine_or_family(command):
        return True, command
    written_words = literal_shell_words(command, allow_backslash=True)
    candidates = [token.strip("'\"") for token in command.split()] + (
        [] if written_words is None else list(written_words)
    )
    if any(matcher.samefile(candidate) for candidate in dict.fromkeys(candidates)):
        return True, command
    return False, command


def _words_relevant(command: str, words: list[str], matcher: _EngineMatcher) -> bool:
    if matcher.any_pair_hits_engine_or_family(command):
        return True
    wrapper_indices = [
        index
        for index, word in enumerate(words)
        if Path(word.casefold()).name in LAUNCHER_WRAPPERS
    ]
    for index, word in enumerate(words):
        if carries_marker(word):
            if matcher.samefile(word) or matcher.within_family(word):
                return True
            if script_path_key(word, cwd=matcher.cwd) is not None:
                continue
            if (
                index == 0
                or matcher.path_ops.isabs(word)
                or any(is_interpreter(w) for w in words[:index])
                or any(w_index < index for w_index in wrapper_indices)
            ):
                return True
            continue
        if reads_as_engine_payload(word):
            return True
    return False


def engine_gate_relevant(
    command: str,
    tool_name: str = "Bash",
    *,
    options: RelevanceOptions,
) -> bool:
    matcher = _EngineMatcher(options)
    allow_backslash = tool_name == "PowerShell"
    if not allow_backslash and bash_reads_only(command):
        return False
    data_free = powershell_without_string_data(command) if allow_backslash else None
    if data_free is not None:
        hit, _ = _powershell_data_free_relevant(command, matcher)
        if hit:
            return True
        command = data_free
    marker_candidates = marker_tokens(command)
    if not any(carries_marker(token) for token in marker_candidates):
        words = literal_shell_words(command, allow_backslash=allow_backslash)
        extra = (
            [token.strip("'\"") for token in command.split()]
            if words is None
            else list(words)
        )
        return any(
            matcher.names_engine(candidate)
            for candidate in dict.fromkeys([*marker_candidates, *extra])
        )
    words = literal_shell_words(command, allow_backslash=allow_backslash)
    if words is None:
        pairs = marker_tokens_with_words(command)
        if any(matcher.same_file_as_bundled(token) for token, _ in pairs):
            return True
        marker_pairs = [pair for pair in pairs if carries_marker(pair[0])]
        return not (
            marker_pairs
            and all(
                matcher.provably_other_file(token, word) for token, word in marker_pairs
            )
        )
    return _words_relevant(command, words, matcher)


def parse_bracket_test_words(command: str) -> list[str] | None:
    text = command.strip()
    if len(text) < 2 or text[0] != "[" or text[-1] != "]":
        return None
    interior = text[1:-1]
    if SHELL_EXPANSION_OR_OPERATOR_CHARS.intersection(without_quoted_braces(interior)):
        return None
    stripped = interior.strip()
    if not stripped:
        return []
    return literal_shell_words(stripped)


def is_readonly_find(tokens: list[str]) -> bool:
    return not any(
        token.casefold() in _FIND_SIDE_EFFECT_PRIMARIES for token in tokens[1:]
    )


def readonly_supporting_basename(head: str) -> str:
    name = _PATH_SEPARATOR.split(head.rstrip("/\\"))[-1]
    if os.name == "nt" and name.lower().endswith((".exe", ".com", ".bat", ".cmd")):
        return name[:-4]
    return name


def nt_known_git_installation_roots() -> tuple[Path, ...]:
    roots: list[Path] = []
    for key in ("ProgramFiles", "ProgramFiles(x86)"):
        base = os.environ.get(key)
        if not base:
            continue
        try:
            candidate = (Path(base) / "Git").resolve()
        except OSError:
            continue
        if candidate.is_dir():
            roots.append(candidate)
    return tuple(roots)


def _system_root_env() -> str | None:
    for key, value in os.environ.items():
        if key.casefold() == "systemroot" and value:
            return value
    return None


@functools.lru_cache(maxsize=1)
def nt_trusted_readonly_bin_roots() -> tuple[Path, ...]:
    """Resolved absolute Windows directories whose contents the belt trusts."""
    return compute_nt_trusted_readonly_bin_roots(nt_known_git_installation_roots)


def compute_nt_trusted_readonly_bin_roots(
    git_roots_fn: Callable[[], tuple[Path, ...]],
) -> tuple[Path, ...]:
    roots: list[Path] = []
    for git_root in git_roots_fn():
        roots.extend(git_root.joinpath(*parts) for parts in _NT_GIT_TRUSTED_BIN_SUBDIRS)
    system_root = _system_root_env()
    if system_root:
        try:
            resolved_system = Path(system_root).resolve()
        except OSError:
            pass
        else:
            roots.extend(
                resolved_system.joinpath(*parts)
                for parts in _NT_SYSTEM_TRUSTED_BIN_SUBDIRS
            )
    return tuple(roots)


def _is_within_directory(path: Path, directory: Path) -> bool:
    base = directory.as_posix().casefold().rstrip("/")
    if not base:
        return False
    return path.as_posix().casefold().startswith(base + "/")


def path_under_trusted_readonly_bin(
    path: Path,
    *,
    nt_trusted_roots_fn: Callable[[], tuple[Path, ...]] | None = None,
) -> bool:
    if not path.is_file():
        return False
    roots_fn = nt_trusted_roots_fn or nt_trusted_readonly_bin_roots
    if os.name == "nt" and any(_is_within_directory(path, root) for root in roots_fn()):
        return True
    key = path.as_posix()
    return any(key.startswith(prefix) for prefix in _TRUSTED_READONLY_BIN_PREFIXES)


def _msys_head_trusted(head: str, opts: ReadonlyHeadOptions) -> bool:
    rel_parts = tuple(part for part in head.split("/") if part)
    if not rel_parts:
        return False
    git_roots_fn = opts.nt_git_roots_fn or nt_known_git_installation_roots
    for git_root in git_roots_fn():
        mapped = git_root.joinpath(*rel_parts)
        for variant in (
            mapped,
            mapped.with_suffix(".exe"),
            mapped.with_suffix(".EXE"),
        ):
            try:
                resolved = variant.resolve()
            except OSError:
                continue
            if path_under_trusted_readonly_bin(
                resolved, nt_trusted_roots_fn=opts.nt_trusted_roots_fn
            ):
                return True
    return False


def trusted_system_readonly_head(
    head: str, *, options: ReadonlyHeadOptions | None = None
) -> bool:
    if not head or ("/" not in head and "\\" not in head):
        return False
    opts = options or ReadonlyHeadOptions()
    if os.name == "nt" and head.startswith("/") and not head.startswith("//"):
        return _msys_head_trusted(head, opts)
    candidate = Path(head)
    if not candidate.is_absolute():
        return False
    try:
        resolved = candidate.resolve()
    except OSError:
        return False
    return path_under_trusted_readonly_bin(
        resolved, nt_trusted_roots_fn=opts.nt_trusted_roots_fn
    )


def absolute_bracket_test_words(command: str) -> tuple[str, list[str]] | None:
    text = command.strip()
    space = text.find(" ")
    if space < 0:
        return None
    head = text[:space]
    if not head.endswith("[") or ("/" not in head and "\\" not in head):
        return None
    rest = text[space + 1 :]
    if rest != "]" and not rest.endswith(" ]"):
        return None
    interior = "" if rest == "]" else rest[:-1].strip()
    if not interior:
        return head, []
    words = literal_shell_words(interior)
    return None if words is None else (head, words)


def is_exact_readonly_supporting_command(
    command: str, *, options: ReadonlyHeadOptions | None = None
) -> bool:
    """Return True for one literal-form read-only supporting Bash command."""
    check_head: Callable[[str], bool] = (
        options.trusted_head_fn
        if options is not None and options.trusted_head_fn is not None
        else lambda h: trusted_system_readonly_head(h, options=options)
    )
    absolute_bracket = absolute_bracket_test_words(command)
    if absolute_bracket is not None:
        head, bracket_words = absolute_bracket
        return bool(bracket_words) and check_head(head)
    if parse_bracket_test_words(command) is not None:
        return False
    tokens = literal_shell_words(command)
    if not tokens:
        return False
    head = tokens[0]
    basename = readonly_supporting_basename(head)
    if basename not in READONLY_SUPPORTING_BASH_HEADS:
        return False
    if not check_head(head):
        return False
    if basename == "find":
        return is_readonly_find(tokens)
    if basename == "test":
        return len(tokens) >= 2
    return True
