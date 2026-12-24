from __future__ import annotations

import re
from collections.abc import Callable, Iterator
from typing import NamedTuple

import doc_powershell
from doc_blocks import WORD, DocFile, indent_of

XML_TAG = re.compile(
    r"""</?[A-Za-z][\w:.-]*(?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*\s*/?>"""
)
XML_REFERENCE = re.compile(
    r"<(param|typeparam|returns|value|exception|example)\b[^<>]*(?<!/)>(?:(?!<\1\b).)*?</\1>",
    re.DOTALL,
)
AT_TAG = re.compile(r"[\s*/]*@([a-z][A-Za-z]*)")
FENCE = "```"
AT_REFERENCE = {
    *("param", "arg", "argument", "template", "typeParam"),
    *("return", "returns", "yield", "yields"),
    *("throws", "exception", "example"),
}
HELP_REFERENCE = {"PARAMETER", "INPUTS", "OUTPUTS", "EXAMPLE"}
PYTHON_SECTION = (
    r"\s*(?:arg(?:ument)?s|(?:other )?parameters|keyword arg(?:ument)?s"
    r"|returns?|yields?|raises?|examples?)\s*"
)
INDENTED_SECTION = re.compile(PYTHON_SECTION + r":\s*$", re.IGNORECASE)
UNDERLINED_SECTION = re.compile(PYTHON_SECTION + r"$", re.IGNORECASE)
UNDERLINE = re.compile(r"\s*-{3,}\s*$")
PYTHON_FIELD = re.compile(
    r"\s*:(?:param|parameter|arg|argument|key|keyword|type|returns?|rtype|yields?"
    r"|raises?|except|exception)\b[^:]*:"
)
PYTHON_PROMPT = re.compile(r"\s*>>>")


class TextLines(NamedTuple):
    prose: int
    reference: int


def count_text(lines: list[int], judged: list[int], file: DocFile) -> TextLines:
    reader = _READERS.get(file.language, _at_tag_lines)
    reference = {lines[at] for at in reader(lines, file)}
    text = [n for n in judged if _has_text(n, file)]
    prose = sum(n not in reference for n in text)
    return TextLines(prose, len(text) - prose)


def _has_text(n: int, file: DocFile) -> bool:
    text = file.lines[n].comment
    if file.language == "C#":
        text = XML_TAG.sub("", text)
    if file.language == "PowerShell":
        text = doc_powershell.without_help_keywords(text)
    return bool(WORD.search(text)) and not file.lines[n].cgo_export


def _xml_lines(lines: list[int], file: DocFile) -> Iterator[int]:
    text = "\n".join(file.lines[n].comment for n in lines)
    rest = XML_REFERENCE.sub(lambda part: "\n" * part.group().count("\n"), text)
    for at, line in enumerate(rest.split("\n")):
        if not WORD.search(XML_TAG.sub("", line)):
            yield at


def _at_tag_lines(lines: list[int], file: DocFile) -> Iterator[int]:
    inside = fenced = False
    for at, n in enumerate(lines):
        text: str = file.lines[n].comment
        fenced ^= bool(text.count(FENCE) % 2)
        if not fenced and (tag := AT_TAG.match(text)):
            inside = tag.group(1) in AT_REFERENCE
        if inside:
            yield at


def _help_lines(lines: list[int], file: DocFile) -> Iterator[int]:
    inside = False
    for at, n in enumerate(lines):
        if keyword := doc_powershell.PS_HELP.match(file.lines[n].comment):
            inside = keyword.group(1).upper() in HELP_REFERENCE
        if inside:
            yield at


def _python_lines(lines: list[int], file: DocFile) -> Iterator[int]:
    source = [file.source[n - 1].expandtabs() for n in lines]
    part, indent = "", 0
    for at, line in enumerate(source):
        text = line.strip()
        is_heading = bool(text) and bool(
            UNDERLINE.match("".join(source[at + 1 : at + 2]))
        )
        ended = {
            "underlined": is_heading,
            "indented": text and indent_of(line) <= indent,
            "prompt": not text,
        }
        if not part or ended[part]:
            part, indent = _python_part(line, is_heading), indent_of(line)
        if part:
            yield at


def _python_part(line: str, is_heading: bool) -> str:
    if is_heading:
        return "underlined" if UNDERLINED_SECTION.match(line) else ""
    if INDENTED_SECTION.match(line) or PYTHON_FIELD.match(line):
        return "indented"
    return "prompt" if PYTHON_PROMPT.match(line) else ""


_READERS: dict[str, Callable[[list[int], DocFile], Iterator[int]]] = {
    "C#": _xml_lines,
    "Go": lambda _lines, _file: iter(()),
    "PowerShell": _help_lines,
    "Python": _python_lines,
}
