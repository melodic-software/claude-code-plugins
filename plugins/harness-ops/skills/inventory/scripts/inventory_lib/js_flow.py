"""Cross-module parser-backed array flow, prototype sink, and namespace checks."""

from __future__ import annotations

import json
from typing import Any

import parser_reader

from inventory_lib.brace_map import _chunk_span, _chunk_starts
from inventory_lib.runtime import active_parser

FLOW_HOPS = 256
_MAX_MODULE_FOLLOW_DEPTH = 8


def _require_parser() -> parser_reader.ParserReader:
    reader = active_parser()
    if reader is None:
        raise RuntimeError("parser reader is not active")
    return reader


def _module_spans(src: str) -> list[tuple[int, int]]:
    reader = _require_parser()
    return reader.module_spans(src) or [
        (lo, _chunk_span(src, lo)[1]) for lo in _chunk_starts(src)
    ]


def _exporter_of(
    src: str, name: str, source: str | None, depth: int = 0
) -> tuple[int, str] | None:
    """Resolve the exporting module start and local binding for an import."""
    reader = _require_parser()
    lo = reader.module_start(src, source) if source else None
    if lo is None or depth > _MAX_MODULE_FOLLOW_DEPTH:
        return None
    found = reader.export_binding(src, *_chunk_span(src, lo), name)
    if found is None:
        return None
    local, via = found
    if local is None:
        return None
    if via is not None:
        return _exporter_of(src, local, via, depth + 1)
    return lo, local


def _imports_of(src: str, name: str) -> list[tuple[tuple[int, int], str]] | None:
    reader = _require_parser()
    out: list[tuple[tuple[int, int], str]] = []
    for lo, hi in _module_spans(src):
        found = reader.imports(src, lo, hi)
        if found is None:
            return None
        out.extend(
            (_chunk_span(src, lo), path) for imported, path in found if imported == name
        )
    return out


def _named_loaders(src: str) -> tuple[str, ...]:
    """Return exported `require` alias names whose modules are never loaded whole."""
    reader = _require_parser()
    names: set[str] = set()
    files: set[str] = set()
    for lo, hi in _module_spans(src):
        exported = reader.aliases(src, lo, hi)
        if not exported:
            continue
        path = reader.module_path(src, lo)
        if path is None:
            return ()
        names.update(exported)
        files.add(path.rsplit("/", 1)[-1])
    loaders = tuple(sorted(names))
    if not loaders:
        return ()
    for lo, hi in _module_spans(src):
        imported = reader.imports(src, lo, hi)
        if imported is None:
            return ()
        files.update(p.rsplit("/", 1)[-1] for n, p in imported if n in names)
    for lo, hi in _module_spans(src):
        loaded = reader.loads(src, lo, hi, loaders)
        if loaded is None or files.intersection(loaded):
            return ()
    return loaders


def _check_non_thenable_files(
    reader: parser_reader.ParserReader, src: str, files: set[str]
) -> bool:
    for file in files:
        starts = reader.modules_named(src, file)
        if not starts:
            return False
        for start in starts:
            exported = reader.exports(src, *_chunk_span(src, start))
            if exported is None or "then" in exported:
                return False
    return True


def _namespace_holds(src: str, lo: int, name: str, paths: list[str]) -> set[str] | None:
    """Return trusted names when no whole load of module `lo` reaches export `name`."""
    reader = _require_parser()
    path = reader.module_path(src, lo)
    files = {p.rsplit("/", 1)[-1] for p in ([path] if path else []) + paths}
    if not files:
        return None
    loaders = _named_loaders(src)
    trusted: set[str] = set()
    thenable = False
    for span in _module_spans(src):
        loaded = reader.loads(src, *span, loaders)
        if loaded is not None and "*" in loaded:
            return None
        targets = files if loaded is None else files.intersection(loaded)
        for file in sorted(targets):
            found = reader.namespace(src, *span, file, name, loaders)
            if not found["safe"]:
                return None
            trusted.update(found["trusted"])
            thenable = thenable or found["thenable"]
    if thenable and not _check_non_thenable_files(reader, src, files):
        return None
    return trusted


def _any_module_loads_whole(
    reader: parser_reader.ParserReader,
    src: str,
    file: str,
    loaders: tuple[str, ...],
) -> bool:
    for span in _module_spans(src):
        loaded = reader.loads(src, *span, loaders)
        if loaded is None or "*" in loaded or file in loaded:
            return True
    return False


def _matching_import_sources(
    reader: parser_reader.ParserReader,
    src: str,
    imported: list[tuple[str, str]],
    target: tuple[int, str],
    name: str,
) -> list[str]:
    target_lo, target_file = target
    matches: list[str] = []
    for source in dict.fromkeys(p for n, p in imported if n == name):
        start = reader.module_start(src, source)
        same_target = start == target_lo or (
            start is None and source.rsplit("/", 1)[-1] == target_file
        )
        if same_target:
            matches.append(source)
    return matches


def _passes_fresh(
    src: str,
    lo: int,
    needs: list[tuple[str, int]],
    loaders: tuple[str, ...],
    depth: int = 0,
) -> set[str] | None:
    """Return trusted names when every importer passes fresh objects for `needs`."""
    reader = _require_parser()
    path = reader.module_path(src, lo)
    if path is None or depth > _MAX_MODULE_FOLLOW_DEPTH:
        return None
    file = path.rsplit("/", 1)[-1]
    if _any_module_loads_whole(reader, src, file, loaders):
        return None
    trusted: set[str] = set()
    for span in _module_spans(src):
        imported = reader.imports(src, *span)
        if imported is None:
            return None
        for name, index in needs:
            sources = _matching_import_sources(reader, src, imported, (lo, file), name)
            for source in sources:
                taken = reader.fresh_args(src, *span, name, source, index)
                if taken is None:
                    return None
                trusted.update(taken["trusted"])
                if taken["needs"]:
                    more = _passes_fresh(
                        src, span[0], taken["needs"], loaders, depth + 1
                    )
                    if more is None:
                        return None
                    trusted |= more
    return trusted


def _sink_hit(src: str, names: list[str]) -> tuple[str, str | None, int] | None:
    """Return the first prototype-mutating sink for `names`, or None when safe."""
    reader = _require_parser()
    loaders = _named_loaders(src)
    trusted = set(names)
    while True:
        relied: set[str] = set()
        for lo, hi in _module_spans(src):
            found = reader.sinks(src, lo, hi, sorted(trusted), loaders)
            if found["hits"]:
                return found["hits"][0]
            for kind, name, at, needs in found["pending"]:
                taken = _passes_fresh(src, lo, needs, loaders)
                if taken is None:
                    return kind, name, at
                relied |= taken
            relied.update(found["trusted"])
        if relied <= trusted:
            return None
        trusted |= relied


def _follow_exit_hop(
    reader: parser_reader.ParserReader,
    src: str,
    span: tuple[int, int],
    hop: list[Any],
    trusted: set[str],
) -> list[tuple[tuple[int, int], dict[str, Any]]] | None:
    if hop[0] == "param":
        home = _exporter_of(src, hop[1], hop[3] if len(hop) > 3 else None)
        if home is None:
            return None
        return [(_chunk_span(src, home[0]), {"param": hop[2], "name": home[1]})]
    name = hop[1]
    if name == "default" or reader.keys_used(src, name, _module_spans(src)):
        return None
    importers = _imports_of(src, name)
    if importers is None:
        return None
    held = _namespace_holds(src, span[0], name, [p for _, p in importers])
    if held is None:
        return None
    trusted.update(held)
    return [
        (site, {"import": name, "calls": hop[0] == "export-call"})
        for site in dict.fromkeys(s for s, _ in importers)
    ]


def _flow_holds(src: str, ident: str, pos: int) -> bool:
    """Return True when the array declared as `ident` at `pos` cannot be mutated."""
    reader = _require_parser()
    pending: list[tuple[tuple[int, int], dict[str, Any]]] = [
        (_chunk_span(src, pos), {"var": True, "offset": pos, "name": ident})
    ]
    done: set[tuple[tuple[int, int], str]] = set()
    trusted: set[str] = set()
    while pending:
        span, start = pending.pop()
        key = (span, json.dumps(start, sort_keys=True))
        if key in done:
            continue
        done.add(key)
        if len(done) > FLOW_HOPS:
            return False
        found = reader.flow(src, *span, start)
        if not found["safe"]:
            return False
        trusted.update(found["trusted"])
        for hop in found["exits"]:
            next_items = _follow_exit_hop(reader, src, span, hop, trusted)
            if next_items is None:
                return False
            pending.extend(next_items)
    return not trusted or not _sink_hit(src, sorted(trusted))
