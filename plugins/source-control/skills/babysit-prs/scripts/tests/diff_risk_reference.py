from __future__ import annotations

import re

import diff_risk

MODEL_ACTIONS = tuple(
    re.compile(
        rf"\buses{quote}\s*:\s*['\"]?([^@\s'\"]*(?:{diff_risk.MODEL_NAMES})[^@\s'\"]*)",
        re.IGNORECASE,
    ).findall
    for quote in ("", "['\"]")
)


def _strip_node_properties(text: str) -> str:
    cut = pos = len(text)
    for _ in range(2):
        while pos and text[pos - 1].isspace():
            pos -= 1
        start = pos
        while start and not text[start - 1].isspace():
            start -= 1
        if not start or text[start] not in "&!":
            break
        cut = pos = start
    return text[:cut]


def uncommented(line: str, quote: str) -> tuple[str, str]:
    carry = bool(quote)
    i = word = 0
    while i < len(line):
        c = line[i]
        if quote == '"' and c == "\\":
            i += 1
        elif c == quote:
            if quote == "'" and line.startswith("''", i):
                i += 1
            else:
                quote = ""
        elif quote:
            pass
        elif c == "#" and i and line[i - 1] in " \t":
            return line[: i - 1], ""
        elif c in "'\"":
            head = line[:i]
            if word and (word == i or line[word] in "&!"):
                head = _strip_node_properties(line[:word])
            before = head.rstrip()
            carry = (
                not before
                or before[-1] in "[{,"
                or (before[-1] in ":-?" and len(before) < len(head))
                or (
                    before[-1] == ":"
                    and before[:-1].rstrip()[-1:] in ("'", '"', "]", "}")
                )
            )
            quote = c
        if line[i : i + 1].isspace():
            word = i + 1
        i += 1
    return line, quote if carry else ""


def scalar_parent(line: str) -> int:
    rest = line.lstrip()
    dash = len(line) - len(rest)
    while rest == "-" or rest.startswith("- "):
        dash = len(line) - len(rest)
        rest = rest[1:].lstrip()
    return dash if rest[:1] in ("|", ">", "&", "!") else len(line) - len(rest)
