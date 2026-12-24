from __future__ import annotations

import functools
import itertools
import json
import re
from pathlib import Path
from typing import Any

from doc_blocks import (
    WORD,
    Block,
    DocFile,
    Joined,
    Span,
    doc_spans,
    folders,
    read_code,
    reason_in_test_code,
    subject_of,
    without_attributes,
)

JS_DOC = re.compile(r"/\*\*(?![*/])")
JS_STATEMENT = re.compile(
    r"(?m)^[ \t]*(?=(?:export|declare|abstract|async|class|interface|enum|namespace|module|type"
    r"|const|let|var|function)\b|(?:module\.)?exports\b)"
)
JS_EXPORT = re.compile(r"(?:export|(?:module\.)?exports)\b")
JS_NAMED = re.compile(
    r"(?:(?:declare|abstract|async|const|default)\s+)*"
    r"(?:function\s*\*?|class|interface|enum|namespace|type|const|let|var)\s+([\w$]+)"
)
JS_TYPE_BODY = re.compile(
    r"(?:(?:export|default|declare|abstract|const)\s+)*(?:class|interface|enum|namespace|module)\b"
)
JS_TYPE_SEEN = ".class\n"
JS_TYPE_ALIAS = re.compile(r"(?:(?:export|declare)\s+)*type\s+[\w$]")
JS_ALIAS_BODY = re.compile(r"(?:[:=&|(\[,<?]|=>|\b(?:extends|readonly))\s*$")
JS_VALUE_BODY = re.compile(r"(?:[:=&|(\[,<]|\bdefault)\s*$")
JS_CONTINUED = re.compile(r"\s*[|&>,)\]]")
JS_PRIVATE = re.compile(r"private\b|#")
JS_EXPORT_LIST = re.compile(
    r"\bexport\s+(?:type\s+)?\{([^}]*)\}|\bmodule\.exports\s*=\s*\{([^}]*)\}"
)
JS_EXPORT_NAME = re.compile(
    r"\bexport\s+default\s+([\w$]+)\s*(?:;|$)|\bexport\s*=\s*([\w$]+)"
    r"|\bexports(?:\.[\w$]+)?\s*=\s*([\w$]+)\s*(?:;|$)",
    re.MULTILINE,
)
JS_BRACED_TAG = re.compile(
    r"@(?:type|param|arg|argument|returns?|property|prop|typedef|satisfies|implements|extends"
    r"|augments|this|enum|template)\s*\{"
)
JS_BARE_TAG = re.compile(
    r"(?m)^[ \t]*(?:/\*\*|\*(?!/))?[ \t]*(?:@(?:overload|readonly|private|protected|override|class"
    r"|constructor|(?:callback|typedef)[ \t]+[\w$.]+"
    r"|template[ \t]+(?:[\w$]+|\[[^\]\n]*\])(?:[ \t]*,[ \t]*[\w$]+)*"
    r"|import\s+(?:[\w$]+|\*\s*as\s+[\w$]+)?[\s,]*(?:\{[\w$\s,*]*\}[\s*]*)?\s*from\s*(?:'[^'\n]*'|\"[^\"\n]*\"))"
    r"[ \t]*)+(?:\*/)?[ \t]*$"
)
JS_CHECKABLE = re.compile(r"\.[cm]?jsx?(?:\.tmpl)?$")
TS_CHECK = re.compile(r"^\s*//+\s*@ts-check\b")
TS_NOCHECK = re.compile(r"^\s*//+\s*@ts-nocheck\b")
JSON_STRING_OR_COMMENT = re.compile(
    r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', re.DOTALL
)
JSON_STRING_OR_LAST_COMMA = re.compile(r'("(?:\\.|[^"\\])*")|,(?=\s*[}\]])')


def javascript(file: DocFile) -> list[Block]:
    if not any(map(JS_DOC.search, file.source)):
        return []
    code, why, blocks = (
        read_code(file, JOINED),
        reason_in_test_code(file.path),
        [],
    )
    names = _js_exported_names(code.text)
    ambient = file.path.endswith((".d.ts", ".d.mts", ".d.cts"))
    checked = _type_checked(file)
    for span, attached in doc_spans(code, JS_DOC):
        member = ""
        if attached:
            member = without_attributes(code.text[span.end :], r"@[\w$.]+\(?")
        blocks.append(
            Block(
                list(range(span.first, span.last + 1)),
                subject_of(member),
                bool(member)
                and not why
                and _js_visible(member, code.enclosing(span.start), names, ambient),
                why,
                _js_type_lines(span) if checked else frozenset(),
            )
        )
    return blocks


def _js_exported_names(code: str) -> set[str]:
    names = {name for found in JS_EXPORT_NAME.findall(code) for name in found if name}
    for found in JS_EXPORT_LIST.findall(code):
        for entry in "".join(found).split(","):
            words = re.findall(r"[\w$]+", entry.partition(" as ")[0])
            names.update(words[-1:])
    return names


def _js_visible(
    member: str, enclosing: tuple[str, ...], names: set[str], ambient: bool
) -> bool:
    if not enclosing:
        return _js_exported(member, names, ambient)
    outer = _js_last_statement(enclosing[0])
    if not _js_exported(outer, names, ambient) or JS_PRIVATE.match(member):
        return False
    body = JS_ALIAS_BODY if JS_TYPE_ALIAS.match(outer) else JS_VALUE_BODY
    return bool(JS_TYPE_BODY.match(outer) or body.search(outer)) and all(
        _js_opens_body(head, body) for head in enclosing[1:]
    )


@functools.lru_cache
def _js_opens_body(head: str, body: re.Pattern) -> bool:
    return bool(JS_TYPE_BODY.search(head) or body.search(head))


@functools.lru_cache(maxsize=1)
def _js_last_statement(code: str) -> str:
    starts = [m.end() for m in JS_STATEMENT.finditer(code)]
    return code[starts[-1] :] if starts else ""


def _js_opening(before: str, text: str) -> str:
    kept = _js_last_statement(text) or _js_last_statement(before)
    in_type = JS_TYPE_BODY.search(before) or JS_TYPE_BODY.search(text)
    if in_type and not JS_TYPE_BODY.search(kept):
        return JS_TYPE_SEEN + kept
    return kept


JOINED = Joined(JS_CONTINUED, _js_opening)


def _js_exported(statement: str, names: set[str], ambient: bool) -> bool:
    if JS_EXPORT.match(statement):
        return True
    named = JS_NAMED.match(statement)
    return bool(named) and (ambient or named.group(1) in names)


def _js_type_lines(span: Span) -> frozenset[int]:
    text = span.text
    read: set[int] = set()
    for tag in JS_BRACED_TAG.finditer(text):
        end = _closing_brace(text, tag.end())
        read.update(_lines_between(span, tag.start(), end or tag.end()))
    for tag in JS_BARE_TAG.finditer(text):
        read.update(_lines_between(span, tag.start(), tag.end()))
    plain = {
        n
        for n, line in enumerate(text.split("\n"), span.first)
        if not WORD.search(line)
    }
    return frozenset(read | plain if read else ())


def _closing_brace(text: str, at: int) -> int:
    depth = 1
    for mark in re.compile(r"[{}]").finditer(text, at):
        depth += 1 if mark.group() == "{" else -1
        if not depth:
            return mark.end()
    return 0


def _lines_between(span: Span, start: int, end: int) -> range:
    first = span.first + span.text.count("\n", 0, start)
    return range(first, first + span.text.count("\n", start, end) + 1)


def _type_checked(file: DocFile) -> bool:
    if not JS_CHECKABLE.search(file.path):
        return False
    opening = itertools.takewhile(lambda line: not line.code, file.lines)
    comments = [line.comment for line in opening if line.comment]
    if any(TS_NOCHECK.match(text) for text in comments):
        return False
    if any(TS_CHECK.match(text) for text in comments):
        return True
    return any(
        _checks_js(config) and not _excludes(config, folder, file)
        for folder in folders(file)
        for config in sorted(folder.glob("[tj]sconfig*.json"))
    )


@functools.cache
def _config(path: Path) -> dict[str, Any]:
    data = path.read_bytes()
    text = data.decode(json.detect_encoding(data), errors="replace")
    text = JSON_STRING_OR_COMMENT.sub(lambda m: m.group(1) or " ", text)
    text = JSON_STRING_OR_LAST_COMMA.sub(lambda m: m.group(1) or "", text)
    try:
        loaded = json.loads(text)
    except ValueError:
        return {}
    return loaded if isinstance(loaded, dict) else {}


def _strings(value: Any) -> list[str]:
    listed = value if isinstance(value, list) else [value]
    return [item for item in listed if isinstance(item, str)]


def _checks_js(path: Path, seen: tuple[Path, ...] = ()) -> bool:
    if path in seen or not path.is_file():
        return False
    config = _config(path)
    options = config.get("compilerOptions")
    if isinstance(options, dict) and "checkJs" in options:
        return options["checkJs"] is True
    return any(
        _checks_js((path.parent / name).resolve(), (*seen, path))
        for base in _strings(config.get("extends"))
        if base.startswith(".")
        for name in (base, base + ".json")
    )


def _excludes(config: Path, folder: Path, file: DocFile) -> bool:
    path = (file.tree or folder).joinpath(file.path).relative_to(folder).as_posix()
    return any(
        re.match(_config_glob(pattern), path)
        for pattern in _strings(_config(config).get("exclude"))
    )


def _config_glob(pattern: str) -> str:
    parts = re.split(r"(\*\*/|\*\*|\*|\?)", pattern.removeprefix("./").rstrip("/"))
    wild = {"**/": "(?:.*/)?", "**": ".*", "*": "[^/]*", "?": "[^/]"}
    return "".join(wild.get(part, re.escape(part)) for part in parts) + r"(?:/|$)"
