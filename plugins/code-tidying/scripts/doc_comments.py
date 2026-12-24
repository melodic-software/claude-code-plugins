from __future__ import annotations

import ast
import functools
import re
import warnings
from collections import deque
from collections.abc import Iterator
from pathlib import Path
from typing import Any, NamedTuple

import doc_javascript
import doc_powershell
import doc_reference
from doc_blocks import (
    JAVASCRIPT,
    TEST_CODE,
    WORD,
    Block,
    DocFile,
    doc_spans,
    folders,
    indent_of,
    read_code,
    reason_in_test_code,
    subject_of,
    without_attributes,
)

DELETE = "delete it, or move the fact to the document that owns it"
SHORTEN = (
    "shorten it to what a caller needs, or move the detail to the document that owns it"
)
REFERENCE = " on parameters, results, errors or examples"
JAVASCRIPT_WHY = "only an export has readers outside the repository"
WHY = {
    "C#": "only a public or protected member of a public type has readers outside the repository",
    **dict.fromkeys(JAVASCRIPT, JAVASCRIPT_WHY),
    "Python": "only a public name has readers outside the repository",
    "PowerShell": "only a script that runs commands or an exported function has help readers",
    "Go": "go doc shows only exported names of exported types",
}

CSHARP_DOC = re.compile(r"///(?!/)|/\*\*(?![*/])")
CSHARP_TYPE = re.compile(r"\b(?:class|struct|interface|record|enum)\b")
CSHARP_TRANSPARENT = re.compile(r"^\s*(?:namespace|extension)\b")
CSHARP_PARTIAL_TYPE = re.compile(r"\bpartial\s+(?:class|struct|interface|record)\b")
CSHARP_ACCESS = re.compile(r"\b(?:public|protected|private|internal)\b")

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


class DocFinding(NamedTuple):
    first: int
    text: str


class DocVerdicts(NamedTuple):
    passing: set[int]
    printed: set[int]
    findings: dict[int, DocFinding]


def judge(file: DocFile, rule: DocRule) -> DocVerdicts:
    readers = _UNLIMITED if rule == DocRule() else _BLOCKS
    blocks = readers.get(file.language, _marked)(file)
    passing: set[int] = set()
    printed: set[int] = set()
    findings: dict[int, DocFinding] = {}
    for block in blocks:
        text = _finding(block, file, rule)
        failing = [n for n in block.lines if text and n not in block.read]
        if file.language not in JAVASCRIPT:
            printed.update(block.read)
        passing.update(n for n in block.lines if n not in failing)
        findings.update((n, DocFinding(failing[0], text)) for n in failing)
    return DocVerdicts(passing, printed, findings)


def _finding(block: Block, file: DocFile, rule: DocRule) -> str:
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
    if rule.max_lines is None or block.any_length:
        return ""
    prose, reference = doc_reference.count_text(block.lines, judged, file)
    if prose > rule.max_lines:
        besides = f" besides {reference}{REFERENCE}" if reference else ""
        return (
            f"doc comment{block.subject}, {prose} lines of text{besides}, over "
            f"doc_max_lines {rule.max_lines}: {SHORTEN}{keep}"
        )
    return ""


def _marked(file: DocFile) -> list[Block]:
    runs: list[list[int]] = []
    for n in range(1, len(file.lines)):
        if not file.lines[n].doc:
            continue
        if runs and runs[-1][-1] == n - 1:
            runs[-1].append(n)
        else:
            runs.append([n])
    return [Block(run, "", public=True) for run in runs]


def _csharp(file: DocFile) -> list[Block]:
    if not any(map(CSHARP_DOC.search, file.source)):
        return []
    code, why = read_code(file), reason_in_test_code(file.path)
    blocks: list[Block] = []
    for span, attached in doc_spans(code, CSHARP_DOC):
        member = without_attributes(code.text[span.end :], r"\[") if attached else ""
        blocks.append(
            Block(
                list(range(span.first, span.last + 1)),
                subject_of(member),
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
    container = without_attributes(enclosing[-1], r"\[") if enclosing else ""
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


def _go(file: DocFile) -> list[Block]:
    blocks: list[Block] = []
    runs = {run[0]: run for run in file.run_of.values()}
    package, _ = _go_package_doc("\n".join(file.source), file)
    enclosing = _EnclosingLines(file.source)
    for start in sorted(runs):
        run = runs[start]
        if file.lines[start].code or run[-1] >= len(file.source):
            continue
        member = file.source[run[-1]]
        owner = _go_owner(member, enclosing, start)
        why = reason_in_test_code(file.path) or _go_internal_reason(file.path)
        if GO_PACKAGE.match(member):
            why = why or _go_kept_package_doc(file)
        elif owner is None:
            continue
        elif package == "main":
            why = why or "no repository can import package main"
        blocks.append(
            Block(
                run,
                subject_of(member),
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
                self._close(indent_of(line))
                self.open.append((indent_of(line), line))
        self.at = start - 1
        self._close(indent)
        return self.open[-1][1] if self.open else ""

    def _close(self, indent: int) -> None:
        while self.open and self.open[-1][0] >= indent:
            self.open.pop()


def _go_owner(member: str, enclosing: _EnclosingLines, start: int) -> str | None:
    if GO_EXPORTED.match(member):
        return member
    if not GO_MEMBER.match(member):
        return None
    line = enclosing.line_before(start, indent_of(member))
    return line if GO_GROUP.match(line) else None


def _go_kept_package_doc(file: DocFile) -> str:
    own = Path(file.path).name
    package, _ = _go_package_doc("\n".join(file.source), file)
    holders = {own}
    for folder in folders(file)[:1]:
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


def _python(file: DocFile) -> list[Block]:
    marked = {n for n in range(1, len(file.lines)) if file.lines[n].doc}
    tree = _python_tree("\n".join(file.source))
    if tree is None:
        return [Block([n], "", public=True) for n in marked]
    blocks = _PythonDocs(tree, file.path).blocks
    judged = {n for block in blocks for n in block.lines}
    data = Block(sorted(marked - judged), "", True, read=frozenset(marked - judged))
    return [*blocks, data]


class _PythonDocs:
    def __init__(self, tree: ast.Module, path: str):
        self.why = reason_in_test_code(path)
        self.blocks: list[Block] = []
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
                    self.blocks.append(Block(lines, "", False, why))
            else:
                self._visit(node, prefix, public)

    def _add(self, node: Any, subject: str, public: bool, printed: bool) -> None:
        if not node.body or not _is_string(node.body[0]):
            return
        doc = node.body[0]
        self.documented.add(doc)
        lines = _node_lines(doc)
        read = frozenset(lines if printed else ())
        self.blocks.append(Block(lines, subject, public, self.why, read))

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
    listed = [value for node in _module_code(tree) for value in _put_in_all(node)]
    if not listed:
        return None
    return {
        item.value
        for value in listed
        for item in ast.walk(value)
        if isinstance(item, ast.Constant) and isinstance(item.value, str)
    }


def _module_code(scope: ast.AST) -> Iterator[ast.AST]:
    for node in _children(scope):
        if not isinstance(node, (ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
            yield node
            yield from _module_code(node)


def _put_in_all(node: ast.AST) -> list[ast.expr]:
    match node:
        case ast.Assign(targets=targets, value=value) if any(map(_is_all, targets)):
            return [value]
        case ast.AnnAssign(target=target, value=ast.expr() as value) if _is_all(target):
            return [value]
        case ast.AugAssign(target=target, op=ast.Add(), value=value) if _is_all(target):
            return [value]
        case ast.Expr(
            value=ast.Call(
                func=ast.Attribute(value=changed, attr="extend" | "append"), args=args
            )
        ) if _is_all(changed):
            return args
        case _:
            return []


def _is_all(node: ast.expr) -> bool:
    return isinstance(node, ast.Name) and node.id == "__all__"


_BLOCKS = {
    "C#": _csharp,
    "Go": _go,
    "PowerShell": doc_powershell.powershell,
    "Python": _python,
    **dict.fromkeys(JAVASCRIPT, doc_javascript.javascript),
}
_UNLIMITED = {name: _BLOCKS[name] for name in ("Go", "PowerShell", "Python")}
