from __future__ import annotations

import bisect
import re
from collections.abc import Callable
from pathlib import Path
from typing import Any, NamedTuple

JAVASCRIPT = ("JavaScript", "JSX", "TypeScript", "TSX")
TEST_CODE = re.compile(
    r"(?:^|/)(?:(?i:tests?|__tests__)|[^/]*Tests)/"
    r"|(?:^|/)(?:test_[^/]*|[^/]*_test|conftest)\.pyi?$|_test\.go$"
    r"|\.(?:test|spec)\.[cm]?[jt]sx?$|Tests?\.cs$|\.Tests\.ps1$"
)
WORD = re.compile(r"\w")
SUBJECT_LENGTH = 60
FILE_OPENING = re.compile(r"\s*(?:import|using)\b")


class DocFile(NamedTuple):
    path: str
    language: str
    tokens: list[tuple[Any, str]]
    source: list[str]
    lines: list[Any]
    run_of: dict[int, list[int]]
    tree: Path | None
    license: re.Pattern[str]
    directive: re.Pattern[str]

    def runs(self) -> list[list[int]]:
        return [run for n, run in self.run_of.items() if run[0] == n]


class Block(NamedTuple):
    lines: list[int]
    subject: str
    public: bool
    why: str = ""
    read: frozenset[int] = frozenset()
    any_length: bool = False


class Span(NamedTuple):
    first: int
    last: int
    start: int
    end: int
    text: str


class Joined(NamedTuple):
    continued: re.Pattern[str]
    opening: Callable[[str, str], str]


class Code(NamedTuple):
    text: str
    comments: list[Span]
    scopes: list[tuple[int, tuple[str, ...]]]

    def enclosing(self, at: int) -> tuple[str, ...]:
        index = bisect.bisect_right(self.scopes, at, key=lambda scope: scope[0])
        return self.scopes[index - 1][1] if index else ()

    def after(self, at: int) -> str:
        return self.text[at:].lstrip()

    def alone(self, span: Span) -> bool:
        return not self.text[
            self.text.rfind("\n", 0, span.start) + 1 : span.start
        ].strip()


def subject_of(declaration: str) -> str:
    if FILE_OPENING.match(declaration):
        return " on the file"
    head = " ".join(re.split(r"[{;=\n]", declaration, maxsplit=1)[0].split())
    if not head:
        return " with no declaration after it"
    short = head[:SUBJECT_LENGTH] + ("..." if len(head) > SUBJECT_LENGTH else "")
    return f' on "{short}"'


def read_code(file: DocFile, joined: Joined | None = None) -> Code:
    from pygments.token import Comment, String

    out: list[str] = []
    comments: list[Span] = []
    line, at = 1, 0
    template: list[str] = []
    traits: dict[Any, tuple[bool, bool, bool]] = {}
    for kind, text in file.tokens:
        if kind not in traits:
            is_code = kind not in Comment and kind not in String
            is_comment = kind in Comment and kind not in Comment.Preproc
            is_quote = file.language in JAVASCRIPT and kind in String
            traits[kind] = is_code, is_comment, is_quote
        is_code, is_comment, is_quote = traits[kind]
        if is_comment:
            body = text.rstrip("\n")
            last = line + body.count("\n")
            comments.append(Span(line, last, at, at + len(body), body))
        shown = is_code and not template
        if is_quote:
            _step_template(template, text)
        out.append(text if shown else re.sub(r"[^\n]", " ", text))
        line += text.count("\n")
        at += len(text)
    code = "".join(out)
    return Code(code, comments, scopes_of(code, joined))


def _step_template(template: list[str], text: str) -> None:
    inside = template[-1] if template else ""
    if (inside, text) in {("`", "`"), ("${", "}")}:
        template.pop()
    elif text in {"`", "${"}:
        template.append(text)


def scopes_of(code: str, joined: Joined | None) -> list[tuple[int, tuple[str, ...]]]:
    scopes: list[tuple[int, tuple[str, ...]]] = []
    stack: tuple[str, ...] = ()
    openings: list[str] = []
    start, before = 0, ""
    for mark in re.finditer(r"[{};]", code):
        if mark.group() == "{":
            text = code[start : mark.start()]
            stack = (*stack, before + text)
            openings.append(joined.opening(before, text) if joined else "")
            before = ""
        elif mark.group() == "}":
            goes_on = bool(
                stack and joined and joined.continued.match(code, mark.end())
            )
            before = openings[-1].removesuffix("{}") + "{}" if goes_on else ""
            stack, openings = stack[:-1], openings[:-1]
        else:
            before = ""
        start = mark.end()
        scopes.append((start, stack))
    return scopes


def doc_spans(code: Code, marker: re.Pattern[str]) -> list[tuple[Span, bool]]:
    spans: list[Span] = []
    for span in code.comments:
        if not marker.match(span.text):
            continue
        joined = span.text.startswith("///") and spans and code.alone(span)
        if joined and spans[-1].last == span.first - 1 and code.alone(spans[-1]):
            spans[-1] = spans[-1]._replace(last=span.last, end=span.end)
        else:
            spans.append(span)
    following = [*(span.start for span in spans[1:]), len(code.text)]
    return [
        (span, code.alone(span) and bool(code.text[span.end : after].strip()))
        for span, after in zip(spans, following, strict=False)
    ]


def without_attributes(text: str, opening: str) -> str:
    text = text.lstrip()
    while match := re.match(opening, text):
        depth = 0
        at = match.end()
        for at in range(match.end() - 1, len(text)):
            depth += (text[at] in "[(") - (text[at] in "])")
            if depth <= 0:
                break
        text = text[at + 1 :].lstrip()
    return text


def reason_in_test_code(path: str) -> str:
    return (
        "test code has no readers outside the repository"
        if TEST_CODE.search(path)
        else ""
    )


def indent_of(line: str) -> int:
    return len(line) - len(line.lstrip())


def folders(file: DocFile) -> list[Path]:
    if file.tree is None:
        return []
    return [file.tree / parent for parent in Path(file.path).parents]
