from __future__ import annotations

import fnmatch
import functools
import re
from collections.abc import Iterator
from pathlib import Path

from doc_blocks import Block, Code, DocFile, folders, read_code, reason_in_test_code

PS_HELP = re.compile(
    r"^\s*(?:#\s*)?\.(SYNOPSIS|DESCRIPTION|PARAMETER|EXAMPLE|INPUTS|OUTPUTS|NOTES|LINK|COMPONENT"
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


def powershell(file: DocFile) -> list[Block]:
    help_blocks = _help_blocks(file)
    if not help_blocks:
        return []
    code = read_code(file)
    starts = [0]
    for text in code.text.split("\n"):
        starts.append(starts[-1] + len(text) + 1)
    opening = {span.first: span.start for span in reversed(code.comments)}
    helped: list[tuple[list[int], tuple[int, int], str | None]] = []
    for run in help_blocks:
        at = (opening.get(run[0], 0), starts[run[-1]])
        helped.append((run, at, _helped_function(code, at)))
    exported = _ps_exported_patterns(file) if any(name for *_, name in helped) else []
    blocks: list[Block] = []
    for index, (run, at, name) in enumerate(helped):
        entry = name is None and _entry_help(file.path, code, at)
        why = "" if entry or name is None else reason_in_test_code(file.path)
        if name and name in [other for _, _, other in helped[index + 1 : index + 2]]:
            why = f"it hides the help inside {name} from Get-Help"
        shown = bool(name) and not why and _ps_exported(name or "", exported)
        read = frozenset(run if entry else ())
        blocks.append(
            Block(run, _ps_subject(name), entry or shown, why, read, any_length=shown)
        )
    return blocks


def without_help_keywords(text: str) -> str:
    return "" if PS_NAMED_HELP.match(text) else PS_HELP.sub("", text)


def _ps_subject(function: str | None) -> str:
    if function is None:
        return " on the file"
    return f" on {function}" if function else " in the middle of a function"


def _help_blocks(file: DocFile) -> list[list[int]]:
    lines = file.lines
    blocks: list[list[int]] = []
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


def _helped_function(code: Code, at: tuple[int, int]) -> str | None:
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


def _entry_help(path: str, code: Code, at: tuple[int, int]) -> bool:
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
    for folder in folders(file):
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
