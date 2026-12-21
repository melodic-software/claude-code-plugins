"""Locate the Claude Code executable and extract its embedded JS bundle."""

from __future__ import annotations

import os
import re
import shutil
import struct
import time
from pathlib import Path
from typing import Any

from inventory_lib.constants import (
    BUNDLE_MARKERS,
    MIN_RUN_BYTES,
    MODULE_RUN_RE,
    REGISTRATION_TOKEN_RE,
    RUN_RE,
)

NATIVE_BINARY_MIN_BYTES = 20_000_000
MIN_BUNDLE_BYTES = 1_000_000
MIN_CLI_VERSION_OCCURRENCES = 20
_GRAPH_TRAILER = b"\n---- Bun! ----\n"
_BUN_AOT_MAGIC = b"BUNAOT01"
_GRAPH_OFFSETS_BYTES = 32
_GRAPH_RECORD_BYTES = 52
_LAUNCHER_RUNTIME_RE = re.compile(r"(node|nodejs|bun)(\.exe)?$")
_CLI_VERSION_RE = re.compile(r'"(\d+\.\d+\.\d+)"')
_PRINTABLE_BYTES = frozenset(b"\t\n\r" + bytes(range(0x20, 0x7F)))


def candidate_binaries() -> list[Path]:
    """Return deduplicated candidate paths for the Claude Code executable."""
    out: list[Path] = []

    pid = os.environ.get("CLAUDE_PID", "")
    if pid.isdigit():
        try:
            exe = Path(
                os.readlink(f"/proc/{pid}/exe")  # noqa: PTH115  # test_inventory mocks os.readlink with str arg
            )
        except OSError:
            exe = None
        if exe and not _LAUNCHER_RUNTIME_RE.match(exe.name):
            out.append(exe)

    resolved = shutil.which("claude")
    if resolved:
        out.append(Path(resolved))

    home = Path.home()
    names = ("claude.exe", "claude") if os.name == "nt" else ("claude",)
    roots = (
        home / ".local" / "bin",
        home / ".claude" / "local",
        Path("/usr/local/bin"),
        Path("/opt/homebrew/bin"),
    )
    for root in roots:
        out.extend(root / name for name in names)

    seen: set[str] = set()
    uniq: list[Path] = []
    for path in out:
        try:
            key = str(path.resolve())
        except OSError:
            key = str(path)
        if key not in seen:
            seen.add(key)
            uniq.append(path)
    return uniq


def _safe_file_size(path: Path) -> int | None:
    try:
        return path.stat().st_size if path.is_file() else None
    except OSError:
        return None


def _safe_is_file(path: Path) -> bool:
    try:
        return path.is_file()
    except OSError:
        return False


def pick_binary(explicit: str | None) -> tuple[Path | None, str]:
    """Return the executable to read, plus a note on how it was chosen.

    A native build is a large single file. An npm install resolves to a small
    launcher script instead; that is reported rather than parsed, because the
    JS bundle it loads lives elsewhere and carries no embedded section.
    """
    if explicit:
        path = Path(explicit)
        if not path.is_file():
            return None, f"--binary {explicit} is not a file"
        return path, "explicit --binary"

    candidates = candidate_binaries()
    for path in candidates:
        size = _safe_file_size(path)
        if size is not None and size > NATIVE_BINARY_MIN_BYTES:
            return path, "auto-detected native build"
    for path in candidates:
        if _safe_is_file(path):
            return (
                path,
                "auto-detected (small file - likely an npm launcher, not a native build)",
            )
    return None, "no claude executable found on PATH or in the usual install roots"


def read_bundle(
    binary: Path,
    module_spans: list[tuple[int, int]] | None = None,
    module_paths: dict[int, str] | None = None,
) -> tuple[str | None, dict[str, Any]]:
    """Pull the embedded JS bundle out of the executable."""
    meta: dict[str, Any] = {"path": str(binary), "size": binary.stat().st_size}
    try:
        data = binary.read_bytes()
    except OSError as exc:
        meta["error"] = f"cannot read binary: {exc}"
        return None, meta

    meta["container"] = detect_container(data)
    return _select_region(data, meta, module_spans, module_paths)


def _graph_modules(data: bytes) -> tuple[range, dict[int, str]]:
    """Return Bun's standalone module graph byte range and file-offset paths."""
    empty: tuple[range, dict[int, str]] = (range(0), {})
    end = data.rfind(_GRAPH_TRAILER)
    if end < _GRAPH_OFFSETS_BYTES:
        return empty
    byte_count, table, size = struct.unpack_from(
        "<QII", data, end - _GRAPH_OFFSETS_BYTES
    )
    base = end - _GRAPH_OFFSETS_BYTES - byte_count
    if base < 0 or size % _GRAPH_RECORD_BYTES or base + table + size > end:
        return empty
    out: dict[int, str] = {}
    for rec in range(base + table, base + table + size, _GRAPH_RECORD_BYTES):
        name_at, name_len, body_at, _ = struct.unpack_from("<4I", data, rec)
        name = data[base + name_at : base + name_at + name_len]
        if not name.startswith(b"/"):
            return empty
        out[base + body_at] = name.decode("utf-8", "replace")
    return range(base, end), out


def _graph_sources(data: bytes) -> dict[int, str]:
    return _graph_modules(data)[1]


def _first_bundle_marker(data: bytes) -> tuple[int, str]:
    first = -1
    marker_used = ""
    for marker in BUNDLE_MARKERS:
        pos = data.find(marker)
        if pos >= 0 and (first < 0 or pos < first):
            first, marker_used = pos, marker.decode("ascii")
    return first, marker_used


def _record_module_metadata(
    data: bytes,
    matches: list[tuple[int, bytes]],
    module_spans: list[tuple[int, int]] | None,
    module_paths: dict[int, str] | None,
) -> int:
    graph, sources = _graph_modules(data)
    outside = 0
    at = 0
    for start, run in matches:
        if module_paths is not None and start in sources:
            module_paths[at] = sources[start]
        if module_spans is not None and run.startswith(BUNDLE_MARKERS[-1]):
            if sources and start not in graph:
                outside += 1
            else:
                module_spans.append((at, at + len(run)))
        at += len(run) + 1
    return outside


def _is_bun_aot(data: bytes) -> bool:
    graph, sources = _graph_modules(data)
    if not graph or not sources:
        return False
    if data.find(_BUN_AOT_MAGIC, graph.start, graph.stop) < 0:
        return False
    return data.find(BUNDLE_MARKERS[-1], graph.start, graph.stop) < 0


def _select_region(
    data: bytes,
    meta: dict[str, Any],
    module_spans: list[tuple[int, int]] | None = None,
    module_paths: dict[int, str] | None = None,
) -> tuple[str | None, dict[str, Any]]:
    """Apply the region rule to raw bytes; fallback to legacy longest-run."""
    started = time.perf_counter()
    if _is_bun_aot(data):
        meta["format"] = "bun-aot"
        meta["error"] = (
            "binary uses Bun AOT format (BUNAOT01) with no embedded JS source bundle"
        )
        meta["elapsed_seconds"] = round(time.perf_counter() - started, 3)
        return None, meta
    first, marker_used = _first_bundle_marker(data)
    if first < 0:
        src, meta = _select_longest_run(data, meta)
        if src is not None and module_spans is not None:
            module_spans.append((0, len(src)))
        return src, meta

    matches = [(m.start(), m.group(0)) for m in RUN_RE.finditer(data, first)]
    small = [
        (m.start(), m.group(0))
        for m in MODULE_RUN_RE.finditer(data, first)
        if len(m.group(0)) < MIN_RUN_BYTES
    ]
    if small:
        matches = sorted(matches + small)
    runs = [run for _, run in matches]
    joined = b"\n".join(runs)
    if module_spans is not None or module_paths is not None:
        outside = _record_module_metadata(data, matches, module_spans, module_paths)
        if outside:
            meta["marker_runs_outside_graph"] = outside
    meta["anchor"] = marker_used
    meta["bundle_offset"] = first
    meta["region_rule"] = (
        f"first bundle marker to end of file; printable runs of at least "
        f"{MIN_RUN_BYTES} bytes, and shorter runs opening with a module header, "
        "joined with newlines"
    )
    meta["runs"] = len(runs)
    meta["module_runs_below_floor"] = len(small)
    meta["joined_bytes"] = len(joined)
    in_region = sum(1 for _ in REGISTRATION_TOKEN_RE.finditer(data, first))
    in_joined = sum(1 for _ in REGISTRATION_TOKEN_RE.finditer(joined))
    meta["runs_below_floor"] = max(0, in_region - in_joined)
    meta["elapsed_seconds"] = round(time.perf_counter() - started, 3)
    if len(joined) < MIN_BUNDLE_BYTES:
        meta["error"] = (
            f"joined printable region is only {len(joined)} bytes - "
            "this build does not embed the CLI bundle where expected"
        )
        return None, meta
    return joined.decode("latin1"), meta


def _printable_run_bounds(data: bytes, pos: int) -> tuple[int, int]:
    total = len(data)
    end = pos
    while end < total and data[end] in _PRINTABLE_BYTES:
        end += 1
    begin = pos
    while begin > 0 and data[begin - 1] in _PRINTABLE_BYTES:
        begin -= 1
    return begin, end


def _select_longest_run(
    data: bytes, meta: dict[str, Any]
) -> tuple[str | None, dict[str, Any]]:
    meta["region_rule"] = (
        "no bundle marker found; largest printable run around an anchor"
    )
    anchors: list[bytes] = [b"registerBundledSkill", *BUNDLE_MARKERS]

    best: tuple[int, int] | None = None
    best_anchor = ""
    for anchor in anchors:
        pos = data.find(anchor)
        while pos >= 0:
            begin, end = _printable_run_bounds(data, pos)
            if best is None or (end - begin) > (best[1] - best[0]):
                best = (begin, end)
                best_anchor = anchor.decode("ascii", "replace")
            pos = data.find(anchor, end if end > pos else pos + 1)
        if best is not None and (best[1] - best[0]) > MIN_BUNDLE_BYTES:
            break

    if best is None:
        meta["error"] = "no embedded JS bundle found - unsupported build layout"
        return None, meta

    begin, end = best
    if end - begin < MIN_BUNDLE_BYTES:
        meta["error"] = (
            f"largest candidate bundle is only {end - begin} bytes - "
            "this build does not embed the CLI bundle where expected"
        )
        return None, meta

    meta["anchor"] = best_anchor
    meta["bundle_offset"] = begin
    meta["bundle_bytes"] = end - begin
    return data[begin:end].decode("latin1"), meta


def detect_container(data: bytes) -> str:
    """Identify the executable binary container format from magic bytes."""
    if data[:2] == b"MZ":
        return "PE"
    if data[:4] == b"\x7fELF":
        return "ELF"
    if data[:4] in (b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
        return "Mach-O"
    return "unknown"


def detect_cli_version(src: str) -> str | None:
    """Best-effort CLI version from the bundle's most frequent version literal."""
    counts: dict[str, int] = {}
    for version in _CLI_VERSION_RE.findall(src):
        counts[version] = counts.get(version, 0) + 1
    best = max(counts, key=counts.__getitem__, default=None)
    return best if best and counts[best] >= MIN_CLI_VERSION_OCCURRENCES else None
