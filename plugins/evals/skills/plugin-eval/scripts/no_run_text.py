from __future__ import annotations

import json
import re
from pathlib import Path
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from collections.abc import Callable

    CommentStyle = tuple[str | None, frozenset[int], dict[int, str]] | None
    RawHunk = tuple[re.Match[str], list[str], list[str]]

NO_RUN_SECTIONS = frozenset(["next", "related", "see also"])
ROUTING_HEADINGS = frozenset(
    [
        "boundaries",
        "scope boundary",
        "siblings",
        "routing",
        "handoff",
        "composition",
        "integration",
        "workflow position",
        "what this skill does not do",
    ]
)
HEADING_RENAME_TARGETS = ROUTING_HEADINGS | frozenset(["next", "related"])
HEADING_RE = re.compile(r"^(#{1,6})[ \t]+(.+?)[ \t]*$")

JSON_STRING_OR_GAP_RE = re.compile(r'("(?:[^"\\]|\\.)*")|[ \t\r\n]+')
HUNK_HEADER_RE = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
SKILL_REF = r"(?<![\w/:.-])/?[a-z][a-z0-9-]*:[a-z][a-z0-9-]*(?![\w-])"
SKILL_REF_RE = re.compile(SKILL_REF)
ROUTING_SEGMENT_RE = re.compile(
    r"(?:^|,\s*)(?:(?:and|or|but)\s+)?(?:not for|skip|prefer)\b[^,]*?"
    + SKILL_REF
    + r"[\s.;:)]*(?=,|$)",
    re.IGNORECASE,
)
DIRECTIVE_RE = re.compile(
    r"^(?:///\s*<|//\s*(?:go:|\+build|@ts-|eslint|prettier|istanbul|c8|biome|#region|#endregion)"
    r"|/\*\s*(?:eslint|istanbul|c8|@ts-)"
    r"|#\s*(?:shellcheck|type:|noqa|pylint|pyright|mypy|ruff|fmt:|-\*-|nosec|nosemgrep"
    r"|gitleaks|yamllint|requires|region|endregion|pragma|(?:vim?:.*)?coding[:=]))",
    re.IGNORECASE,
)
HEREDOC_RE = re.compile(r"(?<!<)<<-?\s*(['\"]?)([A-Za-z_]\w*)\1")
BLOCK_SCALAR_RE = re.compile(
    r"^(\s*)(?:-[ \t]+|\S[^#]*:[ \t]*)(?:[!&]\S*[ \t]+)*[|>][-+0-9]*[ \t]*(?:#.*)?$"
)
HERE_STRING_RE = re.compile(r"@([\"'])\s*$")
STRING_QUOTES = {
    ".py": ('"""', "'''"),
    ".toml": ('"""', "'''"),
    ".cs": ('"""',),
    ".go": ("`",),
}
STRING_QUOTES.update(
    dict.fromkeys([".js", ".mjs", ".cjs", ".ts", ".mts", ".cts"], ("`",))
)
CLAUSE_SPLIT_RE = re.compile(r"(?<=[.;])\s+")
HASH_COMMENT_EXTS = frozenset(
    [".yaml", ".yml", ".sh", ".bash", ".zsh", ".py", ".toml", ".ps1", ".psm1"]
)
SLASH_COMMENT_EXTS = frozenset(
    [".js", ".mjs", ".cjs", ".ts", ".mts", ".cts", ".jsonc", ".go", ".cs"]
)
MEANING_FLIP_WORDS = frozenset(
    [
        "not",
        "never",
        "no",
        "don't",
        "only",
        "except",
        "unless",
        "cannot",
        "can't",
        "won't",
    ]
)


def _refuse_constant(name: str) -> None:
    raise ValueError(name)


def _json_tokens(text: str) -> str | None:
    if "\N{REPLACEMENT CHARACTER}" in text:
        return None
    try:
        json.loads(text, parse_constant=_refuse_constant)
    except (ValueError, RecursionError):
        return None
    return JSON_STRING_OR_GAP_RE.sub(lambda match: match.group(1) or "", text)


def is_json_layout_change(old: str, new: str) -> bool:
    if old == new:
        return False
    tokens = _json_tokens(old)
    return tokens is not None and tokens == _json_tokens(new)


def flips_meaning(word: str) -> bool:
    token = word.replace("\u2019", "'").strip(".,;:!?()\"'`*_").lower()
    return token in MEANING_FLIP_WORDS or token.endswith("n't")


def _is_skill_token(token, plugins):
    return token.startswith("/") or token.split(":", 1)[0] in plugins


def _routing_free_text(text, plugins=frozenset()):
    def cut(match):
        routed = re.findall(SKILL_REF, match.group(0), re.IGNORECASE)[-1]
        return "" if _is_skill_token(routed, plugins) else match.group(0)

    def form(match):
        token = match.group(0)
        return token.lstrip("/") if _is_skill_token(token, plugins) else token

    kept = []
    for clause in CLAUSE_SPLIT_RE.split(text.strip()):
        clause = ROUTING_SEGMENT_RE.sub(cut, clause.rstrip(".;")).strip()
        if clause:
            kept.append(clause)
    return SKILL_REF_RE.sub(form, " ".join(kept))


def is_routing_only_change(
    old: str, new: str, plugins: frozenset[str] = frozenset()
) -> bool:
    return _routing_free_text(old, plugins) == _routing_free_text(new, plugins)


def _shell_quote_after(line, quote):
    index = 0
    while index < len(line):
        char = line[index]
        if quote == "'":
            quote = None if char == "'" else quote
        elif char == "\\":
            index += 1
        elif quote in ('"', "$'"):
            quote = None if char == quote[-1] else quote
        elif char == "$" and line[index + 1 : index + 2] == "'":
            quote = "$'"
            index += 1
        elif char in "'\"":
            quote = char
        elif char == "#" and (index == 0 or line[index - 1] in " \t;|&("):
            break
        index += 1
    return quote


def _closer_done(closer: str, line: str) -> bool:
    if closer.endswith("@"):
        return line.startswith(closer)
    if closer[0].isalpha() or closer[0] == "_":
        return line.strip() == closer
    return bool(line.count(closer) % 2)


def _open_block_closer(
    ext: str, line: str, quotes: tuple[str, ...]
) -> str | int | None:
    heredoc = HEREDOC_RE.search(line) if ext in (".sh", ".bash", ".zsh") else None
    if heredoc:
        return heredoc.group(2)
    here = HERE_STRING_RE.search(line) if ext in (".ps1", ".psm1") else None
    if here:
        return here.group(1) + "@"
    scalar = BLOCK_SCALAR_RE.match(line) if ext in (".yaml", ".yml") else None
    if scalar:
        return len(scalar.group(1))
    return next((q for q in quotes if line.count(q) % 2), None)


def string_block_lines(ext: str, text: str) -> frozenset[int] | None:
    inside = set()
    closer: str | int | None = None
    quote = None
    shell = ext in (".sh", ".bash", ".zsh")
    quotes = STRING_QUOTES.get(ext, ())
    for number, line in enumerate(text.splitlines(), 1):
        if shell and closer is None:
            if quote is not None:
                inside.add(number)
            quote = _shell_quote_after(line, quote)
            if quote is not None:
                continue
        if isinstance(closer, int):
            if not line.strip() or len(line) - len(line.lstrip()) > closer:
                inside.add(number)
                continue
            closer = None
        elif closer is not None:
            inside.add(number)
            closer = None if _closer_done(closer, line) else closer
            continue
        closer = _open_block_closer(ext, line, quotes)
    return None if quote is not None else frozenset(inside)


def _advance_shell_stack(
    char: str, pair: str, top: str | None, stack: list[str]
) -> int:
    if top in ("'", "`"):
        if char == top:
            stack.pop()
        return 1
    if top == "$'":
        if char == "'":
            stack.pop()
        return 1
    if top == '"':
        if char == '"':
            stack.pop()
        elif pair in ("$(", "${") or char == "`":
            stack.append(pair if char == "$" else char)
            return 2 if char == "$" else 1
        return 1
    if pair in ("$(", "${", "$'", "$[", "[["):
        stack.append(pair)
        return 2
    if pair == "]]" and top == "[[":
        stack.pop()
        return 2
    if (
        (char == "]" and top == "$[")
        or (char == ")" and top in ("$(", "("))
        or (char == "}" and top == "${")
    ):
        stack.pop()
    elif char in "\"'`(":
        stack.append(char)
    return 1


def shell_comment_start(line: str) -> int | None:
    stack: list[str] = []
    blank = False
    index = 0
    while index < len(line):
        char, top = line[index], stack[-1] if stack else None
        pair = line[index : index + 2]
        if char == "\\" and top != "'":
            index += 2
            blank = False
            continue
        if top not in ("'", "`", "$'", '"') and char == "#" and blank:
            return index if not stack else None
        index += _advance_shell_stack(char, pair, top, stack)
        blank = char in " \t"
    return None


def yaml_comment_scan(line: str) -> tuple[int | None, bool]:
    quote, start_ok, index = None, True, 0
    while index < len(line):
        char = line[index]
        if quote == "'":
            if char == "'" and line[index + 1 : index + 2] == "'":
                index += 1
            elif char == "'":
                quote = None
        elif quote == '"':
            if char == "\\":
                index += 1
            elif char == '"':
                quote = None
        elif char in "'\"" and start_ok:
            quote = char
        elif char == "#" and index and line[index - 1] in " \t":
            return (index if line[:index].strip() else None), False
        elif not char.isspace():
            start_ok = char in "[{," or (
                char in "-:" and line[index + 1 : index + 2] in (" ", "")
            )
        index += 1
    return None, quote is not None


def _yaml_comment_start(line):
    return yaml_comment_scan(line)[0]


def _trailing_comments(path, text, inside, parse):
    ext = Path(path).suffix.lower()
    is_yaml = Path(path).name == "case.yaml" and parse is not None
    if ext not in (".sh", ".bash", ".zsh") and not is_yaml:
        return {}
    lines = text.splitlines()
    found = {}
    unread = object()
    original = unread
    for number, line in enumerate(lines, 1):
        start = (
            None
            if number in inside
            else (_yaml_comment_start(line) if is_yaml else shell_comment_start(line))
        )
        if start is None or DIRECTIVE_RE.match(line[start:]):
            continue
        code = line[:start].rstrip(" \t")
        if (len(code) - len(code.rstrip("\\"))) % 2:
            continue
        if is_yaml:
            try:
                if original is unread:
                    original = parse(text)
                same = original == parse(
                    "\n".join([*lines[: number - 1], code, *lines[number:]])
                )
            except Exception:
                same = False
            if not same:
                continue
        found[number] = code
    return found


def comment_style(
    path: str,
    text: str = "",
    hidden: bool = False,
    parse: Callable[[str], Any] | None = None,
) -> CommentStyle:
    ext = Path(path).suffix.lower()
    kind = (
        "hash"
        if ext in HASH_COMMENT_EXTS
        else "slash"
        if ext in SLASH_COMMENT_EXTS
        else None
    )
    if Path(path).name == ".editorconfig":
        return "ini", frozenset(), {}
    if ("/evals/" in "/" + path and not hidden) or (
        ext == ".go" and 'import "C"' in text
    ):
        return None
    inside = string_block_lines(ext, text) if kind else None
    if inside is None:
        return None
    return kind, inside, _trailing_comments(path, text, inside, parse)


def _comment_line_mask(lines, style):
    mask = []
    in_block = False
    opened = 0
    for line in lines:
        stripped = line.strip()
        if style == "ini":
            mask.append(not stripped or stripped.startswith(("#", ";")))
        elif style == "hash":
            mask.append(
                not stripped
                or (
                    stripped.startswith("#")
                    and not stripped.startswith(("#!", "#>"))
                    and not stripped.endswith("#>")
                )
            )
        elif in_block:
            closes = "*/" in stripped
            mask.append(
                not closes or (stripped.endswith("*/") and stripped.count("*/") == 1)
            )
            in_block = not closes
        elif not stripped or stripped.startswith("//"):
            mask.append(True)
        elif stripped.startswith("/*"):
            rest = stripped[2:]
            if "*/" not in rest:
                opened = len(mask)
                mask.append(True)
                in_block = True
            else:
                mask.append(rest.endswith("*/") and rest.count("*/") == 1)
        else:
            mask.append(False)
    if in_block:
        mask[opened:] = [False] * (len(mask) - opened)
    return [
        m and not DIRECTIVE_RE.match(line.strip())
        for m, line in zip(mask, lines, strict=True)
    ]


def hunk_is_no_run(
    old_lines: list[str], new_lines: list[str], style: CommentStyle, old_start: int = 1
) -> bool:
    if style is None:
        return False
    kind, inside, trailing = style
    mask = _comment_line_mask(old_lines, kind)
    kept = [
        (line, trailing.get(number))
        for number, (line, comment) in enumerate(
            zip(old_lines, mask, strict=True),
            old_start,
        )
        if not comment or number in inside
    ]
    return (
        len(kept) == len(new_lines)
        and all(new in kept[i] for i, new in enumerate(new_lines))
        and (
            len(kept) < len(old_lines)
            or any(new != kept[i][0] for i, new in enumerate(new_lines))
        )
    )


def raw_hunks(diff_text: str) -> list[RawHunk] | None:
    hunks = []
    for line in diff_text.splitlines():
        if line.startswith("Binary files "):
            return None
        header = HUNK_HEADER_RE.match(line)
        if header:
            hunks.append((header, [], []))
        elif hunks and line.startswith("-"):
            hunks[-1][1].append(line[1:])
        elif hunks and line.startswith("+"):
            hunks[-1][2].append(line[1:])
    return hunks


def _heading_name(line):
    match = HEADING_RE.match(line)
    if not match:
        return None, None
    return match.group(1), match.group(2).rstrip(":").strip().lower()


def is_routing_heading_rename(old_lines: list[str], new_lines: list[str]) -> bool:
    if not old_lines or len(old_lines) != len(new_lines):
        return False
    for old, new in zip(old_lines, new_lines, strict=True):
        old_level, old_name = _heading_name(old)
        new_level, new_name = _heading_name(new)
        if (
            old_level is None
            or old_level != new_level
            or old_name not in ROUTING_HEADINGS
            or new_name not in HEADING_RENAME_TARGETS
        ):
            return False
    return True


def no_run_section_lines(text: str) -> tuple[tuple[int, int], ...]:
    lines = text.splitlines()
    ranges = []
    for index, line in enumerate(lines):
        level, name = _heading_name(line)
        if level == "##" and name in NO_RUN_SECTIONS:
            end = next(
                (j for j in range(index + 1, len(lines)) if lines[j].startswith("## ")),
                len(lines),
            )
            ranges.append((index + 2, end))
    return tuple(ranges)
