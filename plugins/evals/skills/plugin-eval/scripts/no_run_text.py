"""Text-only classifiers for changes that run no eval case: decided-term swaps, routing
clauses in a description, and whole-comment-line deletions. Shared by `select_mapping.py`.
Python 3.8+, standard library only.
"""

from __future__ import annotations

import difflib
import re
from pathlib import Path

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

HUNK_HEADER_RE = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
SKILL_TOKEN = r"(?<![\w/:.-])/?[a-z][a-z0-9-]*:[a-z][a-z0-9-]*(?![\w-])"  # noqa: S105  # regex pattern for skill reference, not a secret
SKILL_TOKEN_RE = re.compile(SKILL_TOKEN)
ROUTING_SEGMENT_RE = re.compile(
    r"(?:^|,\s*)(?:(?:and|or|but)\s+)?(?:not for|skip|prefer)\b[^,]*?"
    + SKILL_TOKEN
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
SWAP_TOKEN_RE = re.compile(r"[A-Za-z]+|[0-9]+|\s+|\\.|[^\sA-Za-z0-9]")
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
SWAP_CONTEXT = 6
MAX_DECIDED_TERM_WORDS = 3


def flips_meaning(word):
    token = word.replace("\u2019", "'").strip(".,;:!?()\"'`*_").lower()
    return token in MEANING_FLIP_WORDS or token.endswith("n't")


def _term_words(text):
    """A term's tokens, lowercased, each whitespace run between words one space."""
    return tuple(
        " " if token.isspace() else token.lower()
        for token in SWAP_TOKEN_RE.findall(re.sub(r"[`*\"']", "", text).strip())
    )


def _parse_rejected_terms(text):
    """(rejected words, decided words) pairs from the table under a `Rejected` heading. The
    decided term is the cell's bold term, else its text before the first comma, semicolon or
    parenthesis; a longer phrase there is a doctrine, not a word to swap in."""
    pairs = []
    in_section = False
    past_header = False
    for line in text.splitlines():
        if line.startswith("#"):
            in_section = "rejected" in line.lower()
            past_header = False
            continue
        if not in_section or not line.lstrip().startswith("|"):
            continue
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if not past_header:
            past_header = (
                bool(cells) and set(cells[0]) <= set("-: ") and "-" in cells[0]
            )
            continue
        if len(cells) < 2:
            continue
        bold = re.match(r"\*\*([^*]+)\*\*", cells[1])
        decided = _term_words(
            bold.group(1) if bold else re.split(r"[,;(]", cells[1])[0]
        )
        if (
            not decided
            or sum(not t.isspace() for t in decided) > MAX_DECIDED_TERM_WORDS
        ):
            continue
        for rejected in re.sub(r"\*\([^)]*\)\*", "", cells[0]).split("/"):
            words = _term_words(rejected)
            if words and words != decided:
                pairs.append((words, decided))
    return tuple(pairs)


def _is_skill_token(token, plugins):
    """A `plugin:skill` token names a skill: it carries the leading slash, or its plugin part is a
    plugin in the repository (`mode:fast` is a value, not a skill)."""
    return token.startswith("/") or token.split(":", 1)[0] in plugins


def _routing_free_tokens(text, plugins=frozenset()):
    """Description tokens with each routing segment (`Not for ...`, `Skip ...` or `prefer ...` at a
    clause start or after a comma, ending with a skill token before the next comma) cut, the
    clause-ending `.` or `;` dropped, and each skill token's leading slash dropped, so only a
    change of form (`plugin:skill` to `/plugin:skill`) compares equal."""

    def cut(match):
        routed = re.findall(SKILL_TOKEN, match.group(0), re.IGNORECASE)[-1]
        return "" if _is_skill_token(routed, plugins) else match.group(0)

    def form(match):
        token = match.group(0)
        return token.lstrip("/") if _is_skill_token(token, plugins) else token

    kept = []
    for clause in CLAUSE_SPLIT_RE.split(text.strip()):
        clause = ROUTING_SEGMENT_RE.sub(cut, clause.rstrip(".;")).strip()
        if clause:
            kept.append(clause)
    return SWAP_TOKEN_RE.findall(SKILL_TOKEN_RE.sub(form, " ".join(kept)))


def _plural(words):
    return (*words[:-1], words[-1] + "s")


def _swap_forms(rejected, decided):
    """(old, new) token forms one swap may take: the decided term, or its last word alone (as a
    `--lane` flag becomes `--area` for `focus area`), either side singular or plural, and the
    rejected term dropped after the decided one (`concern lane` to `concern`)."""
    news = [decided] + ([decided[-1:]] if len(decided) > 1 else [])
    for old in (rejected, _plural(rejected)):
        for new in news:
            yield old, new
            yield old, _plural(new)
        yield (*decided, " ", *old), decided
        yield (*decided, " ", *old), _plural(decided)


def _is_swap_run(old_tokens, new_tokens, forms):
    """The old tokens become the new ones by swaps alone, every other token identical; a term
    matches case-insensitively, whitespace and punctuation byte for byte."""
    if not old_tokens or not new_tokens:
        return not old_tokens and not new_tokens
    if old_tokens[0] == new_tokens[0] and _is_swap_run(
        old_tokens[1:], new_tokens[1:], forms
    ):
        return True
    for old_form, new_form in forms:
        if (
            tuple(t.lower() for t in old_tokens[: len(old_form)]) == old_form
            and tuple(t.lower() for t in new_tokens[: len(new_form)]) == new_form
            and _is_swap_run(
                old_tokens[len(old_form) :], new_tokens[len(new_form) :], forms
            )
        ):
            return True
    return False


def _differs_only_by_swaps(old_tokens, new_tokens, pairs):
    """Each change the diff finds, widened by up to SWAP_CONTEXT identical tokens on each side
    so a swap the diff split (`concern lane` to `concern`) is seen whole, is a run of swaps."""
    forms = [
        form for rejected, decided in pairs for form in _swap_forms(rejected, decided)
    ]
    matcher = difflib.SequenceMatcher(None, old_tokens, new_tokens, autojunk=False)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal":
            continue
        if not any(
            _is_swap_run(
                tuple(old_tokens[max(0, i1 - before) : i2 + after]),
                tuple(new_tokens[max(0, j1 - before) : j2 + after]),
                forms,
            )
            for before in range(min(i1, j1, SWAP_CONTEXT) + 1)
            for after in range(SWAP_CONTEXT + 1)
        ):
            return False
    return True


def is_term_swap_only(old, new, pairs):
    """True when the texts differ and are byte-identical once each decided-term swap is
    replaced."""
    return (
        bool(pairs)
        and old != new
        and _differs_only_by_swaps(
            SWAP_TOKEN_RE.findall(old), SWAP_TOKEN_RE.findall(new), pairs
        )
    )


def is_routing_only_change(old, new, pairs, plugins=frozenset()):
    """True when, with routing clauses, skill-token form and decided-term swaps removed, the two
    texts are equal; `plugins` names the repository's plugins."""
    return _differs_only_by_swaps(
        _routing_free_tokens(old, plugins), _routing_free_tokens(new, plugins), pairs
    )


def _shell_quote_after(line, quote):
    """The quote still open at the end of `line`, given the one open at its start (`$'` for an
    ANSI-C string, which a backslash escapes inside and the next unescaped `'` closes)."""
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


def _string_block_lines(ext, text):
    """1-based numbers of the lines `text` holds inside a shell heredoc or multi-line quoted
    string, a PowerShell here-string, a YAML block scalar or a multi-line string, where a
    comment-shaped line is content; None when a shell file's strings do not read cleanly."""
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


def shell_comment_start(line):
    """Index of the `#` that starts a comment after code on a shell `line` (unquoted, after an
    unescaped blank, outside every quote, `$(`, `${`, `$[`, `[[`, `(`, `((` and backtick), or None when the
    line has none or this reading is unsure (a comment-shaped `#` inside one of those, or a quote
    left open)."""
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


def yaml_comment_scan(line):
    """(index of the `#` that starts a comment after a value on a YAML `line`, or None; whether a
    quoted scalar is still open at its end). A quote opens a scalar only where one can start (the
    line start, or after `: `, `- `, `[`, `{` or `,`), `''` escapes inside single quotes and `\\`
    inside double quotes, so an apostrophe in a plain scalar opens nothing."""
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
    """Index of the `#` that starts a comment after a value on `line`, else None."""
    return yaml_comment_scan(line)[0]


def _trailing_comments(path, text, inside, parse):
    """{line number: the line with its trailing comment and the blanks before it cut} for each
    shell or `case.yaml` line outside `inside` that ends in a comment after code; a `case.yaml`
    line counts only when `parse` reads the file the same without that comment."""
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


def comment_style(path, text="", hidden=False, parse=None):
    """(`hash`, `slash` or `ini`, the lines of `text` inside a heredoc, block scalar or multi-line
    string, the trailing comments `_trailing_comments` finds) for a code, YAML, shell or
    `.editorconfig` file; None for markdown and any other type, whose comments a model may read as
    instructions, for an eval file unless `hidden` (the agent under test never sees it), and for a
    cgo file, whose preamble comment is C code. An `.editorconfig` comment holds editor settings,
    never instructions, so its style holds under `evals/` too."""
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
    inside = _string_block_lines(ext, text) if kind else None
    if inside is None:
        return None
    return kind, inside, _trailing_comments(path, text, inside, parse)


def _comment_line_mask(lines, style):
    """Per line, whether a comment (or nothing) fills it; an `ini` comment starts its line with
    `#` or `;`, and a `#` after a value is part of it. A `/*` line that does not close opens a
    block whose lines count only when a later line in `lines` ends it with `*/`; code after a
    comment never counts."""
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
        for m, line in zip(mask, lines)  # noqa: B905  # Python 3.8 minimum
    ]


def _hunk_is_no_run(old_lines, new_lines, pairs, style, old_start=1):
    """The hunk only deletes whole comment lines, none inside a string block, and trailing
    comments that leave the code before them byte for byte, and swaps decided terms in the
    rest."""
    if style is not None:
        kind, inside, trailing = style
        mask = _comment_line_mask(old_lines, kind)
        kept = [
            (line, trailing.get(number))
            for number, (line, comment) in enumerate(
                zip(old_lines, mask),  # noqa: B905  # Python 3.8 minimum
                old_start,
            )
            if not comment or number in inside
        ]
        pairs_kept = list(zip(kept, new_lines, strict=False))
        if (
            len(kept) == len(new_lines)
            and all(new in (line, code) for (line, code), new in pairs_kept)
            and (
                len(kept) < len(old_lines)
                or any(new != line for (line, _), new in pairs_kept)
            )
        ):
            return True
        old_lines = [line for line, _ in kept]
    return is_term_swap_only("\n".join(old_lines), "\n".join(new_lines), pairs)


def _raw_hunks(diff_text):
    hunks = []
    for line in diff_text.splitlines():
        if line.startswith("Binary files "):
            return None
        header = HUNK_HEADER_RE.match(line)
        if header:
            hunks.append((int(header.group(1)), [], []))
        elif hunks and line.startswith("-") and not line.startswith("---"):
            hunks[-1][1].append(line[1:])
        elif hunks and line.startswith("+") and not line.startswith("+++"):
            hunks[-1][2].append(line[1:])
    return hunks


def _heading_name(line):
    match = HEADING_RE.match(line)
    if not match:
        return None, None
    return match.group(1), match.group(2).rstrip(":").strip().lower()


def _is_routing_heading_rename(old_lines, new_lines):
    """Every old line is a routing heading renamed, at the same level, to another routing
    heading or to Next or Related."""
    if not old_lines or len(old_lines) != len(new_lines):
        return False
    for old, new in zip(old_lines, new_lines):  # noqa: B905  # Python 3.8 minimum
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


def _no_run_section_lines(text):
    """1-based line ranges of each `## Next`, `## Related` and `## See also` body, heading
    excluded. They name other skills for the person and change no tool call, so editing them
    runs nothing."""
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
