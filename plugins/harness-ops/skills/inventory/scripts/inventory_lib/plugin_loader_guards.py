"""Built-in plugin loader guard walking and feature-flag gate extraction."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from typing import Any

from inventory_lib.brace_map import BraceMap
from inventory_lib.js_literals import _IDENT, _STR, _match_close, _skip_ws, _unescape
from inventory_lib.js_object_walk import (
    _bool_of,
    _expr_end,
    _local_binding,
    _split_top,
    _statement_end,
    _string_of,
    _strip_span,
)
from inventory_lib.js_scope import _function_block, _function_body

_PLUGIN_REGISTRAR_RE = re.compile(
    r"function\s+("
    + _IDENT
    + r")\s*\(("
    + _IDENT
    + r")\)\s*\{[^;{}]*\.builtinPlugins\.set\(\2\.name,\2\)"
)
_PLUGIN_LATCH = ".builtinPluginsInitialized"
_PLUGIN_LOADER_CALL_RE = re.compile(
    r"(?<![\w$.])(" + _IDENT + r")\(" + _STR + r",\(\)=>import\.meta\.require\("
)
_PLUGIN_ALIAS_RE = re.compile(r'\["([a-z0-9][a-z0-9-]*)","(cc-plugin-[a-z0-9-]+)"\]')
_MANIFEST_RE = re.compile(r"\{(?:scan|shipped):\{")
_TENGU_RE = re.compile(r'"(tengu_[A-Za-z0-9_]+)"')
_EXIT_RE = re.compile(r"(?<![\w$.])(?:return|throw)(?![\w$])")
_EXIT_START_RE = re.compile(r"(?:return|throw)(?![\w$])")
_LATCH_RE = re.compile(r"[\w$.]+" + re.escape(_PLUGIN_LATCH))
_IF_OPEN_RE = re.compile(r"if\s*\(")
_DECL_START_RE = re.compile(r"(?:let|const|var)\s+")
_ALIAS_ASSIGN_RE = re.compile(r"\s*(" + _IDENT + r")\s*=(?!=)")
_IDENT_CALL_RE = re.compile(r"(?<![\w$.])" + _IDENT + r"\(")
_IDENT_OPT_CALL_RE = re.compile(r"(" + _IDENT + r")(\(\))?")
_FUNC_HEAD_RE = re.compile(r"function\s+(" + _IDENT + r")\s*\(([^()]*)\)\s*\{")
_IF_LOOKAHEAD = 8


@dataclass
class _GuardWalker:
    src: str
    braces: BraceMap
    out: dict[int, list[str] | None] = field(default_factory=dict)
    aliases: dict[str, str] = field(default_factory=dict)
    poisoned: bool = False

    def always_exits(self, a: int, b: int) -> bool:
        stmts: list[tuple[int, int]] = []
        i = a
        while i < b:
            while i < b and self.src[i] in " \t\r\n;":
                i += 1
            if i >= b:
                break
            end = _statement_end(self.src, self.braces, i, b)
            stmts.append((i, end))
            i = end + 1
        if not stmts or not _EXIT_START_RE.match(self.src[stmts[-1][0] :]):
            return False
        head = self.src[a : stmts[-1][0]]
        return not _EXIT_RE.search(head) and not _PLUGIN_LOADER_CALL_RE.search(head)

    def record(self, a: int, b: int, guards: list[str]) -> None:
        for m in _PLUGIN_LOADER_CALL_RE.finditer(self.src, a, b):
            self.out[m.start()] = None
        if self.poisoned:
            return
        for pa, pb in _split_top(self.src, self.braces, a, b):
            pa, pb = _strip_span(self.src, pa, pb)
            m = _PLUGIN_LOADER_CALL_RE.match(self.src, pa, pb)
            if m and _match_close(self.src, self.braces, m.end(1), pb) == pb:
                self.out[m.start()] = list(guards)

    def _walk_if(
        self, i: int, b: int, head_end: int, guards: list[str]
    ) -> tuple[int, list[str]]:
        p = i + head_end - 1
        close = _match_close(self.src, self.braces, p, b)
        parts = _split_top(self.src, self.braces, p + 1, close - 1)
        for pa, pb in parts[:-1]:
            self.record(pa, pb, guards)
        ca, cb = _strip_span(self.src, *parts[-1])
        cond = self.aliases.get(self.src[ca:cb], self.src[ca:cb])
        body = _skip_ws(self.src, close, b)
        braced = self.src.startswith("{", body)
        end = (
            self.braces.pairs[body]
            if braced
            else _statement_end(self.src, self.braces, body, b)
        )
        inner = (body + 1, end) if braced else (body, end)
        nxt = end + 1
        exits = _EXIT_RE.search(self.src, inner[0], inner[1]) is not None
        always = self.always_exits(*inner)
        if _PLUGIN_LATCH in cond and not (_LATCH_RE.fullmatch(cond) and always):
            self.poisoned = True
        if exits and always:
            if _PLUGIN_LATCH not in cond:
                guards = [*guards, f"!({cond})"]
        elif exits and not _PLUGIN_LOADER_CALL_RE.search(self.src, inner[0], inner[1]):
            self.poisoned = True
        else:
            (self.walk if braced else self.record)(inner[0], inner[1], [*guards, cond])
            if exits:
                self.poisoned = True
        if self.src.startswith("else", _skip_ws(self.src, nxt, b)):
            raise ValueError("an else branch")
        return nxt, guards

    def _walk_decl(self, i: int, end: int, decl_end: int) -> None:
        for pa, pb in _split_top(self.src, self.braces, i + decl_end, end):
            m = _ALIAS_ASSIGN_RE.match(self.src[pa:pb])
            if m:
                self.aliases[m.group(1)] = self.src[pa + m.end() : pb].strip()
            for call in _PLUGIN_LOADER_CALL_RE.finditer(self.src, pa, pb):
                self.out[call.start()] = None

    def walk(self, a: int, b: int, guards: list[str]) -> None:
        i = a
        while True:
            while i < b and self.src[i] in " \t\r\n;":
                i += 1
            if i >= b:
                return
            head = _IF_OPEN_RE.match(self.src[i : i + _IF_LOOKAHEAD])
            if head:
                i, guards = self._walk_if(i, b, head.end(), guards)
                continue
            end = _statement_end(self.src, self.braces, i, b)
            decl = _DECL_START_RE.match(self.src[i:end])
            if decl:
                self._walk_decl(i, end, decl.end())
            else:
                self.record(i, end, guards)
                if _EXIT_START_RE.match(self.src[i:end]):
                    self.poisoned = True
            i = end + 1


def _loader_guards(
    src: str, braces: BraceMap, lo: int, hi: int
) -> dict[int, list[str] | None]:
    walker = _GuardWalker(src=src, braces=braces)
    walker.walk(lo, hi, [])
    return walker.out


def _combined_load(sites: list[list[str] | None]) -> dict[str, Any]:
    if [] in sites:
        return {"load": "unconditional", "load_guards": []}
    if None in sites or any(g != sites[0] for g in sites):
        return {"load": None, "load_guards": None}
    return {"load": "conditional", "load_guards": sites[0]}


def _builtin_plugin_loader(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], list[str]]:
    sites: dict[str, list[list[str] | None]] = {}
    callees: set[str] = set()
    for latch in re.finditer(re.escape(_PLUGIN_LATCH) + r"=!0", src):
        block = _function_block(src, braces, latch.start())
        if block is None:
            continue
        lo, hi = block[0] + 1, block[1]
        try:
            guards = _loader_guards(src, braces, lo, hi)
        except (ValueError, IndexError, KeyError):
            guards = {}
        for m in _PLUGIN_LOADER_CALL_RE.finditer(src, lo, hi):
            callees.add(m.group(1))
            sites.setdefault(_unescape(m.group(2)), []).append(guards.get(m.start()))
    return {name: _combined_load(gs) for name, gs in sites.items()}, sorted(callees)


def _resolve_gate_span(
    src: str, braces: BraceMap, pos: int
) -> tuple[int, int, bool] | None:
    try:
        text_lo, text_hi = pos, _expr_end(src, braces, pos)
    except (ValueError, IndexError):
        return None
    ident = re.fullmatch(_IDENT, src[text_lo:text_hi].strip())
    if not ident:
        return text_lo, text_hi, False
    v = _local_binding(src, braces, ident.group(0), pos, deferred=True)
    fn = _function_body(src, braces, ident.group(0), pos) if v is None else None
    if fn is not None and fn[0] in braces.pairs:
        return fn[0], braces.pairs[fn[0]] + 1, True
    if v is None:
        return None
    try:
        return v, _expr_end(src, braces, v), False
    except (ValueError, IndexError):
        return None


def _gate_flags(src: str, braces: BraceMap, pos: int) -> list[dict[str, Any]] | None:
    """Extract `tengu_*` feature flags tested by an `isAvailable` gate."""
    resolved = _resolve_gate_span(src, braces, pos)
    if resolved is None:
        return None
    text_lo, text_hi, from_fn = resolved
    flags: list[dict[str, Any]] = []
    for m in _IDENT_CALL_RE.finditer(src, text_lo, text_hi):
        try:
            args = _split_top(
                src,
                braces,
                m.end(),
                _match_close(src, braces, m.end() - 1, text_hi) - 1,
            )
        except (ValueError, IndexError):
            return None
        if len(args) != 2:
            continue
        first = src[args[0][0] : args[0][1]].strip()
        lit = _TENGU_RE.fullmatch(first)
        flag = lit.group(1) if lit else None
        called = _IDENT_OPT_CALL_RE.fullmatch(first)
        if flag is None and called:
            value = _string_of(src, braces, called.group(1), m.start())
            flag = value if value and value.startswith("tengu_") else None
        if flag:
            flags.append(
                {
                    "flag": flag,
                    "default": _bool_of(
                        src, braces, src[args[1][0] : args[1][1]], m.start()
                    ),
                }
            )
    return None if from_fn and not flags else flags


def _called_functions(
    src: str, braces: BraceMap, block: tuple[int, int], span: tuple[int, int]
) -> set[tuple[int, int]]:
    """Return bodies of functions declared in `span` that `block` calls."""
    lo, hi = span
    called = set(
        re.findall(r"(?<![\w$.])(" + _IDENT + r")\(", src[block[0] : block[1]])
    )
    out: set[tuple[int, int]] = set()
    for head in _FUNC_HEAD_RE.finditer(src, lo, hi):
        close = braces.pairs.get(head.end() - 1)
        if head.group(1) in called and close is not None:
            out.add((head.end() - 1, close))
    return out
