from __future__ import annotations

import ast
import bisect
import fnmatch
import functools
import itertools
import json
import re
import warnings
from collections import deque
from collections.abc import Iterator
from pathlib import Path
from typing import Any, NamedTuple

DELETE = "delete it, or move the fact to the document that owns it"
SHORTEN = (
    "shorten it to what a caller needs, or move the detail to the document that owns it"
)
WHY = {
    "C#": "only a public or protected member of a public type has readers outside the repository",
    "JavaScript": "only an export has readers outside the repository",
    "Python": "only a public name has readers outside the repository",
    "PowerShell": "only a script that runs commands or an exported function has help readers",
    "Go": "go doc shows only exported names of exported types",
}
JAVASCRIPT = ("JavaScript", "JSX", "TypeScript", "TSX")
WHY |= dict.fromkeys(JAVASCRIPT, WHY["JavaScript"])
TEST_CODE = re.compile(
    r"(?:^|/)(?:(?i:tests?|__tests__)|[^/]*Tests)/"
    r"|(?:^|/)(?:test_[^/]*|[^/]*_test|conftest)\.pyi?$|_test\.go$"
    r"|\.(?:test|spec)\.[cm]?[jt]sx?$|Tests?\.cs$|\.Tests\.ps1$"
)
WORD = re.compile(r"\w")
XML_TAG = re.compile(
    r"""</?[A-Za-z][\w:.-]*(?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*\s*/?>"""
)
SUBJECT_LENGTH = 60
FILE_OPENING = re.compile(r"\s*(?:import|using)\b")

CSHARP_DOC = re.compile(r"///(?!/)|/\*\*(?![*/])")
CSHARP_TYPE = re.compile(r"\b(?:class|struct|interface|record|enum)\b")
CSHARP_TRANSPARENT = re.compile(r"^\s*(?:namespace|extension)\b")
CSHARP_PARTIAL_TYPE = re.compile(r"\bpartial\s+(?:class|struct|interface|record)\b")
CSHARP_ACCESS = re.compile(r"\b(?:public|protected|private|internal)\b")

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

PS_HELP = re.compile(
    r"^\s*(?:#\s*)?\.(?:SYNOPSIS|DESCRIPTION|PARAMETER|EXAMPLE|INPUTS|OUTPUTS|NOTES|LINK|COMPONENT"
    r"|ROLE|FUNCTIONALITY|FORWARDHELPTARGETNAME|FORWARDHELPCATEGORY|REMOTEHELPRUNSPACE|EXTERNALHELP)\b",
    re.IGNORECASE,
)
PS_NAMED_HELP = re.compile(
    r"^\s*(?:#\s*)?\.(?:PARAMETER|FORWARDHELPTARGETNAME|FORWARDHELPCATEGORY|REMOTEHELPRUNSPACE"
    r"|EXTERNALHELP)\s+\S+\s*$",
    re.IGNORECASE,
)
PS_FUNCTION = r"(?:function|filter)\s+(?:\w+:)?([\w-]+)\s*(?:\([^)]*\))?\s*"
PS_FUNCTION_HEAD = re.compile(PS_FUNCTION + r"\{", re.IGNORECASE)
PS_FUNCTION_BODY = re.compile(r"\b" + PS_FUNCTION + r"$", re.IGNORECASE)
PS_BOUNDARY = re.compile(r"[({\[)}\];\n]")
PS_CONTINUED = re.compile(r"[`|,=]\s*$")
PS_TYPE = re.compile(r"\s*(?:class|enum)\s", re.IGNORECASE)
PS_DEFINES = re.compile(
    r"\s*(?:\.\s|[\d.]+\s*$|(?:Set-StrictMode|Import-Module|Add-Type|using|class|enum)\b"
    r"|(?:\[[^\n]*?\]\s*)?\$[\w:]+(?:\.\w+|\[[^\]]*\])*\s*(?:[-+*/%]?=|$))",
    re.IGNORECASE,
)
PS_STRING_OR_COMMENT = re.compile(
    r"""(@'\n.*?\n'@|@"\n.*?\n"@|'[^']*'|"(?:`.|[^"`])*")|<#.*?#>|(?<!\w)#[^\n]*""",
    re.DOTALL,
)
PS_EXPORTS = re.compile(
    r"(?:^|[;{])[ \t]*(FunctionsToExport\s*=\s*|Export-ModuleMember\b)"
    r"((?:[,`]\s*\n|\([^)]*\)|[^\n(;])*)",
    re.IGNORECASE | re.MULTILINE,
)
PS_OTHER_EXPORTS = re.compile(
    r"-(?:Alias|Cmdlet|Variable)\b.*?(?=\s-(?:Function|Alias|Cmdlet|Variable)\b|\Z)",
    re.IGNORECASE | re.DOTALL,
)
PS_COMPUTED = re.compile(r"\$|@\w|(?<!@)\(")
PS_PATTERN = re.compile(r"[\w*?-]+")

GO_EXPORTED = re.compile(r"^(?:func\s+(?:\([^)]*\)\s*)?|type\s+|var\s+|const\s+)[A-Z]")
GO_GROUP = re.compile(
    r"^\s*(?:type\s+\w+(?:\[[^\]]*\])?\s+(?:struct|interface)\s*\{|(?:const|var|type)\s*\()\s*$"
)
GO_MEMBER = re.compile(r"^\s+[A-Z]")
GO_HIDDEN_TYPE = re.compile(r"func\s+\((?:\w+\s+)?\*?[a-z_]\w*[)\[]|\s*type\s+[a-z_]")
GO_PACKAGE = re.compile(r"package\s+(\w+)")
GO_COMMENT = re.compile(r"\s*(//[^\n]*|/\*.*?\*/)", re.DOTALL)
GO_INTERNAL_FOLDER = re.compile(r"(?:^|/)internal/")

CLI_LIBRARIES = {"click", "typer", "rich_click", "asyncclick", "cyclopts"}
CLI_DECORATORS = {"command", "group", "callback", "default"}


class DocRule(NamedTuple):
    scope: str = "all"
    max_lines: int | None = None


class DocFile(NamedTuple):
    path: str
    language: str
    tokens: list
    source: list[str]
    lines: list
    run_of: dict[int, list[int]]
    tree: Path | None
    license: re.Pattern
    directive: re.Pattern


class DocFinding(NamedTuple):
    first: int
    text: str


class DocVerdicts(NamedTuple):
    passing: set[int]
    findings: dict[int, DocFinding]


class _Block(NamedTuple):
    lines: list[int]
    subject: str
    public: bool
    why: str = ""
    read: frozenset[int] = frozenset()


class _Span(NamedTuple):
    first: int
    last: int
    start: int
    end: int
    text: str


class _Code(NamedTuple):
    text: str
    comments: list[_Span]
    scopes: list[tuple[int, tuple[str, ...]]]

    def enclosing(self, at: int) -> tuple[str, ...]:
        index = bisect.bisect_right(self.scopes, at, key=lambda scope: scope[0])
        return self.scopes[index - 1][1] if index else ()

    def after(self, at: int) -> str:
        return self.text[at:].lstrip()

    def alone(self, span: _Span) -> bool:
        return not self.text[
            self.text.rfind("\n", 0, span.start) + 1 : span.start
        ].strip()


def judge(file: DocFile, rule: DocRule) -> DocVerdicts:
    readers = _UNLIMITED if rule == DocRule() else _BLOCKS
    blocks = readers.get(file.language, _marked)(file)
    passing: set[int] = set()
    findings: dict[int, DocFinding] = {}
    for block in blocks:
        text = _finding(block, file, rule)
        failing = [n for n in block.lines if text and n not in block.read]
        passing.update(n for n in block.lines if n not in failing)
        findings.update((n, DocFinding(failing[0], text)) for n in failing)
    return DocVerdicts(passing, findings)


def _finding(block: _Block, file: DocFile, rule: DocRule) -> str:
    judged = [n for n in block.lines if n not in block.read]
    if not judged:
        return ""
    keep = "; keep its type tags, which the type checker reads" if block.read else ""
    if rule.scope == "none" or (rule.scope == "public" and not block.public):
        why = block.why or WHY.get(file.language, "")
        reason = why if rule.scope == "public" else "only text a program reads passes"
        return (
            f"doc comment{block.subject}, outside doc_scope {rule.scope} ({reason}): "
            f"{DELETE}{keep}"
        )
    count = sum(_has_text(n, file) for n in judged)
    if rule.max_lines is not None and count > rule.max_lines:
        return (
            f"doc comment{block.subject}, {count} lines of text, over "
            f"doc_max_lines {rule.max_lines}: {SHORTEN}{keep}"
        )
    return ""


def _has_text(n: int, file: DocFile) -> bool:
    text = file.lines[n].comment
    if file.language == "C#":
        text = XML_TAG.sub("", text)
    if file.language == "PowerShell":
        text = "" if PS_NAMED_HELP.match(text) else PS_HELP.sub("", text)
    return bool(WORD.search(text)) and not file.lines[n].cgo_export


def _subject(declaration: str) -> str:
    if FILE_OPENING.match(declaration):
        return " on the file"
    head = " ".join(re.split(r"[{;=\n]", declaration, maxsplit=1)[0].split())
    if not head:
        return " with no declaration after it"
    short = head[:SUBJECT_LENGTH] + ("..." if len(head) > SUBJECT_LENGTH else "")
    return f' on "{short}"'


def _marked(file: DocFile) -> list[_Block]:
    runs: list[list[int]] = []
    for n in range(1, len(file.lines)):
        if not file.lines[n].doc:
            continue
        if runs and runs[-1][-1] == n - 1:
            runs[-1].append(n)
        else:
            runs.append([n])
    return [_Block(run, "", public=True) for run in runs]


def _code(file: DocFile) -> _Code:
    from pygments.token import Comment, String

    out: list[str] = []
    comments: list[_Span] = []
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
            comments.append(_Span(line, last, at, at + len(body), body))
        shown = is_code and not template
        if is_quote:
            _step_template(template, text)
        out.append(text if shown else re.sub(r"[^\n]", " ", text))
        line += text.count("\n")
        at += len(text)
    code = "".join(out)
    continued = JS_CONTINUED if file.language in JAVASCRIPT else None
    return _Code(code, comments, _scopes(code, continued))


def _step_template(template: list[str], text: str) -> None:
    inside = template[-1] if template else ""
    if (inside, text) in {("`", "`"), ("${", "}")}:
        template.pop()
    elif text in {"`", "${"}:
        template.append(text)


def _scopes(
    code: str, continued: re.Pattern | None
) -> list[tuple[int, tuple[str, ...]]]:
    scopes: list[tuple[int, tuple[str, ...]]] = []
    stack: tuple[str, ...] = ()
    start, head = 0, ""
    for mark in re.finditer(r"[{};]", code):
        if mark.group() == "{":
            stack = (*stack, head + code[start : mark.start()])
            head = ""
        elif mark.group() == "}":
            goes_on = stack and continued and continued.match(code, mark.end())
            head = stack[-1] + "{}" if goes_on else ""
            stack = stack[:-1]
        else:
            head = ""
        start = mark.end()
        scopes.append((start, stack))
    return scopes


def _doc_spans(code: _Code, marker: re.Pattern) -> list[tuple[_Span, bool]]:
    spans: list[_Span] = []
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


def _without_attributes(text: str, opening: str) -> str:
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


def _csharp(file: DocFile) -> list[_Block]:
    if not any(map(CSHARP_DOC.search, file.source)):
        return []
    code, why, blocks = _code(file), _test_reason(file.path), []
    for span, attached in _doc_spans(code, CSHARP_DOC):
        member = _without_attributes(code.text[span.end :], r"\[") if attached else ""
        blocks.append(
            _Block(
                list(range(span.first, span.last + 1)),
                _subject(member),
                bool(member)
                and not why
                and _csharp_visible(member, code.enclosing(span.start)),
                why,
            )
        )
    return blocks


def _csharp_visible(member: str, enclosing: tuple[str, ...]) -> bool:
    while enclosing and CSHARP_TRANSPARENT.match(enclosing[-1]):
        enclosing = enclosing[:-1]
    container = _without_attributes(enclosing[-1], r"\[") if enclosing else ""
    if enclosing and not (
        CSHARP_TYPE.search(container) and _csharp_visible(container, enclosing[:-1])
    ):
        return False
    head = re.split(r"[({=;,}]", member, maxsplit=1)[0]
    access = set(CSHARP_ACCESS.findall(head))
    if not access:
        return bool(
            CSHARP_PARTIAL_TYPE.search(head)
            or re.search(r"\b(?:interface|enum)\b", container)
        )
    return "public" in access or ("protected" in access and "private" not in access)


def _test_reason(path: str) -> str:
    return (
        "test code has no readers outside the repository"
        if TEST_CODE.search(path)
        else ""
    )


def _javascript(file: DocFile) -> list[_Block]:
    if not any(map(JS_DOC.search, file.source)):
        return []
    code, why, blocks = _code(file), _test_reason(file.path), []
    names = _js_exported_names(code.text)
    ambient = file.path.endswith((".d.ts", ".d.mts", ".d.cts"))
    checked = _type_checked(file)
    for span, attached in _doc_spans(code, JS_DOC):
        member = ""
        if attached:
            member = _without_attributes(code.text[span.end :], r"@[\w$.]+\(?")
        blocks.append(
            _Block(
                list(range(span.first, span.last + 1)),
                _subject(member),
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


def _js_exported(statement: str, names: set[str], ambient: bool) -> bool:
    if JS_EXPORT.match(statement):
        return True
    named = JS_NAMED.match(statement)
    return bool(named) and (ambient or named.group(1) in names)


def _js_type_lines(span: _Span) -> frozenset[int]:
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


def _lines_between(span: _Span, start: int, end: int) -> range:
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
        for folder in _folders(file)
        for config in sorted(folder.glob("[tj]sconfig*.json"))
    )


def _folders(file: DocFile) -> list[Path]:
    if file.tree is None:
        return []
    return [file.tree / parent for parent in Path(file.path).parents]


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


def _powershell(file: DocFile) -> list[_Block]:
    help_blocks = _help_blocks(file)
    if not help_blocks:
        return []
    code = _code(file)
    starts = [0]
    for text in code.text.split("\n"):
        starts.append(starts[-1] + len(text) + 1)
    opening = {span.first: span.start for span in reversed(code.comments)}
    helped = []
    for run in help_blocks:
        at = (opening.get(run[0], 0), starts[run[-1]])
        helped.append((run, at, _helped_function(code, at)))
    exported = _ps_exported_patterns(file) if any(name for *_, name in helped) else []
    blocks = []
    for index, (run, at, name) in enumerate(helped):
        entry = name is None and _entry_help(file.path, code, at)
        why = "" if entry or name is None else _test_reason(file.path)
        if name and name in [other for _, _, other in helped[index + 1 : index + 2]]:
            why = f"it hides the help inside {name} from Get-Help"
        blocks.append(
            _Block(
                run,
                _ps_subject(name),
                entry
                or (bool(name) and not why and _ps_exported(name or "", exported)),
                why,
                frozenset(run) if entry else frozenset(),
            )
        )
    return blocks


def _ps_subject(function: str | None) -> str:
    if function is None:
        return " on the file"
    return f" on {function}" if function else " in the middle of a function"


def _powershell_help(file: DocFile) -> list[_Block]:
    return [_Block(run, "", public=True) for run in _help_blocks(file)]


def _help_blocks(file: DocFile) -> list[list[int]]:
    lines, blocks = file.lines, []
    runs = {run[0]: run for run in file.run_of.values()}
    for start in sorted(runs):
        block: list[int] = []
        for n in runs[start]:
            if block and (lines[n].opens or lines[block[-1]].closes):
                blocks.append(block)
                block = []
            block.append(n)
        blocks.append(block)
    return [
        [
            n
            for n in block
            if not (lines[n].closes and lines[n].comment.partition("#>")[2].strip())
        ]
        for block in blocks
        if any(PS_HELP.match(lines[n].comment) for n in block)
    ]


def _helped_function(code: _Code, at: tuple[int, int]) -> str | None:
    enclosing = code.enclosing(at[0])
    if enclosing:
        body = PS_FUNCTION_BODY.search(enclosing[-1])
        before = code.text[: at[0]].rstrip()
        edge = before.endswith("{") or code.after(at[1]).startswith("}")
        return body.group(1) if body and edge and len(enclosing) == 1 else ""
    rest = code.text[at[1] :]
    gap = rest[: len(rest) - len(rest.lstrip())]
    following = PS_FUNCTION_HEAD.match(rest.lstrip())
    return following.group(1) if following and gap.count("\n") < 2 else None


def _entry_help(path: str, code: _Code, at: tuple[int, int]) -> bool:
    if not path.lower().removesuffix(".tmpl").endswith(".ps1"):
        return False
    if path.lower().endswith(".tests.ps1"):
        return False
    edge = not code.text[: at[0]].strip() or not code.text[at[1] :].strip()
    return edge and _runs_commands(code.text)


@functools.lru_cache(maxsize=1)
def _runs_commands(code: str) -> bool:
    outside = _outside_functions(code)
    statements = [text for text in _ps_statements(outside) if text.strip()]
    if outside == code and not any(PS_TYPE.match(text) for text in statements):
        return bool(statements)
    return not all(PS_DEFINES.match(text) for text in statements)


def _ps_statements(code: str) -> Iterator[str]:
    depth = start = 0
    for mark in PS_BOUNDARY.finditer(code):
        depth += (mark.group() in "({[") - (mark.group() in ")}]")
        text = code[start : mark.start()]
        if mark.group() in ";\n" and depth <= 0 and not PS_CONTINUED.search(text):
            yield text
            start = mark.end()
    yield code[start:]


def _outside_functions(code: str) -> str:
    out, at = [], 0
    for head in PS_FUNCTION_HEAD.finditer(code):
        if head.start() < at:
            continue
        out.append(code[at : head.start()])
        depth, at = 1, head.end()
        while depth and (mark := re.compile(r"[{}]").search(code, at)):
            depth += 1 if mark.group() == "{" else -1
            at = mark.end()
    return "".join(out) + code[at:]


def _ps_exported_patterns(file: DocFile) -> list[str]:
    is_module = file.path.lower().endswith(".psm1")
    own = "\n".join(file.source) if is_module else ""
    members = _ps_exports(own, "export-modulemember")
    manifests: list[list[str]] = []
    for folder in _folders(file):
        beside, declared = _ps_module_exports(folder)
        members += beside
        manifests += declared
    if members:
        manifests = [names for names in manifests if names != ["*"]]
    exports = members + manifests
    if not exports:
        return ["*"] if is_module else []
    return [pattern for names in exports for pattern in names]


def _ps_exported(name: str, patterns: list[str]) -> bool:
    return any(fnmatch.fnmatchcase(name.lower(), pattern) for pattern in patterns)


@functools.cache
def _ps_module_exports(folder: Path) -> tuple[list[list[str]], list[list[str]]]:
    text = "\n".join(
        module.read_text(encoding="utf-8", errors="replace")
        for module in sorted(folder.glob("*.ps[md]1"))
    )
    return (
        _ps_exports(text, "export-modulemember"),
        _ps_exports(text, "functionstoexport"),
    )


def _ps_exports(text: str, keyword: str) -> list[list[str]]:
    code = PS_STRING_OR_COMMENT.sub(lambda m: m.group(1) or "", text)
    exports: list[list[str]] = []
    for found, value in PS_EXPORTS.findall(code):
        if not found.lower().startswith(keyword):
            continue
        value = PS_OTHER_EXPORTS.sub("", value)
        value = re.sub(r"(?i)-Function\b", " ", value)
        computed = PS_COMPUTED.search(value)
        exports.append(["*"] if computed else PS_PATTERN.findall(value.lower()))
    return exports


def _go(file: DocFile) -> list[_Block]:
    blocks = []
    runs = {run[0]: run for run in file.run_of.values()}
    package, _ = _go_package_doc("\n".join(file.source), file)
    enclosing = _EnclosingLines(file.source)
    for start in sorted(runs):
        run = runs[start]
        if file.lines[start].code or run[-1] >= len(file.source):
            continue
        member = file.source[run[-1]]
        owner = _go_owner(member, enclosing, start)
        why = _test_reason(file.path) or _go_internal_reason(file.path)
        if GO_PACKAGE.match(member):
            why = why or _go_kept_package_doc(file)
        elif owner is None:
            continue
        elif package == "main":
            why = why or "no repository can import package main"
        blocks.append(
            _Block(
                run,
                _subject(member),
                not why and not GO_HIDDEN_TYPE.match(owner or ""),
                why,
            )
        )
    return blocks


def _go_internal_reason(path: str) -> str:
    if GO_INTERNAL_FOLDER.search(path):
        return "no other repository can import a package under internal/"
    return ""


class _EnclosingLines:
    def __init__(self, source: list[str]):
        self.source = source
        self.at = 0
        self.open: list[tuple[int, str]] = []

    def line_before(self, start: int, indent: int) -> str:
        for line in self.source[self.at : start - 1]:
            if line.strip():
                self._close(_indent(line))
                self.open.append((_indent(line), line))
        self.at = start - 1
        self._close(indent)
        return self.open[-1][1] if self.open else ""

    def _close(self, indent: int) -> None:
        while self.open and self.open[-1][0] >= indent:
            self.open.pop()


def _indent(line: str) -> int:
    return len(line) - len(line.lstrip())


def _go_owner(member: str, enclosing: _EnclosingLines, start: int) -> str | None:
    if GO_EXPORTED.match(member):
        return member
    if not GO_MEMBER.match(member):
        return None
    line = enclosing.line_before(start, _indent(member))
    return line if GO_GROUP.match(line) else None


def _go_kept_package_doc(file: DocFile) -> str:
    own = Path(file.path).name
    package, _ = _go_package_doc("\n".join(file.source), file)
    holders = {own}
    for folder in _folders(file)[:1]:
        for other in folder.glob("*.go"):
            text = other.read_text(encoding="utf-8", errors="replace")
            documented = _go_package_doc(text, file) == (package, True)
            if documented and not TEST_CODE.search(other.name):
                holders.add(other.name)
    kept = min(holders, key=lambda name: (name != "doc.go", name))
    return "" if kept == own else f"{kept} already holds the package doc"


def _go_package_doc(text: str, file: DocFile) -> tuple[str, bool]:
    at, doc = 0, []
    while comment := GO_COMMENT.match(text, at):
        if text.count("\n", at, comment.start(1)) > 1:
            doc = []
        doc.append(comment.group(1))
        at = comment.end()
    code = text[at:].lstrip()
    if text.count("\n", at, len(text) - len(code)) > 1:
        doc = []
    package = GO_PACKAGE.match(code)
    prose = [c for c in doc if WORD.search(c) and not file.directive.search(c)]
    licensed = any(file.license.search(comment) for comment in doc)
    return package.group(1) if package else "", bool(prose) and not licensed


def docstrings(language: str, source: list[str]) -> list[Any]:
    tree = _python_tree("\n".join(source)) if language == "Python" else None
    return [node for node in _statements(tree) if _is_string(node)] if tree else []


def _statements(tree: ast.Module) -> Iterator[ast.AST]:
    todo: deque[ast.AST] = deque([tree])
    while todo:
        node = todo.popleft()
        yield node
        todo.extend(_children(node))


def _children(node: ast.AST) -> Iterator[ast.AST]:
    return (
        child for child in ast.iter_child_nodes(node) if not isinstance(child, ast.expr)
    )


@functools.lru_cache(maxsize=2)
def _python_tree(text: str) -> ast.Module | None:
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            return ast.parse(text)
    except (SyntaxError, ValueError):
        return None


def _python(file: DocFile) -> list[_Block]:
    marked = {n for n in range(1, len(file.lines)) if file.lines[n].doc}
    tree = _python_tree("\n".join(file.source))
    if tree is None:
        return [_Block([n], "", public=True) for n in marked]
    blocks = _PythonDocs(tree, file.path).blocks
    judged = {n for block in blocks for n in block.lines}
    data = _Block(sorted(marked - judged), "", True, read=frozenset(marked - judged))
    return [*blocks, data]


class _PythonDocs:
    def __init__(self, tree: ast.Module, path: str):
        self.why = _test_reason(path)
        self.blocks: list[_Block] = []
        self.documented: set[ast.AST] = set()
        nodes = list(ast.walk(tree))
        self.printed = _printed_names(nodes)
        self.cli = _imports_cli(nodes)
        self.listed = _listed_names(tree)
        public = not self.why and _is_public(Path(path).name.partition(".")[0])
        prints_module = any(
            isinstance(node, ast.Name) and node.id == "__doc__" for node in nodes
        )
        self._add(tree, " on the module", public, prints_module)
        self._visit(tree, "", public)

    def _visit(self, scope: ast.AST, prefix: str, public: bool) -> None:
        for node in _children(scope):
            if isinstance(node, (ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
                shown = public and self._is_shown(node.name, prefix)
                name = prefix + node.name
                self._add(node, f" on {name}", shown, self._is_printed(node))
                members = shown and isinstance(node, ast.ClassDef)
                self._visit(node, name + ".", members)
            elif _is_string(node):
                if node not in self.documented:
                    lines = _node_lines(node)
                    why = "no tool reads a string that opens no definition"
                    self.blocks.append(_Block(lines, "", False, why))
            else:
                self._visit(node, prefix, public)

    def _add(self, node: Any, subject: str, public: bool, printed: bool) -> None:
        if not node.body or not _is_string(node.body[0]):
            return
        doc = node.body[0]
        self.documented.add(doc)
        lines = _node_lines(doc)
        read = frozenset(lines if printed else ())
        self.blocks.append(_Block(lines, subject, public, self.why, read))

    def _is_shown(self, name: str, prefix: str) -> bool:
        if not prefix and self.listed is not None:
            return name in self.listed
        return _is_public(name)

    def _is_printed(self, node: Any) -> bool:
        targets = [
            decorator.func if isinstance(decorator, ast.Call) else decorator
            for decorator in node.decorator_list
        ]
        return node.name in self.printed or (
            self.cli and any(_last_name(target) in CLI_DECORATORS for target in targets)
        )


def _is_string(node: Any) -> bool:
    return (
        isinstance(node, ast.Expr)
        and isinstance(node.value, ast.Constant)
        and isinstance(node.value.value, str)
    )


def _node_lines(node: Any) -> list[int]:
    return list(range(node.lineno, node.end_lineno + 1))


def _is_public(name: str) -> bool:
    return not name.startswith("_") or (name.startswith("__") and name.endswith("__"))


def _last_name(node: ast.AST) -> str:
    if isinstance(node, ast.Attribute):
        return node.attr
    return node.id if isinstance(node, ast.Name) else ""


def _printed_names(nodes: list[ast.AST]) -> set[str]:
    return {
        _last_name(node.value)
        for node in nodes
        if isinstance(node, ast.Attribute) and node.attr == "__doc__"
    }


def _imports_cli(nodes: list[ast.AST]) -> bool:
    modules = [
        alias.name for n in nodes if isinstance(n, ast.Import) for alias in n.names
    ]
    modules += [n.module or "" for n in nodes if isinstance(n, ast.ImportFrom)]
    return any(module.partition(".")[0] in CLI_LIBRARIES for module in modules)


def _listed_names(tree: ast.Module) -> set[str] | None:
    for node in tree.body:
        if isinstance(node, ast.Assign) and "__all__" in map(_last_name, node.targets):
            return {
                item.value
                for item in ast.walk(node.value)
                if isinstance(item, ast.Constant) and isinstance(item.value, str)
            }
    return None


_UNLIMITED = {"Go": _go, "PowerShell": _powershell_help}
_BLOCKS = {
    "C#": _csharp,
    "Go": _go,
    "PowerShell": _powershell,
    "Python": _python,
    **dict.fromkeys(JAVASCRIPT, _javascript),
}
