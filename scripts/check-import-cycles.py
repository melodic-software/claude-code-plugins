#!/usr/bin/env python3
"""Check Python and JS/TS source trees for circular imports using Tarjan SCC.

Exit codes: 0 no unallowlisted cycles (and no stale allowlist entries);
1 cycle or stale allowlist finding; 2 usage or environment error.
"""

from __future__ import annotations

import argparse
import ast
import os
import re
import sys
from collections import defaultdict
from collections.abc import Iterable, Mapping
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

DEFAULT_SCAN_DIRS = ("plugins", "lib")

ALLOWLISTED_PREFIXES: dict[str, str] = {
    "plugins/source-control/skills/babysit-prs/scripts/": "#24224",
}

SKIP_DIR_NAMES = frozenset({"node_modules", "__pycache__", ".venv", "venv", ".git"})
SKIP_EVAL_DIRS = frozenset({"fixtures", "fixture", "long-tasks"})
JS_EXTENSIONS = (".ts", ".tsx", ".mts", ".cts", ".js", ".jsx", ".mjs", ".cjs")
JS_EXTENSION_MAP: dict[str, tuple[str, ...]] = {
    ".js": (".ts", ".tsx", ".js", ".jsx"),
    ".jsx": (".tsx", ".jsx", ".ts", ".js"),
    ".mjs": (".mts", ".mjs"),
    ".cjs": (".cts", ".cjs"),
}
JS_LEX_RE = re.compile(
    r"""(?P<comment>//[^\n]*|/\*[\s\S]*?\*/)"""
    r"""|(?P<str>'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*")"""
    r"""|(?P<tpl_open>`(?:\\.|[^`\\$]|\$(?!\{))*\$\{)"""
    r"""|(?P<tpl_full>`(?:\\.|[^`\\$]|\$(?!\{))*`)"""
    r"""|(?P<arrow>=>)"""
    r"""|(?P<id>[A-Za-z_$][A-Za-z0-9_$]*)"""
    r"""|(?P<num>[0-9]+(?:\.[0-9]+)?)"""
    r"""|(?P<punct>[(){}\[\];,.:=!&|^+\-*~<>?%])"""
    r"""|(?P<slash>/)"""
)
JS_TPL_TAIL_RE = re.compile(r"""(?:\\.|[^`\\$]|\$(?!\{))*(?P<end>\$\{|`)""")
JS_DECL_KEYWORDS = frozenset(
    {"const", "let", "var", "function", "class", "default", "interface", "enum"}
)
JS_REGEX_PREFIX_PUNCT = frozenset(
    {
        "(",
        "[",
        "{",
        ",",
        ";",
        ":",
        "=",
        "!",
        "?",
        "&",
        "|",
        "^",
        "+",
        "-",
        "*",
        "/",
        "%",
        "~",
        "<",
        ">",
        "=>",
    }
)
JS_REGEX_PREFIX_KEYWORDS = frozenset(
    {
        "return",
        "case",
        "throw",
        "in",
        "of",
        "typeof",
        "void",
        "delete",
        "new",
        "else",
        "do",
        "yield",
        "await",
        "instanceof",
        "export",
        "default",
    }
)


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


def _can_precede_regex(tokens: list[tuple[str, str]]) -> bool:
    if not tokens:
        return True
    kind, val = tokens[-1]
    if kind == "ID":
        return val in JS_REGEX_PREFIX_KEYWORDS
    if kind == "P":
        return val in JS_REGEX_PREFIX_PUNCT
    return False


def _consume_regex_literal(text: str, pos: int) -> int | None:
    i = pos
    n = len(text)
    in_class = False
    while i < n:
        ch = text[i]
        if ch in ("\n", "\r"):
            return None
        if ch == "\\":
            if i + 1 >= n or text[i + 1] in ("\n", "\r"):
                return None
            i += 2
            continue
        if ch == "[":
            in_class = True
        elif ch == "]" and in_class:
            in_class = False
        elif ch == "/" and not in_class:
            i += 1
            while i < n and text[i].isalpha():
                i += 1
            return i
        i += 1
    return None


def _consume_template_tail(
    text: str, pos: int, tpl_depths: list[int], brace_depth: int
) -> tuple[int, bool]:
    tail = JS_TPL_TAIL_RE.match(text, pos)
    if tail is None:
        return len(text), True
    if tail.group("end") == "${":
        tpl_depths.append(brace_depth)
        return tail.end(), False
    return tail.end(), True


def _lex_simple_token(kind: str | None, raw: str) -> tuple[str, str] | None:
    if kind == "str":
        return ("STR", raw[1:-1])
    if kind == "id":
        return ("ID", raw)
    if kind == "tpl_full":
        return ("TPL", "")
    if kind == "num":
        return ("NUM", raw)
    if kind == "arrow":
        return ("P", "=>")
    return None


def _tokenize_js(text: str) -> list[tuple[str, str]]:
    tokens: list[tuple[str, str]] = []
    tpl_depths: list[int] = []
    brace_depth = 0
    pos = 0
    length = len(text)
    while pos < length:
        match = JS_LEX_RE.search(text, pos)
        if match is None:
            break
        pos = match.end()
        kind = match.lastgroup
        if kind == "comment":
            continue
        if kind == "slash":
            regex_end = (
                _consume_regex_literal(text, pos)
                if _can_precede_regex(tokens)
                else None
            )
            if regex_end is None:
                tokens.append(("P", "/"))
            else:
                pos = regex_end
                tokens.append(("REGEX", ""))
            continue
        if kind == "tpl_open":
            tpl_depths.append(brace_depth)
            tokens.append(("TPL", ""))
            continue
        simple = _lex_simple_token(kind, match.group(0))
        if simple is not None:
            tokens.append(simple)
            continue
        ch = match.group(0)
        if ch == "{":
            brace_depth += 1
        elif ch == "}":
            if tpl_depths and tpl_depths[-1] == brace_depth:
                tpl_depths.pop()
                pos, closed = _consume_template_tail(text, pos, tpl_depths, brace_depth)
                if closed:
                    tokens.append(("TPL", ""))
                continue
            brace_depth = max(0, brace_depth - 1)
        tokens.append(("P", ch))
    return tokens


def _is_clause_stopper(kind: str, val: str, depth: int) -> bool:
    if kind == "ID":
        return depth == 0 and val in JS_DECL_KEYWORDS
    if kind == "P":
        return val not in ("{", "}", ",", "*")
    return not (kind == "STR" and depth > 0)


def _scan_clause_from(
    tokens: list[tuple[str, str]], idx: int
) -> tuple[str | None, int]:
    depth = 0
    n = len(tokens)
    while idx < n:
        kind, val = tokens[idx]
        if kind == "P" and val == "{":
            depth += 1
        elif kind == "P" and val == "}":
            depth -= 1
            if depth < 0:
                return None, idx
        elif depth == 0 and kind == "ID" and val == "from":
            if idx + 1 < n and tokens[idx + 1][0] == "STR":
                return tokens[idx + 1][1], idx + 2
            return None, idx + 1
        elif _is_clause_stopper(kind, val, depth):
            return None, idx
        idx += 1
    return None, idx


def _extract_js_specifiers(text: str) -> list[str]:
    tokens = _tokenize_js(text)
    specs: list[str] = []
    n = len(tokens)
    i = 0
    while i < n:
        kind, val = tokens[i]
        is_member = i > 0 and tokens[i - 1] == ("P", ".")
        if kind != "ID" or is_member:
            i += 1
            continue
        if (
            val in ("require", "import")
            and i + 3 < n
            and tokens[i + 1] == ("P", "(")
            and tokens[i + 2][0] == "STR"
            and tokens[i + 3] in (("P", ")"), ("P", ","))
        ):
            spec = tokens[i + 2][1]
            if spec.startswith("."):
                specs.append(spec)
            i += 4
            continue
        if val == "import" and i + 1 < n and tokens[i + 1][0] == "STR":
            spec = tokens[i + 1][1]
            if spec.startswith("."):
                specs.append(spec)
            i += 2
            continue
        if val in ("import", "export"):
            spec, i = _scan_clause_from(tokens, i + 1)
            if spec and spec.startswith("."):
                specs.append(spec)
            continue
        i += 1
    return specs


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
    tracked = set(js_files)
    for src in js_files:
        raw_text = src.read_text(encoding="utf-8", errors="replace")
        if (
            "import" not in raw_text
            and "export" not in raw_text
            and "require" not in raw_text
        ):
            continue
        for spec in _extract_js_specifiers(raw_text):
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

    unallowlisted, stale_allowlist = evaluate_cycles(
        root, scan_dirs=scan_dirs, allowlist=allowlist
    )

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
