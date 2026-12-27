#!/usr/bin/env python3
"""Check Python and JS/TS source trees for circular imports using Tarjan SCC.

Exit codes: 0 no unallowlisted cycles (and no stale allowlist entries);
1 cycle or stale allowlist finding; 2 usage or environment error.
"""

from __future__ import annotations

import argparse
import ast
import os
import sys
from collections import defaultdict
from collections.abc import Callable, Iterable, Mapping, Sequence
from concurrent.futures import ProcessPoolExecutor
from importlib import import_module
from pathlib import Path
from types import ModuleType
from typing import NamedTuple, Protocol, cast

DEFAULT_SCAN_DIRS = ("plugins", "lib")

ALLOWLISTED_PREFIXES: dict[str, str] = {
    "plugins/source-control/skills/babysit-prs/scripts/": "#24224",
}

SKIP_DIR_NAMES = frozenset({"node_modules", "__pycache__", ".venv", "venv", ".git"})
SKIP_EVAL_DIRS = frozenset({"fixtures", "fixture", "long-tasks"})
JS_LANGUAGE_BY_SUFFIX: dict[str, str] = {
    ".ts": "typescript",
    ".mts": "typescript",
    ".cts": "typescript",
    ".tsx": "tsx",
    ".js": "javascript",
    ".jsx": "javascript",
    ".mjs": "javascript",
    ".cjs": "javascript",
}
JS_EXTENSIONS = tuple(JS_LANGUAGE_BY_SUFFIX)
JS_EXTENSION_MAP: dict[str, tuple[str, ...]] = {
    ".js": (".ts", ".tsx", ".js", ".jsx"),
    ".jsx": (".tsx", ".jsx", ".ts", ".js"),
    ".mjs": (".mts", ".mjs"),
    ".cjs": (".cts", ".cjs"),
}
JS_BASE_IMPORT_QUERY = """
(import_statement source: (string) @spec)
(export_statement source: (string) @spec)
(call_expression
  function: (import)
  arguments: (arguments) @call_args)
(call_expression
  function: (identifier) @fn
  arguments: (arguments) @call_args
  (#eq? @fn "require"))
"""
TS_EXTRA_IMPORT_QUERY = "(import_require_clause source: (string) @spec)\n"
JS_PREFILTER_TOKENS = (b"import", b"export", b"require")
JS_PARSER_PACKAGES = (
    "tree-sitter",
    "tree-sitter-typescript",
    "tree-sitter-javascript",
)
JS_ESCAPE_MAP: dict[str, str] = {
    "\\n": "\n",
    "\\r": "\r",
    "\\t": "\t",
    "\\\\": "\\",
    "\\/": "/",
    "\\'": "'",
    '\\"': '"',
    "\\`": "`",
}


class _TSNode(Protocol):
    @property
    def type(self) -> str: ...

    @property
    def text(self) -> bytes | None: ...

    @property
    def named_children(self) -> Sequence[_TSNode]: ...


class _TSTree(Protocol):
    @property
    def root_node(self) -> _TSNode: ...


class _TSParser(Protocol):
    def parse(self, source: bytes) -> _TSTree: ...


class _TSQuery(Protocol):
    pass


class _TSQueryCursor(Protocol):
    def matches(
        self, node: _TSNode
    ) -> Sequence[tuple[int, Mapping[str, Sequence[_TSNode]]]]: ...


class _TreeSitterApi(NamedTuple):
    language: Callable[[object], object]
    parser: Callable[[object], _TSParser]
    query: Callable[[object, str], _TSQuery]
    query_cursor: Callable[[_TSQuery], _TSQueryCursor]
    language_typescript: Callable[[], object]
    language_tsx: Callable[[], object]
    language_javascript: Callable[[], object]


_JS_PARSERS: dict[str, tuple[_TSParser, _TSQuery, _TreeSitterApi]] = {}


class ParserUnavailableError(RuntimeError):
    """Raised when the pinned tree-sitter JS/TS parser packages cannot be loaded."""


def collect_source_files(
    root: Path, scan_dirs: Iterable[str]
) -> tuple[list[Path], list[Path]]:
    py_files: list[Path] = []
    js_files: list[Path] = []
    for rel_dir in scan_dirs:
        base = root / rel_dir
        if not base.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(base):
            rel_parts = Path(dirpath).relative_to(root).parts
            in_evals = "evals" in rel_parts
            dirnames[:] = [
                name
                for name in sorted(dirnames)
                if name not in SKIP_DIR_NAMES
                and not (in_evals and name in SKIP_EVAL_DIRS)
            ]
            parent = Path(dirpath)
            for filename in sorted(filenames):
                if filename.endswith(".py"):
                    py_files.append(parent / filename)
                elif filename.endswith(JS_EXTENSIONS):
                    js_files.append(parent / filename)
    return py_files, js_files


def _package_roots(src: Path, root: Path, tracked: set[Path]) -> list[Path]:
    roots: list[Path] = [src.parent]
    cur = src.parent
    while cur != root and (cur / "__init__.py") in tracked:
        cur = cur.parent
        if cur not in roots:
            roots.append(cur)
    return roots


def _match_submodule(
    base: Path, parts: list[str], name: str, src: Path, tracked: set[Path]
) -> Path | None:
    sub = base.joinpath(*parts, name)
    for target in (sub.with_suffix(".py"), sub / "__init__.py"):
        if target in tracked and target != src:
            return target
    return None


def _resolve_in_base(
    src: Path, base: Path, parts: list[str], names: list[str], tracked: set[Path]
) -> set[Path]:
    targets: set[Path] = set()
    if parts:
        cand = base.joinpath(*parts)
        py_mod = cand.with_suffix(".py")
        if py_mod in tracked:
            return set() if py_mod == src else {py_mod}
        pkg_init = cand / "__init__.py"
        if pkg_init in tracked:
            if pkg_init != src:
                targets.add(pkg_init)
            for name in names:
                hit = _match_submodule(base, parts, name, src, tracked)
                if hit is not None:
                    targets.add(hit)
            return targets
    for name in names:
        hit = _match_submodule(base, parts, name, src, tracked)
        if hit is not None:
            targets.add(hit)
    return targets


def _resolve_relative_import(
    src: Path,
    base: Path,
    module: str,
    names: list[str],
    tracked: set[Path],
) -> set[Path]:
    parts = [part for part in module.split(".") if part] if module else []
    if parts:
        return _resolve_in_base(src, base, parts, names, tracked)
    targets: set[Path] = set()
    unresolved = False
    for name in names:
        hit = _match_submodule(base, [], name, src, tracked)
        if hit is None:
            unresolved = True
        else:
            targets.add(hit)
    if unresolved or not names:
        pkg_init = base / "__init__.py"
        if pkg_init in tracked and pkg_init != src:
            targets.add(pkg_init)
    return targets


def _resolve_py_import(
    src: Path,
    bases: list[Path],
    module: str,
    names: list[str],
    tracked: set[Path],
) -> set[Path]:
    parts = [part for part in module.split(".") if part] if module else []
    for base in bases:
        targets = _resolve_in_base(src, base, parts, names, tracked)
        if targets:
            return targets
    return set()


def _child_suites(stmt: ast.stmt) -> list[list[ast.stmt]]:
    suites: list[list[ast.stmt]] = []
    for attr in ("body", "orelse", "finalbody"):
        child = getattr(stmt, attr, None)
        if isinstance(child, list):
            suites.append(child)
    for attr in ("handlers", "cases"):
        items = getattr(stmt, attr, None)
        if isinstance(items, list):
            suites.extend(
                item.body
                for item in items
                if isinstance(item, (ast.ExceptHandler, ast.match_case))
            )
    return suites


def _iter_import_nodes(tree: ast.Module) -> Iterable[ast.Import | ast.ImportFrom]:
    pending: list[list[ast.stmt]] = [tree.body]
    while pending:
        for stmt in pending.pop():
            if isinstance(stmt, (ast.Import, ast.ImportFrom)):
                yield stmt
            else:
                pending.extend(_child_suites(stmt))


def _relative_base(src: Path, level: int) -> Path:
    base = src.parent
    for _ in range(level - 1):
        base = base.parent
    return base


def _parse_py_imports(
    src: Path,
) -> tuple[Path, list[tuple[str, int, list[str]]]]:
    text = src.read_text(encoding="utf-8", errors="replace")
    if "import" not in text:
        return src, []
    try:
        tree = ast.parse(text, filename=str(src))
    except SyntaxError:
        return src, []
    found: list[tuple[str, int, list[str]]] = []
    for node in _iter_import_nodes(tree):
        if isinstance(node, ast.Import):
            found.extend((alias.name, 0, []) for alias in node.names)
        else:
            names = [a.name for a in node.names if a.name != "*"]
            found.append((node.module or "", node.level or 0, names))
    return src, found


def _worker_count(item_count: int) -> int:
    if item_count < 128:
        return 1
    cores = (
        len(os.sched_getaffinity(0))
        if hasattr(os, "sched_getaffinity")
        else os.cpu_count() or 1
    )
    return min(cores, 8, max(1, item_count // 64))


def build_python_graph(py_files: list[Path], root: Path) -> dict[Path, set[Path]]:
    graph: dict[Path, set[Path]] = defaultdict(set)
    tracked = set(py_files)
    workers = _worker_count(len(py_files))
    if workers > 1:
        with ProcessPoolExecutor(workers) as pool:
            parsed = list(pool.map(_parse_py_imports, py_files, chunksize=32))
    else:
        parsed = [_parse_py_imports(src) for src in py_files]

    for src, imports in parsed:
        if not imports:
            continue
        pkg_bases = _package_roots(src, root, tracked)
        for module, level, names in imports:
            if level:
                base = _relative_base(src, level)
                graph[src].update(
                    _resolve_relative_import(src, base, module, names, tracked)
                )
            else:
                graph[src].update(
                    _resolve_py_import(src, pkg_bases, module, names, tracked)
                )
    return graph


def _require_attr(module: ModuleType, name: str) -> object:
    return cast(object, getattr(module, name))


def _load_tree_sitter_api() -> _TreeSitterApi:
    try:
        ts_mod = import_module("tree_sitter")
        ts_grammar_mod = import_module("tree_sitter_typescript")
        js_grammar_mod = import_module("tree_sitter_javascript")
        return _TreeSitterApi(
            language=cast(
                Callable[[object], object], _require_attr(ts_mod, "Language")
            ),
            parser=cast(Callable[[object], _TSParser], _require_attr(ts_mod, "Parser")),
            query=cast(
                Callable[[object, str], _TSQuery], _require_attr(ts_mod, "Query")
            ),
            query_cursor=cast(
                Callable[[_TSQuery], _TSQueryCursor],
                _require_attr(ts_mod, "QueryCursor"),
            ),
            language_typescript=cast(
                Callable[[], object],
                _require_attr(ts_grammar_mod, "language_typescript"),
            ),
            language_tsx=cast(
                Callable[[], object], _require_attr(ts_grammar_mod, "language_tsx")
            ),
            language_javascript=cast(
                Callable[[], object], _require_attr(js_grammar_mod, "language")
            ),
        )
    except (AttributeError, ImportError, ModuleNotFoundError) as exc:
        pkgs = ", ".join(JS_PARSER_PACKAGES)
        raise ParserUnavailableError(
            f"JS/TS import cycle analysis requires {pkgs} "
            "(pinned in .github/requirements-ci.txt; run bash scripts/setup-env.sh)."
        ) from exc


def _verify_js_parsers_available() -> None:
    _load_tree_sitter_api()


def _reset_js_worker_parsers() -> None:
    _JS_PARSERS.clear()


def _get_js_parser(language_key: str) -> tuple[_TSParser, _TSQuery, _TreeSitterApi]:
    cached = _JS_PARSERS.get(language_key)
    if cached is not None:
        return cached
    api = _load_tree_sitter_api()

    if language_key == "typescript":
        lang = api.language(api.language_typescript())
        query_source = JS_BASE_IMPORT_QUERY + TS_EXTRA_IMPORT_QUERY
    elif language_key == "tsx":
        lang = api.language(api.language_tsx())
        query_source = JS_BASE_IMPORT_QUERY + TS_EXTRA_IMPORT_QUERY
    else:
        lang = api.language(api.language_javascript())
        query_source = JS_BASE_IMPORT_QUERY

    bundle = (api.parser(lang), api.query(lang, query_source), api)
    _JS_PARSERS[language_key] = bundle
    return bundle


def _decode_js_escape(raw: str) -> str:
    mapped = JS_ESCAPE_MAP.get(raw)
    if mapped is not None:
        return mapped
    if len(raw) == 2 and raw[0] == "\\":
        return raw[1]
    return raw


def _decode_js_string_node(node: _TSNode) -> str | None:
    if node.type not in ("string", "template_string"):
        return None
    parts: list[str] = []
    for child in node.named_children:
        if child.type == "template_substitution":
            return None
        raw_bytes = child.text
        if raw_bytes is None:
            return None
        text = raw_bytes.decode("utf-8", errors="replace")
        if child.type == "string_fragment":
            parts.append(text)
        elif child.type == "escape_sequence":
            parts.append(_decode_js_escape(text))
        else:
            return None
    return "".join(parts)


def _first_argument_node(args_node: _TSNode) -> _TSNode | None:
    for child in args_node.named_children:
        if child.type != "comment":
            return child
    return None


def _extract_js_specifiers(raw: bytes, language_key: str) -> list[str]:
    parser, query, api = _get_js_parser(language_key)
    tree = parser.parse(raw)
    cursor = api.query_cursor(query)
    specs: list[str] = []
    for _pattern_idx, captures in cursor.matches(tree.root_node):
        candidates = list(captures.get("spec", ()))
        for args_node in captures.get("call_args", ()):
            first_arg = _first_argument_node(args_node)
            if first_arg is not None:
                candidates.append(first_arg)
        for spec_node in candidates:
            spec = _decode_js_string_node(spec_node)
            if spec is not None and spec.startswith("."):
                specs.append(spec)
    return specs


def _parse_js_imports(src: Path) -> tuple[Path, list[str]]:
    raw = src.read_bytes()
    if not any(token in raw for token in JS_PREFILTER_TOKENS):
        return src, []
    language_key = JS_LANGUAGE_BY_SUFFIX[src.suffix]
    return src, _extract_js_specifiers(raw, language_key)


def _norm_relative(parent: Path, spec: str) -> Path:
    cur = parent
    for part in spec.split("/"):
        if not part or part == ".":
            continue
        cur = cur.parent if part == ".." else cur / part
    return cur


def _resolve_js_import(src: Path, spec: str, tracked: set[Path]) -> Path | None:
    raw = _norm_relative(src.parent, spec)
    candidates: list[Path]
    if spec in (".", "..") or spec.endswith("/"):
        candidates = [raw / f"index{ext}" for ext in JS_EXTENSIONS]
    elif raw.suffix in JS_EXTENSION_MAP:
        stem = raw.with_suffix("")
        candidates = [
            stem.with_name(stem.name + ext) for ext in JS_EXTENSION_MAP[raw.suffix]
        ]
    else:
        candidates = [
            raw,
            *(raw.with_name(raw.name + ext) for ext in JS_EXTENSIONS),
            *(raw / f"index{ext}" for ext in JS_EXTENSIONS),
        ]
    for cand in candidates:
        if cand in tracked and cand != src:
            return cand
    return None


def build_js_graph(js_files: list[Path]) -> dict[Path, set[Path]]:
    graph: dict[Path, set[Path]] = defaultdict(set)
    if not js_files:
        return graph
    _verify_js_parsers_available()
    tracked = set(js_files)
    workers = _worker_count(len(js_files))
    if workers > 1:
        with ProcessPoolExecutor(workers, initializer=_reset_js_worker_parsers) as pool:
            parsed = list(pool.map(_parse_js_imports, js_files, chunksize=32))
    else:
        parsed = [_parse_js_imports(src) for src in js_files]

    for src, specs in parsed:
        for spec in specs:
            target = _resolve_js_import(src, spec, tracked)
            if target is not None:
                graph[src].add(target)
    return graph


def find_cycles(graph: Mapping[Path, set[Path]]) -> list[list[Path]]:
    """Iterative Tarjan SCC returning sorted components with size > 1."""
    index = 0
    indices: dict[Path, int] = {}
    lowlink: dict[Path, int] = {}
    stack: list[Path] = []
    on_stack: set[Path] = set()
    sccs: list[list[Path]] = []

    for start in sorted(graph):
        if start in indices:
            continue
        indices[start] = lowlink[start] = index
        index += 1
        stack.append(start)
        on_stack.add(start)
        call_stack: list[tuple[Path, list[Path], int]] = [
            (start, sorted(graph.get(start, set())), 0)
        ]
        while call_stack:
            v, neighbors, pos = call_stack[-1]
            if pos < len(neighbors):
                call_stack[-1] = (v, neighbors, pos + 1)
                w = neighbors[pos]
                if w not in indices:
                    indices[w] = lowlink[w] = index
                    index += 1
                    stack.append(w)
                    on_stack.add(w)
                    call_stack.append((w, sorted(graph.get(w, set())), 0))
                elif w in on_stack:
                    lowlink[v] = min(lowlink[v], indices[w])
                continue
            call_stack.pop()
            if lowlink[v] == indices[v]:
                component: list[Path] = []
                while True:
                    node = stack.pop()
                    on_stack.remove(node)
                    component.append(node)
                    if node == v:
                        break
                if len(component) > 1:
                    sccs.append(sorted(component))
            if call_stack:
                parent = call_stack[-1][0]
                lowlink[parent] = min(lowlink[parent], lowlink[v])
    return sorted(sccs)


def evaluate_cycles(
    root: Path,
    scan_dirs: Iterable[str] = DEFAULT_SCAN_DIRS,
    allowlist: Mapping[str, str] | None = None,
) -> tuple[list[tuple[str, list[str]]], list[tuple[str, str]]]:
    resolved_root = root.resolve()
    active_allowlist = ALLOWLISTED_PREFIXES if allowlist is None else allowlist
    py_files, js_files = collect_source_files(resolved_root, scan_dirs)
    py_sccs = find_cycles(build_python_graph(py_files, resolved_root))
    js_sccs = find_cycles(build_js_graph(js_files))

    all_sccs: list[tuple[str, list[str]]] = [
        ("python", [p.relative_to(resolved_root).as_posix() for p in scc])
        for scc in py_sccs
    ] + [
        ("js/ts", [p.relative_to(resolved_root).as_posix() for p in scc])
        for scc in js_sccs
    ]

    used_prefixes: set[str] = set()
    unallowlisted: list[tuple[str, list[str]]] = []
    for lang, members in all_sccs:
        matched = [
            prefix
            for prefix in active_allowlist
            if all(member.startswith(prefix) for member in members)
        ]
        if matched:
            used_prefixes.update(matched)
        else:
            unallowlisted.append((lang, members))

    stale_allowlist = [
        (prefix, issue)
        for prefix, issue in active_allowlist.items()
        if prefix not in used_prefixes
    ]
    return unallowlisted, stale_allowlist


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="check-import-cycles",
        description="Fail on circular Python or JS/TS imports outside the shrinking allowlist.",
    )
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parent.parent,
        help="Repository root to scan (defaults to this script's repository).",
    )
    parser.add_argument(
        "--scan-dir",
        action="append",
        dest="scan_dirs",
        help="Relative directory under --root to scan (repeatable; default: plugins, lib).",
    )
    parser.add_argument(
        "--no-allowlist",
        action="store_true",
        help="Ignore the ratchet allowlist and fail on every cycle.",
    )
    parser.add_argument(
        "--allowlist-prefix",
        action="append",
        default=[],
        metavar="PREFIX",
        help="Replace the built-in allowlist with explicit prefix(es) (for testing).",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    root: Path = args.root
    if not root.is_dir():
        print(f"check-import-cycles: root not found: {root}", file=sys.stderr)
        return 2
    scan_dirs = tuple(args.scan_dirs) if args.scan_dirs else DEFAULT_SCAN_DIRS
    allowlist: dict[str, str] | None
    if args.no_allowlist:
        allowlist = {}
    elif args.allowlist_prefix:
        allowlist = dict.fromkeys(args.allowlist_prefix, "custom")
    else:
        allowlist = None

    try:
        unallowlisted, stale_allowlist = evaluate_cycles(
            root, scan_dirs=scan_dirs, allowlist=allowlist
        )
    except ParserUnavailableError as exc:
        print(f"check-import-cycles: {exc}", file=sys.stderr)
        return 2

    for lang, members in unallowlisted:
        print(
            f"IMPORT CYCLE ({lang}, {len(members)} modules): {' <-> '.join(members)}",
            file=sys.stderr,
        )
    for prefix, issue in stale_allowlist:
        print(
            f"STALE ALLOWLIST ENTRY: {prefix!r} ({issue}) has no remaining import cycles; "
            "remove it from ALLOWLISTED_PREFIXES in scripts/check-import-cycles.py.",
            file=sys.stderr,
        )
    if unallowlisted or stale_allowlist:
        return 1
    print("check-import-cycles: 0 unallowlisted import cycles.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
