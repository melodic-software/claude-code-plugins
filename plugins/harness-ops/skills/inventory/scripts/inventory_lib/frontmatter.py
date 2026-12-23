"""Read the plain-scalar keys of a Markdown file's YAML frontmatter."""

from __future__ import annotations

import re

_FRONTMATTER_RE = re.compile(r"---\n(.*?)\n---", re.DOTALL)
_FRONTMATTER_KV_RE = re.compile(r"([A-Za-z][\w-]*):\s*(.*)$")
_BLOCK_SCALAR_RE = re.compile(r"[|>][+-]?")


def _read_block_scalar(lines: list[str], i: int, indicator: str) -> tuple[str, int]:
    block: list[str] = []
    while i < len(lines) and (lines[i].startswith((" ", "\t")) or not lines[i].strip()):
        block.append(lines[i].strip())
        i += 1
    text = (
        "\n".join(block).strip()
        if indicator.startswith("|")
        else " ".join(b for b in block if b)
    )
    return text, i


def frontmatter(text: str) -> dict[str, str]:
    match = _FRONTMATTER_RE.match(text)
    lines = (match.group(1) if match else "").splitlines()
    out: dict[str, str] = {}
    i = 0
    while i < len(lines):
        kv = _FRONTMATTER_KV_RE.match(lines[i])
        i += 1
        if not kv:
            continue
        value = kv.group(2).strip()
        if _BLOCK_SCALAR_RE.fullmatch(value):
            scalar, i = _read_block_scalar(lines, i, value)
            if scalar:
                out[kv.group(1)] = scalar
        elif value and not value.startswith(("{", "[", "&", "*", "!")):
            more: list[str] = []
            while (
                i < len(lines) and lines[i].startswith((" ", "\t")) and lines[i].strip()
            ):
                more.append(lines[i].strip())
                i += 1
            if more and value.startswith(("'", '"')):
                continue
            out[kv.group(1)] = " ".join([value, *more]).strip("\"'")
    return out
