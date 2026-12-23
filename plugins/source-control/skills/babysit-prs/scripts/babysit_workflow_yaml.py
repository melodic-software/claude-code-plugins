"""GitHub workflow YAML text scanners and strict loader for `diff_risk`.

Pure workflow-text readers with no policy rules and no imports from
`diff_risk`: line-based entry/flow-mapping scanning (re-exported from
`babysit_workflow_yaml_flow`), quoting/comment/block-scalar state machines,
and an optional PyYAML strict loader that rejects repeated keys, anchors,
and aliases.
"""

from __future__ import annotations

from functools import lru_cache
from typing import Any

from babysit_workflow_yaml_flow import BLOCK_SCALAR_RE as BLOCK_SCALAR_RE
from babysit_workflow_yaml_flow import ENTRY_RE as ENTRY_RE
from babysit_workflow_yaml_flow import block_text as block_text
from babysit_workflow_yaml_flow import flow_pairs as flow_pairs
from babysit_workflow_yaml_flow import join_flow as join_flow
from babysit_workflow_yaml_flow import strip_scalar as strip_scalar
from babysit_workflow_yaml_flow import yaml_entries as yaml_entries

UNREADABLE_YAML = object()


def opens_block_scalar(line: str) -> bool:
    """Whether `line` ends with a YAML block-scalar header (`|`, `>`, etc.)."""
    body = line.rstrip()
    pos = len(body)
    while pos and ("0" <= body[pos - 1] <= "9" or body[pos - 1] in "+-"):
        pos -= 1
    if not pos or body[pos - 1] not in "|>":
        return False
    pos -= 1
    while True:
        end = pos
        while pos and body[pos - 1].isspace():
            pos -= 1
        if pos == end:
            return False
        if not pos or body[pos - 1] in ":-":
            return True
        start = pos
        while start and not body[start - 1].isspace():
            start -= 1
        if not start or body[start] not in "&!":
            return False
        pos = start


def _rstripped_end(text: str, end: int) -> int:
    """The length of `text[:end].rstrip()`, read without copying the text."""
    while end and text[end - 1].isspace():
        end -= 1
    return end


def node_properties_start(text: str, end: int) -> int:
    """Where the tag and anchor a YAML node may end `text[:end]` with start."""
    cut = pos = end
    for _ in range(2):
        pos = _rstripped_end(text, pos)
        start = pos
        while start and not text[start - 1].isspace():
            start -= 1
        if not start or text[start] not in "&!":
            break
        cut = pos = start
    return cut


def _quote_can_open(line: str, head: int) -> bool:
    """Whether a quote after `line[:head]` opens a quoted scalar."""
    before = _rstripped_end(line, head)
    last = line[before - 1] if before else ""
    key = _rstripped_end(line, before - 1) if last == ":" else 0
    return (
        not before
        or last in "[{,"
        or (last in ":-?" and before < head)
        or (key > 0 and line[key - 1] in "'\"]}")
    )


def _step_in_quote(line: str, i: int, quote: str) -> tuple[int, str]:
    c = line[i]
    if quote == '"' and c == "\\":
        return i + 1, quote
    if c == quote:
        if quote == "'" and line.startswith("''", i):
            return i + 1, quote
        return i, ""
    return i, quote


def _open_quote_carry(
    line: str, i: int, word: int, word_carry: tuple[int, bool]
) -> tuple[bool, tuple[int, bool]]:
    if word and (word == i or line[word] in "&!"):
        if word_carry[0] != word:
            start = node_properties_start(line, word)
            word_carry = (word, _quote_can_open(line, start))
        return word_carry[1], word_carry
    return _quote_can_open(line, i), word_carry


def uncommented(line: str, quote: str) -> tuple[str, str]:
    """`line` up to a YAML comment, a `#` after whitespace outside quotes,
    and the quote of a quoted scalar still open at its end; `quote` carries
    one in from the line before. A quote opens a scalar only where one can
    start: the line's start, after `: `, `- ` or `? `, after the `:` of a
    quoted or bracketed key (a flow mapping's `{"K":"v"}`), or after `[`,
    `{` or `,`. A quote inside a plain scalar is text to YAML, but the line
    is read as if it opened one, to the line's end at most, so a ` #` after
    it never hides the rest."""
    carry = bool(quote)
    i = word = 0
    word_carry = (-1, False)
    while i < len(line):
        c = line[i]
        if quote:
            i, quote = _step_in_quote(line, i, quote)
        elif c == "#" and i and line[i - 1] in " \t":
            return line[: i - 1], ""
        elif c in "'\"":
            carry, word_carry = _open_quote_carry(line, i, word, word_carry)
            quote = c
        if line[i : i + 1].isspace():
            word = i + 1
        i += 1
    return line, quote if carry else ""


def scalar_parent(line: str) -> int:
    """Indentation column of the parent owning a block scalar opened on `line`."""
    end = len(line)
    pos = dash = end - len(line.lstrip())
    while line[pos : pos + 1] == "-" and line[pos + 1 : pos + 2] in ("", " "):
        dash = pos
        pos += 1
        while pos < end and line[pos].isspace():
            pos += 1
    return dash if line[pos : pos + 1] in ("|", ">", "&", "!") else pos


def code_lines(lines: list[str]) -> list[str]:
    """Return workflow YAML lines with non-scalar comments stripped."""
    code: list[str] = []
    scalar_at: int | None = None
    quote = ""
    for line in lines:
        stripped = line.lstrip()
        if scalar_at is not None and (
            not stripped or len(line) - len(stripped) > scalar_at
        ):
            code.append(line)
            continue
        scalar_at = None
        if not quote and stripped.startswith("#"):
            continue
        cut, quote = uncommented(line, quote)
        code.append(cut)
        if not quote and opens_block_scalar(cut):
            scalar_at = scalar_parent(cut)
    return code


@lru_cache(maxsize=16)
def text_code_lines(text: str) -> tuple[str, ...]:
    """Cached `code_lines` over a full workflow text."""
    return tuple(code_lines(text.split("\n")))


def yaml_module() -> Any:
    """Import and return PyYAML (`yaml`) when available, else None."""
    try:
        import yaml
    except ImportError:
        return None
    return yaml


def _strict_mapping(loader: Any, node: Any) -> dict[Any, Any]:
    seen: dict[Any, Any] = {}
    for key_node, value_node in node.value:
        key = loader.construct_object(key_node, deep=True)
        if str(key).casefold() in (str(k).casefold() for k in seen):
            raise ValueError("repeated key")
        seen[key] = loader.construct_object(value_node, deep=True)
    return seen


def load_strict_workflow(text: str) -> Any:
    """Parse workflow YAML with PyYAML, rejecting duplicate keys, anchors, and aliases."""
    yaml = yaml_module()
    if yaml is None:
        return UNREADABLE_YAML

    class _Strict(yaml.SafeLoader):
        pass

    _Strict.add_constructor(
        yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, _strict_mapping
    )
    try:
        for event in yaml.parse(text, Loader=_Strict):
            if isinstance(event, yaml.AliasEvent) or getattr(event, "anchor", None):
                return UNREADABLE_YAML
        return yaml.load(text, Loader=_Strict)
    except Exception:
        return UNREADABLE_YAML
