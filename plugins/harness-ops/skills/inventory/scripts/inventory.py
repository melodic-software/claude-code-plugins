#!/usr/bin/env python3
"""Enumerate the Claude Code ecosystem on this machine.

Emits one JSON document describing what this machine can actually invoke:
built-in CLI commands, bundled skills, and every installed plugin component.

Two independent evidence sources, never conflated in the output:

  binary  - the shipped Claude Code executable. The only complete source for
            built-in commands and bundled skills, because the official docs do
            not publish either list (docs/en/slash-commands now serves the
            skills page). Read-only; the file is never modified.
  disk    - settings, marketplaces, and plugin trees under the config dir.

Requires Python 3.11+ and, only for `--reader=parser` or `--reader=compare`,
node and npm, which install the pinned JavaScript parser on first use
(parser_reader.py); the default `--reader=regex` needs nothing else. No
strings(1), no jq, no shell. Every path is built with pathlib so Windows, macOS, and Linux
behave alike.
"""

from __future__ import annotations

import argparse
import bisect
import contextlib
import functools
import hashlib
import itertools
import json
import math
import os
import platform
import re
import shutil
import struct
import subprocess
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path
from types import MappingProxyType
from typing import Any, Iterator, Literal, Mapping

_LIB_DIR = Path(__file__).resolve().parents[3] / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import transcript_sources  # noqa: E402  (path set above; plugin-bundled module)
from registrations import registrations_of  # noqa: E402  (path set above; plugin-bundled module)

if str(Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
import parser_reader  # noqa: E402  (sibling module)
from compare_reports import compare as compare_reports  # noqa: E402  (sibling module)
from docs_crosscheck import build_crosscheck  # noqa: E402  (sibling module)

MIN_PYTHON = (3, 11)

VALIDATED_AGAINST = "2.1.333"

CANARY_COMMANDS = ("help", "clear", "config", "resume", "status")

KNOWN_REGISTRAR_EXPORTS = frozenset(
    {
        "registerApprovalsPolicySkill",
        "registerBundledSkill",
        "registerBundledSkillSessionReset",
        "registerClaudeApiSkill",
        "registerClaudeCodeSkill",
        "registerContinueInProjectsSkill",
        "registerCoworkSetupSkill",
        "registerLoopSkill",
        "registerMotionSkill",
        "registerRunSkill",
        "registerRunSkillGeneratorSkill",
        "registerScheduleRemoteAgentsSkill",
        "registerShipLocalSkill",
        "registerAgentProxyEnvFn",
        "registerDesignCanvasSkill",
        "registerSlidesSkill",
        "registerWhiteboardSkill",
        "registerWorkflowAuthoringSkill",
        "registerWorktreeHookCommand",
    }
)

MIN_COMMAND_YIELD = 0.40

PLUGIN_BACKED_CANARY = ("security-review",)

BUNDLE_MARKERS = (b"// @bun @bytecode @bun-cjs", b"// @bun @bun-cjs", b"// @bun")

MIN_RUN_BYTES = 256
RUN_RE = re.compile(rb"[\t\n\r\x20-\x7e]{%d,}" % MIN_RUN_BYTES)
MODULE_RUN_RE = re.compile(rb"(?<![\t\n\r\x20-\x7e])// @bun[\t\n\r\x20-\x7e]*")
REGISTRATION_TOKEN_RE = re.compile(rb"\(\{name:(?=[\"`A-Za-z_$])")

SHORT_IDENT_LOCALITY_BYTES = 65_536

LANES = ("builtin_commands", "bundled_skills", "plugin_backed")
WORKFLOW_LANE = "bundled_workflows"

WORKFLOW_CANARY = ("deep-research",)

AGENT_LANE = "builtin_agents"
TOOL_LANE = "builtin_tools"

AGENT_CANARY = ("general-purpose", "Explore", "Plan", "statusline-setup")
TOOL_CANARY = ("Bash", "Read", "Edit", "Write", "WebFetch")

PLUGIN_LANE = "builtin_plugins"
PLUGIN_CANARY = ("cc-plugin-sec-default", "cc-plugin-agents-md")

AGENT_NAME_RE = r"[A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)*"
TOOL_NAME_RE = (
    r"[A-Z][A-Za-z0-9]*|[a-z][a-z0-9]*(?:_[a-z0-9]+)+|[a-z]+__mcp__[A-Za-z0-9_-]+"
)

SHORT_VALUE_LOCALITY_BYTES = 4_096

PLUGIN_COMPONENTS: dict[str, dict[str, str]] = {
    "skills": {"dir": "skills", "manifest": "skills", "kind": "dir-of-dirs"},
    "commands": {"dir": "commands", "manifest": "commands", "kind": "dir-of-files"},
    "agents": {"dir": "agents", "manifest": "agents", "kind": "dir-of-files"},
    "workflows": {"dir": "workflows", "manifest": "workflows", "kind": "dir-of-files"},
    "output-styles": {
        "dir": "output-styles",
        "manifest": "outputStyles",
        "kind": "dir-of-files",
    },
    "themes": {
        "dir": "themes",
        "manifest": "experimental.themes",
        "kind": "dir-of-files",
    },
    "monitors": {
        "dir": "monitors",
        "manifest": "experimental.monitors",
        "kind": "dir-of-files",
    },
    "hooks": {"dir": "hooks", "manifest": "hooks", "kind": "dir-of-files"},
    "bin": {"dir": "bin", "manifest": "", "kind": "dir-of-files"},
    "mcp-servers": {
        "dir": "",
        "manifest": "mcpServers",
        "kind": "file",
        "file": ".mcp.json",
    },
    "lsp-servers": {
        "dir": "",
        "manifest": "lspServers",
        "kind": "file",
        "file": ".lsp.json",
    },
    "settings": {"dir": "", "manifest": "", "kind": "file", "file": "settings.json"},
}


def candidate_binaries() -> list[Path]:
    out: list[Path] = []

    pid = os.environ.get("CLAUDE_PID", "")
    if pid.isdigit():
        try:
            exe = Path(os.readlink(f"/proc/{pid}/exe"))
        except OSError:
            exe = None
        if exe and not re.match(r"(node|nodejs|bun)(\.exe)?$", exe.name):
            out.append(exe)

    resolved = shutil.which("claude")
    if resolved:
        out.append(Path(resolved))

    home = Path.home()
    names = ("claude.exe", "claude") if os.name == "nt" else ("claude",)
    roots = [
        home / ".local" / "bin",
        home / ".claude" / "local",
        Path("/usr/local/bin"),
        Path("/opt/homebrew/bin"),
    ]
    for root in roots:
        for name in names:
            out.append(root / name)

    seen: set[str] = set()
    uniq: list[Path] = []
    for p in out:
        try:
            key = str(p.resolve())
        except OSError:
            key = str(p)
        if key not in seen:
            seen.add(key)
            uniq.append(p)
    return uniq


def pick_binary(explicit: str | None) -> tuple[Path | None, str]:
    """Return the executable to read, plus a note on how it was chosen.

    A native build is a large single file. An npm install resolves to a small
    launcher script instead; that is reported rather than parsed, because the
    JS bundle it loads lives elsewhere and carries no embedded section.
    """
    if explicit:
        p = Path(explicit)
        if not p.is_file():
            return None, f"--binary {explicit} is not a file"
        return p, "explicit --binary"

    candidates = candidate_binaries()
    for p in candidates:
        try:
            if not p.is_file():
                continue
            size = p.stat().st_size
        except OSError:
            continue
        if size > 20_000_000:
            return p, "auto-detected native build"
    for p in candidates:
        try:
            if p.is_file():
                return (
                    p,
                    "auto-detected (small file - likely an npm launcher, not a native build)",
                )
        except OSError:
            continue
    return None, "no claude executable found on PATH or in the usual install roots"


def read_bundle(
    binary: Path,
    module_spans: list[tuple[int, int]] | None = None,
    module_paths: dict[int, str] | None = None,
) -> tuple[str | None, dict[str, Any]]:
    """Pull the embedded JS bundle out of the executable.

    `module_spans`, when given, receives the `[start, end)` in the returned
    source of each printable run that opens with a bundle marker: the units
    the parser reader parses, since the runs joined after a module are
    bytecode string tables, not JavaScript. When Bun's module graph decodes,
    a marker run outside its byte range is no module: Bun's own `// @bun`
    bootstrap stub sits among the runtime's string literals, which join onto
    it unseparated, so it does not parse. `meta["marker_runs_outside_graph"]`
    counts the runs left out. `module_paths`, when given,
    receives each module's `/$bunfs/root/...` path by the start of its
    source in the returned text (`_graph_modules`).

    Deliberately format-agnostic. Parsing the PE section table (or Mach-O load
    commands, or ELF section headers) would work but ties the script to each
    container format and to the section name the packer happens to use. The
    bundle announces itself with a marker comment, so the marker is located and
    the surrounding printable run is taken. That behaves the same whether the
    host is Windows, macOS, or Linux.
    """
    meta: dict[str, Any] = {"path": str(binary), "size": binary.stat().st_size}
    try:
        data = binary.read_bytes()
    except OSError as exc:
        meta["error"] = f"cannot read binary: {exc}"
        return None, meta

    meta["container"] = detect_container(data)
    return _select_region(data, meta, module_spans, module_paths)


_GRAPH_TRAILER = b"\n---- Bun! ----\n"
_GRAPH_RECORD_BYTES = 52


def _graph_modules(data: bytes) -> tuple[range, dict[int, str]]:
    """The Bun standalone module graph's byte range in `data`, and each
    module's path by the file offset of its source: the graph ends with a
    trailer, after a fixed offsets block whose first fields are the graph's
    byte count and the module table's (offset, length); each 52-byte table
    record opens with the module's name and contents as (offset, length)
    into the graph. An empty range and no modules for a build without one,
    or a table that does not decode."""
    none: tuple[range, dict[int, str]] = (range(0), {})
    end = data.rfind(_GRAPH_TRAILER)
    if end < 32:
        return none
    byte_count, table, size = struct.unpack_from("<QII", data, end - 32)
    base = end - 32 - byte_count
    if base < 0 or size % _GRAPH_RECORD_BYTES or base + table + size > end:
        return none
    out: dict[int, str] = {}
    for rec in range(base + table, base + table + size, _GRAPH_RECORD_BYTES):
        name_at, name_len, body_at, _ = struct.unpack_from("<4I", data, rec)
        name = data[base + name_at : base + name_at + name_len]
        if not name.startswith(b"/"):
            return none
        out[base + body_at] = name.decode("utf-8", "replace")
    return range(base, end), out


def _graph_sources(data: bytes) -> dict[int, str]:
    return _graph_modules(data)[1]


def _select_region(
    data: bytes,
    meta: dict[str, Any],
    module_spans: list[tuple[int, int]] | None = None,
    module_paths: dict[int, str] | None = None,
) -> tuple[str | None, dict[str, Any]]:
    """Apply the region rule to raw bytes; the legacy longest-run path is the fallback.

    Region rule: from the first bundle marker to end of file, every printable
    run of at least `MIN_RUN_BYTES`, and every shorter run that opens with a
    module header (`MODULE_RUN_RE`), joined with newlines. A build with no
    marker at all falls back to the largest printable run around a known
    anchor, which is what every build before the bytecode layout needed.
    """
    started = time.perf_counter()
    first = -1
    marker_used = ""
    for marker in BUNDLE_MARKERS:
        pos = data.find(marker)
        if pos >= 0 and (first < 0 or pos < first):
            first, marker_used = pos, marker.decode("ascii")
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
    if len(joined) < 1_000_000:
        meta["error"] = (
            f"joined printable region is only {len(joined)} bytes - "
            "this build does not embed the CLI bundle where expected"
        )
        return None, meta
    return joined.decode("latin1"), meta


def _select_longest_run(
    data: bytes, meta: dict[str, Any]
) -> tuple[str | None, dict[str, Any]]:
    meta["region_rule"] = (
        "no bundle marker found; largest printable run around an anchor"
    )
    printable = frozenset(b"\t\n\r" + bytes(range(0x20, 0x7F)))

    def run_bounds(pos: int) -> tuple[int, int]:
        n = len(data)
        end = pos
        while end < n and data[end] in printable:
            end += 1
        begin = pos
        while begin > 0 and data[begin - 1] in printable:
            begin -= 1
        return begin, end

    anchors: list[bytes] = [b"registerBundledSkill", *BUNDLE_MARKERS]

    best: tuple[int, int] | None = None
    best_anchor = ""
    for anchor in anchors:
        pos = data.find(anchor)
        while pos >= 0:
            begin, end = run_bounds(pos)
            if best is None or (end - begin) > (best[1] - best[0]):
                best = (begin, end)
                best_anchor = anchor.decode("ascii", "replace")
            pos = data.find(anchor, end if end > pos else pos + 1)
        if best is not None and (best[1] - best[0]) > 1_000_000:
            break

    if best is None:
        meta["error"] = "no embedded JS bundle found - unsupported build layout"
        return None, meta

    begin, end = best
    if end - begin < 1_000_000:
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
    if data[:2] == b"MZ":
        return "PE"
    if data[:4] == b"\x7fELF":
        return "ELF"
    if data[:4] in (b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xca\xfe\xba\xbe"):
        return "Mach-O"
    return "unknown"


_ID_CHARS = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$")
_REGEX_PRECEDERS = set("(,=:[!&|?{};+-*%^~<>") | {"\n"}
_REGEX_KEYWORDS = {
    "return",
    "typeof",
    "instanceof",
    "in",
    "of",
    "new",
    "delete",
    "void",
    "case",
    "do",
    "else",
    "yield",
    "await",
}


@dataclass
class BraceMap:
    """Positions of every matched {...} pair in the source."""

    pairs: dict[int, int] = field(default_factory=dict)
    opens: list[int] = field(default_factory=list)

    def enclosing(self, pos: int) -> tuple[int, int] | None:
        k = bisect.bisect_right(self.opens, pos) - 1
        while k >= 0:
            o = self.opens[k]
            if self.pairs[o] > pos:
                return o, self.pairs[o]
            k -= 1
        return None


def build_brace_map(s: str) -> BraceMap:
    """Match braces while skipping strings, templates, regex literals, comments.

    Minified JS packs object literals against each other, so a fixed-width
    window around a match routinely spans two neighboring objects and mixes
    their fields. Tracking real brace depth is what keeps each command's fields
    attributed to that command.

    Each module (`_chunk_starts`) is tokenized on its own, from a clean
    state: the region joins modules with bytecode string tables, whose text
    can leave a brace or a quote open, and a module boundary is where that
    text ends.
    """
    pairs: dict[int, int] = {}
    starts = _chunk_starts(s)
    for k, lo in enumerate(starts):
        hi = starts[k + 1] if k + 1 < len(starts) else len(s)
        _brace_pairs(s, lo, hi, pairs)
    return BraceMap(pairs=pairs, opens=sorted(pairs))


def _brace_pairs(s: str, lo: int, n: int, pairs: dict[int, int]) -> None:
    stack: list[int] = []
    templates: list[int] = []
    i = lo
    prev_sig = "\n"
    prev_word = ""

    while i < n:
        c = s[i]
        if c in " \t\r\n":
            i += 1
            continue
        if c == "/" and i + 1 < n and s[i + 1] == "/":
            j = s.find("\n", i, n)
            i = n if j < 0 else j + 1
            continue
        if c == "/" and i + 1 < n and s[i + 1] == "*":
            j = s.find("*/", i + 2, n)
            i = n if j < 0 else j + 2
            continue
        if c in "\"'":
            q = c
            i += 1
            while i < n:
                if s[i] == "\\":
                    i += 2
                    continue
                if s[i] == q:
                    i += 1
                    break
                i += 1
            prev_sig, prev_word = q, ""
            continue
        resumes_template = c == "}" and templates and templates[-1] == len(stack)
        if c == "`" or resumes_template:
            if resumes_template:
                templates.pop()
            i, opened = _scan_template_text(s, i + 1, n)
            if opened:
                templates.append(len(stack))
                prev_sig, prev_word = "{", ""
            else:
                prev_sig, prev_word = "`", ""
            continue
        if c == "/":
            if prev_word in _REGEX_KEYWORDS or prev_sig in _REGEX_PRECEDERS:
                i = _skip_regex(s, i, n)
            else:
                i += 1
            prev_sig, prev_word = "/", ""
            continue
        if s.startswith("...", i):
            prev_sig, prev_word = "(", ""
            i += 3
            continue
        if c in _ID_CHARS:
            j = i
            while j < n and s[j] in _ID_CHARS:
                j += 1
            word = s[i:j]
            of_ident = word == "of" and not (
                prev_sig in ("]", "}")
                or (prev_word and prev_word not in _REGEX_KEYWORDS)
            )
            prev_word = "" if of_ident else word
            prev_sig = s[j - 1]
            i = j
            continue
        if c == "{":
            stack.append(i)
        elif c == "}":
            if stack:
                pairs[stack.pop()] = i
        prev_sig, prev_word = c, ""
        i += 1


def _scan_template_text(s: str, i: int, n: int) -> tuple[int, bool]:
    while i < n:
        if s[i] == "\\":
            i += 2
            continue
        if s[i] == "`":
            return i + 1, False
        if s[i] == "$" and i + 1 < n and s[i + 1] == "{":
            return i + 2, True
        i += 1
    return i, False


def _skip_regex(s: str, i: int, n: int) -> int:
    i += 1
    in_class = False
    while i < n:
        if s[i] == "\\":
            i += 2
            continue
        if s[i] == "[":
            in_class = True
        elif s[i] == "]":
            in_class = False
        elif s[i] == "/" and not in_class:
            i += 1
            break
        elif s[i] == "\n":
            break
        i += 1
    while i < n and s[i] in "gimsuyvd":
        i += 1
    return i


_STR = r'"((?:[^"\\]|\\.)*)"'


def _unescape(raw: str) -> str:
    try:
        return json.loads('"' + raw + '"')
    except Exception:
        return raw


_QUOTES = "\"'`"
_ELLIPSIS = "\u2026"
_ID_START = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_$")
_NON_STRING_WORDS = frozenset(
    {"void", "null", "undefined", "true", "false", "typeof", "new", "await", "this"}
)
_JS_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "b": "\b", "f": "\f", "v": "\v"}
_ESCAPE_RE = re.compile(r"\\(u\{[0-9a-fA-F]+\}|u[0-9a-fA-F]{4}|x[0-9a-fA-F]{2}|[\s\S])")
_MAX_HOPS = 6
_MAX_COMBINATIONS = 16
Scope = Mapping[str, "list[str] | None"]
NO_SCOPE: Scope = MappingProxyType({})
_NONSTRING = object()
_NULLISH_WORDS = ("null", "undefined", "void")
_NUMBER_RE = re.compile(
    r"[-+]?(?:0[xX][0-9a-fA-F_]+|0[oO][0-7_]+|0[bB][01_]+"
    r"|(?:\d[\d_]*(?:\.[\d_]*)?|\.\d[\d_]*)(?:[eE][-+]?\d[\d_]*)?)n?(?![\w$])"
)


_FUNCTION_KEYWORD_RE = re.compile(r"function\s*\*?\s*[\w$]*\s*\Z")


def _open_paren(src: str, close: int) -> int | None:
    depth, k = 0, close
    while k >= 0 and close - k < 4096:
        depth += (src[k] == ")") - (src[k] == "(")
        if depth == 0:
            return k
        k -= 1
    return None


def _close_paren_before(src: str, brace: int) -> int | None:
    j = brace - 1
    while j >= 0 and src[j] in " \t\r\n":
        j -= 1
    return j if j >= 0 and src[j] == ")" else None


def _opens_function(src: str, braces: BraceMap, brace: int) -> bool:
    j = _close_paren_before(src, brace)
    if j is None:
        return False
    k = _head_open(src, braces, j)
    return bool(_FUNCTION_KEYWORD_RE.search(src, max(0, k - 200), k))


def _catch_params(src: str, braces: BraceMap, brace: int) -> Scope:
    j = _close_paren_before(src, brace)
    if j is None:
        return NO_SCOPE
    k = _head_open(src, braces, j)
    if not re.search(r"(?<![\w$.])catch\s*$", src[max(0, k - 16) : k]):
        return NO_SCOPE
    return _param_names(src[k + 1 : j])


_FOR_KEYWORD_RE = re.compile(r"(?<![\w$.])for\s*(?:await\s*)?$")
_FOR_DECL_RE = re.compile(r"\s*(?:let|const)(?![\w$])([^;]*)")


def _for_params(src: str, braces: BraceMap, brace: int) -> Scope:
    j = _close_paren_before(src, brace)
    return NO_SCOPE if j is None else _for_head_names(src, braces, j)


def _for_head_names(src: str, braces: BraceMap, close: int) -> Scope:
    k = _head_open(src, braces, close)
    if not _FOR_KEYWORD_RE.search(src[max(0, k - 24) : k]):
        return NO_SCOPE
    decl = _FOR_DECL_RE.match(_mask_strings(src[k + 1 : close]))
    return _param_names(decl.group(1)) if decl else NO_SCOPE


def _head_open(src: str, braces: BraceMap, close: int) -> int:
    outer = braces.enclosing(close)
    lo = outer[0] + 1 if outer else max(_chunk_span(src, close)[0], close - 4096)
    k = _open_paren(_mask_strings(src[lo : close + 1]), close - lo)
    if k is None:
        raise ValueError("unmatched parameter list")
    return lo + k


def _mask_strings(text: str) -> str:
    out, i, n = [], 0, len(text)
    while i < n:
        q = text[i]
        if q not in _QUOTES:
            out.append(q)
            i += 1
            continue
        j = i + 1
        out.append(" ")
        while j < n and text[j] != q:
            if text[j] == "\\":
                out.append("  ")
                j += 2
            elif q == "`" and text.startswith("${", j):
                try:
                    end = _skip_substitution(text, j + 2, n)
                except ValueError:
                    end = n
                out.append("  " + _mask_strings(text[j + 2 : end - 1]) + " ")
                j = end
            else:
                out.append(" ")
                j += 1
        out.append(" ")
        i = j + 1
    return "".join(out)[:n]


def _primitive_text(text: str, *, joined: bool) -> str | None:
    text = text.strip()
    if text in ("null", "undefined") or text.startswith("void "):
        return "" if joined else ("null" if text == "null" else "undefined")
    if text in ("true", "false"):
        return text
    if re.fullmatch(r"-?(?:0|[1-9]\d{0,14})", text):
        return str(int(text))
    return None


def _unparen(text: str) -> str:
    text = text.strip()
    while text.startswith("(") and text.endswith(")"):
        depth = 0
        for k, ch in enumerate(text):
            depth += (ch == "(") - (ch == ")")
            if depth == 0 and k < len(text) - 1:
                return text
        text = text[1:-1].strip()
    return text


def _literal_truthy(text: str) -> bool | None:
    text = _unparen(text)
    if text.startswith("!"):
        inner = _literal_truthy(text[1:])
        return None if inner is None else not inner
    if text == "true":
        return True
    if text == "false" or text.startswith(_NULLISH_WORDS):
        return False
    number = _number_value(text)
    return None if number is None else number != 0


def _literal_nullish(text: str) -> bool | None:
    text = _unparen(text)
    if text.startswith(_NULLISH_WORDS):
        return True
    if (
        text.startswith("!")
        or text in ("true", "false")
        or _number_value(text) is not None
    ):
        return False
    return None


def _number_value(text: str) -> int | float | None:
    if not _NUMBER_RE.fullmatch(text):
        return None
    text = text.replace("_", "").rstrip("n")
    try:
        return int(text, 0) if re.match(r"[-+]?0[xXoObB]", text) else float(text)
    except (ValueError, OverflowError):
        return None


def _js_unescape(raw: str) -> str:
    def sub(m: re.Match[str]) -> str:
        e = m.group(1)
        if e.startswith("u{"):
            return chr(int(e[2:-1], 16))
        if e[0] in "ux" and len(e) > 1:
            return chr(int(e[1:], 16))
        if e == "\n":
            return ""
        return _JS_ESCAPES.get(e, e)

    text = _ESCAPE_RE.sub(sub, raw)
    return text.encode("utf-16", "surrogatepass").decode("utf-16", "replace")


def _read_literal(src: str, i: int, n: int) -> tuple[str, int, bool]:
    q = src[i]
    j = i + 1
    if q != "`":
        while j < n:
            ch = src[j]
            if ch == "\\":
                j += 2
                continue
            if ch == q:
                return _js_unescape(src[i + 1 : j]), j + 1, False
            if ch == "\n":
                break
            j += 1
        raise ValueError("unterminated string")
    parts: list[str] = []
    seg, subst = j, False
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 2
            continue
        if ch == "`":
            parts.append(_js_unescape(src[seg:j]))
            return "".join(parts), j + 1, subst
        if ch == "$" and src.startswith("{", j + 1):
            parts.append(_js_unescape(src[seg:j]) + _ELLIPSIS)
            subst = True
            j = _skip_substitution(src, j + 2, n)
            seg = j
            continue
        j += 1
    raise ValueError("unterminated template")


def _skip_substitution(src: str, i: int, n: int) -> int:
    depth = 1
    while i < n:
        ch = src[i]
        if ch in _QUOTES:
            i = _read_literal(src, i, n)[1]
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError("unterminated substitution")


def _skip_ws(src: str, i: int, n: int) -> int:
    while i < n and src[i] in " \t\r\n":
        i += 1
    return i


def _ident_end(src: str, i: int) -> int:
    n = len(src)
    while i < n and src[i] in _ID_CHARS:
        i += 1
    return i


def _match_close(src: str, braces: BraceMap, i: int, n: int) -> int:
    depth = 0
    while i < n:
        ch = src[i]
        if ch in _QUOTES:
            i = _read_literal(src, i, n)[1]
            continue
        if ch == "{":
            close = braces.pairs.get(i)
            if close is None:
                raise ValueError("unmatched brace")
            i = close + 1
            continue
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError("unterminated group")


@dataclass
class _Values:
    """String values an expression can take, collected in source order."""

    variants: list[str] = field(default_factory=list)
    unresolved: int = 0
    via: set[str] = field(default_factory=set)

    def add(self, value: str) -> None:
        if value in self.variants:
            self.variants.remove(value)
        self.variants.append(value)


def _object_fields(
    src: str, braces: BraceMap, open_i: int, *, methods: bool = False
) -> dict[str, tuple[str, int]]:
    close = braces.pairs.get(open_i)
    if close is None:
        return {}
    fields: dict[str, tuple[str, int]] = {}
    head = re.compile(r"(?:(get|set|async)\s+)?(" + _IDENT + r")\s*(:|\()")
    i, expect_key = open_i + 1, True
    while i < close:
        ch = src[i]
        if ch in " \t\r\n":
            i += 1
            continue
        if ch == ",":
            expect_key = True
            i += 1
            continue
        if expect_key and ch in _ID_START:
            m = head.match(src, i, close)
            if m:
                key = m.group(2)
                if m.group(3) == ":" and not m.group(1):
                    fields.setdefault(key, ("value", m.end()))
                    i, expect_key = m.end(), False
                    continue
                j = _skip_ws(src, _match_close(src, braces, m.end() - 1, close), close)
                if m.group(1) == "get" and src.startswith("{", j):
                    fields.setdefault(key, ("getter", j))
                elif methods and m.group(1) != "set" and src.startswith("{", j):
                    fields.setdefault(key, ("method", j))
                i, expect_key = j, False
                continue
        expect_key = False
        if ch in _QUOTES:
            i = _read_literal(src, i, close)[1]
        elif ch == "{":
            end = braces.pairs.get(i)
            if end is None:
                break
            i = end + 1
        elif ch in "([":
            i = _match_close(src, braces, i, close)
        else:
            i += 1
    return fields


def _scan(
    src: str,
    braces: BraceMap,
    i: int,
    end: int,
    acc: _Values,
    *,
    block: bool,
    hops: int,
    anchor: int | None,
    shadow: Scope = NO_SCOPE,
    deferred: bool = False,
) -> int:
    active = at_value = not block
    depth = 0
    prev, prev_word = "", ""
    loop = NO_SCOPE
    n = min(end, len(src))
    while i < n:
        c = src[i]
        if c in " \t\r\n":
            i += 1
            continue
        if (
            active
            and at_value
            and depth == 0
            and (
                c in _QUOTES
                or c in _ID_START
                or c in "([!"
                or _NUMBER_RE.match(src, i, n) is not None
            )
        ):
            i = _operand(
                src,
                braces,
                i,
                n,
                acc,
                hops=hops,
                anchor=anchor,
                shadow=shadow | loop,
                deferred=deferred,
            )
            at_value, prev, prev_word = False, "x", ""
            continue
        if c in _QUOTES:
            i = _read_literal(src, i, n)[1]
            at_value, prev = False, c
            continue
        if c == "{":
            close = braces.pairs.get(i)
            if close is None:
                raise ValueError("unmatched brace")
            if (
                block
                and depth == 0
                and (prev == ")" or prev_word in ("else", "try", "finally"))
                and not _opens_function(src, braces, i)
            ):
                _scan(
                    src,
                    braces,
                    i + 1,
                    close,
                    acc,
                    block=True,
                    hops=hops,
                    anchor=anchor,
                    shadow=shadow
                    | loop
                    | _catch_params(src, braces, i)
                    | _for_params(src, braces, i),
                    deferred=deferred,
                )
                ends = not re.match(
                    r"\s*(?:else|catch|finally)(?![\w$])", src[close + 1 : close + 17]
                )
                if ends:
                    loop = NO_SCOPE
            i, at_value, prev, prev_word = close + 1, False, "}", ""
            continue
        if c == "}":
            break
        if c in "([":
            depth += 1
        elif c in ")]":
            if depth == 0:
                break
            depth -= 1
            if depth == 0 and c == ")" and block:
                nxt = _skip_ws(src, i + 1, n)
                if not src.startswith("{", nxt):
                    loop = loop | _for_head_names(src, braces, i)
        elif depth == 0 and c in ",;":
            loop = NO_SCOPE
            if not block:
                break
            if c == ";":
                active = False
        elif depth == 0 and (c == "?" or src.startswith("||", i)):
            if src.startswith(("??", "||"), i):
                i = _skip_ws(src, i + 2, n)
                after = _skip_ws(src, i + 2, n)
                empty = src[i : i + 2] in ('""', "''", "``") and (
                    after >= n or src[after] in ",;})]:"
                )
                at_value, prev = active and not empty, "?"
                continue
            if src.startswith("?.", i):
                i += 2
                at_value, prev = False, "?"
                continue
            at_value = active
            i, prev = i + 1, c
            continue
        elif depth == 0 and c == ":":
            at_value = active
            i, prev = i + 1, c
            continue
        elif c in _ID_START:
            j = _ident_end(src, i)
            word = src[i:j]
            if block and depth == 0 and word == "return":
                active = at_value = True
            else:
                at_value = False
            i, prev, prev_word = j, "x", word
            continue
        at_value, prev, prev_word = False, c, ""
        i += 1
    return i


_TABLE_NAME = r"[A-Za-z_$][A-Za-z0-9_$]*"
_TABLE_READ_RE = re.compile(
    r"(" + _TABLE_NAME + r")\(\)\.(" + _TABLE_NAME + r")(?:\(\))?\s*(?=[,;})\]]|\Z)"
)
_TABLE_LOCAL_RE = re.compile(r"\(\)\s*=>\s*(" + _TABLE_NAME + r")\[")
_TABLE_DEFAULT_RE = re.compile(r"\?\?\s*([\"'])([^\"'\\]*)\1\s*\Z")


def _table_arrow(
    src: str,
    braces: BraceMap,
    k: int,
    n: int,
    acc: _Values,
    *,
    hops: int,
    anchor: int | None,
    shadow: Scope,
) -> int | None:
    read = _TABLE_READ_RE.match(src, k, n)
    if read is None or hops <= 0 or read.group(1) in shadow:
        return None
    at = anchor if anchor is not None else k
    local = _binding_value(src, braces, read.group(1), at, deferred=True)
    head = None if local is None else _TABLE_LOCAL_RE.match(src, local)
    if head is None or head.group(1) in shadow:
        return None
    bracket = head.end() - 1
    close = _match_close(src, braces, bracket, n) - 1
    after = _skip_ws(src, close + 1, n)
    if after < n and src[after] not in ",;})]":
        return None
    default = _TABLE_DEFAULT_RE.search(src[bracket + 1 : close])
    table = _binding_value(src, braces, head.group(1), at, deferred=True)
    table_close = None if table is None else braces.pairs.get(table)
    if default is None or table is None or table_close is None:
        return None
    variants: list[str] = []
    default_value: str | None = None
    for key, (kind, pos) in _object_fields(src, braces, table).items():
        row = _skip_ws(src, pos, table_close)
        if kind != "value" or not src.startswith("{", row):
            return None
        sub = _Values()
        found = _eval_field(
            src, braces, row, read.group(2), sub, hops=hops - 1, methods=True
        )
        if found is None or not sub.variants or sub.unresolved:
            continue
        if key == default.group(2):
            default_value = sub.variants[-1]
        elif sub.variants[-1] not in variants:
            variants.append(sub.variants[-1])
    if default_value is None:
        return None
    acc.via.add("arrow")
    for v in [*variants, default_value]:
        acc.add(v)
    return read.end()


def _operand(
    src: str,
    braces: BraceMap,
    i: int,
    n: int,
    acc: _Values,
    *,
    hops: int,
    anchor: int | None,
    shadow: Scope = NO_SCOPE,
    deferred: bool = False,
) -> int:
    kw = {"hops": hops, "anchor": anchor, "shadow": shadow, "deferred": deferred}
    if src[i] == "(":
        close = _match_close(src, braces, i, n)
        k = _skip_ws(src, close, n)
        if src.startswith("=>", k):
            params = shadow | _param_names(src[i + 1 : close - 1])
            if not src[i + 1 : close - 1].strip():
                body = _skip_ws(src, k + 2, n)
                tabled = _table_arrow(
                    src, braces, body, n, acc, hops=hops, anchor=anchor, shadow=params
                )
                if tabled is not None:
                    return tabled
            return _arrow_body(src, braces, k + 2, n, acc, **{**kw, "shadow": params})
    start = i
    parts: list[Any] = []
    computed = False
    quoted = True
    while True:
        i = _skip_ws(src, i, n)
        if i >= n:
            break
        c = src[i]
        quoted = quoted and c in _QUOTES
        if c in _QUOTES:
            texts, i, via = _read_string(src, braces, i, n, **kw)
            parts.append(texts if len(texts) > 1 else texts[0])
            acc.via |= via
        elif c == "(":
            close = _match_close(src, braces, i, n)
            group = _sub_value(src, braces, i + 1, close - 1, acc, **kw)
            computed = computed or bool(group and group.partial)
            inner = src[i + 1 : close - 1]
            known = _literal_truthy(inner) is not None or _literal_nullish(inner)
            parts.append(_NONSTRING if group is None and known else group)
            i = close
        elif c == "[":
            joined, i = _array_join(src, braces, i, n, acc, **kw)
            parts.append(joined)
        elif c in _ID_START:
            j = _ident_end(src, i)
            word = src[i:j]
            k = _skip_ws(src, j, n)
            if word == "async" and k < n and (src[k] == "(" or src[k] in _ID_START):
                return _operand(src, braces, k, n, acc, **kw)
            if src.startswith("=>", k):
                return _arrow_body(
                    src,
                    braces,
                    k + 2,
                    n,
                    acc,
                    **{**kw, "shadow": shadow | {word: None}},
                )
            if word in _NON_STRING_WORDS:
                i = _skip_ws(src, j, n)
                if (
                    word in ("void", "typeof", "new", "await")
                    and i < n
                    and src[i] in _ID_CHARS
                ):
                    i = _ident_end(src, i)
                parts.append(_NONSTRING)
            else:
                chain, i = _read_chain(src, braces, i, n)
                computed = computed or any(e[0] == "call" for e in chain)
                parts.append(_resolve_chain(src, braces, chain, i, acc, **kw))
        elif number := _NUMBER_RE.match(src, i, n):
            i = number.end()
            parts.append(_NONSTRING)
        elif c == "!":
            j = i
            while src.startswith("!", j):
                j += 1
            number = _NUMBER_RE.match(src, j, n)
            i = number.end() if number else _ident_end(src, j)
            parts.append(_NONSTRING)
        else:
            break
        k = _skip_ws(src, i, n)
        if src.startswith("+", k) and not src.startswith(("++", "+="), k):
            i = k + 1
            continue
        i = k
        break
    t = src[i] if i < n else ""
    if t == "?" and not src.startswith(("??", "?."), i):
        return i
    fallback = src.startswith(("||", "??"), i)
    if t and t not in ":,;})]" and not fallback:
        return i
    values: list[str] | None = []
    if len(parts) == 1:
        p = parts[0]
        values = p if isinstance(p, list) else [p] if isinstance(p, str) else None
        if p is _NONSTRING:
            values = []
            acc.unresolved += 1
    elif len(parts) > 1 and any(isinstance(p, (str, list)) and p for p in parts):
        values = _combine(
            [
                [p]
                if isinstance(p, str)
                else (p if isinstance(p, list) and p else [_ELLIPSIS])
                for p in parts
            ]
        )
    if fallback:
        literal = src[start:i].strip() if parts == [_NONSTRING] else None
        or_op = src.startswith("||", i)
        kept = (not or_op and quoted and bool(parts)) or (
            bool(literal)
            and (
                _literal_truthy(literal) is True
                if or_op
                else _literal_nullish(literal) is False
            )
        )
        if kept:
            values = values if quoted else []
        elif (
            computed or not values or _ELLIPSIS in values or (or_op and not all(values))
        ):
            for v in values or []:
                if v:
                    _add_static(acc, v)
            return i
        while src.startswith(("||", "??"), i):
            i = _operand(src, braces, _skip_ws(src, i + 2, n), n, _Values(), **kw)
            i = _skip_ws(src, i, n)
    if values is None:
        acc.unresolved += 1
    for v in values or []:
        _add_static(acc, v)
    return i


def _combine(choices: list[list[str]], sep: str = "") -> list[str]:
    if math.prod(len(c) for c in choices) > _MAX_COMBINATIONS:
        choices = [[c[-1]] for c in choices]
    return [sep.join(combo) for combo in itertools.product(*choices)]


class _Alternatives(list):
    """An expression's string values; `partial` when it may also yield a
    value this reader did not record (a non-string or an unresolved part)."""

    partial = False


_STATIC_WORD_RE = re.compile(r"[A-Za-z0-9]")


def _add_static(acc: _Values, text: str) -> None:
    if _ELLIPSIS in text and not _STATIC_WORD_RE.search(text.replace(_ELLIPSIS, "")):
        acc.unresolved += 1
    else:
        acc.add(text)


def _param_names(text: str) -> Scope:
    return {name: None for name in re.findall(_IDENT, text)}


def _params_before(src: str, braces: BraceMap, body_open: int) -> Scope:
    j = _close_paren_before(src, body_open)
    if j is None:
        return NO_SCOPE
    return _param_names(src[_head_open(src, braces, j) + 1 : j])


def _sub_value(
    src: str,
    braces: BraceMap,
    start: int,
    end: int,
    acc: _Values,
    **kw: Any,
) -> _Alternatives | None:
    sub = _Values()
    stop = _scan(src, braces, start, end, sub, block=False, **kw)
    if not sub.variants or _skip_ws(src, stop, end) < end:
        return None
    acc.via |= sub.via
    out = _Alternatives(sub.variants)
    out.partial = sub.unresolved > 0
    return out


def _read_string(
    src: str,
    braces: BraceMap,
    i: int,
    n: int,
    *,
    hops: int,
    anchor: int | None,
    shadow: Scope,
    deferred: bool = False,
) -> tuple[list[str], int, set[str]]:
    if src[i] != "`":
        text, end, _ = _read_literal(src, i, n)
        return [text], end, {"literal"}
    via: set[str] = set()
    parts: list[list[str]] = []
    j = seg = i + 1
    while j < n:
        ch = src[j]
        if ch == "\\":
            j += 2
            continue
        if ch == "`":
            parts.append([_js_unescape(src[seg:j])])
            return _combine(parts), j + 1, via or {"literal"}
        if ch == "$" and src.startswith("{", j + 1):
            parts.append([_js_unescape(src[seg:j])])
            end = _skip_substitution(src, j + 2, n)
            acc = _Values()
            value = (
                _sub_value(
                    src,
                    braces,
                    j + 2,
                    end - 1,
                    acc,
                    hops=hops - 1,
                    anchor=anchor,
                    shadow=shadow,
                    deferred=deferred,
                )
                if hops > 1
                else None
            )
            primitive = _primitive_text(src[j + 2 : end - 1], joined=False)
            if value is None and primitive is not None:
                parts.append([primitive])
            elif value is None:
                parts.append([_ELLIPSIS])
                via.add("template")
            else:
                parts.append(([_ELLIPSIS] if value.partial else []) + list(value))
                if value.partial:
                    via.add("template")
                via |= acc.via
            j = seg = end
            continue
        j += 1
    raise ValueError("unterminated template")


_JOIN_CALL_RE = re.compile(r"\s*\.join\(\s*")


def _array_join(
    src: str, braces: BraceMap, i: int, n: int, acc: _Values, **kw: Any
) -> tuple[list[str] | None, int]:
    close = _match_close(src, braces, i, n)
    m = _JOIN_CALL_RE.match(src, close, n)
    if not m:
        return None, close
    k = m.end()
    sep = ","
    if k < n and src[k] in _QUOTES:
        sep, k, subst = _read_literal(src, k, n)
        if subst:
            return None, close
        k = _skip_ws(src, k, n)
    if not src.startswith(")", k):
        return None, close

    def elements(open_i: int, end: int) -> list[list[str]]:
        out: list[list[str]] = []
        starts = _split_args(src, braces, open_i + 1)
        for idx, start in enumerate(starts):
            stop = (starts[idx + 1] if idx + 1 < len(starts) else end) - 1
            while stop > start and src[stop] in " \t\r\n,":
                stop -= 1
            if src.startswith("]", start):
                continue
            if start > stop or src.startswith(",", start):
                out.append([""])
                continue
            if src.startswith("...[", start):
                inner = _match_close(src, braces, start + 3, n)
                out.extend(elements(start + 3, inner - 1))
                continue
            value = _sub_value(src, braces, start, stop + 1, acc, **kw)
            primitive = _primitive_text(src[start : stop + 1], joined=True)
            if value is None and primitive is not None:
                out.append([primitive])
                continue
            partial = not value or value.partial
            out.append(([_ELLIPSIS] if partial else []) + list(value or []))
            if partial:
                acc.via.add("template")
        return out

    acc.via.add("literal")
    return _combine(elements(i, close - 1), sep), k + 1


def _arrow_body(
    src: str,
    braces: BraceMap,
    k: int,
    n: int,
    acc: _Values,
    *,
    hops: int,
    anchor: int | None,
    shadow: Scope = NO_SCOPE,
    deferred: bool = False,
) -> int:
    acc.via.add("arrow")
    kw = {"hops": hops, "anchor": anchor, "shadow": shadow, "deferred": True}
    k = _skip_ws(src, k, n)
    if src.startswith("{", k):
        close = braces.pairs.get(k)
        if close is None:
            raise ValueError("unmatched brace")
        _scan(src, braces, k + 1, close, acc, block=True, **kw)
        return close + 1
    return _scan(src, braces, k, n, acc, block=False, **kw)


def _read_chain(
    src: str, braces: BraceMap, i: int, n: int
) -> tuple[list[tuple[str, str]], int]:
    j = _ident_end(src, i)
    chain = [("id", src[i:j])]
    i = j
    while i < n:
        if src.startswith("?.", i):
            i += 1
        if src.startswith(".", i) and i + 1 < n and src[i + 1] in _ID_START:
            j = _ident_end(src, i + 1)
            chain.append(("prop", src[i + 1 : j]))
            i = j
        elif src.startswith("(", i):
            j = _match_close(src, braces, i, n)
            chain.append(("call", src[i + 1 : j - 1].strip(), i))
            i = j
        elif src.startswith("[", i):
            j = _match_close(src, braces, i, n)
            chain.append(("index", ""))
            i = j
        else:
            break
    return chain, i


_CHUNK_MARKER = "\n// @bun"


@functools.lru_cache(maxsize=4)
def _chunk_starts(src: str) -> tuple[int, ...]:
    """Where each bundled module begins: the bytecode layout concatenates
    modules, each opening with its own `// @bun` header."""
    starts, i = [0], src.find(_CHUNK_MARKER)
    while i >= 0:
        starts.append(i + 1)
        i = src.find(_CHUNK_MARKER, i + 1)
    return tuple(starts)


def _chunk_span(src: str, at: int) -> tuple[int, int]:
    starts = _chunk_starts(src)
    k = bisect.bisect_right(starts, at) - 1
    return starts[k], starts[k + 1] if k + 1 < len(starts) else len(src)


_HEADER_LINE_RE = re.compile(r"[ \t]*(?://[^\n]*)?\n")
_IMPORT_STMT_RE = re.compile(r'\s*import\s*(?:\{([^{}]*)\}\s*from\s*)?"[^"\n]*"\s*;?')
_EXPORT_TAIL_RE = re.compile(r"export\s*\{([^{}]*)\}\s*;?\s*\Z")


@functools.lru_cache(maxsize=4096)
def _chunk_imports(src: str, lo: int, hi: int) -> dict[str, str]:
    """A module's imported names: local name to the name its exporter uses."""
    i = lo
    while (m := _HEADER_LINE_RE.match(src, i, hi)) and m.end() > i:
        i = m.end()
    out: dict[str, str] = {}
    while (m := _IMPORT_STMT_RE.match(src, i, hi)) and m.end() > i:
        i = m.end()
        for part in (m.group(1) or "").split(","):
            exported, _, local = part.strip().partition(" as ")
            if exported := exported.strip():
                out[local.strip() or exported] = exported
    return out


@functools.lru_cache(maxsize=4)
def _export_index(src: str) -> dict[str, list[tuple[int, str]]]:
    """Every exported name: the start of each module exporting it, and the
    local name it has there."""
    out: dict[str, list[tuple[int, str]]] = {}
    starts = _chunk_starts(src)
    for lo, hi in zip(starts, starts[1:] + (len(src),)):
        m = _EXPORT_TAIL_RE.search(src[max(lo, hi - 65_536) : hi])
        if not m:
            continue
        for part in m.group(1).split(","):
            local, _, exported = part.strip().partition(" as ")
            if local := local.strip():
                out.setdefault(exported.strip() or local, []).append((lo, local))
    return out


_CONTROL_HEAD_RE = re.compile(r"(?<![\w$.])(?:if|for|while|switch|catch|with)\s*\Z")
_KEYWORD_START_RE = re.compile(r"\s*(var|let|const)\s")


def _function_block(src: str, braces: BraceMap, pos: int) -> tuple[int, int] | None:
    block = braces.enclosing(max(pos - 1, 0))
    while block is not None:
        j = block[0] - 1
        while j >= 0 and src[j] in " \t\r\n":
            j -= 1
        if src.startswith("=>", j - 1):
            return block
        if j >= 0 and src[j] == ")":
            try:
                k = _head_open(src, braces, j)
            except ValueError:
                return block
            if not _CONTROL_HEAD_RE.search(src, max(0, k - 16), k):
                return block
        block = braces.enclosing(block[0] - 1) if block[0] > 0 else None
    return None


def _statement_keyword(src: str, pos: int) -> str | None:
    start = _statement_start(src, pos)
    m = None if start is None else _KEYWORD_START_RE.match(src, start)
    return m.group(1) if m else None


def _for_scope(src: str, braces: BraceMap, pos: int) -> tuple[int, int] | None:
    start = _statement_start(src, pos)
    if not start or src[start - 1] != "(":
        return None
    if not re.search(r"\bfor\s*(?:await\s*)?$", src[max(0, start - 16) : start - 1]):
        return None
    if _statement_keyword(src, pos) not in ("let", "const"):
        return None
    body = _skip_ws(src, _match_close(src, braces, start - 1, len(src)), len(src))
    end = braces.pairs.get(body) if body < len(src) and src[body] == "{" else None
    if end is None:
        raise ValueError("unbraced loop body")
    return start - 1, end


def _statement_start(src: str, pos: int) -> int | None:
    lo = max(0, pos - 4096)
    text = _mask_strings(src[lo:pos])
    depth, k = 0, len(text) - 1
    while k >= 0:
        c = text[k]
        if c in ")]}":
            depth += 1
        elif c in "([{":
            if depth == 0:
                break
            depth -= 1
        elif c == ";" and depth == 0:
            break
        k -= 1
    if k < 0 and lo > 0:
        return None
    return lo + k + 1


def _is_var(src: str, pos: int) -> bool:
    return _statement_keyword(src, pos) == "var"


def _declares(src: str, pos: int) -> bool:
    head = src[max(0, pos - 8) : pos]
    if re.search(r"\b(?:var|let|const)\s+$", head):
        return True
    return bool(re.search(r",\s*$", head)) and _statement_keyword(src, pos) is not None


def _name_re(ident: str) -> re.Pattern[str]:
    return re.compile(r"(?<![\w$.])" + re.escape(ident) + r"(?![\w$])")


def _redeclared_later(src: str, braces: BraceMap, ident: str, at: int) -> bool:
    reader = _function_block(src, braces, at)
    if reader is None:
        return False
    for m in _name_re(ident).finditer(_mask_strings(src[at : reader[1]])):
        pos = at + m.start()
        if not _declares(src, pos):
            continue
        if _is_var(src, pos):
            if _function_block(src, braces, pos) == reader:
                return True
        elif _visible(braces, pos, at):
            return True
    return False


def _unset_between(src: str, braces: BraceMap, ident: str, lo: int, at: int) -> bool:
    for m in _name_re(ident).finditer(_mask_strings(src[lo:at]), 1):
        pos = lo + m.start()
        if re.search(r"catch\s*\(\s*$", src[max(0, pos - 12) : pos]):
            if _visible(braces, pos, at):
                return True
        elif (
            _declares(src, pos)
            and not re.match(r"\s*=(?![=>])", src[m.end() + lo : m.end() + lo + 8])
            and _visible(braces, pos, at, src)
        ):
            return True
    return False


def _visible(braces: BraceMap, pos: int, at: int, src: str | None = None) -> bool:
    if src is not None and (loop := _for_scope(src, braces, pos)) is not None:
        return loop[0] < at <= loop[1]
    block = braces.enclosing(pos)
    if block is None or block[0] < at <= block[1]:
        return True
    if src is None or not _is_var(src, pos):
        return False
    scope = _function_block(src, braces, pos)
    return scope is not None and scope[0] < at <= scope[1]


_PARSER: parser_reader.ParserReader | None = None


@contextlib.contextmanager
def use_reader(reader: parser_reader.ParserReader | None) -> Iterator[None]:
    """Answer binding lookups with `reader` inside the block, regex with None.

    The lru caches on the source text (`_chunk_starts`, `_chunk_imports`,
    `_export_index`) hold text facts both readers share. Anything a reader
    resolves is memoized on the reader itself, so a parser run never sees a
    regex answer and the reverse.
    """
    global _PARSER
    previous, _PARSER = _PARSER, reader
    try:
        yield
    finally:
        _PARSER = previous


def _parsed_candidates(
    src: str, ident: str, at: int, pattern_for: Any
) -> tuple[list[tuple[re.Match[str], bool]], bool] | None:
    assert _PARSER is not None
    found = _PARSER.binding(src, *_chunk_span(src, at), ident, at)
    imported = False
    if found is not None and found["kind"] == "import":
        homes = _export_index(src).get(found["imported"], [])
        if len(homes) != 1:
            return None
        home, ident = homes[0]
        found = _PARSER.binding(src, *_chunk_span(src, home), ident, None)
        imported = True
    if found is None:
        return None
    pattern = pattern_for(ident)
    out: list[tuple[re.Match[str], bool]] = []
    if pattern_for is _function_pattern:
        for kind, name_at, node_at, top in found["defs"]:
            if kind == "FunctionName":
                m = pattern.match(src, src.rfind("function", node_at, name_at))
                if m:
                    out.append((m, top))
    else:
        for w, top in found["writes"]:
            if m := pattern.match(src, w):
                out.append((m, top))
    return out, imported


def _parsed_declaration(
    src: str, braces: BraceMap, ident: str, at: int, pattern_for: Any, later_ok: Any
) -> re.Match[str] | None:
    resolved = _parsed_candidates(src, ident, at, pattern_for)
    if resolved is None:
        return None
    sites, imported = resolved
    if imported:
        top = [m for m, is_top in sites if is_top]
        return top[0] if len(top) == 1 else None
    if pattern_for is _function_pattern:
        return sites[-1][0] if sites else None
    visible = [m for m, _ in sites if _visible(braces, m.start(), at, src)]
    before = [m for m in visible if m.start() < at]
    if before:
        return before[-1]
    after = next((m for m in visible if m.start() >= at), None)
    return after if after is not None and later_ok(after) else None


def _declaration(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    pattern_for: Any,
    later_ok: Any = lambda _m: True,
) -> re.Match[str] | None:
    if _PARSER is not None:
        return _parsed_declaration(src, braces, ident, at, pattern_for, later_ok)
    if len(_chunk_starts(src)) == 1:
        found = None
        for m in pattern_for(ident).finditer(src, 0, at):
            if _visible(braces, m.start(), at, src):
                found = m
        return found
    lo, hi = _chunk_span(src, at)
    exported = _chunk_imports(src, lo, hi).get(ident)
    if exported is not None and any(
        braces.enclosing(m.start()) is not None and _visible(braces, m.start(), at, src)
        for m in pattern_for(ident).finditer(src, lo, hi)
    ):
        exported = None
    if exported is not None:
        homes = _export_index(src).get(exported, [])
        if len(homes) != 1:
            return None
        home, local = homes[0]
        top = [
            m
            for m in pattern_for(local).finditer(src, home, _chunk_span(src, home)[1])
            if braces.enclosing(m.start()) is None
        ]
        return top[0] if len(top) == 1 else None
    pattern = pattern_for(ident)
    if pattern_for is _function_pattern:
        visible = [
            m for m in pattern.finditer(src, lo, hi) if _visible(braces, m.start(), at)
        ]
        if not visible:
            return None

        def rank(m: re.Match[str]) -> tuple[int, int]:
            block = braces.enclosing(m.start())
            return (block[0] if block else -1, -abs(m.start() - at))

        return max(visible, key=rank)
    found = None
    for m in pattern.finditer(src, lo, at):
        if _visible(braces, m.start(), at, src):
            found = m
    if found is not None:
        outer = braces.enclosing(found.start())
        outer_open = outer[0] if outer else -1
        reader = _function_block(src, braces, at)
        for m in pattern.finditer(src, at, hi):
            block = braces.enclosing(m.start())
            if (
                block
                and block[0] > outer_open
                and (
                    _visible(braces, m.start(), at, src)
                    or (
                        reader is not None
                        and reader[0] < m.start() < reader[1]
                        and _is_var(src, m.start())
                    )
                )
                and re.search(
                    r"(?:\b(?:var|let|const)\s+|,\s*)$",
                    src[max(0, m.start() - 8) : m.start()],
                )
            ):
                return None
    if found is None:
        found = next(
            (
                m
                for m in pattern.finditer(src, at, hi)
                if _visible(braces, m.start(), at, src)
            ),
            None,
        )
        if found is not None and not later_ok(found):
            found = None
    return found


def _write_pattern(ident: str) -> re.Pattern[str]:
    name = re.escape(ident)
    return re.compile(
        r"(?<![\w$.])(?:(?:\+\+|--)\s*"
        + name
        + r"(?![\w$])|"
        + name
        + r"\s*(?:\+\+|--|(?:\*\*|<<|>>>?|&&|\|\||\?\?|[-+*/%&|^])?=(?![=>])))"
        + r"|(?<![\w$.])"
        + name
        + r"(?![\w$])[^;]*?[\]}]\s*=(?![=>])"
        + r"|for\s*\(\s*"
        + name
        + r"\s+(?:of|in)\b"
    )


def _binding_pattern(ident: str) -> re.Pattern[str]:
    name = re.escape(ident)
    return re.compile(name + r"(?<![\w$.]" + name + r")\s*=(?![=>])\s*")


def _binding_value(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    *,
    deferred: bool = False,
    window: int = SHORT_VALUE_LOCALITY_BYTES,
) -> int | None:
    if len(ident) == 1:
        lo = max(_chunk_span(src, at)[0], at - window)
        found = None
        if _PARSER is not None:
            resolved = _parsed_candidates(src, ident, at, _binding_pattern)
            sites = [m for m, _ in resolved[0]] if resolved and not resolved[1] else []
        else:
            sites = list(_binding_pattern(ident).finditer(src, lo, at))
        for m in sites:
            if lo <= m.start() < at and _visible(braces, m.start(), at, src):
                found = m
    else:
        found = _declaration(
            src,
            braces,
            ident,
            at,
            _binding_pattern,
            lambda later: deferred and braces.enclosing(later.start()) is None,
        )
    if found is None:
        return None
    if _PARSER is not None:
        return found.end()
    home = _chunk_span(src, at)[0]
    lo = found.start() if home <= found.start() < at else home
    if _redeclared_later(src, braces, ident, at) or _unset_between(
        src, braces, ident, lo, at
    ):
        return None
    return found.end()


def _spread_array(src: str, braces: BraceMap, ident: str, at: int) -> int | None:
    try:
        v = _binding_value(src, braces, ident, at, window=SHORT_IDENT_LOCALITY_BYTES)
    except (ValueError, IndexError, RecursionError):
        return None
    if v is None or not src.startswith("[", v):
        return None
    head_lo = max(0, v - 256)
    head = re.search(r"(?<![\w$.])" + re.escape(ident) + r"\s*=\s*$", src[head_lo:v])
    if head is None or _written_elsewhere(src, braces, ident, head_lo + head.start()):
        return None
    return v


def _written_elsewhere(src: str, braces: BraceMap, ident: str, pos: int) -> bool:
    """Whether the binding at `pos` may not hold its initializer when read:
    it is a bare assignment rather than a declaration (`if(c)x=2`,
    `c&&(x=2)`), it sits in an expression-bodied arrow (`()=>x=2`), or any
    other code writes it, in the same block (`if(c)x=2;`), a nested block,
    or a function. A write that a nearer declaration of `ident` shadows is
    to that local instead.

    Under the parser reader the AST answers (`_parsed_written_elsewhere`),
    and a possible mutation counts as well.
    """
    if _PARSER is not None:
        return _parsed_written_elsewhere(src, ident, pos)
    ident_re = r"[A-Za-z_$][\w$]*"
    simple = r"(?:" + _STR + r"|[\w$.]+|\[(?:" + _STR + r'|[^\[\]"])*\])'
    chain = re.compile(
        r"(?<![\w$.])(?:var|let|const)\s+(?:"
        + ident_re
        + r"\s*=\s*"
        + simple
        + r"\s*,\s*)*$"
    )
    if not (_declares(src, pos) or chain.search(src, max(0, pos - 4096), pos)):
        return True
    lo, hi = _chunk_span(src, pos)

    def in_arrow(at: int) -> bool:
        head = _statement_start(src, at)
        head = max(lo, at - 4096) if head is None else head
        return "=>" in _mask_strings(src[head:at])

    if in_arrow(pos):
        return True
    home_fn = _function_block(src, braces, pos)
    home_block = braces.enclosing(pos)

    def separate(d: int) -> bool:
        if d == pos or not _declares(src, d):
            return False
        if _is_var(src, d) or re.search(r"\bvar\s+$", src[max(0, d - 8) : d]):
            return _function_block(src, braces, d) != home_fn
        return braces.enclosing(d) != home_block

    name = _name_re(ident)
    for m in _write_pattern(ident).finditer(src, lo, hi):
        found = name.search(src, m.start(), m.end())
        if found is None or found.start() == pos:
            continue
        w = found.start()
        if separate(w) or not _visible(braces, pos, w, src):
            continue
        scope = _function_block(src, braces, w) or braces.enclosing(w)
        if scope is None or not any(
            separate(d.start()) and _visible(braces, d.start(), w, src)
            for d in name.finditer(src, scope[0], scope[1])
        ):
            return True
    return False


def _parsed_written_elsewhere(src: str, ident: str, pos: int) -> bool:
    """`_written_elsewhere` from the AST: true unless `pos` names a plain
    `var`/`let`/`const` declarator (so neither a bare assignment nor an
    arrow body) whose variable has no other write and whose array no code
    may change. A reference other than a spread into an array or call and a
    member read used as a value may let the array change later, so the
    array is then followed (`_flow_holds`) and counts as written unless
    every place it reaches is known safe. A spread or a member read used as
    a value changes nothing itself, but it is followed too, since the
    engine looks names up on the prototypes for it (`@@iterator`, the key
    read) and a module may patch them (`_sink_hit`). Text in strings and
    comments is no reference, and a write the parser resolves to another
    binding is that binding's. A name the parser cannot answer for counts
    as written."""
    assert _PARSER is not None
    found = _PARSER.writes(src, *_chunk_span(src, pos), ident, pos)
    if found is None or not found["declares"]:
        return True
    if any(w != pos for _, w, _ in found["writes"]):
        return True
    if not (found["mutations"] or found["reads"]):
        return False
    return not _flow_holds(src, ident, pos)


FLOW_HOPS = 256


def _flow_holds(src: str, ident: str, pos: int) -> bool:
    """Whether the array declared as `ident` at `pos` reaches no code that
    may change it. The parser's `flow` op follows it inside a module
    through aliases, returns, arguments and callbacks of array methods that
    never change the array; this follows the hops that leave the module:

    - an export, to every module whose import or re-export declaration
      takes the exported name (`_imports_of`; a re-export exports it
      again), when no module reads that name as a property, since
      `ns.name` on a module namespace reaches the export too, and every
      whole load of the exporting file reads other exports only by name
      (`_namespace_holds`);
    - an argument to an imported function, to that function's parameter in
      the module its `from` path names in Bun's module table.

    Any hop it cannot follow, and more than FLOW_HOPS of them, is false, as
    is a bundle with a sink for a name the walk trusted (the built-in
    methods it called on the array, a name it relied on the prototypes not
    holding, a key it read as a value, and what the engine looks up for a
    spread, a method building a new array or a coercion: `@@iterator`,
    `next`, `constructor`, `@@species`, `@@isConcatSpreadable`,
    `@@toPrimitive` and the rest): a module that may write one of
    those names on an object that could be a built-in prototype
    (`_sink_hit`)."""
    assert _PARSER is not None
    pending = [(_chunk_span(src, pos), {"var": True, "offset": pos, "name": ident})]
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
        found = _PARSER.flow(src, *span, start)
        if not found["safe"]:
            return False
        trusted.update(found["trusted"])
        for hop in found["exits"]:
            if hop[0] == "param":
                home = _exporter_of(src, hop[1], hop[3] if len(hop) > 3 else None)
                if home is None:
                    return False
                pending.append(
                    (_chunk_span(src, home[0]), {"param": hop[2], "name": home[1]})
                )
                continue
            name = hop[1]
            if name == "default" or _PARSER.keys_used(src, name, _module_spans(src)):
                return False
            importers = _imports_of(src, name)
            if importers is None:
                return False
            held = _namespace_holds(src, span[0], name, [p for _, p in importers])
            if held is None:
                return False
            trusted.update(held)
            pending.extend(
                (site, {"import": name, "calls": hop[0] == "export-call"})
                for site in dict.fromkeys(s for s, _ in importers)
            )
    return not trusted or not _sink_hit(src, sorted(trusted))


def _sink_hit(src: str, names: list[str]) -> tuple[str, str | None, int] | None:
    """The first place any module may write one of `names` (the built-in
    methods, keys and engine lookups the flow trusted) on an object that
    could be a built-in prototype, or None. See the helper's `sinks` op.
    A target it clears as fresh may rely on more names (`create` for
    `Object.create`), which every module is then checked for as well; a
    hit on a target fresh only through its importers (an exported helper's
    parameter) stands unless `_passes_fresh` shows they pass fresh
    objects."""
    assert _PARSER is not None
    loaders = _named_loaders(src)
    trusted = set(names)
    while True:
        relied: set[str] = set()
        for lo, hi in _module_spans(src):
            found = _PARSER.sinks(src, lo, hi, sorted(trusted), loaders)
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


def _passes_fresh(
    src: str,
    lo: int,
    needs: list[tuple[str, int]],
    loaders: tuple[str, ...],
    depth: int = 0,
) -> set[str] | None:
    """The names trusted in showing that, for each (name, index) in
    `needs`, every module importing the export `name` of the module
    starting at `lo` calls it directly with a fresh object as argument
    `index` (the parser's `fresh_args` op), or None when one may not. The
    module needs a path in Bun's module table, since importers name it by
    path, and no module may load its file whole or load a file the parser
    cannot name, since a namespace hands the export out unseen. An
    importer's argument that is a parameter of its own export adds that
    export's needs, followed at most 8 deep."""
    assert _PARSER is not None
    path = _PARSER.module_path(src, lo)
    if path is None or depth > 8:
        return None
    file = path.rsplit("/", 1)[-1]
    for span in _module_spans(src):
        loaded = _PARSER.loads(src, *span, loaders)
        if loaded is None or "*" in loaded or file in loaded:
            return None
    trusted: set[str] = set()
    for span in _module_spans(src):
        imported = _PARSER.imports(src, *span)
        if imported is None:
            return None
        for name, index in needs:
            for source in dict.fromkeys(p for n, p in imported if n == name):
                start = _PARSER.module_start(src, source)
                if start != lo and (
                    start is not None or source.rsplit("/", 1)[-1] != file
                ):
                    continue
                taken = _PARSER.fresh_args(src, *span, name, source, index)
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


def _module_spans(src: str) -> list[tuple[int, int]]:
    assert _PARSER is not None
    return _PARSER.module_spans(src) or [
        (lo, _chunk_span(src, lo)[1]) for lo in _chunk_starts(src)
    ]


def _exporter_of(
    src: str, name: str, source: str | None, depth: int = 0
) -> tuple[int, str] | None:
    """The module an import of `name` from `source` reaches, and the local
    binding that export names there: the module whose path in Bun's module
    table is `source`, read by the parser's `exports` op. A re-export
    (`export{g}from"..."`) is followed to its own source the same way. None
    for an external or unknown source, a bundle without a module table, a
    module that does not export the name or exports no binding under it,
    and a chain of more than 8 re-exports."""
    assert _PARSER is not None
    lo = _PARSER.module_start(src, source) if source else None
    if lo is None or depth > 8:
        return None
    found = _PARSER.export_binding(src, *_chunk_span(src, lo), name)
    if found is None or found[0] is None:
        return None
    local, via = found
    if via is not None:
        return _exporter_of(src, local, via, depth + 1)
    return lo, local


def _imports_of(src: str, name: str) -> list[tuple[tuple[int, int], str]] | None:
    assert _PARSER is not None
    out: list[tuple[tuple[int, int], str]] = []
    for lo, hi in _module_spans(src):
        found = _PARSER.imports(src, lo, hi)
        if found is None:
            return None
        out.extend(
            (_chunk_span(src, lo), path) for imported, path in found if imported == name
        )
    return out


def _namespace_holds(src: str, lo: int, name: str, paths: list[str]) -> set[str] | None:
    """The built-in names trusted in showing that no whole load of the
    module starting at `lo`, which exports `name`, reaches that export, or
    None when one may.

    Its files are the Bun module table's path for it and every file its
    importers import `name` from (`paths`); with neither, the file is
    unknown and nothing rules out a namespace of it. Every module that
    loads one of those files whole (`import(...)`, `require(...)`,
    `import*as`, `export*`, the parser's `loads` op) is followed by the
    `namespace` op, which accepts only reads of other exports by name. A
    module that may load a file the parser cannot name (an aliased
    `require`, `require.call`, `import(x)`) could load this one, so it
    fails the hop; an exported alias is followed into its importers
    instead (`_named_loaders`). A promise settled with the namespace reads
    its `then` export, so each file's module must be known and export no
    `then`."""
    assert _PARSER is not None
    path = _PARSER.module_path(src, lo)
    files = {p.rsplit("/", 1)[-1] for p in ([path] if path else []) + paths}
    if not files:
        return None
    loaders = _named_loaders(src)
    trusted: set[str] = set()
    thenable = False
    for span in _module_spans(src):
        loaded = _PARSER.loads(src, *span, loaders)
        if loaded is not None and "*" in loaded:
            return None
        for file in sorted(files if loaded is None else files.intersection(loaded)):
            found = _PARSER.namespace(src, *span, file, name, loaders)
            if not found["safe"]:
                return None
            trusted.update(found["trusted"])
            thenable = thenable or found["thenable"]
    if thenable:
        for file in files:
            starts = _PARSER.modules_named(src, file)
            if not starts:
                return None
            for start in starts:
                exported = _PARSER.exports(src, *_chunk_span(src, start))
                if exported is None or "then" in exported:
                    return None
    return trusted


def _named_loaders(src: str) -> tuple[str, ...]:
    """Every name a module exports an alias of `require` under (the
    parser's `aliases`; Bun's runtime chunk exports
    `Fe=import.meta.require`), for the `loads`, `namespace` and `sinks`
    ops: each importer's call of one with a literal specifier loads that
    file, and any other use may load any. Empty, so each alias stays a load
    the parser cannot name, when a module exporting one has no path in
    Bun's module table, or some module loads one whole (by that path or any
    importer's `from`), since a namespace of it hands the alias out."""
    assert _PARSER is not None
    names: set[str] = set()
    files: set[str] = set()
    for lo, hi in _module_spans(src):
        exported = _PARSER.aliases(src, lo, hi)
        if not exported:
            continue
        path = _PARSER.module_path(src, lo)
        if path is None:
            return ()
        names.update(exported)
        files.add(path.rsplit("/", 1)[-1])
    loaders = tuple(sorted(names))
    if not loaders:
        return ()
    for lo, hi in _module_spans(src):
        imported = _PARSER.imports(src, lo, hi)
        if imported is None:
            return ()
        files.update(p.rsplit("/", 1)[-1] for n, p in imported if n in names)
    for lo, hi in _module_spans(src):
        loaded = _PARSER.loads(src, lo, hi, loaders)
        if loaded is None or files.intersection(loaded):
            return ()
    return loaders


def _reassigned(src: str, ident: str, body: tuple[int, int], masked: str) -> bool:
    if _PARSER is None:
        return _write_pattern(ident).search(masked) is not None
    found = _PARSER.writes(src, *_chunk_span(src, body[0]), ident, body[0])
    return found is None or any(body[0] < w < body[1] for _, w, _ in found["writes"])


def _function_pattern(ident: str) -> re.Pattern[str]:
    return re.compile(r"function\s+" + re.escape(ident) + r"\s*\(([^()]*)\)\s*\{")


def _function_body(
    src: str, braces: BraceMap, ident: str, at: int
) -> tuple[int, Scope, str] | None:
    lo, hi = _chunk_span(src, at)
    pattern = _function_pattern(ident)
    head = re.compile(r"function\s+" + re.escape(ident) + r"\s*\(")
    if len(head.findall(src, lo, hi)) != len(pattern.findall(src, lo, hi)):
        return None
    single_module = len(_chunk_starts(src)) == 1
    if len(ident) == 1:
        if single_module:
            return None
        top = [
            m
            for m in pattern.finditer(src, lo, hi)
            if braces.enclosing(m.start()) is None
        ]
        if len(top) != 1:
            return None
        found: re.Match[str] | None = top[0]
    else:
        found = _declaration(src, braces, ident, at, _function_pattern)
        if found is None and single_module:
            found = pattern.search(src, at)
        if found is None:
            return None
    return found.end() - 1, _param_names(found.group(1)), found.group(1)


def _bound_arguments(
    src: str,
    braces: BraceMap,
    params: str,
    open_paren: int,
    *,
    hops: int,
    shadow: Scope,
    deferred: bool = False,
) -> dict[str, list[str]]:
    names = [p.strip() for p in params.split(",")] if params.strip() else []
    if hops <= 0 or not all(re.fullmatch(_IDENT, p) for p in names):
        return {}
    close = _match_close(src, braces, open_paren, len(src)) - 1
    starts = _split_args(src, braces, open_paren + 1)
    out: dict[str, list[str]] = {}
    for k, name in enumerate(names[: len(starts)]):
        stop = (starts[k + 1] if k + 1 < len(starts) else close) - 1
        while stop >= starts[k] and src[stop] in " \t\r\n,":
            stop -= 1
        if stop < starts[k]:
            continue
        value = _sub_value(
            src,
            braces,
            starts[k],
            stop + 1,
            _Values(),
            hops=hops,
            anchor=None,
            shadow=shadow,
            deferred=deferred,
        )
        if value:
            out[name] = ([_ELLIPSIS] if value.partial else []) + list(value)
    return out


def _resolve_chain(
    src: str,
    braces: BraceMap,
    chain: list[tuple[str, str]],
    pos: int,
    acc: _Values,
    *,
    hops: int,
    anchor: int | None,
    shadow: Scope = NO_SCOPE,
    deferred: bool = False,
) -> list[str] | None:
    ident = chain[0][1]
    if ident in shadow:
        bound = shadow[ident]
        return bound if bound is not None and len(chain) == 1 else None
    if hops <= 0:
        return None
    at = anchor if anchor is not None else pos
    sub = _Values()
    single = len(chain) == 1
    v = _binding_value(src, braces, ident, at, deferred=deferred) if single else None
    fn = _function_body(src, braces, ident, at) if single else None
    if fn is not None and v is not None and (fn[0] > at or fn[0] < v):
        fn = None
    if single and fn is None:
        if v is None:
            return None
        local = braces.enclosing(v) is not None
        _scan(
            src,
            braces,
            v,
            len(src),
            sub,
            block=False,
            hops=hops - 1,
            anchor=None,
            shadow=shadow if local else NO_SCOPE,
            deferred=deferred and local,
        )
        acc.via.add("constant")
    elif (len(chain) == 2 and chain[1][0] == "call") or fn is not None:
        fn = fn or _function_body(src, braces, ident, at)
        close = None if fn is None else braces.pairs.get(fn[0])
        if fn is None or close is None:
            return None
        nested = braces.enclosing(fn[0] - 1) is not None
        scope = {**shadow, **fn[1]} if nested else fn[1]
        if len(chain) == 2:
            body = _mask_strings(src[fn[0] : close])
            scope = {
                **scope,
                **{
                    name: values
                    for name, values in _bound_arguments(
                        src,
                        braces,
                        fn[2],
                        chain[1][2],
                        hops=hops - 1,
                        shadow=shadow,
                        deferred=deferred,
                    ).items()
                    if not _reassigned(src, name, (fn[0], close), body)
                },
            }
        _scan(
            src,
            braces,
            fn[0] + 1,
            close,
            sub,
            block=True,
            hops=hops - 1,
            anchor=None,
            shadow=scope,
            deferred=deferred or single,
        )
        acc.via.add("call")
    elif len(chain) == 2 and chain[1][0] == "prop":
        if len(ident) == 1:
            return None
        obj, target, where, hop_deferred = None, ident, at, deferred
        for _ in range(_MAX_HOPS):
            v = _binding_value(src, braces, target, where, deferred=hop_deferred)
            if v is None:
                break
            close_v = braces.pairs.get(v)
            if close_v is not None:
                obj = (v, src[v : close_v + 1])
                break
            alias = re.match(_IDENT + r"(?=[;,)\s])", src[v : v + 64])
            if not alias:
                break
            hop_deferred = hop_deferred and braces.enclosing(v) is not None
            target, where = alias.group(0), v
        if obj is None:
            return None
        found = _eval_field(
            src,
            braces,
            obj[0],
            chain[1][1],
            sub,
            hops=hops - 1,
            anchor=None,
            shadow=shadow if braces.enclosing(obj[0] - 1) is not None else NO_SCOPE,
        )
        if found is None:
            return None
        acc.via.add("constant")
    else:
        return None
    acc.via |= sub.via
    acc.unresolved += sub.unresolved
    return sub.variants or None


def _eval_field(
    src: str,
    braces: BraceMap,
    open_i: int,
    key: str,
    acc: _Values,
    *,
    hops: int = _MAX_HOPS,
    anchor: int | None = None,
    methods: bool = False,
    shadow: Scope = NO_SCOPE,
) -> str | None:
    entry = _object_fields(src, braces, open_i, methods=methods).get(key)
    if entry is None:
        return None
    kind, pos = entry
    if kind in ("getter", "method"):
        if kind == "method":
            acc.via.add("call")
        close = braces.pairs.get(pos)
        if close is None:
            return kind
        _scan(
            src,
            braces,
            pos + 1,
            close,
            acc,
            block=True,
            hops=hops,
            anchor=anchor,
            shadow={**shadow, **_params_before(src, braces, pos)},
            deferred=True,
        )
        return kind
    close = braces.pairs.get(open_i, len(src))
    _scan(
        src,
        braces,
        pos,
        close,
        acc,
        block=False,
        hops=hops,
        anchor=anchor,
        shadow=shadow,
    )
    return "value"


def resolve_field(
    src: str,
    braces: BraceMap,
    open_i: int,
    key: str,
    anchor: int | None = None,
    *,
    methods: bool = False,
) -> dict[str, Any] | None:
    """Statically resolve one string field of an object literal.

    Returns None when the object has no such field. Otherwise `value` is the
    fallthrough variant (the else branch of a ternary, the last `return` of a
    getter), which is what a default session shows; `variants` lists every
    alternative when there is more than one; `source` names the form:
    literal, template (a runtime substitution rendered as an ellipsis),
    constant, call, getter, arrow, or unresolved. With `methods`, a method
    (`description(){return x}`) is read like a getter and labeled `call`.
    """
    acc = _Values()
    try:
        form = _eval_field(
            src, braces, open_i, key, acc, anchor=anchor, methods=methods
        )
    except (ValueError, IndexError, RecursionError):
        form, acc = "value", _Values()
    if form is None:
        return None
    if not acc.variants:
        source = "unresolved"
    elif form == "getter":
        source = "getter"
    else:
        source = next(
            (s for s in ("arrow", "call", "constant", "template") if s in acc.via),
            "literal",
        )
    out: dict[str, Any] = {
        "value": acc.variants[-1] if acc.variants else None,
        "source": source,
    }
    if len(acc.variants) > 1:
        out["variants"] = acc.variants
    return out


def _apply_field(
    rec: dict[str, Any], key: str, resolved: dict[str, Any] | None
) -> None:
    rec[key] = resolved["value"] if resolved else None
    rec[f"{key}_source"] = resolved["source"] if resolved else "absent"
    if resolved and "variants" in resolved:
        rec[f"{key}_variants"] = resolved["variants"]


_TYPE_RE = re.compile(r'type:"(local|local-jsx|prompt)"')
_NAME_RE = re.compile(r"(?:^|[,{])name:" + _STR)
_NAME_IDENT_RE = re.compile(r"(?:^\{|,)name:([A-Za-z_$][A-Za-z0-9_$]*)(?=[,}])")
_UFN_RE = re.compile(r"userFacingName\(\)\{return" + _STR)
_ALIAS_RE = re.compile(r"aliases:\[([^\]]*)\]")
_NAME_OK = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9:_-]{0,40}")

INTERNAL_NAMES = {
    "mcp__",
    "workflow-launch-exec",
    "pro-trial-expired",
    "rate-limit-options",
    "stub",
}


def extract_builtin_commands(src: str, braces: BraceMap) -> dict[str, dict[str, Any]]:
    """Built-in CLI commands, keyed by name.

    Each command is a small object literal carrying `type` and `name`. The
    enclosing object is resolved by brace depth, then its own fields are read,
    so an adjacent command's description cannot bleed in.
    """
    literals: list[tuple[re.Match[str], int, str]] = []
    for m in _TYPE_RE.finditer(src):
        enc = braces.enclosing(m.start())
        if not enc:
            continue
        open_i, close_i = enc
        if close_i - open_i > 4000:
            continue
        literals.append((m, open_i, src[open_i : close_i + 1]))

    idents = {
        c.group(1)
        for _, _, body in literals
        if not _NAME_RE.search(body)
        for c in [_NAME_IDENT_RE.search(body)]
        if c and len(c.group(1)) > 1
    }
    index = build_const_index(src, idents)

    out: dict[str, dict[str, Any]] = {}
    for m, open_i, body in literals:
        nm = _NAME_RE.search(body) or _UFN_RE.search(body)
        if nm:
            name = _unescape(nm.group(1))
        else:
            c = _NAME_IDENT_RE.search(body)
            if not c or c.group(1) not in idents:
                continue
            name = resolve_name_ident(src, braces, c.group(1), open_i, index)
        if not name or not _NAME_OK.fullmatch(name):
            continue
        aliases = _read_aliases(body)
        rec = {
            "name": name,
            "source": "builtin",
            "type": m.group(1),
            "aliases": aliases,
            "hidden": "isHidden" in body,
            "gated": "isEnabled" in body,
            "internal": name in INTERNAL_NAMES,
        }
        _apply_field(
            rec, "description", resolve_field(src, braces, open_i, "description")
        )
        rec["description"] = rec["description"] or ""
        _apply_field(
            rec, "argument_hint", resolve_field(src, braces, open_i, "argumentHint")
        )
        rec.update(read_invocation_fields(body))
        origin = resolve_field(src, braces, open_i, "source")
        rec.update(command_invocability(rec, origin["value"] if origin else None))
        prev = out.get(name)
        if prev is None or (not prev["description"] and rec["description"]):
            if prev is not None:
                rec["aliases"] = sorted(set(prev["aliases"]) | set(aliases))
            out[name] = rec
        elif aliases:
            prev["aliases"] = sorted(set(prev["aliases"]) | set(aliases))
    return out


def command_invocability(rec: dict[str, Any], origin: str | None) -> dict[str, Any]:
    """Who can invoke a built-in command, as far as the bundle decides it.

    The Skill tool admits a command only when it is `type:"prompt"`, not
    `disableModelInvocation`, and (for a built-in) declares `source:"builtin"`;
    `local` and `local-jsx` commands never reach it. A function-valued field
    is decided at runtime, so it reads null rather than a guess. A per-machine
    skill override in settings can still turn a command off; that is config,
    not the bundle, and is not read here.
    """
    flag_driven = set(rec.get("flag_driven") or [])
    user = None if "user_invocable" in flag_driven else rec.get("user_invocable", True)
    if rec["type"] != "prompt":
        model: bool | None = False
    elif "disable_model_invocation" in flag_driven:
        model = None
    elif rec.get("disable_model_invocation"):
        model = False
    elif origin == "builtin":
        model = True
    else:
        model = None
    return {"user_invocable": user, "model_invocable": model}


def skill_invocability(rec: dict[str, Any]) -> dict[str, Any]:
    """Who can invoke a bundled skill: `userInvocable` defaults true and
    `disableModelInvocation` false in the bundled registrar; a function-valued
    field becomes a runtime getter and reads null."""
    flag_driven = set(rec.get("flag_driven") or [])
    user = None if "user_invocable" in flag_driven else rec.get("user_invocable", True)
    if "disable_model_invocation" in flag_driven:
        model = None
    else:
        model = not rec.get("disable_model_invocation", False)
    return {"user_invocable": user, "model_invocable": model}


def _read_aliases(body: str) -> list[str]:
    m = _ALIAS_RE.search(body)
    if not m:
        return []
    return re.findall(r'"([^"]+)"', m.group(1))


_IDENT = r"[A-Za-z_$][A-Za-z0-9_$]*"
_CANARY_REGISTRATION = r'\(\{name:"doctor",aliases:\["checkup"\]'


def discover_registrar_route(
    src: str, export_name: str
) -> tuple[str | None, str | None]:
    """Resolve a minified registrar function, and say which route resolved it.

    Minified identifiers are regenerated every release, so hardcoding one dates
    the script immediately. Three routes, tried in order, each keyed on
    something the bundle keeps readable:

      export-map   the CJS getter `registerBundledSkill:()=>xu`
      esm-export   the ESM export list `xu as registerBundledSkill`
      canary       the callee immediately preceding the `doctor` registration
                   (only for the bundled-skill registrar)

    Returns (identifier, route), or (None, None) when no route resolves.
    """
    m = re.search(re.escape(export_name) + r":\(\)=>(" + _IDENT + ")", src)
    if m:
        return m.group(1), "export-map"
    m = re.search(r"\b(" + _IDENT + r") as " + re.escape(export_name) + r"\b", src)
    if m:
        return m.group(1), "esm-export"
    if export_name == "registerBundledSkill":
        m = re.search(r"\b(" + _IDENT + r")" + _CANARY_REGISTRATION, src)
        if m:
            return m.group(1), "canary"
    return None, None


def discover_registrar(src: str, export_name: str) -> str | None:
    return discover_registrar_route(src, export_name)[0]


_KEBAB_BINDING_RE = re.compile(
    r"\b(" + _IDENT + r')\s*=\s*"([a-z][a-z0-9]*(?:-[a-z0-9]+)*)"'
)


def build_const_index(
    src: str, idents: set[str] | None = None, value_re: str | None = None
) -> dict[str, list[tuple[int, str]]]:
    """Every `ident="kebab-case"` binding, keyed by identifier, in source order.

    Several bundled skills are registered as `xu({name:gme,...})` where `gme`
    is a hoisted constant, so a literal-only scan silently misses them. The
    positions are kept because a name is resolved by locality, never by a
    single global value: the same identifier is bound to other strings in
    unrelated modules, and in the bytecode layout the real binding sits
    megabytes ahead of the registration. Passing the identifiers that need
    resolving narrows the scan to those names, which is a fraction of the cost
    of indexing every binding in a 37 MB source.
    """
    value = value_re or r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*"
    if idents is not None:
        if not idents:
            return {}
        pattern = re.compile(
            r"(?<![\w$])("
            + "|".join(re.escape(i) for i in sorted(idents, key=len, reverse=True))
            + r')\s*=\s*"('
            + value
            + r')"'
        )
    elif value_re:
        pattern = re.compile(r"(?<![\w$])(" + _IDENT + r')\s*=\s*"(' + value + r')"')
    else:
        pattern = _KEBAB_BINDING_RE
    index: dict[str, list[tuple[int, str]]] = {}
    for m in pattern.finditer(src):
        index.setdefault(m.group(1), []).append((m.start(), m.group(2)))
    return index


def resolve_name_ident(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    index: dict[str, list[tuple[int, str]]],
) -> str | None:
    """Resolve a registration's name identifier by its nearest preceding binding.

    Locality rule, stated exactly: the binding is the nearest `ident="..."`
    before the registration; a farther binding never wins over a nearer one,
    which is what keeps an unrelated module's `oO="ehrpd"` from shadowing the
    real `oO="artifact-design"` bound closer in. A single-character identifier
    is trusted only when that nearest binding lies within
    `SHORT_IDENT_LOCALITY_BYTES`, because such names are function-local and a
    far binding belongs to some other function. No preceding binding at all is
    unresolved, never guessed. The candidate must also pass `_scoped_constant`.
    """
    bindings = index.get(ident)
    if not bindings:
        return None
    k = bisect.bisect_left(bindings, (at, "")) - 1
    if k < 0:
        return None
    pos, value = bindings[k]
    if len(ident) == 1 and at - pos > SHORT_IDENT_LOCALITY_BYTES:
        return None
    return _scoped_constant(src, braces, ident, at, value)


_CONST_VALUE_RE = re.compile(_STR + r"(?=[ \t]*(?:[,;)}\n]|\Z))")


def _scoped_constant(
    src: str, braces: BraceMap, ident: str, at: int, candidate: str
) -> str | None:
    """`candidate` when the binding the read of `ident` at `at` sees, under
    the module and scope rule of `_binding_value`, is that string constant.

    A constant index holds only string bindings, so its nearest entry can be
    an unrelated one far behind a nearer binding to a conditional or a call
    (`Vt=$t?smt(e):e`), or one in another module. Either way the read's
    value is not that constant, and the name stays unresolved.
    """
    try:
        v = _binding_value(src, braces, ident, at, window=SHORT_IDENT_LOCALITY_BYTES)
    except (ValueError, IndexError, RecursionError):
        return None
    m = _CONST_VALUE_RE.match(src, v) if v is not None else None
    return candidate if m and _unescape(m.group(1)) == candidate else None


def _nearest_binding(src: str, ident: str, at: int) -> int | None:
    lo = max(0, at - SHORT_IDENT_LOCALITY_BYTES) if len(ident) == 1 else 0
    if _PARSER is not None:
        resolved = _parsed_candidates(src, ident, at, _binding_pattern)
        if resolved is None:
            return None
        sites, imported = resolved
        if imported:
            top = [m for m, is_top in sites if is_top]
            return top[0].end() if len(top) == 1 and len(ident) > 1 else None
        before = [m for m, _ in sites if lo <= m.start() < at]
        return before[-1].end() if before else None
    last = None
    for m in _binding_pattern(ident).finditer(src, lo, at):
        last = m
    return last.end() if last else None


def _resolve_object(
    src: str, braces: BraceMap, ident: str, at: int, hops: int = 4
) -> tuple[int, str] | None:
    for _ in range(hops):
        v = _nearest_binding(src, ident, at)
        if v is None:
            return None
        if src.startswith("{", v):
            close = braces.pairs.get(v)
            return None if close is None else (v, src[v : close + 1])
        alias = re.match(_IDENT + r"(?=[;,)\s])", src[v : v + 64])
        if not alias:
            return None
        ident, at = alias.group(0), v
    return None


def _argument_object(
    src: str, braces: BraceMap, ident: str, at: int
) -> tuple[int, str] | Literal[False] | None:
    body = _function_block(src, braces, at)
    if body is None:
        return None
    head_lo = max(0, body[0] - 256)
    head = re.compile(r"function\s+(" + _IDENT + r")\s*\(([^()]*)\)\s*\Z").search(
        src[head_lo : body[0]]
    )
    params = [p.strip() for p in head.group(2).split(",")] if head else []
    if ident not in params:
        return None
    name = re.escape(ident)
    if re.search(
        r"(?<![\w$.])" + name + r"\s*[-+*/%&|^?]*=(?![=>])",
        _mask_strings(src[body[0] : at]),
    ):
        return False
    fn, k = head.group(1), params.index(ident)
    lo, hi = _chunk_span(src, at)
    refs = {lo + m.start() for m in _name_re(fn).finditer(_mask_strings(src[lo:hi]))}
    calls = refs - {head_lo + head.start(1)}
    call = min(calls) if len(calls) == 1 else -1
    if len(refs) != 2 or not src.startswith("(", call + len(fn)):
        return False
    try:
        starts = _split_args(src, braces, call + len(fn) + 1)
    except ValueError:
        return False
    arg_re = re.compile(_IDENT + r"(?=\s*[,)])")
    arg = arg_re.match(src, starts[k]) if k < len(starts) else None
    if arg is None:
        return False
    try:
        v = _binding_value(
            src, braces, arg.group(0), call, window=SHORT_IDENT_LOCALITY_BYTES
        )
    except (ValueError, IndexError, RecursionError):
        return False
    close = braces.pairs.get(v) if v is not None else None
    return False if close is None else (v, src[v : close + 1])


def _resolve_descriptor_name(
    src: str, braces: BraceMap, ident: str, at: int
) -> tuple[str, int] | None:
    obj = _argument_object(src, braces, ident, at)
    if obj is None:
        obj = _resolve_object(src, braces, ident, at)
    elif obj is False:
        return None
    if obj is None:
        return None
    open_i, body = obj
    m = re.search(r"(?:^\{|,)name:(?:" + _STR + r"|(" + _IDENT + r")\b)", body)
    if not m:
        return None
    if m.group(1) is not None:
        return _unescape(m.group(1)), open_i
    v = _nearest_binding(src, m.group(2), open_i)
    lit = re.match(_STR, src[v : v + 256]) if v is not None else None
    return (_unescape(lit.group(1)), open_i) if lit else None


def _object_name(src: str, braces: BraceMap, open_i: int) -> str | None:
    """The string a descriptor object's own `name` field holds: a literal, or
    a constant read through `_binding_value`, which follows a module import,
    across up to three aliases (`Ln=l4`, with `l4="ship-local"` imported)."""
    close = braces.pairs.get(open_i)
    if close is None:
        return None
    fields = _object_fields(src, braces, open_i)
    if "name" not in fields:
        return None
    kind, text = _name_expr(src, fields, "name")
    if kind == "literal":
        return text
    if kind != "ident" or not text:
        return None
    at = open_i
    for _ in range(4):
        try:
            v = _binding_value(src, braces, text, at, window=SHORT_IDENT_LOCALITY_BYTES)
        except (ValueError, IndexError, RecursionError):
            return None
        if v is None:
            return None
        if m := _CONST_VALUE_RE.match(src, v):
            return _unescape(m.group(1))
        alias = re.compile(_IDENT + r"(?=\s*[,;\n])").match(src, v)
        if alias is None:
            return None
        text, at = alias.group(0), v
    return None


def _top_level_params(text: str) -> list[str]:
    out, depth, start = [], 0, 0
    for i, ch in enumerate(text):
        if ch in "{[":
            depth += 1
        elif ch in "}]":
            depth -= 1
        elif ch == "," and depth == 0:
            out.append(text[start:i].strip())
            start = i + 1
    out.append(text[start:].strip())
    return out


def _wrapper_registrations(
    src: str, braces: BraceMap, ident: str, member: bool, at: int
) -> list[tuple[str, int, bool]] | None:
    """Registrations a wrapper makes for each of its callers.

    A registrar call inside `function a(t){Mu({name:t.name,...})}` or
    `function yr({name:e,...},l){Mu({name:e,...})}` takes its name from the
    descriptor each caller passes. Every call of the wrapper in its module is
    read: the argument in the descriptor's position is an object literal or
    an identifier bound to one, and its `name` field is the skill's name. One
    record per call. Any call that cannot be read, or the wrapper passed by
    reference, leaves the whole registration unresolved, never a partial list.
    The third item says whether the registration spreads the descriptor
    (`...h` or `...t`), so the caller's own fields reach it.
    """
    body = _function_block(src, braces, at)
    if body is None:
        return None
    head_lo = max(0, body[0] - 512)
    head = re.compile(r"function\s+(" + _IDENT + r")\s*\(([^()]*)\)\s*\Z").search(
        src[head_lo : body[0]]
    )
    if head is None:
        return None
    params = _top_level_params(head.group(2))
    if member:
        k = params.index(ident) if ident in params else -1
    else:
        named = re.compile(r"(?:^\{|,)\s*name\s*:\s*" + re.escape(ident) + r"\s*[,}=]")
        k = next(
            (i for i, p in enumerate(params) if p.startswith("{") and named.search(p)),
            -1,
        )
    if k < 0 or re.search(
        r"(?<![\w$.])" + re.escape(ident) + r"\s*[-+*/%&|^?]*=(?![=>])",
        _mask_strings(src[body[0] : at]),
    ):
        return None
    rest = ident if member else None
    if not member:
        tail = re.search(r"\.\.\.\s*(" + _IDENT + r")\s*\}\s*(?:=[^,]*)?$", params[k])
        rest = tail.group(1) if tail else None
    reg_open = src.find("{", at)
    reg_close = braces.pairs.get(reg_open)
    spread = bool(
        rest
        and reg_close is not None
        and re.search(
            r"\.\.\." + re.escape(rest) + r"(?![\w$])", src[reg_open:reg_close]
        )
    )
    fn = head.group(1)
    lo, hi = _chunk_span(src, at)
    defined_at = head_lo + head.start(1)
    calls = sorted(
        lo + m.start()
        for m in _name_re(fn).finditer(_mask_strings(src[lo:hi]))
        if lo + m.start() != defined_at
    )
    out: list[tuple[str, int, bool]] = []
    for call in calls:
        if not src.startswith("(", call + len(fn)):
            return None
        try:
            starts = _split_args(src, braces, call + len(fn) + 1)
        except ValueError:
            return None
        if k >= len(starts):
            return None
        s = starts[k]
        if not src.startswith("{", s):
            arg = re.compile(_IDENT + r"(?=\s*[,)])").match(src, s)
            if arg is None:
                return None
            try:
                s = _binding_value(
                    src, braces, arg.group(0), call, window=SHORT_IDENT_LOCALITY_BYTES
                )
            except (ValueError, IndexError, RecursionError):
                return None
            if s is None or not src.startswith("{", s):
                return None
        name = _object_name(src, braces, s)
        if name is None or not _NAME_OK.fullmatch(name):
            return None
        out.append((name, s, spread))
    return out or None


def _factory_registration(
    src: str, braces: BraceMap, factory: str, at: int
) -> tuple[str, int] | None:
    """The descriptor a registrar call such as `Mu(QMd(n))` receives: the one
    object literal with a `name` field at the top level of the factory's body,
    and only when it is the value the body returns: the last operand of a
    top-level `return` (`return ...,{name:"claude-api",...}`). None otherwise."""
    found = _function_body(src, braces, factory, at)
    if found is None:
        return None
    body_open = found[0]
    close = braces.pairs.get(body_open)
    if close is None:
        return None
    objs = [
        m.start()
        for m in re.compile(r"\{name:").finditer(src, body_open + 1, close)
        if braces.enclosing(m.start() - 1) == (body_open, close)
    ]
    if len(objs) != 1 or not _returned_last(src, braces, body_open, objs[0]):
        return None
    name = _object_name(src, braces, objs[0])
    return (name, objs[0]) if name and _NAME_OK.fullmatch(name) else None


def _returned_last(src: str, braces: BraceMap, body_open: int, obj: int) -> bool:
    """Whether the object at `obj` is the last operand of a `return` statement
    at the top level of the function body opened at `body_open`."""
    stmt, depth, i = body_open + 1, 0, body_open + 1
    while i < obj:
        ch = src[i]
        if ch in _QUOTES:
            i = _read_literal(src, i, obj)[1]
            continue
        if ch == "{" and i in braces.pairs:
            i = braces.pairs[i] + 1
            continue
        if ch in "([":
            depth += 1
        elif ch in ")]":
            depth -= 1
        elif ch == ";" and depth == 0:
            stmt = i + 1
        i += 1
    if depth != 0 or not re.match(r"\s*return\b", src[stmt:obj]):
        return False
    after = _skip_ws(src, braces.pairs[obj] + 1, len(src))
    return src.startswith((";", "}"), after)


_ROSTER_HEAD_RE = re.compile(
    r"for\(\s*(?:let|const|var)\s*\{(?P<pattern>[^{}]*)\}\s*of\s*(?P<table>"
    + _IDENT
    + r")\s*\)\s*\{?\s*$"
)


def _resolve_roster(
    src: str, braces: BraceMap, call_start: int
) -> tuple[str, dict[str, str], list[str]] | None:
    pre = src[max(0, call_start - 300) : call_start]
    head = _ROSTER_HEAD_RE.search(pre)
    if not head:
        return None
    var_to_key: dict[str, str] = {}
    for part in head.group("pattern").split(","):
        key, _, var = part.strip().partition(":")
        if not re.fullmatch(_IDENT, key) or (var and not re.fullmatch(_IDENT, var)):
            return None
        var_to_key[var or key] = key
    table = head.group("table")
    v = _nearest_binding(src, table, call_start - len(pre) + head.start())
    if v is None or not src.startswith("[", v):
        return None
    rows: list[str] = []
    i = v + 1
    while True:
        while i < len(src) and src[i] in " \t\r\n,":
            i += 1
        if src.startswith("]", i):
            return table, var_to_key, rows
        close = braces.pairs.get(i) if src.startswith("{", i) else None
        if close is None:
            return None
        rows.append(src[i : close + 1])
        i = close + 1


def _row_field(row: str, key: str) -> str | None:
    m = re.search(r"(?:^\{|,)" + re.escape(key) + ":" + _STR, row)
    return _unescape(m.group(1)) if m else None


_FOR_HEAD_RE = re.compile(r"for\((?P<head>[^()]*)\)\s*\{?\s*$")
_INVOCATION_FIELDS: tuple[tuple[str, str], ...] = (
    ("user_invocable", "userInvocable"),
    ("disable_model_invocation", "disableModelInvocation"),
    ("terminal_oriented", "terminalOriented"),
    ("survives_kill_switch", "survivesBundledKillSwitch"),
)


def _is_loop_registration(src: str, call_start: int, ident: str) -> bool:
    pre = src[max(0, call_start - 300) : call_start]
    m = _FOR_HEAD_RE.search(pre)
    if not m:
        return False
    head = m.group("head")
    return bool(
        re.search(r"\bof\b", head) and re.search(r"\b" + re.escape(ident) + r"\b", head)
    )


def read_invocation_fields(body: str) -> dict[str, Any]:
    """The invocation-control fields a registration carries, when present.

    `!0` is true and `!1` false in the minified source. A function-valued
    field (`disableModelInvocation:()=>...`) is recorded as true with
    `flag_driven`, matching the binary's own serializer, which treats any
    function as disabled.
    """
    out: dict[str, Any] = {}
    for key, field_name in _INVOCATION_FIELDS:
        m = re.search(
            r"\b" + field_name + r":(!0|!1|\(\)=>|function\b|[A-Za-z_$])", body
        )
        if not m:
            continue
        token = m.group(1)
        if token == "!0":
            out[key] = True
        elif token == "!1":
            out[key] = False
        else:
            out[key] = True
            out.setdefault("flag_driven", []).append(key)
    return out


def extract_bundled_skills(
    src: str, braces: BraceMap
) -> tuple[dict[str, Any], dict[str, Any]]:
    """Bundled skills, keyed by name, plus notes about resolution.

    Each registration's fields are bound to its own `{...}` via the brace map,
    for the same reason command extraction is: registrations sit flush against
    one another, so a fixed-width window around one silently adopts the next
    one's description or aliases whenever a field is absent.

    Two distinct registrations sharing one name are both kept, as a list under
    that name with a `collision` note, never merged and never last-writer-wins:
    a consumer deciding a per-registration property such as model
    invocability would otherwise read whichever the bundle happened to place
    last.
    """
    notes: dict[str, Any] = {}
    fn, route = discover_registrar_route(src, "registerBundledSkill")
    notes["registrar"] = fn
    notes["registrar_route"] = route
    if not fn:
        notes["error"] = "registerBundledSkill export not found - build layout changed"
        return {}, notes
    homes = [
        lo
        for lo, local in _export_index(src).get("registerBundledSkill", [])
        if local == fn
    ]
    home = homes[0] if homes else 0

    calls: list[tuple[int, int, str, re.Match[str]]] = []
    unbounded = 0
    same_ident_calls = 0
    name_re = re.compile(
        r"\bname:(?:" + _STR + r"|(" + _IDENT + r")(\.name\b)?|(`[^`]*`))"
    )
    for m in re.finditer(r"(?<![\w$.])" + re.escape(fn) + r"\(\{", src):
        open_i = m.end() - 1
        close_i = braces.pairs.get(open_i)
        if close_i is None:
            unbounded += 1
            continue
        body = src[open_i : close_i + 1]
        nm = name_re.search(body)
        if not nm:
            same_ident_calls += 1
            continue
        calls.append((m.start(), open_i, body, nm))

    idents = {nm.group(2) for *_, nm in calls if nm.group(2) and not nm.group(3)}
    index = build_const_index(src, idents)
    out: dict[str, Any] = {}
    unresolved: list[str] = []
    dynamic_rosters = 0
    dynamic_patterns: list[str] = []
    rosters: dict[str, int] = {}
    seen = 0
    resolved_calls = 0
    collisions: list[str] = []

    def add(rec: dict[str, Any]) -> None:
        name = rec["name"]
        prev = out.get(name)
        if prev is None:
            out[name] = rec
            return
        existing = registrations_of(prev)
        if any(_same_registration(e, rec) for e in existing):
            return
        for e in existing:
            e["collision"] = True
        rec["collision"] = True
        out[name] = [*existing, rec]
        if name not in collisions:
            collisions.append(name)

    for call_start, open_i, body, nm in calls:
        seen += 1
        descriptor: int | None = None
        if nm.group(1) is not None:
            name = _unescape(nm.group(1))
        elif nm.group(4) is not None or _is_loop_registration(
            src, call_start, nm.group(2)
        ):
            roster = _resolve_roster(src, braces, call_start)
            rows = _roster_records(src, braces, open_i, nm, roster) if roster else None
            if roster is None or rows is None:
                dynamic_rosters += 1
                dynamic_patterns.append(
                    nm.group(4) or f"for(... of ...) over {nm.group(2)}"
                )
                continue
            resolved_calls += 1
            rosters[roster[0]] = len(rows)
            for rec in rows:
                add(rec)
            continue
        else:
            member = nm.group(3) is not None
            if member:
                found = _resolve_descriptor_name(src, braces, nm.group(2), call_start)
            else:
                ident_name = resolve_name_ident(
                    src, braces, nm.group(2), call_start, index
                )
                found = None if ident_name is None else (ident_name, None)
            if found is None:
                fanned = _wrapper_registrations(
                    src, braces, nm.group(2), member, call_start
                )
                if fanned is None:
                    unresolved.append(nm.group(2) + (".name" if member else ""))
                    continue
                resolved_calls += 1
                for name, descriptor, spread in fanned:
                    add(
                        _skill_record(
                            src, braces, name, open_i, descriptor, spread=spread
                        )
                    )
                continue
            name, descriptor = found
        resolved_calls += 1
        add(_skill_record(src, braces, name, open_i, descriptor))

    for m in re.finditer(
        r"(?<![\w$.])" + re.escape(fn) + r"\((" + _IDENT + r")\(", src
    ):
        lo, hi = _chunk_span(src, m.start())
        if lo != home and re.search(
            r"function\s+"
            + re.escape(fn)
            + r"\s*\(|(?<![\w$.])"
            + re.escape(fn)
            + r"\s*=(?![=>])",
            src[lo:hi],
        ):
            continue
        seen += 1
        got = _factory_registration(src, braces, m.group(1), m.start())
        if got is None:
            unresolved.append(m.group(1) + "(...)")
            continue
        resolved_calls += 1
        add(_skill_record(src, braces, got[0], got[1]))

    notes["registrations_seen"] = seen
    notes["resolved"] = resolved_calls
    if rosters:
        notes["rosters_resolved"] = rosters
    if unresolved:
        notes["unresolved_dynamic_names"] = sorted(set(unresolved))
    if dynamic_rosters:
        notes["dynamic_roster"] = dynamic_rosters
        notes["dynamic_roster_patterns"] = dynamic_patterns
    if unbounded:
        notes["unbounded_registrations"] = unbounded
    if same_ident_calls:
        notes["same_identifier_calls_skipped"] = same_ident_calls
    if collisions:
        notes["collisions"] = sorted(collisions)
    return out, notes


def _skill_record(
    src: str,
    braces: BraceMap,
    name: str,
    open_i: int,
    descriptor: int | None = None,
    row: dict[str, str | None] | None = None,
    *,
    spread: bool = False,
) -> dict[str, Any]:
    """One skill's record. With `spread`, the registration spreads the
    descriptor at `descriptor` into itself, so the descriptor's aliases,
    visibility and invocation fields apply wherever the registration's own
    literal does not set them."""
    close = braces.pairs[open_i]
    body = src[open_i : close + 1]
    carried = ""
    if spread and descriptor is not None and descriptor in braces.pairs:
        carried = src[descriptor : braces.pairs[descriptor] + 1]
    rec: dict[str, Any] = {
        "name": name,
        "source": "bundled-skill",
        "aliases": _read_aliases(body) or (_read_aliases(carried) if carried else []),
        "gated": "isEnabled" in body or "isEnabled" in carried,
        "hidden": "isHidden" in body or "isHidden" in carried,
    }

    def field_of(key: str) -> dict[str, Any] | None:
        if row:
            m = re.search(r"(?:^\{|,)" + key + r":(" + _IDENT + r")(?=[,}])", body)
            if m and m.group(1) in row:
                value = row[m.group(1)]
                return {"value": value, "source": "roster"} if value else None
        found = resolve_field(src, braces, open_i, key)
        if (found is None or found["value"] is None) and descriptor is not None:
            found = resolve_field(src, braces, descriptor, key) or found
        return found

    desc = field_of("description")
    menu = field_of("menuDescription")
    if (desc is None or desc["value"] is None) and menu and menu["value"]:
        desc = menu
    _apply_field(rec, "description", desc)
    rec["description"] = rec["description"] or ""
    if menu and menu["value"]:
        rec["menu_description"] = menu["value"]
    _apply_field(rec, "argument_hint", field_of("argumentHint"))
    fields = read_invocation_fields(carried) if carried else {}
    own = read_invocation_fields(body)
    flagged = [k for k in fields.get("flag_driven", []) if k not in own] + own.get(
        "flag_driven", []
    )
    fields.update(own)
    fields.pop("flag_driven", None)
    if flagged:
        fields["flag_driven"] = flagged
    rec.update(fields)
    rec.update(skill_invocability(rec))
    return rec


def _roster_records(
    src: str,
    braces: BraceMap,
    open_i: int,
    nm: re.Match[str],
    roster: tuple[str, dict[str, str], list[str]],
) -> list[dict[str, Any]] | None:
    _, var_to_key, rows = roster
    template = nm.group(4)
    out: list[dict[str, Any]] = []
    for row in rows:
        values = {var: _row_field(row, key) for var, key in var_to_key.items()}
        if template:
            parts = re.split(r"\$\{(" + _IDENT + r")\}", template[1:-1])
            if any(values.get(v) is None for v in parts[1::2]):
                return None
            name = "".join(
                p if k % 2 == 0 else str(values[p]) for k, p in enumerate(parts)
            )
        else:
            name = values.get(nm.group(2)) or ""
        if not _NAME_OK.fullmatch(name):
            return None
        out.append(_skill_record(src, braces, name, open_i, row=values))
    return out


_REGISTRATION_IDENTITY = (
    "description",
    "argument_hint",
    "aliases",
    "gated",
    "hidden",
    "flag_driven",
) + tuple(k for k, _ in _INVOCATION_FIELDS)


def _same_registration(a: dict[str, Any], b: dict[str, Any]) -> bool:
    return all(a.get(k) == b.get(k) for k in _REGISTRATION_IDENTITY)


_PLUGIN_NAME_RE = re.compile(r'(?<![\w$])pluginName:"([a-z0-9-]+)"')


def extract_plugin_backed(src: str, braces: BraceMap) -> dict[str, str]:
    """Commands the build registers as plugin-backed (`pluginName`), keyed by
    the command name of the object literal that carries the field. The name
    is read by `resolve_field`, so a constant (`name:$gr`, imported from the
    module binding `$gr="security-review"`) resolves like a literal."""
    out: dict[str, str] = {}
    for m in _PLUGIN_NAME_RE.finditer(src):
        enc = braces.enclosing(m.start())
        if enc is None:
            continue
        name = resolve_field(src, braces, enc[0], "name")
        if name and name["value"] and _NAME_OK.fullmatch(name["value"]):
            out[name["value"]] = m.group(1)
    return out


_WORKFLOW_PUSH = ".bundledWorkflows.push("
_FUNC_HEAD_RE = re.compile(r"function\s+(" + _IDENT + r")\s*\(([^()]*)\)\s*\{")


def _split_args(src: str, braces: BraceMap, i: int) -> list[int]:
    n = len(src)
    starts = [_skip_ws(src, i, n)]
    depth = 0
    while i < n:
        ch = src[i]
        if ch in _QUOTES:
            i = _read_literal(src, i, n)[1]
            continue
        if ch == "{":
            close = braces.pairs.get(i)
            if close is None:
                raise ValueError("unmatched brace")
            i = close + 1
            continue
        if ch in "([":
            depth += 1
        elif ch in ")]":
            if depth == 0:
                return starts
            depth -= 1
        elif ch == "," and depth == 0:
            starts.append(_skip_ws(src, i + 1, n))
        i += 1
    raise ValueError("unterminated call")


def _workflow_registrars(
    src: str, braces: BraceMap
) -> dict[str, tuple[int | None, int | None]]:
    """Each function that pushes onto `bundledWorkflows`, with its argument layout.

    The registrar has no readable export name, so it is found by what it
    does: `function f(script,meta,opts){...bundledWorkflows.push({...meta,
    script, disableModelInvocation: opts?.disableModelInvocation})}`, or
    (2.1.333) `push({...meta,script,...opts})`. Returns the index of the first
    spread (meta) argument and of the options argument: the one read through
    `?.disableModelInvocation`, else the next spread parameter.
    """
    out: dict[str, tuple[int | None, int | None]] = {}
    for m in re.finditer(re.escape(_WORKFLOW_PUSH), src):
        heads = list(_FUNC_HEAD_RE.finditer(src, max(0, m.start() - 400), m.start()))
        if not heads:
            continue
        head = heads[-1]
        params = [p.strip() for p in head.group(2).split(",")]
        close = braces.pairs.get(m.end())
        tail = src[m.end() : close if close is not None else m.end() + 400]
        spreads = [
            params.index(s)
            for s in re.findall(r"\.\.\.(" + _IDENT + r")", tail)
            if s in params
        ]
        opts = re.search(r"(" + _IDENT + r")\?\.disableModelInvocation", tail)
        if opts and opts.group(1) in params:
            opts_i: int | None = params.index(opts.group(1))
        else:
            opts_i = spreads[1] if len(spreads) > 1 else None
        out[head.group(1)] = (spreads[0] if spreads else None, opts_i)
    return out


def _array_titles(src: str, braces: BraceMap, ident: str, at: int) -> list[str] | None:
    v = _binding_value(src, braces, ident, at)
    if v is None or not src.startswith("[", v):
        return None
    titles: list[str] = []
    i = v + 1
    while True:
        i = _skip_ws(src, i, len(src))
        if src.startswith(",", i):
            i += 1
            continue
        if src.startswith("]", i):
            return titles
        close = braces.pairs.get(i) if src.startswith("{", i) else None
        if close is None:
            return None
        title = resolve_field(src, braces, i, "title")
        if title and title["value"]:
            titles.append(title["value"])
        i = close + 1


def extract_bundled_workflows(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Bundled workflows (`/deep-research`), keyed by name, plus resolution notes.

    A registration is `registrar(\\`<script>\\`,{name,description,whenToUse,
    phases},{disableModelInvocation})`. Its fields are resolved from the call
    site, never from the script text, whose own identifiers would shadow the
    real bindings under the nearest-preceding rule.
    """
    notes: dict[str, Any] = {"registrar": None, "registrar_route": None}
    registrars = _workflow_registrars(src, braces)
    if not registrars:
        notes["error"] = (
            "no function pushes onto bundledWorkflows - build layout changed"
        )
        return {}, notes
    callees = {r: r for r in registrars}
    for r in registrars:
        for alias in re.findall(r"\b" + re.escape(r) + r" as (" + _IDENT + r")\b", src):
            callees[alias] = r
    notes["registrar"] = sorted(registrars)
    notes["registrar_route"] = "push-site"

    out: dict[str, dict[str, Any]] = {}
    seen = 0
    unresolved: list[str] = []
    for callee, target in callees.items():
        meta_i, opts_i = registrars[target]
        for m in re.finditer(r"(?<![\w$.])" + re.escape(callee) + r"\(", src):
            at = m.start()
            if src[max(0, at - 9) : at].endswith("function "):
                continue
            seen += 1
            try:
                args = _split_args(src, braces, m.end())
            except (ValueError, IndexError):
                args = []
            meta = args[meta_i] if meta_i is not None and meta_i < len(args) else -1
            if meta >= 0 and not src.startswith("{", meta):
                ident = src[meta : _ident_end(src, meta)]
                obj = _resolve_object(src, braces, ident, at)
                meta = obj[0] if obj else -1

            def field(key: str) -> dict[str, Any] | None:
                return resolve_field(src, braces, meta, key, anchor=at)

            name = field("name") if meta >= 0 else None
            if not name or not name["value"] or not _NAME_OK.fullmatch(name["value"]):
                unresolved.append(f"{callee}(...) at {at}")
                continue
            rec: dict[str, Any] = {"name": name["value"], "source": "bundled-workflow"}
            _apply_field(rec, "description", field("description"))
            rec["description"] = rec["description"] or ""
            when = field("whenToUse")
            rec["when_to_use"] = when["value"] if when else None
            _apply_field(rec, "argument_hint", field("argumentHint"))
            phases = _object_fields(src, braces, meta).get("phases")
            if phases and phases[0] == "value" and src[phases[1]] in _ID_START:
                ident = src[phases[1] : _ident_end(src, phases[1])]
                rec["phases"] = _array_titles(src, braces, ident, at)
            rec.update(_workflow_invocation(src, braces, args, opts_i))
            out[rec["name"]] = rec
    notes["registrations_seen"] = seen
    notes["resolved"] = len(out)
    if unresolved:
        notes["unresolved"] = unresolved
    return out, notes


def _workflow_invocation(
    src: str, braces: BraceMap, args: list[int], opts_i: int | None
) -> dict[str, Any]:
    """Invocation fields of a workflow registration.

    A bundled workflow becomes a `type:"prompt"` command with no
    `userInvocable` field, so users can always type it. Its
    `disableModelInvocation` is a function the command loader calls at load
    time, which makes model invocability a runtime decision (null) unless the
    registration passes a constant.
    """
    rec: dict[str, Any] = {"user_invocable": True, "model_invocable": True}
    if opts_i is None or opts_i >= len(args) or not src.startswith("{", args[opts_i]):
        return rec
    entry = _object_fields(src, braces, args[opts_i]).get("disableModelInvocation")
    if entry is None:
        return rec
    token = src[entry[1] : entry[1] + 2]
    if entry[0] == "value" and token in ("!0", "!1"):
        rec["disable_model_invocation"] = token == "!0"
        rec["model_invocable"] = token == "!1"
    else:
        rec["disable_model_invocation"] = True
        rec["flag_driven"] = ["disable_model_invocation"]
        rec["model_invocable"] = None
    return rec


_PASCAL_RE = re.compile(r"[A-Z][A-Za-z0-9]*")
_NAME_EXPR_RE = re.compile(_STR + r"|(" + _IDENT + r")(\.[A-Za-z_$][\w$]*)?(?=\s*[,}])")
_BINDING_HEAD_RE = re.compile(r"(?<![\w$.])(" + _IDENT + r")\s*=\s*$")
_EXPORT_RE = re.compile(r"export\{([^{}]*)\}")
_ELEM_LITERAL_RE = re.compile(_STR + r"(?=\s*[,\]])")
_ELEM_SPREAD_RE = re.compile(r"\.\.\.(" + _IDENT + r")(?=\s*[,\]])")
_ELEM_IDENT_RE = re.compile(_IDENT + r"(?=\s*[,\]])")


def resolve_tool_ident(
    src: str,
    braces: BraceMap,
    ident: str,
    at: int,
    index: dict[str, list[tuple[int, str]]],
) -> str | None:
    """Resolve a tool-name identifier by its nearest preceding PascalCase binding.

    Tool names are PascalCase, and in the bytecode layout their constants sit
    megabytes ahead of use, with unrelated modules rebinding the same minified
    identifier in between (`no="SendMessage"`, then `no="column"`). The index
    holds only tool-shaped values; among them the nearest PascalCase binding
    wins, and a snake_case one is taken only when no PascalCase binding
    precedes. A single-character identifier keeps the usual locality limit,
    and the chosen value must pass `_scoped_constant`.
    """
    bindings = index.get(ident)
    if not bindings:
        return None
    before = bindings[: bisect.bisect_left(bindings, (at, ""))]
    if len(ident) == 1:
        before = [b for b in before if at - b[0] <= SHORT_IDENT_LOCALITY_BYTES]
    value = next(
        (v for _, v in reversed(before) if _PASCAL_RE.fullmatch(v)),
        before[-1][1] if before else None,
    )
    return None if value is None else _scoped_constant(src, braces, ident, at, value)


def _name_expr(
    src: str, fields: dict[str, tuple[str, int]], key: str
) -> tuple[str, str | None]:
    entry = fields.get(key)
    if entry is None or entry[0] != "value":
        return "expr", None
    m = _NAME_EXPR_RE.match(src, entry[1])
    if not m:
        return "expr", None
    if m.group(1) is not None:
        return "literal", _unescape(m.group(1))
    return ("member" if m.group(3) else "ident"), m.group(2)


def _literal_flag(
    src: str, fields: dict[str, tuple[str, int]], key: str, default: bool
) -> bool | None:
    entry = fields.get(key)
    if entry is None:
        return default
    if entry[0] == "value" and src.startswith(("!0", "!1"), entry[1]):
        return src.startswith("!0", entry[1])
    return None


def _array_names(
    src: str,
    braces: BraceMap,
    open_i: int,
    index: dict[str, list[tuple[int, str]]],
    at: int,
    hops: int = 2,
) -> tuple[list[str], bool]:
    names: list[str] = []
    complete = True
    for start in _split_args(src, braces, open_i + 1):
        if src.startswith("]", start):
            continue
        lit = _ELEM_LITERAL_RE.match(src, start)
        spread = _ELEM_SPREAD_RE.match(src, start)
        ident = _ELEM_IDENT_RE.match(src, start)
        if lit:
            names.append(_unescape(lit.group(1)))
        elif spread and hops > 0:
            v = _spread_array(src, braces, spread.group(1), start)
            if v is not None:
                more, ok = _array_names(src, braces, v, index, v, hops - 1)
                names.extend(more)
                complete = complete and ok
            else:
                complete = False
        elif ident and not spread:
            value = resolve_tool_ident(src, braces, ident.group(0), at, index)
            if value is None:
                complete = False
            else:
                names.append(value)
        else:
            complete = False
    return names, complete


def _tool_list(
    src: str,
    braces: BraceMap,
    open_i: int,
    fields: dict[str, tuple[str, int]],
    key: str,
    index: dict[str, list[tuple[int, str]]],
) -> tuple[list[str] | None, str]:
    """A subagent's tool list and how it was read: `literal`, `partial` (some
    element did not resolve; the list is a floor), `getter` (decided per
    session), `reference` (another object's field), or `absent`."""
    entry = fields.get(key)
    if entry is None:
        return None, "absent"
    if entry[0] != "value":
        return None, "getter"
    if not src.startswith("[", entry[1]):
        return None, "reference"
    try:
        names, complete = _array_names(src, braces, entry[1], index, open_i)
    except (ValueError, IndexError):
        return None, "partial"
    return names, "literal" if complete else "partial"


def _binding_ident(src: str, open_i: int) -> str | None:
    m = _BINDING_HEAD_RE.search(src, max(0, open_i - 80), open_i)
    return m.group(1) if m else None


def _export_names(src: str, ident: str, close_i: int) -> list[str]:
    """Names an `export{...}` gives `ident`.

    The chunk's closing export statement is always read. A one- or
    two-character identifier is chunk-local, so only that statement can
    speak for it; a longer one may be re-exported under another name by a
    later statement (`export{qHe}` then `export{qHe as CLAUDE_AGENT}`), so
    every export statement naming it is read.
    """
    statements = []
    first = _EXPORT_RE.search(src, close_i, close_i + 262_144)
    if first:
        statements.append(first.group(1))
    if len(ident) > 2:
        pattern = re.compile(
            r"export\{([^{}]*(?<![\w$])" + re.escape(ident) + r"(?![\w$])[^{}]*)\}"
        )
        statements.extend(m.group(1) for m in pattern.finditer(src))
    out: list[str] = []
    for statement in statements:
        for part in statement.split(","):
            local, _, exported = part.strip().partition(" as ")
            if local == ident and (exported or local) not in out:
                out.append(exported or local)
    return out


def _agent_roster(
    src: str, braces: BraceMap, refs: dict[str, str]
) -> tuple[dict[str, str], bool]:
    """Which built-in agents the default roster registers, and how.

    `refs` maps each identifier or export name an agent is reachable by to its
    agent name. The roster is the function whose array initializer holds a
    known agent and whose pushes add more: `let n=[GP];if(c)n.push(SL);...`.
    An agent in the initializer is `default`; one pushed is `conditional`
    (the push sits under a runtime condition). An agent loaded from another
    chunk is pushed through a destructured export (`{CLAUDE_AGENT:s}=...`).
    Returns (name -> status, roster found).
    """
    best: tuple[int, dict[str, str]] | None = None
    long_refs = {r: n for r, n in refs.items() if len(r) > 1}
    if not long_refs:
        return {}, False
    init_re = re.compile(r"(?<![\w$.])(" + _IDENT + r")=\[([^\[\]]*)\]")
    for m in init_re.finditer(src):
        elems = [e.strip() for e in m.group(2).split(",") if e.strip()]
        if not elems or not any(e in long_refs for e in elems):
            continue
        enc = braces.enclosing(m.start())
        if enc is None or enc[1] - enc[0] > 8_192:
            continue
        body = src[enc[0] : enc[1] + 1]
        status = {long_refs[e]: "default" for e in elems if e in long_refs}
        local = {
            d.group(2): long_refs[d.group(1)]
            for d in re.finditer(r"\{(" + _IDENT + r"):(" + _IDENT + r")\}", body)
            if d.group(1) in long_refs
        }
        push_re = re.compile(re.escape(m.group(1)) + r"\.push\(([^()]*)\)")
        for push in push_re.finditer(body):
            for arg in push.group(1).split(","):
                arg = arg.strip()
                name = local.get(arg) or long_refs.get(arg)
                if name:
                    status.setdefault(name, "conditional")
        if len(status) >= 2 and (best is None or len(status) > best[0]):
            best = (len(status), status)
    return (best[1], True) if best else ({}, False)


def extract_builtin_agents(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Built-in subagent types, keyed by name, plus resolution notes.

    A definition is an object literal carrying `agentType` and
    `source:"built-in"`; its name is a literal or a constant resolved by the
    nearest-preceding rule. Fields are read from the literal itself, so the
    registration path (a roster function, a chunk export, a feature's own
    spawn) does not matter for finding it; the roster says which ones a
    default session registers.
    """
    notes: dict[str, Any] = {}
    found: list[tuple[int, dict[str, tuple[str, int]]]] = []
    opens: set[int] = set()
    for m in re.finditer(r"[{,]agentType:", src):
        enc = braces.enclosing(m.start() + 1)
        if enc is None or enc[0] in opens:
            continue
        fields = _object_fields(src, braces, enc[0], methods=True)
        if "agentType" not in fields or not {"whenToUse", "getSystemPrompt"} & set(
            fields
        ):
            continue
        origin = resolve_field(src, braces, enc[0], "source")
        if not origin or origin["value"] != "built-in":
            continue
        opens.add(enc[0])
        found.append((enc[0], fields))

    exprs = [(o, f, _name_expr(src, f, "agentType")) for o, f in found]
    idents = {e[1] for *_, e in exprs if e[0] == "ident" and e[1]}
    name_index = build_const_index(src, idents, AGENT_NAME_RE)
    tools_index = build_const_index(src, None, TOOL_NAME_RE)

    out: dict[str, dict[str, Any]] = {}
    refs: dict[str, str] = {}
    unresolved: list[str] = []
    for open_i, fields, (kind, text) in exprs:
        if kind == "literal":
            name = text
        elif kind == "ident" and text:
            name = resolve_name_ident(src, braces, text, open_i, name_index)
        else:
            name = None
        if not name or not re.fullmatch(AGENT_NAME_RE, name):
            unresolved.append(text or f"agentType at {open_i}")
            continue
        if name in out:
            out[name]["definitions"] += 1
            continue
        ident = _binding_ident(src, open_i)
        if ident:
            refs.setdefault(ident, name)
            for exported in _export_names(src, ident, braces.pairs[open_i]):
                refs.setdefault(exported, name)
        rec: dict[str, Any] = {"name": name, "source": "builtin-agent"}
        _apply_field(
            rec, "description", resolve_field(src, braces, open_i, "whenToUse")
        )
        rec["description"] = rec["description"] or ""
        for key, field_name in (
            ("tools", "tools"),
            ("disallowed_tools", "disallowedTools"),
        ):
            names, how = _tool_list(
                src, braces, open_i, fields, field_name, tools_index
            )
            rec[key], rec[f"{key}_source"] = names, how
        for key, field_name in (
            ("model", "model"),
            ("permission_mode", "permissionMode"),
        ):
            got = resolve_field(src, braces, open_i, field_name)
            rec[key] = (
                got["value"]
                if got and got["source"] in ("literal", "constant")
                else None
            )
        turns = fields.get("maxTurns")
        digits = re.match(r"\d+", src[turns[1] : turns[1] + 8]) if turns else None
        rec["max_turns"] = int(digits.group(0)) if digits else None
        rec["omit_claude_md"] = _literal_flag(src, fields, "omitClaudeMd", False)
        rec["definitions"] = 1
        out[name] = rec

    roster, roster_found = _agent_roster(src, braces, refs)
    for name, rec in out.items():
        status = roster.get(name, "absent")
        rec["roster"] = status
        rec["gated"] = status != "default"
        who: bool | None = None if status == "absent" else True
        rec["user_invocable"] = who
        rec["model_invocable"] = who

    notes["definitions_seen"] = len(found)
    notes["resolved"] = len(found) - len(unresolved)
    notes["roster_found"] = roster_found
    notes["roster"] = {
        s: sorted(n for n, r in out.items() if r["roster"] == s)
        for s in ("default", "conditional", "absent")
    }
    if unresolved:
        notes["unresolved_names"] = sorted(set(unresolved))
    return out, notes


def _tool_aliases(
    src: str,
    braces: BraceMap,
    entry: tuple[str, int] | None,
    index: dict[str, list[tuple[int, str]]],
    open_i: int,
) -> tuple[list[str], str | None]:
    """A tool's `aliases` and how they were read: the names that resolved,
    `literal` when every element did, `absent` when the field is missing,
    `partial` when an element of the array did not (the list is a floor),
    `unresolved` when the field is not an array literal. An unread alias is
    never reported as a tool with none."""
    if entry is None:
        return [], "absent"
    if entry[0] != "value" or not src.startswith("[", entry[1]):
        return [], "unresolved"
    try:
        names, complete = _array_names(src, braces, entry[1], index, open_i)
    except (ValueError, IndexError):
        return [], "partial"
    return names, "literal" if complete else "partial"


def extract_builtin_tools(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Built-in tools, keyed by name, plus resolution notes.

    A tool definition is an object literal with top-level `name` and
    `maxResultSizeChars`, whether passed to the tool builder or assigned
    directly, so the builder's minified name is never needed. A name held in
    a function parameter (`name:e.name`, or a lone `e` with no binding in
    reach) is a factory that builds tools at runtime: counted in
    `factory_definitions`, never guessed. An `isMcp:!0` literal is the MCP
    tool template and is skipped.
    """
    notes: dict[str, Any] = {}
    found: list[tuple[int, dict[str, tuple[str, int]]]] = []
    opens: set[int] = set()
    templates = 0
    for m in re.finditer(
        r"[{,](?:(?:get\s+)?maxResultSizeChars|registryToolId:\")", src
    ):
        enc = braces.enclosing(m.start() + 1)
        if enc is None or enc[0] in opens:
            continue
        opens.add(enc[0])
        fields = _object_fields(src, braces, enc[0], methods=True)
        anchor = (
            "registryToolId"
            if src.startswith("registryToolId", m.start() + 1)
            else "maxResultSizeChars"
        )
        if anchor not in fields or "name" not in fields:
            continue
        if _literal_flag(src, fields, "isMcp", False):
            templates += 1
            continue
        found.append((enc[0], fields))

    exprs = [(o, f, _name_expr(src, f, "name")) for o, f in found]
    index = build_const_index(src, None, TOOL_NAME_RE)
    out: dict[str, dict[str, Any]] = {}
    unresolved: list[str] = []
    factories = 0
    for open_i, fields, (kind, text) in exprs:
        name = None
        if kind == "literal":
            name = text
        elif kind == "ident" and text:
            name = resolve_tool_ident(src, braces, text, open_i, index)
        if name is None and (
            kind == "member" or (kind == "ident" and len(text or "") == 1)
        ):
            factories += 1
            continue
        if not name or not re.fullmatch(TOOL_NAME_RE, name):
            unresolved.append(text or f"name at {open_i}")
            continue
        rec: dict[str, Any] = {"name": name, "source": "builtin-tool"}
        desc = resolve_field(src, braces, open_i, "description", methods=True)
        _apply_field(rec, "description", desc)
        rec["description"] = rec["description"] or ""
        hint = resolve_field(src, braces, open_i, "searchHint", methods=True)
        rec["search_hint"] = hint["value"] if hint else None
        ufn = resolve_field(src, braces, open_i, "userFacingName", methods=True)
        if ufn and ufn["value"] and ufn["value"] != name:
            rec["user_facing_name"] = ufn["value"]
        rec["aliases"], alias_source = _tool_aliases(
            src, braces, fields.get("aliases"), index, open_i
        )
        rec["aliases_source"] = alias_source
        rec["deferred"] = _literal_flag(src, fields, "shouldDefer", False)
        rec["always_load"] = _literal_flag(src, fields, "alwaysLoad", False)
        flag_driven = [k for k in ("deferred", "always_load") if rec[k] is None]
        if flag_driven:
            rec["flag_driven"] = flag_driven
        rec["gated"] = "isEnabled" in fields
        rec["user_invocable"] = False
        rec["model_invocable"] = True
        prev = out.get(name)
        if prev is None:
            rec["definitions"] = 1
            out[name] = rec
        else:
            prev["definitions"] += 1
            if not prev["description"] and rec["description"]:
                rec["definitions"] = prev["definitions"]
                out[name] = rec

    notes["definitions_seen"] = len(found)
    notes["resolved"] = len(found) - len(unresolved) - factories
    if factories:
        notes["factory_definitions"] = factories
    if templates:
        notes["templates_skipped"] = templates
    if unresolved:
        notes["unresolved_names"] = sorted(set(unresolved))
    notes["description_unresolved"] = sum(
        1 for r in out.values() if r["description_source"] in ("unresolved", "absent")
    )
    return out, notes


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


def _skip_nested(src: str, braces: BraceMap, i: int, hi: int) -> int | None:
    ch = src[i]
    if ch in _QUOTES:
        return _read_literal(src, i, hi)[1]
    if ch == "{":
        close = braces.pairs.get(i)
        if close is None:
            raise ValueError("unmatched brace")
        return close + 1
    if ch in "([":
        return _match_close(src, braces, i, hi)
    return None


def _split_top(src: str, braces: BraceMap, lo: int, hi: int) -> list[tuple[int, int]]:
    parts, start, i = [], lo, lo
    while i < hi:
        if (nxt := _skip_nested(src, braces, i, hi)) is not None:
            i = nxt
        elif src[i] == ",":
            parts.append((start, i))
            start, i = i + 1, i + 1
        else:
            i += 1
    parts.append((start, hi))
    return [(a, b) for a, b in parts if src[a:b].strip()]


def _statement_end(src: str, braces: BraceMap, i: int, hi: int) -> int:
    while i < hi:
        if (nxt := _skip_nested(src, braces, i, hi)) is not None:
            i = nxt
        elif src[i] == ";":
            return i
        else:
            i += 1
    return hi


def _expr_end(src: str, braces: BraceMap, i: int) -> int:
    n = len(src)
    while i < n:
        if (nxt := _skip_nested(src, braces, i, n)) is not None:
            i = nxt
        elif src[i] in ",;)]}":
            return i
        else:
            i += 1
    return n


def _strip_span(src: str, a: int, b: int) -> tuple[int, int]:
    while a < b and src[a] in " \t\r\n":
        a += 1
    while b > a and src[b - 1] in " \t\r\n":
        b -= 1
    return a, b


def _loader_guards(
    src: str, braces: BraceMap, lo: int, hi: int
) -> dict[int, list[str] | None]:
    out: dict[int, list[str] | None] = {}
    aliases: dict[str, str] = {}
    state = {"poisoned": False}
    exit_re = re.compile(r"(?<![\w$.])(?:return|throw)(?![\w$])")
    latch_re = re.compile(r"[\w$.]+" + re.escape(_PLUGIN_LATCH))

    def always_exits(a: int, b: int) -> bool:
        stmts, i = [], a
        while i < b:
            while i < b and src[i] in " \t\r\n;":
                i += 1
            if i >= b:
                break
            end = _statement_end(src, braces, i, b)
            stmts.append((i, end))
            i = end + 1
        if not stmts or not re.match(r"(?:return|throw)(?![\w$])", src[stmts[-1][0] :]):
            return False
        head = src[a : stmts[-1][0]]
        return not exit_re.search(head) and not _PLUGIN_LOADER_CALL_RE.search(head)

    def record(a: int, b: int, guards: list[str]) -> None:
        for m in _PLUGIN_LOADER_CALL_RE.finditer(src, a, b):
            out[m.start()] = None
        if state["poisoned"]:
            return
        for pa, pb in _split_top(src, braces, a, b):
            pa, pb = _strip_span(src, pa, pb)
            m = _PLUGIN_LOADER_CALL_RE.match(src, pa, pb)
            if m and _match_close(src, braces, m.end(1), pb) == pb:
                out[m.start()] = list(guards)

    def walk(a: int, b: int, guards: list[str]) -> None:
        i = a
        while True:
            while i < b and src[i] in " \t\r\n;":
                i += 1
            if i >= b:
                return
            head = re.match(r"if\s*\(", src[i : i + 8])
            if head:
                p = i + head.end() - 1
                close = _match_close(src, braces, p, b)
                parts = _split_top(src, braces, p + 1, close - 1)
                for pa, pb in parts[:-1]:
                    record(pa, pb, guards)
                ca, cb = _strip_span(src, *parts[-1])
                cond = aliases.get(src[ca:cb], src[ca:cb])
                body = _skip_ws(src, close, b)
                braced = src.startswith("{", body)
                if braced:
                    end = braces.pairs[body]
                    inner = (body + 1, end)
                else:
                    end = _statement_end(src, braces, body, b)
                    inner = (body, end)
                nxt = end + 1
                exits = exit_re.search(src, inner[0], inner[1]) is not None
                if _PLUGIN_LATCH in cond and not (
                    latch_re.fullmatch(cond) and always_exits(*inner)
                ):
                    state["poisoned"] = True
                if exits and always_exits(*inner):
                    if _PLUGIN_LATCH not in cond:
                        guards = [*guards, f"!({cond})"]
                elif exits and not _PLUGIN_LOADER_CALL_RE.search(
                    src, inner[0], inner[1]
                ):
                    state["poisoned"] = True
                else:
                    (walk if braced else record)(inner[0], inner[1], [*guards, cond])
                    if exits:
                        state["poisoned"] = True
                if src.startswith("else", _skip_ws(src, nxt, b)):
                    raise ValueError("an else branch")
                i = nxt
                continue
            end = _statement_end(src, braces, i, b)
            decl = re.match(r"(?:let|const|var)\s+", src[i:end])
            if decl:
                for pa, pb in _split_top(src, braces, i + decl.end(), end):
                    m = re.match(r"\s*(" + _IDENT + r")\s*=(?!=)", src[pa:pb])
                    if m:
                        aliases[m.group(1)] = src[pa + m.end() : pb].strip()
                    for c in _PLUGIN_LOADER_CALL_RE.finditer(src, pa, pb):
                        out[c.start()] = None
            else:
                record(i, end, guards)
                if re.match(r"(?:return|throw)(?![\w$])", src[i:end]):
                    state["poisoned"] = True
            i = end + 1

    walk(lo, hi, [])
    return out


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


def _combined_load(sites: list[list[str] | None]) -> dict[str, Any]:
    if [] in sites:
        return {"load": "unconditional", "load_guards": []}
    if None in sites or any(g != sites[0] for g in sites):
        return {"load": None, "load_guards": None}
    return {"load": "conditional", "load_guards": sites[0]}


def _local_binding(
    src: str, braces: BraceMap, ident: str, at: int, *, deferred: bool = False
) -> int | None:
    try:
        return _binding_value(
            src,
            braces,
            ident,
            at,
            deferred=deferred,
            window=SHORT_IDENT_LOCALITY_BYTES,
        )
    except (ValueError, IndexError, RecursionError):
        return None


def _object_value(
    src: str, braces: BraceMap, ident: str, at: int, *, deferred: bool
) -> int | None:
    for _ in range(4):
        v = _local_binding(src, braces, ident, at, deferred=deferred)
        if v is None:
            return None
        frozen = re.match(r"Object\.freeze\(\s*", src[v : v + 32])
        if frozen:
            v += frozen.end()
        if src.startswith("{", v):
            return v if v in braces.pairs else None
        alias = re.match(_IDENT + r"(?=\s*[;,)}\n])", src[v : v + 64])
        if not alias or frozen:
            return None
        ident, at = alias.group(0), v
    return None


_PLAIN_PART_RE = re.compile(r"(?:(?:get|set|async)\s+)?" + _IDENT + r"\s*[:(]")


def _object_keys(src: str, braces: BraceMap, open_i: int) -> tuple[list[str], bool]:
    keys = sorted(_object_fields(src, braces, open_i, methods=True))
    close = braces.pairs.get(open_i)
    if close is None:
        return keys, False
    try:
        parts = _split_top(src, braces, open_i + 1, close)
    except (ValueError, IndexError):
        return keys, False
    for a, b in parts:
        a, b = _strip_span(src, a, b)
        if src.startswith("...", a) or not _PLAIN_PART_RE.match(src, a, b):
            return keys, False
    return keys, True


def _conditional_spread(src: str, braces: BraceMap, a: int, b: int) -> int | None:
    if not src.startswith("...", a) or src[b - 1] != "}":
        return None
    for m in re.finditer(r"&&\s*\{", src[a:b]):
        o = a + m.end() - 1
        if braces.pairs.get(o) == b - 1:
            cond = src[a + 3 : a + m.start()]
            return o if re.fullmatch(r"[^|?,{}]+", cond) else None
    return None


def _merged_fields(
    src: str,
    braces: BraceMap,
    open_i: int,
    *,
    deferred: bool,
    bound: Mapping[str, int] = MappingProxyType({}),
    depth: int = 3,
    conditional: bool = False,
) -> tuple[dict[str, tuple[int, str, int]], bool]:
    close = braces.pairs.get(open_i)
    if close is None:
        return {}, False
    complete = True
    last_unresolved = -1
    entries: list[tuple[int, dict[str, tuple[int, str, int]]]] = []
    own = _object_fields(src, braces, open_i, methods=True)
    for key, (form, pos) in own.items():
        entries.append((pos, {key: (open_i, form, pos)}))
    for a, b in _split_top(src, braces, open_i + 1, close):
        a, b = _strip_span(src, a, b)
        m = re.fullmatch(r"\.\.\.(" + _IDENT + r")", src[a:b])
        lit = _conditional_spread(src, braces, a, b) if conditional else None
        if lit is not None:
            inner, ok = _merged_fields(
                src, braces, lit, deferred=deferred, depth=depth - 1
            )
            if not ok:
                complete, last_unresolved = False, a
            entries.append(
                (a, {k: (v[0], "conditional", v[2]) for k, v in inner.items()})
            )
            continue
        if not m:
            if src.startswith("...", a) or not _PLAIN_PART_RE.match(src, a, b):
                complete, last_unresolved = False, a
            continue
        target = bound.get(m.group(1))
        if target is None and depth > 0:
            target = _object_value(src, braces, m.group(1), a, deferred=deferred)
        if target is None:
            complete, last_unresolved = False, a
            continue
        inner, ok = _merged_fields(
            src, braces, target, deferred=deferred, depth=depth - 1
        )
        if not ok:
            complete, last_unresolved = False, a
        entries.append((a, inner))
    merged: dict[str, tuple[int, str, int]] = {}
    for _, fields in sorted(entries, key=lambda e: e[0]):
        merged.update(fields)
    if last_unresolved >= 0:
        keep = {k for at, fields in entries if at >= last_unresolved for k in fields}
        merged = {k: v for k, v in merged.items() if k in keep}
    return merged, complete


def _merged_string(
    src: str, braces: BraceMap, fields: dict[str, tuple[int, str, int]], key: str
) -> dict[str, Any] | None:
    entry = fields.get(key)
    if entry is None:
        return None
    if entry[1] == "conditional":
        return {"value": None, "source": "unresolved"}
    resolved = resolve_field(src, braces, entry[0], key, methods=entry[1] == "method")
    if resolved and resolved["source"] != "unresolved":
        return resolved
    ident = re.match(_IDENT + r"(?=\s*[,}])", src[entry[2] : entry[2] + 64])
    if entry[1] == "value" and ident:
        v = _local_binding(src, braces, ident.group(0), entry[2])
        m = _CONST_VALUE_RE.match(src, v) if v is not None else None
        if m:
            return {"value": _unescape(m.group(1)), "source": "constant"}
    member = re.match(
        "(" + _IDENT + r")\.(" + _IDENT + r")(?=\s*[,}])",
        src[entry[2] : entry[2] + 128],
    )
    if entry[1] == "value" and member:
        obj = _object_value(src, braces, member.group(1), entry[2], deferred=True)
        inner = (
            _object_fields(src, braces, obj).get(member.group(2))
            if obj is not None
            else None
        )
        m = (
            _CONST_VALUE_RE.match(src, inner[1])
            if inner and inner[0] == "value"
            else None
        )
        if m:
            return {"value": _unescape(m.group(1)), "source": "constant"}
    return resolved


def _merged_flag(
    src: str, fields: dict[str, tuple[int, str, int]], key: str
) -> bool | None:
    entry = fields.get(key)
    if entry is None:
        return None
    if entry[1] == "value" and src.startswith(("!0", "!1"), entry[2]):
        return src.startswith("!0", entry[2])
    return None


def _string_of(src: str, braces: BraceMap, ident: str, at: int) -> str | None:
    try:
        v = _binding_value(
            src, braces, ident, at, deferred=True, window=SHORT_IDENT_LOCALITY_BYTES
        )
    except (ValueError, IndexError, RecursionError):
        return None
    if v is None:
        fn = _function_body(src, braces, ident, at)
        m = (
            re.match(r"\{\s*return\s*" + _STR + r"\s*;?\s*\}", src[fn[0] : fn[0] + 256])
            if fn
            else None
        )
        return _unescape(m.group(1)) if m else None
    m = re.match(r"(?:\(\)\s*=>\s*)?" + _STR + r"(?=\s*[;,)}\n])", src[v : v + 256])
    return _unescape(m.group(1)) if m else None


def _bool_of(src: str, braces: BraceMap, text: str, at: int) -> bool | None:
    text = text.strip()
    if text in ("!0", "!1"):
        return text == "!0"
    ident = re.fullmatch(r"(" + _IDENT + r")(\(\))?", text)
    if not ident:
        return None
    v = _local_binding(src, braces, ident.group(1), at, deferred=True)
    arrow = r"\(\)\s*=>\s*" if ident.group(2) else ""
    m = (
        re.match(arrow + r"!([01])(?=\s*[;,)}\n])", src[v : v + 16])
        if v is not None
        else None
    )
    return m.group(1) == "0" if m else None


def _gate_flags(src: str, braces: BraceMap, pos: int) -> list[dict[str, Any]] | None:
    """Feature flags an `isAvailable` value tests: a call `f(FLAG, DEFAULT)`
    whose first argument reads a `tengu_` string, through one identifier.
    The gate is the value itself, an identifier's binding, or the body of a
    `function` it names. Other conditions in the gate are runtime state and
    are not listed, so the list is a floor. None when the gate expression
    itself is not read (an identifier with no binding in reach, a call this
    reader cannot split, a function body showing no flag call)."""
    try:
        text_lo, text_hi = pos, _expr_end(src, braces, pos)
    except (ValueError, IndexError):
        return None
    ident = re.fullmatch(_IDENT, src[text_lo:text_hi].strip())
    fn = None
    if ident:
        v = _local_binding(src, braces, ident.group(0), pos, deferred=True)
        fn = _function_body(src, braces, ident.group(0), pos) if v is None else None
        if fn is not None and fn[0] in braces.pairs:
            text_lo, text_hi = fn[0], braces.pairs[fn[0]] + 1
        elif v is None:
            return None
        else:
            try:
                text_lo, text_hi = v, _expr_end(src, braces, v)
            except (ValueError, IndexError):
                return None
    flags: list[dict[str, Any]] = []
    call = re.compile(r"(?<![\w$.])" + _IDENT + r"\(")
    for m in call.finditer(src, text_lo, text_hi):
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
        called = re.fullmatch(r"(" + _IDENT + r")(\(\))?", first)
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
    return None if fn is not None and not flags else flags


def _array_elements(
    src: str, braces: BraceMap, pos: int, *, deferred: bool
) -> list[tuple[int, int]] | None:
    if not src.startswith("[", pos):
        m = re.match(_IDENT + r"(?=\s*[,}])", src[pos : pos + 64])
        if not m:
            return None
        v = _local_binding(src, braces, m.group(0), pos, deferred=deferred)
        if v is None or not src.startswith("[", v):
            return None
        pos = v
    close = _match_close(src, braces, pos, len(src)) - 1
    return [_strip_span(src, a, b) for a, b in _split_top(src, braces, pos + 1, close)]


def _factory_skill(
    src: str, braces: BraceMap, a: int, b: int, *, deferred: bool
) -> tuple[dict[str, tuple[int, str, int]], bool, str | None] | None:
    m = re.match(r"(" + _IDENT + r")\(", src[a:b])
    if not m:
        return None
    paren = a + m.end() - 1
    if _match_close(src, braces, paren, b) != b:
        return None
    found = _function_body(src, braces, m.group(1), a)
    if found is None:
        return None
    body, _, params_text = found
    params = [p.strip() for p in params_text.split(",") if p.strip()]
    ret = re.match(r"\{\s*return\s*\{", src[body : body + 32])
    if not ret or not all(re.fullmatch(_IDENT, p) for p in params):
        return None
    obj = body + ret.end() - 1
    args = [
        _strip_span(src, x, y) for x, y in _split_top(src, braces, paren + 1, b - 1)
    ]
    literal: dict[str, str] = {}
    bound: dict[str, int] = {}
    for p, (x, y) in zip(params, args):
        lit = re.fullmatch(_STR, src[x:y])
        if lit:
            literal[p] = _unescape(lit.group(1))
        elif src.startswith("{", x) and braces.pairs.get(x) == y - 1:
            bound[p] = x
    fields, complete = _merged_fields(
        src, braces, obj, deferred=deferred, bound=bound, conditional=True
    )
    name = None
    entry = _object_fields(src, braces, obj).get("name")
    if entry and entry[0] == "value":
        expr = re.match(
            r"(" + _IDENT + r")(?:\[(" + _IDENT + r")\])?(?=\s*[,}])",
            src[entry[1] : entry[1] + 64],
        )
        if expr and expr.group(2) is None:
            name = literal.get(expr.group(1))
        elif expr and expr.group(2) in literal:
            table = _object_value(src, braces, expr.group(1), entry[1], deferred=True)
            if table is not None:
                row = resolve_field(src, braces, table, literal[expr.group(2)])
                name = row["value"] if row and row["source"] == "literal" else None
    merged = fields.get("name")
    if entry and merged is not None and merged[1:] != (entry[0], entry[1]):
        name = None
    fields = {k: v for k, v in fields.items() if k != "name"}
    return fields, complete, name


def _plugin_skills(
    src: str, braces: BraceMap, pos: int, *, deferred: bool
) -> tuple[list[dict[str, Any]], bool]:
    elements = _array_elements(src, braces, pos, deferred=deferred)
    if elements is None:
        return [], False
    skills: list[dict[str, Any]] = []
    complete = True
    for a, b in elements:
        name_value: str | None = None
        source = "skills-field"
        if src.startswith("{", a) and braces.pairs.get(a) == b - 1:
            fields, ok = _merged_fields(src, braces, a, deferred=deferred)
        elif re.fullmatch(_IDENT, src[a:b]):
            obj = _object_value(src, braces, src[a:b], a, deferred=deferred)
            if obj is None:
                complete = False
                continue
            fields, ok = _merged_fields(src, braces, obj, deferred=deferred)
        else:
            built = _factory_skill(src, braces, a, b, deferred=deferred)
            if built is None:
                complete = False
                continue
            fields, ok, name_value = built
            source = "factory"
        rec: dict[str, Any] = {"source": source}
        if name_value is not None:
            rec["name"], rec["name_source"] = name_value, "factory"
        else:
            _apply_field(rec, "name", _merged_string(src, braces, fields, "name"))
        if not rec.get("name") or rec.get("name_source") == "template":
            complete = False
            continue
        _apply_field(
            rec, "description", _merged_string(src, braces, fields, "description")
        )
        if rec["description_source"] == "absent" and not ok:
            rec["description_source"] = "unresolved"
        flag = _merged_flag(src, fields, "userInvocable")
        rec["user_invocable"] = (
            flag
            if flag is not None
            else (True if ok and "userInvocable" not in fields else None)
        )
        complete = (
            complete
            and ok
            and rec["description_source"] != "unresolved"
            and rec["user_invocable"] is not None
        )
        skills.append(rec)
    return skills, complete


def _frontmatter(text: str) -> dict[str, str]:
    m = re.match(r"---\n(.*?)\n---", text, re.DOTALL)
    lines = (m.group(1) if m else "").splitlines()
    out: dict[str, str] = {}
    i = 0
    while i < len(lines):
        kv = re.match(r"([A-Za-z][\w-]*):\s*(.*)$", lines[i])
        i += 1
        if not kv:
            continue
        value = kv.group(2).strip()
        if re.fullmatch(r"[|>][+-]?", value):
            block: list[str] = []
            while i < len(lines) and (
                lines[i].startswith((" ", "\t")) or not lines[i].strip()
            ):
                block.append(lines[i].strip())
                i += 1
            text_ = (
                "\n".join(block).strip()
                if value.startswith("|")
                else " ".join(b for b in block if b)
            )
            if text_:
                out[kv.group(1)] = text_
        elif value and not value.startswith(("{", "[", "&", "*", "!")):
            more: list[str] = []
            while (
                i < len(lines) and lines[i].startswith((" ", "\t")) and lines[i].strip()
            ):
                more.append(lines[i].strip())
                i += 1
            if more and value.startswith(("'", '"')):
                continue
            out[kv.group(1)] = " ".join([value, *more]).strip("\"'")
    return out


def _plugin_manifest(
    src: str, braces: BraceMap, lo: int, hi: int
) -> tuple[dict[str, Any] | None, int]:
    """The function-hooks manifest (`{scan|shipped:{...},files:{...}}`) in a
    plugin's module: its hook events, declared calls, and embedded files."""
    found = [
        m.start()
        for m in _MANIFEST_RE.finditer(src, lo, hi)
        if "files" in _object_fields(src, braces, m.start())
    ]
    if len(found) != 1:
        return None, len(found)
    fields = _object_fields(src, braces, found[0])
    decl_key = "scan" if "scan" in fields else "shipped"
    decl_at = fields[decl_key][1]
    decl = _object_fields(src, braces, decl_at)

    def has_spread(open_i: int) -> bool:
        close = braces.pairs.get(open_i)
        return close is None or any(
            not _PLAIN_PART_RE.match(src, *_strip_span(src, a, b))
            for a, b in _split_top(src, braces, open_i + 1, close)
        )

    manifest_spread = has_spread(found[0])
    decl_spread = (
        fields[decl_key][0] != "value"
        or not src.startswith("{", decl_at)
        or has_spread(decl_at)
    )

    def strings(key: str) -> list[str] | None:
        if manifest_spread or decl_spread:
            return None
        entry = decl.get(key)
        if entry is None:
            return []
        if entry[0] != "value" or not src.startswith("[", entry[1]):
            return None
        close = _match_close(src, braces, entry[1], hi) - 1
        values = []
        for a, b in _split_top(src, braces, entry[1] + 1, close):
            a, b = _strip_span(src, a, b)
            lit = re.fullmatch(_STR, src[a:b])
            if not lit:
                return None
            values.append(_unescape(lit.group(1)))
        return values

    files: dict[str, str | None] = {}
    files_complete = (
        not manifest_spread
        and fields["files"][0] == "value"
        and src.startswith("{", fields["files"][1])
    )
    files_at = fields["files"][1]
    if files_complete:
        for a, b in _split_top(src, braces, files_at + 1, braces.pairs[files_at]):
            a, b = _strip_span(src, a, b)
            key = re.match(_STR + r"\s*:\s*", src[a:b])
            if not key:
                files_complete = False
                continue
            v = a + key.end()
            text = None
            if src[v : v + 1] in _QUOTES:
                text, end, subst = _read_literal(src, v, b)
                text = text if end == b and not subst else None
            files[_unescape(key.group(1))] = text
    return {
        "hooks": strings("hooks"),
        "calls": strings("calls"),
        "files": files,
        "files_complete": files_complete,
    }, 1


def _plugin_commands(
    src: str, braces: BraceMap, lo: int, hi: int
) -> tuple[list[dict[str, Any]], bool]:
    """Commands a plugin's module registers through the hooks API
    (`x.command.register(obj)` or a `registerCommand(obj)` wrapper). An
    argument that is the enclosing arrow's own parameter, or an object that
    spreads it, passes another call's object through and is skipped; any
    other unresolved one leaves the list partial."""
    out: list[dict[str, Any]] = []
    complete = True
    for m in re.finditer(r"\.(?:command\.register|registerCommand)\(", src[lo:hi]):
        paren = lo + m.end() - 1
        try:
            close = _match_close(src, braces, paren, hi) - 1
        except (ValueError, IndexError):
            complete = False
            continue
        a, b = _strip_span(src, paren + 1, close)
        start = lo + m.start()
        while start > lo and src[start - 1] in _ID_CHARS | {"."}:
            start -= 1
        head = src[max(lo, start - 64) : start]

        def arrow_param(ident: str) -> bool:
            return bool(
                re.search(r"\(?\s*" + re.escape(ident) + r"\s*\)?\s*=>\s*$", head)
            )

        if src.startswith("{", a) and braces.pairs.get(a) == b - 1:
            spread = re.match(r"\{\s*\.\.\.(" + _IDENT + r")\s*[,}]", src[a:b])
            if spread and arrow_param(spread.group(1)):
                continue
            obj = a
        elif re.fullmatch(_IDENT, src[a:b]):
            if arrow_param(src[a:b]):
                continue
            obj = _object_value(src, braces, src[a:b], a, deferred=True)
        else:
            obj = None
        if obj is None:
            complete = False
            continue
        fields, ok = _merged_fields(src, braces, obj, deferred=True)
        rec: dict[str, Any] = {"source": "command.register"}
        _apply_field(rec, "name", _merged_string(src, braces, fields, "name"))
        if not rec["name"]:
            complete = False
            continue
        _apply_field(
            rec, "description", _merged_string(src, braces, fields, "description")
        )
        if rec["description_source"] == "absent" and not ok:
            rec["description_source"] = "unresolved"
        complete = complete and ok and rec["description_source"] != "unresolved"
        if rec in out:
            continue
        if any(r["name"] == rec["name"] for r in out):
            complete = False
        out.append(rec)
    return out, complete


def _plugin_registrations(
    src: str,
) -> tuple[list[tuple[str, int]], list[re.Match[str]]]:
    registrars = [
        (m.group(1), _chunk_span(src, m.start())[0])
        for m in _PLUGIN_REGISTRAR_RE.finditer(src)
    ]
    if not registrars:
        return [], []
    exported = {
        exp
        for exp, homes in _export_index(src).items()
        for home, local in homes
        if (local, home) in registrars
    }
    locals_ = {name for name, _ in registrars} | exported
    for m in re.finditer(r"import\{([^{}]*)\}", src):
        for part in m.group(1).split(","):
            exp, _, local = part.strip().partition(" as ")
            if local and exp.strip() in exported:
                locals_.add(local.strip())
    call = re.compile(
        r"(?<![\w$.])(" + "|".join(sorted(map(re.escape, locals_))) + r")\(\{"
    )
    calls = []
    for m in call.finditer(src):
        lo, hi = _chunk_span(src, m.start())
        callee = m.group(1)
        if (callee, lo) in registrars or (
            _chunk_imports(src, lo, hi).get(callee) in exported
        ):
            calls.append(m)
    return registrars, calls


def _called_functions(
    src: str, braces: BraceMap, block: tuple[int, int], lo: int, hi: int
) -> set[tuple[int, int]]:
    """Bodies of the functions declared in `src[lo:hi]` that `block` calls."""
    called = set(
        re.findall(r"(?<![\w$.])(" + _IDENT + r")\(", src[block[0] : block[1]])
    )
    out: set[tuple[int, int]] = set()
    for head in _FUNC_HEAD_RE.finditer(src, lo, hi):
        close = braces.pairs.get(head.end() - 1)
        if head.group(1) in called and close is not None:
            out.add((head.end() - 1, close))
    return out


def extract_builtin_plugins(
    src: str, braces: BraceMap
) -> tuple[dict[str, dict[str, Any]], dict[str, Any]]:
    """Built-in plugins (`cc-plugin-*@builtin`), keyed by name, plus notes.

    A plugin is the object a registration call passes to the registrar,
    with `...spread` descriptors merged; its components are the `skills`
    field, the agents and commands its function-hooks manifest embeds as
    files, commands its module registers through the hooks API, and the
    manifest's hook events. A name held in a parameter (a test seating any
    plugin) is a factory, counted and never guessed.
    """
    notes: dict[str, Any] = {"registrar_route": "builtinPlugins.set"}
    loader, callees = _builtin_plugin_loader(src, braces)
    notes["loader_found"] = bool(callees)
    registrars, calls = _plugin_registrations(src)
    notes["registrars"] = sorted({name for name, _ in registrars})
    if not registrars:
        notes["error"] = (
            "no function stores a plugin in `builtinPlugins` - the built-in "
            "plugin registrar was not found"
        )
        return {}, notes

    walkers: set[tuple[int, int]] = set()
    helpers: set[tuple[int, int]] = set()
    for _, home in registrars:
        chunk_lo, end = _chunk_span(src, home)
        for m in re.finditer(re.escape(".builtinPlugins"), src[home:end]):
            block = _function_block(src, braces, home + m.start())
            if block:
                walkers.add(block)
                helpers.update(_called_functions(src, braces, block, chunk_lo, end))
    found: set[str | None] = set()
    defaults: set[str] = set()
    for lo_, hi_ in walkers:
        for m in re.finditer(
            r"`\$\{" + _IDENT + r"\}@\$\{(" + _IDENT + r")\}`", src[lo_:hi_]
        ):
            found.add(_string_of(src, braces, m.group(1), lo_ + m.start()))
    for lo_, hi_ in walkers | helpers:
        defaults.update(re.findall(r"\.defaultEnabled\?\?(!0|!1|[\w$]+)", src[lo_:hi_]))
    marketplace = found.pop() if len(found) == 1 else None
    notes["marketplace"] = marketplace
    default_rule = defaults == {"!0"}
    notes["default_enabled_rule_found"] = default_rule

    aliases: dict[str, set[str]] = {}
    for m in _PLUGIN_ALIAS_RE.finditer(src):
        aliases.setdefault(m.group(2), set()).add(m.group(1))

    out: dict[str, dict[str, Any]] = {}
    unresolved: list[str] = []
    factories = 0
    for call in calls:
        open_i = call.end() - 1
        deferred = _function_block(src, braces, call.start()) is not None
        fields, complete = _merged_fields(src, braces, open_i, deferred=deferred)
        name_entry = fields.get("name")
        if name_entry is None:
            if complete:
                notes["same_identifier_calls_skipped"] = (
                    notes.get("same_identifier_calls_skipped", 0) + 1
                )
            else:
                unresolved.append(f"spread at {open_i}")
            continue
        named = _merged_string(src, braces, fields, "name")
        if not named or named["source"] not in ("literal", "constant"):
            text = src[name_entry[2] : name_entry[2] + 32]
            ident = re.match(_IDENT + r"(?=\s*[,}])", text)
            if ident and len(ident.group(0)) == 1:
                factories += 1
            else:
                unresolved.append(text.split(",")[0])
            continue
        name = named["value"]
        lo, hi = _chunk_span(src, call.start())
        rec: dict[str, Any] = {
            "name": name,
            "name_source": named["source"],
            "id": f"{name}@{marketplace}" if marketplace else None,
            "aliases": sorted(aliases.get(name, ())),
            "source": "builtin-plugin",
        }
        partial: list[str] = []
        if rec["id"] is None:
            partial.append("id")
        _apply_field(
            rec, "description", _merged_string(src, braces, fields, "description")
        )
        _apply_field(rec, "version", _merged_string(src, braces, fields, "version"))
        for key in ("description", "version"):
            if rec[f"{key}_source"] == "absent" and not complete:
                rec[f"{key}_source"] = "unresolved"
            if rec[f"{key}_source"] == "unresolved":
                partial.append(key)
        load = loader.get(name)
        rec["load"] = load["load"] if load else None
        rec["load_guards"] = load["load_guards"] if load else None
        rec["in_loader"] = (load is not None) if callees else None
        if rec["in_loader"] and rec["load"] is None:
            partial.append("load")

        default = _merged_flag(src, fields, "defaultEnabled")
        if default is not None:
            rec["default_enabled"], rec["default_enabled_source"] = default, "literal"
        elif "defaultEnabled" in fields or not complete or not default_rule:
            rec["default_enabled"], rec["default_enabled_source"] = None, "unresolved"
            partial.append("default_enabled")
        else:
            rec["default_enabled"], rec["default_enabled_source"] = (
                True,
                "absent-default",
            )
        for key, out_key in (
            ("enabledFromPolicyOnly", "enabled_from_policy_only"),
            ("enabledFromTrustedSettingsOnly", "enabled_from_trusted_settings_only"),
        ):
            flag = _merged_flag(src, fields, key)
            if flag is None and (key in fields or not complete):
                partial.append(out_key)
            elif flag is None:
                flag = False
            rec[out_key] = flag
        gate = fields.get("isAvailable")
        rec["gated"] = gate is not None if (gate is not None or complete) else None
        if rec["gated"] is None:
            partial.append("gated")
        if gate is None:
            rec["gate_flags"] = [] if complete else None
        else:
            rec["gate_flags"] = (
                _gate_flags(src, braces, gate[2]) if gate[1] == "value" else None
            )
        if rec["gate_flags"] is None or any(
            f["default"] is None for f in rec["gate_flags"]
        ):
            partial.append("gate_flags")

        skills_entry = fields.get("skills")
        if skills_entry and skills_entry[1] == "value":
            skills, ok = _plugin_skills(src, braces, skills_entry[2], deferred=deferred)
            if not ok:
                partial.append("skills")
        else:
            skills = []
            if skills_entry or not complete:
                partial.append("skills")

        manifest, manifests = _plugin_manifest(src, braces, lo, hi)
        agents: list[dict[str, Any]] = []
        commands: list[dict[str, Any]] = []
        hooks_module = "hooksModule" in fields
        rec["hook_events"] = [] if complete and not hooks_module else None
        if manifest is None and (hooks_module or not complete):
            partial += ["agents", "commands", "skills"]
        if manifest is not None:
            rec["hook_events"] = manifest["hooks"]
            if not manifest["files_complete"]:
                partial += ["agents", "commands", "skills"]
            for path, text in sorted(manifest["files"].items()):
                kind = re.match(r"(agents|commands)/([^/]+)\.md$", path) or re.match(
                    r"(skills)/([^/]+)/SKILL\.md$", path
                )
                if not kind:
                    continue
                fm = _frontmatter(text or "")
                entry = {
                    "name": fm.get("name") or kind.group(2),
                    "name_source": "frontmatter" if fm.get("name") else "file-name",
                    "description": fm.get("description"),
                    "description_source": "frontmatter"
                    if fm.get("description")
                    else "unresolved",
                    "file": path,
                    "source": "embedded-file",
                }
                if (
                    text is None
                    or entry["name_source"] != "frontmatter"
                    or entry["description_source"] != "frontmatter"
                ):
                    partial.append(kind.group(1))
                {"agents": agents, "commands": commands, "skills": skills}[
                    kind.group(1)
                ].append(entry)
            if manifest["calls"] is None:
                partial.append("commands")
            elif "command.register" in manifest["calls"]:
                registered, ok = _plugin_commands(src, braces, lo, hi)
                commands.extend(registered)
                if not ok or not registered:
                    partial.append("commands")
        if rec["hook_events"] is None:
            partial.append("hook_events")
        rec["hooks_module"] = hooks_module or (False if complete else None)
        rec["user_config"] = "userConfig" in fields or (False if complete else None)
        classic = fields.get("hooks")
        classic_read = True
        if classic and classic[1] == "value" and src.startswith("{", classic[2]):
            rec["classic_hooks"], classic_read = _object_keys(src, braces, classic[2])
        else:
            rec["classic_hooks"] = None if classic is None else "unresolved"
        mcp = fields.get("mcpServers")
        rec["mcp_servers"] = None if mcp is None else mcp[1]
        partial += [k for k in ("hooks_module", "user_config") if rec[k] is None]
        if not complete:
            partial += [k for k in ("classic_hooks", "mcp_servers") if rec[k] is None]
        if rec["classic_hooks"] == "unresolved" or not classic_read:
            partial.append("classic_hooks")
        rec["skills"] = skills
        rec["agents"] = agents
        rec["commands"] = commands
        rec["partial"] = sorted(set(partial))
        if name in out:
            notes.setdefault("duplicate_registrations", []).append(name)
            out[name]["partial"] = sorted({*out[name]["partial"], "registration"})
            continue
        out[name] = rec

    notes["registrations_seen"] = len(calls)
    notes["resolved"] = len(out)
    notes["floors"] = ["aliases", "gate_flags"]
    if factories:
        notes["factory_registrations"] = factories
    if unresolved:
        notes["unresolved_names"] = sorted(set(unresolved))
    notes["loader_callees"] = callees
    notes["loaded_not_registered"] = sorted(set(loader) - set(out))
    notes["registered_not_loaded"] = sorted(set(out) - set(loader)) if callees else []
    return out, notes


def detect_cli_version(src: str) -> str | None:
    """Best-effort CLI version from the bundle.

    The build stamps its own version far more often than any dependency's, so
    the most frequent version-shaped literal is a reliable read without having
    to execute the binary.
    """
    counts: dict[str, int] = {}
    for version in re.findall(r'"(\d+\.\d+\.\d+)"', src):
        counts[version] = counts.get(version, 0) + 1
    best = max(counts, key=counts.__getitem__, default=None)
    return best if best and counts[best] >= 20 else None


def _lane_status(problems: list[str], advisories: list[str]) -> str:
    return "broken" if problems else ("degraded" if advisories else "ok")


def check_integrity(
    src: str,
    commands: dict[str, Any],
    skills: dict[str, Any],
    skill_notes: dict[str, Any],
    plugin_backed: dict[str, str] | None = None,
    runs_below_floor: int = 0,
    workflows: dict[str, Any] | None = None,
    workflow_notes: dict[str, Any] | None = None,
    *,
    agents: dict[str, Any] | None = None,
    agent_notes: dict[str, Any] | None = None,
    tools: dict[str, Any] | None = None,
    tool_notes: dict[str, Any] | None = None,
    plugins: dict[str, Any] | None = None,
    plugin_notes: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Decide whether this extraction can be trusted, per lane, and say why.

    A drifted build usually degrades quietly: the script still returns rows,
    just fewer than exist. Every check here exists to convert that quiet
    shortfall into a stated one, so a downstream reader is never handed a
    confident short list.

    One rule for one state: each lane (`builtin_commands`, `bundled_skills`,
    `plugin_backed`) carries its own status, and the top-level status is the
    worst lane. `broken` at the top level means every lane is broken or the
    binary is unreadable; a run with at least one healthy lane is at most
    `degraded`, with each broken lane's problems restated as top-level
    advisories prefixed by the lane name, so the healthy lanes' counts stay
    reportable and the broken lane is named rather than hidden.
    """
    present = LANES + tuple(
        lane
        for lane, payload in (
            (WORKFLOW_LANE, workflows),
            (AGENT_LANE, agents),
            (TOOL_LANE, tools),
            (PLUGIN_LANE, plugins),
        )
        if payload is not None
    )
    lanes: dict[str, dict[str, Any]] = {
        lane: {"status": "ok", "problems": [], "advisories": []} for lane in present
    }
    top_advisories: list[str] = []

    version = detect_cli_version(src)
    if version is None:
        top_advisories.append(
            "could not read a CLI version from the bundle; drift against the last "
            f"validated build {VALIDATED_AGAINST} cannot be checked"
        )
    elif version != VALIDATED_AGAINST:
        top_advisories.append(
            f"cli {version} differs from the last validated build {VALIDATED_AGAINST}; "
            "counts are believed, not verified - re-run the skill's evals to revalidate"
        )

    builtin = lanes["builtin_commands"]
    missing = [c for c in CANARY_COMMANDS if c not in commands]
    if missing:
        builtin["problems"].append(
            f"canary commands absent: {', '.join(missing)} - extraction is broken, "
            "not merely drifted"
        )
    type_tokens = len(_TYPE_RE.findall(src))
    yield_ratio = (len(commands) / type_tokens) if type_tokens else 0.0
    if type_tokens and yield_ratio < MIN_COMMAND_YIELD:
        builtin["problems"].append(
            f"resolved {len(commands)} commands from {type_tokens} type tokens "
            f"({yield_ratio:.0%}); the brace reader is not resolving enclosing objects"
        )

    bundled = lanes["bundled_skills"]
    found_registrars = set(re.findall(r"\b(register[A-Z][A-Za-z]*)\s*:\(\)=>", src))
    found_registrars |= set(
        re.findall(
            r"\b" + _IDENT + r" as (register[A-Z][A-Za-z]*(?:Skill|Command|Agent))\b",
            src,
        )
    )
    registrar_like = {
        r for r in found_registrars if re.search(r"(Skill|Command|Agent)", r)
    }
    unknown = sorted(registrar_like - KNOWN_REGISTRAR_EXPORTS)
    if unknown:
        bundled["advisories"].append(
            "unrecognized registrar-shaped exports: "
            + ", ".join(unknown)
            + " - a new registration path may exist and this run may under-report"
        )
    seen = skill_notes.get("registrations_seen")
    resolved = skill_notes.get("resolved")
    dynamic = skill_notes.get("dynamic_roster", 0)
    if isinstance(seen, int) and isinstance(resolved, int):
        gap = seen - resolved - (dynamic if isinstance(dynamic, int) else 0)
        if gap > 0:
            bundled["advisories"].append(
                f"{gap} bundled-skill registration(s) used a computed name and "
                "were not resolved; the bundled-skill list is a floor, not a total"
            )
    if isinstance(dynamic, int) and dynamic > 0:
        bundled["advisories"].append(
            f"{dynamic} registration(s) register a dynamic roster (a loop over a "
            "table); those names are not enumerable statically and the "
            "bundled-skill list is a floor, not a total"
        )
    if not skills:
        bundled["problems"].append(
            "no bundled skills resolved - the registrar lookup failed"
        )

    if runs_below_floor > 0:
        bundled["advisories"].append(
            f"{runs_below_floor} registration literal(s) sit in printable runs shorter "
            f"than the {MIN_RUN_BYTES}-byte floor and were not read; the bundled-skill "
            "list (and possibly the command list) is a floor, not a total"
        )

    backed = lanes["plugin_backed"]
    if plugin_backed is not None:
        missing_backed = [c for c in PLUGIN_BACKED_CANARY if c not in plugin_backed]
        if missing_backed:
            backed["problems"].append(
                f"canary plugin-backed built-in(s) absent: {', '.join(missing_backed)} - "
                "the pluginName scan resolved nothing it should have"
            )

    if workflows is not None:
        flow = lanes[WORKFLOW_LANE]
        wnotes = workflow_notes or {}
        if wnotes.get("error"):
            flow["problems"].append(wnotes["error"])
        missing_flows = [w for w in WORKFLOW_CANARY if w not in workflows]
        if missing_flows and not wnotes.get("error"):
            flow["problems"].append(
                f"canary bundled workflow(s) absent: {', '.join(missing_flows)} - the "
                "workflow scan resolved nothing it should have"
            )
        if wnotes.get("unresolved"):
            flow["advisories"].append(
                f"{len(wnotes['unresolved'])} bundled-workflow registration(s) did not "
                "resolve a name; the bundled-workflow list is a floor, not a total"
            )

    for lane, payload, lane_notes, canary, noun in (
        (AGENT_LANE, agents, agent_notes, AGENT_CANARY, "built-in agent"),
        (TOOL_LANE, tools, tool_notes, TOOL_CANARY, "built-in tool"),
    ):
        if payload is None:
            continue
        entry, lnotes = lanes[lane], lane_notes or {}
        if not payload:
            entry["problems"].append(
                f"no {noun} definition resolved - the {noun} scan found nothing"
            )
        else:
            missing_names = [c for c in canary if c not in payload]
            if missing_names:
                entry["problems"].append(
                    f"canary {noun}(s) absent: {', '.join(missing_names)} - the scan "
                    "resolved nothing it should have"
                )
        if lnotes.get("unresolved_names"):
            entry["advisories"].append(
                f"{len(lnotes['unresolved_names'])} {noun} definition(s) did not "
                f"resolve a name; the {noun} list is a floor, not a total"
            )
    if agents and not (agent_notes or {}).get("roster_found"):
        lanes[AGENT_LANE]["advisories"].append(
            "the default agent roster was not located; every agent reads roster "
            "`absent`, so which agents a default session registers is unknown"
        )

    if plugins is not None:
        entry, pnotes = lanes[PLUGIN_LANE], plugin_notes or {}
        if pnotes.get("error"):
            entry["problems"].append(pnotes["error"])
        elif not plugins:
            entry["problems"].append(
                "no built-in plugin registration resolved - the plugin scan found nothing"
            )
        else:
            missing_plugins = [c for c in PLUGIN_CANARY if c not in plugins]
            if missing_plugins:
                entry["problems"].append(
                    f"canary built-in plugin(s) absent: {', '.join(missing_plugins)} - "
                    "the scan resolved nothing it should have"
                )
        if plugins and not pnotes.get("loader_found"):
            entry["advisories"].append(
                "the built-in plugin loader was not located; every plugin's load "
                "condition is unknown"
            )
        if pnotes.get("unresolved_names"):
            entry["advisories"].append(
                f"{len(pnotes['unresolved_names'])} built-in plugin registration(s) did "
                "not resolve a name; the built-in plugin list is a floor, not a total"
            )
        if pnotes.get("loaded_not_registered"):
            entry["advisories"].append(
                "the loader requires plugin(s) no registration was resolved for: "
                + ", ".join(pnotes["loaded_not_registered"])
                + "; the built-in plugin list is a floor, not a total"
            )
        if pnotes.get("duplicate_registrations"):
            entry["advisories"].append(
                "built-in plugin name(s) registered more than once; only the first "
                "registration is reported: "
                + ", ".join(sorted(set(pnotes["duplicate_registrations"])))
            )
        if pnotes.get("registered_not_loaded"):
            entry["advisories"].append(
                "registration(s) the loader never requires: "
                + ", ".join(pnotes["registered_not_loaded"])
                + "; they are not proven live, carry `in_loader: false`, and are "
                "left out of overlap detection"
            )
        partial = sorted(n for n, r in plugins.items() if r.get("partial"))
        if partial:
            entry["advisories"].append(
                "built-in plugin(s) with fields or components this read could not "
                "resolve: " + ", ".join(partial) + "; their component lists are floors"
            )

    problems: list[str] = []
    advisories: list[str] = list(top_advisories)
    for lane in present:
        lanes[lane]["status"] = _lane_status(
            lanes[lane]["problems"], lanes[lane]["advisories"]
        )
    all_broken = all(lanes[lane]["status"] == "broken" for lane in present)
    for lane in present:
        entry = lanes[lane]
        if entry["status"] == "broken" and all_broken:
            problems.extend(f"{lane}: {p}" for p in entry["problems"])
        elif entry["status"] == "broken":
            advisories.extend(
                f"{lane} lane broken: {p} (its counts are not reportable; the other "
                "lanes' counts stand)"
                for p in entry["problems"]
            )
        advisories.extend(f"{lane}: {a}" for a in entry["advisories"])

    return {
        "status": _lane_status(problems, advisories),
        "lanes": lanes,
        "cli_version": version,
        "validated_against": VALIDATED_AGAINST,
        "command_yield": round(yield_ratio, 3),
        "type_tokens": type_tokens,
        "registrars_seen": sorted(registrar_like),
        "registrar_route": skill_notes.get("registrar_route"),
        "problems": problems,
        "advisories": advisories,
    }


def _load_json(path: Path) -> Any | None:
    try:
        with path.open(encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, json.JSONDecodeError):
        return None


def scan_disk(root: Path) -> dict[str, Any]:
    out: dict[str, Any] = {"config_dir": str(root), "exists": root.is_dir()}

    settings = _load_json(root / "settings.json") or {}
    enabled = settings.get("enabledPlugins")
    if isinstance(enabled, dict):
        out["enabled_plugins"] = {
            "total_entries": len(enabled),
            "enabled": sorted(k for k, v in enabled.items() if v),
            "disabled": sorted(k for k, v in enabled.items() if not v),
        }
    else:
        out["enabled_plugins"] = {"total_entries": 0, "enabled": [], "disabled": []}
        out["enabled_plugins_note"] = "no enabledPlugins map in settings.json"

    known = _load_json(root / "plugins" / "known_marketplaces.json")
    if not isinstance(known, dict):
        known = {}
    marketplaces: dict[str, Any] = {}
    for name, entry in known.items():
        meta = entry or {}
        loc = meta.get("installLocation")
        marketplaces[name] = {
            "install_location": loc,
            "last_updated": meta.get("lastUpdated"),
            "plugins": scan_marketplace(Path(loc)) if loc else {},
        }
    out["marketplaces"] = marketplaces

    out["installed_plugins"] = scan_installed(root)
    out["config_scope_components"] = scan_config_scope(root)
    return out


_CLI_TEMP_DIR_RE = re.compile(
    r"temp_(?:local|npm|github|git|subdir|archive|command|unknown)"
    r"_\d{10,}_[a-z0-9]{1,6}(?:_x|\.clone)?"
)


def _cache_marketplaces(cache: Path) -> list[Path]:
    """Marketplace directories under the plugin cache, without the CLI's own
    temp directories (`temp_<source>_<ms>_<rand>[_x|.clone]`), which a failed
    marketplace clone leaves behind."""
    if not cache.is_dir():
        return []
    return sorted(
        p
        for p in cache.iterdir()
        if p.is_dir() and not _CLI_TEMP_DIR_RE.fullmatch(p.name)
    )


def scan_installed(root: Path) -> dict[str, Any]:
    """Plugins actually installed under the config dir's plugin cache.

    A marketplace checkout is a catalog of what is *available*; this is what is
    present locally. The two can disagree - a plugin can be installed from a
    marketplace that is no longer cached - so neither substitutes for the other.
    """
    out: dict[str, Any] = {}
    for marketplace in _cache_marketplaces(root / "plugins" / "cache"):
        plugins: dict[str, Any] = {}
        for entry in sorted(p for p in marketplace.iterdir() if p.is_dir()):
            candidate = entry
            if (
                not (entry / ".claude-plugin").is_dir()
                and not (entry / "skills").is_dir()
            ):
                subdirs = [d for d in sorted(entry.iterdir()) if d.is_dir()]
                if len(subdirs) == 1:
                    candidate = subdirs[0]
            plugins[entry.name] = scan_plugin(candidate)
        if plugins:
            out[marketplace.name] = plugins
    return out


def scan_marketplace(loc: Path) -> dict[str, Any]:
    found: dict[str, Any] = {}
    if not loc.is_dir():
        return found
    for parent in ("plugins", "external_plugins"):
        base = loc / parent
        if not base.is_dir():
            continue
        for entry in sorted(base.iterdir()):
            if entry.is_dir() and not entry.name.startswith("."):
                found[entry.name] = scan_plugin(entry) | {"catalog_section": parent}
    return found


def scan_plugin(root: Path) -> dict[str, Any]:
    manifest = _load_json(root / ".claude-plugin" / "plugin.json") or {}
    info: dict[str, Any] = {
        "version": manifest.get("version"),
        "has_manifest": bool(manifest),
        "components": {},
    }
    if isinstance(manifest.get("dependencies"), list):
        info["dependencies"] = manifest["dependencies"]

    for comp, spec in PLUGIN_COMPONENTS.items():
        names = _scan_component(root, spec, manifest)
        if names:
            info["components"][comp] = names
    return info


def _manifest_paths(manifest: dict[str, Any], key: str) -> list[str] | None:
    """Component locations a manifest declares, or None if it declares none.

    A declared path *replaces* the default directory rather than adding to it,
    so scanning the default tree regardless would report components a plugin
    does not actually ship. Dotted keys address the `experimental` block.
    """
    if not key:
        return None
    node: Any = manifest
    for part in key.split("."):
        if not isinstance(node, dict) or part not in node:
            return None
        node = node[part]
    if isinstance(node, str):
        return [node]
    if isinstance(node, list):
        return [p for p in node if isinstance(p, str)]
    return None


def _scan_component(
    root: Path, spec: dict[str, str], manifest: dict[str, Any]
) -> list[str]:
    declared = _manifest_paths(manifest, spec.get("manifest", ""))
    kind = spec["kind"]

    if kind == "file":
        if declared:
            return [d for d in declared if (root / d).is_file()]
        target = root / spec["file"]
        return [spec["file"]] if target.is_file() else []

    targets = [root / d for d in declared] if declared else [root / spec["dir"]]

    out: list[str] = []
    for target in targets:
        if target.is_file():
            out.append(target.name)
            continue
        if not target.is_dir():
            continue
        for entry in sorted(target.iterdir()):
            if kind == "dir-of-dirs":
                if entry.is_dir() and (entry / "SKILL.md").is_file():
                    out.append(entry.name)
            elif entry.is_file() and not entry.name.startswith("."):
                out.append(entry.name)
    return sorted(set(out))


def scan_config_scope(root: Path) -> dict[str, Any]:
    out: dict[str, Any] = {}
    skills = root / "skills"
    if skills.is_dir():
        out["skills"] = sorted(
            e.name
            for e in skills.iterdir()
            if e.is_dir() and (e / "SKILL.md").is_file()
        )
    for name in ("agents", "commands"):
        d = root / name
        if d.is_dir():
            out[name] = sorted(e.name for e in d.iterdir() if e.is_file())
    settings = _load_json(root / "settings.json") or {}
    if isinstance(settings.get("hooks"), dict):
        out["hooks_events"] = sorted(settings["hooks"].keys())
    mcp = _load_json(root / ".mcp.json")
    if isinstance(mcp, dict) and isinstance(mcp.get("mcpServers"), dict):
        out["mcp_servers"] = sorted(mcp["mcpServers"].keys())
    return out


_INSTRUCTION_GLOBS = (
    ":(glob)**/CLAUDE.md",
    ":(glob)**/CLAUDE.local.md",
    ":(glob)**/AGENTS.md",
    ":(glob)**/.claude/rules/**/*.md",
)
_CLAUDE_MD_SET = ("CLAUDE.md", ".claude/CLAUDE.md", "CLAUDE.local.md")
_SCOPE_ORDER = {"managed": 0, "user": 1, "project": 2, "local": 3}
_MANAGED_DIRS = {
    "Darwin": "/Library/Application Support/ClaudeCode",
    "Linux": "/etc/claude-code",
    "Windows": r"C:\Program Files\ClaudeCode",
}


def managed_policy_dir() -> Path | None:
    """The managed-policy CLAUDE.md directory for this OS, per the memory page."""
    found = _MANAGED_DIRS.get(platform.system())
    return Path(found) if found else None


def git_toplevel(path: Path) -> Path:
    try:
        out = subprocess.run(
            ["git", "-C", str(path), "rev-parse", "--show-toplevel"],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return path
    return Path(out) if out else path


def _repo_instruction_paths(root: Path) -> list[str]:
    """Repo-relative instruction-file paths: tracked and untracked, skipping
    ignored trees (a fresh clone lacks them), plus ignored CLAUDE.local.md
    files, which are gitignored by design. Outside a repo, the root only."""
    git = ["git", "-C", str(root), "ls-files", "-z", "--exclude-standard"]
    try:
        out = subprocess.run(
            [*git, "--cached", "--others", "--", *_INSTRUCTION_GLOBS],
            capture_output=True,
            check=True,
        ).stdout
        out += subprocess.run(
            [*git, "--others", "--ignored", "--", ":(glob)**/CLAUDE.local.md"],
            capture_output=True,
            check=True,
        ).stdout
    except (OSError, subprocess.CalledProcessError):
        found = [*_CLAUDE_MD_SET, "AGENTS.md", ".claude/AGENTS.md"]
        rules = root / ".claude" / "rules"
        if rules.is_dir():
            found += [p.relative_to(root).as_posix() for p in rules.rglob("*.md")]
        return sorted(p for p in found if (root / p).is_file())
    paths = set()
    for raw in out.split(b"\0"):
        try:
            paths.add(raw.decode("utf-8"))
        except UnicodeDecodeError:
            continue
    paths.discard("")
    return sorted(paths)


def _path_scoped(data: bytes) -> bool:
    m = re.match(rb"---\r?\n(.*?)\r?\n---", data, re.DOTALL)
    return bool(m and re.search(rb"^paths\s*:", m.group(1), re.MULTILINE))


def _instruction_dir(rel: str) -> str:
    """The directory a CLAUDE.md, CLAUDE.local.md or AGENTS.md belongs to:
    its parent, or the parent's parent when it sits in a `.claude` folder."""
    parent = rel.rpartition("/")[0]
    if parent == ".claude" or parent.endswith("/.claude"):
        parent = parent.rpartition("/")[0]
    return parent


def _classify(rel: str, present: set[str]) -> tuple[str, str, str] | None:
    name = rel.rpartition("/")[2]
    if re.search(r"(^|/)\.claude/rules/.+\.md$", rel):
        if not rel.startswith(".claude/rules/"):
            return "project", "rule", "on-demand"
        return "project", "rule", ""
    if name not in ("CLAUDE.md", "CLAUDE.local.md", "AGENTS.md"):
        return None
    folder = _instruction_dir(rel)
    root = folder == ""
    if name == "CLAUDE.local.md":
        return "local", "claude-local-md", "launch" if root else "on-demand"
    if name == "CLAUDE.md":
        return "project", "claude-md", "launch" if root else "on-demand"
    parts = folder.split("/") if folder else []
    prefixes = ["/".join(parts[:i]) + "/" if i else "" for i in range(len(parts) + 1)]
    if any(pre + p in present for pre in prefixes for p in _CLAUDE_MD_SET):
        return "project", "agents-md", "not-by-default"
    return "project", "agents-md", "launch" if root else "on-demand"


def _instruction_entry(
    path: Path, shown: str, scope: str, kind: str, loads: str
) -> dict[str, Any] | None:
    try:
        data = path.read_bytes()
    except OSError:
        return None
    if kind == "rule" and not loads:
        loads = "path-scoped" if _path_scoped(data) else "launch"
    return {
        "path": shown,
        "scope": scope,
        "kind": kind,
        "loads": loads,
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
    }


def instruction_files(
    project_root: Path, config_root: Path, home: Path, managed_dir: Path | None
) -> list[dict[str, Any]]:
    """Every managed, user and project instruction file, with a path relative
    to a symbolic prefix, the home directory (`~/`) or the project root, never
    absolute, so two runs from different homes over one repository compare
    equal."""
    try:
        user_prefix = "~/" + config_root.relative_to(home).as_posix() + "/"
    except ValueError:
        user_prefix = "$CLAUDE_CONFIG_DIR/"
    entries: list[dict[str, Any]] = []
    if managed_dir and (managed_dir / "CLAUDE.md").is_file():
        entries.append(
            _instruction_entry(
                managed_dir / "CLAUDE.md",
                "$MANAGED_POLICY_DIR/CLAUDE.md",
                "managed",
                "claude-md",
                "launch",
            )
        )
    user = [config_root / "CLAUDE.md"]
    if (config_root / "rules").is_dir():
        user += sorted((config_root / "rules").rglob("*.md"))
    for path in user:
        if path.is_file():
            rel = path.relative_to(config_root).as_posix()
            kind = "claude-md" if rel == "CLAUDE.md" else "rule"
            entries.append(
                _instruction_entry(
                    path,
                    user_prefix + rel,
                    "user",
                    kind,
                    "launch" if kind != "rule" else "",
                )
            )
    rels = _repo_instruction_paths(project_root)
    present = set(rels)
    for rel in rels:
        classified = _classify(rel, present)
        if classified:
            entries.append(_instruction_entry(project_root / rel, rel, *classified))
    found = [e for e in entries if e is not None]
    return sorted(found, key=lambda e: (_SCOPE_ORDER[e["scope"]], e["path"]))


MODS_ROLLOUT_FLAG = "tengu_plugin_hooks_modules"
BUILTIN_STATE_CAVEATS = (
    "`cached` is this account's flag value as last fetched into the global config; "
    "an absent key means the in-binary default applies.",
    "A gate read through the per-process pin (`pinnedFeatureValues`, as "
    "cc-plugin-diff's `isAvailable` reads `tengu_quiet_dolphin`) is fixed when the "
    "session starts. The cache can refresh later, so a running session may use a "
    "value other than `cached`.",
    "`enabled_setting` reads user, project and local settings only (local wins, "
    "then project, then user); managed settings and `--settings` are not read. A "
    "scope in `enabled_plugins_rejected` holds a non-Boolean value, so Claude Code "
    "ignores its whole `enabledPlugins` map and it contributes no override.",
)
_SETTINGS_PRECEDENCE = ("local", "project", "user")


def _settings_scopes(root: Path, project_root: Path) -> dict[str, Path]:
    """The user, project and local settings files; managed settings are not read."""
    return {
        "user": root / "settings.json",
        "project": project_root / ".claude" / "settings.json",
        "local": project_root / ".claude" / "settings.local.json",
    }


def _enabled_plugin_maps(
    scopes: dict[str, Path],
) -> tuple[dict[str, dict[str, Any]], dict[str, list[str]]]:
    enabled: dict[str, dict[str, Any]] = {}
    rejected: dict[str, list[str]] = {}
    for scope, path in scopes.items():
        data = _load_json(path)
        found = data.get("enabledPlugins") if isinstance(data, dict) else None
        found = found if isinstance(found, dict) else {}
        bad = sorted(k for k, v in found.items() if not isinstance(v, bool))
        if bad:
            rejected[scope] = bad
            found = {}
        enabled[scope] = found
    return enabled, rejected


def global_config_path(root: Path, custom: bool) -> Path:
    """`${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json`: inside a custom config dir,
    in the home directory for the default one. Never the custom dir's parent."""
    return (root if custom else Path.home()) / ".claude.json"


def custom_config_dir(
    config_dir: str | None, sources: transcript_sources.Sources, root: Path
) -> bool:
    """A sources-file root equal to `~/.claude` is the default dir, whose `.claude.json` sits in home."""
    if config_dir or os.environ.get("CLAUDE_CONFIG_DIR"):
        return True
    return (
        sources.origin == "file"
        and bool(sources.local())
        and root.expanduser().resolve() != (Path.home() / ".claude").resolve()
    )


def builtin_plugin_state(
    plugins: dict[str, dict[str, Any]],
    root: Path,
    project_root: Path,
    mods_flag_in_bundle: bool | None,
    custom_config_dir: bool,
) -> dict[str, Any]:
    gcfg_path = global_config_path(root, custom_config_dir)
    gcfg = _load_json(gcfg_path)
    cache = gcfg.get("cachedGrowthBookFeatures") if isinstance(gcfg, dict) else None
    cache_read = isinstance(cache, dict)

    def cached(flag: str) -> dict[str, Any]:
        if not cache_read:
            return {"cached": None, "cached_present": None}
        return {"cached": cache.get(flag), "cached_present": flag in cache}

    scopes = _settings_scopes(root, project_root)
    enabled, rejected = _enabled_plugin_maps(scopes)

    out: dict[str, Any] = {}
    for name, rec in sorted(plugins.items()):
        pid = rec.get("id")
        overrides = {s: m[pid] for s, m in enabled.items() if pid and pid in m}
        out[name] = {
            "id": pid,
            "default_enabled": rec.get("default_enabled"),
            "gate_flags": [
                {**flag, **cached(flag["flag"])} for flag in rec.get("gate_flags") or []
            ],
            "enabled_overrides": overrides,
            "enabled_setting": next(
                (overrides[s] for s in _SETTINGS_PRECEDENCE if s in overrides), None
            ),
        }
    return {
        "global_config": str(gcfg_path) if gcfg is not None else None,
        "flag_cache_read": cache_read,
        "settings_read": sorted(s for s, p in scopes.items() if p.is_file()),
        "enabled_plugins_rejected": rejected,
        "mods_flag": {
            "flag": MODS_ROLLOUT_FLAG,
            "in_bundle": mods_flag_in_bundle,
            **cached(MODS_ROLLOUT_FLAG),
        },
        "plugins": out,
        "caveats": list(BUILTIN_STATE_CAVEATS),
    }


SKILL_STATES = ("enabled", "disabled", "not-installed")


def _skill_overrides(scopes: dict[str, Path]) -> dict[str, Any]:
    """`skillOverrides` merged key by key, local over project over user."""
    merged: dict[str, Any] = {}
    for scope in reversed(_SETTINGS_PRECEDENCE):
        data = _load_json(scopes[scope])
        found = data.get("skillOverrides") if isinstance(data, dict) else None
        if isinstance(found, dict):
            merged.update(found)
    return merged


def _cached_plugin_root(entry: Path) -> Path | None:
    """The live copy under `cache/<marketplace>/<plugin>/`: the entry itself when
    it holds the plugin, else its newest version directory with no
    `.orphaned_at` marker, which an update or uninstall leaves on the old one."""
    if not entry.is_dir():
        return None
    if (entry / ".claude-plugin").is_dir() or (entry / "skills").is_dir():
        return entry
    live = [
        d for d in entry.iterdir() if d.is_dir() and not (d / ".orphaned_at").exists()
    ]
    return max(live, key=lambda d: (d.stat().st_mtime, d.name), default=None)


def _skill_files(root: Path, manifest: dict[str, Any]) -> list[Path]:
    """Each SKILL.md the plugin at `root` loads: `skills/` plus each directory
    the manifest's `skills` adds (a folder of `<name>/SKILL.md`, or one holding
    `SKILL.md` itself), else a root `SKILL.md` when neither exists."""
    declared = _manifest_paths(manifest, "skills")
    found: dict[Path, Path] = {}
    for d in [root / "skills", *(root / p for p in declared or [])]:
        if (d / "SKILL.md").is_file():
            found.setdefault(d.resolve(), d / "SKILL.md")
        elif d.is_dir():
            for sub in sorted(d.iterdir()):
                if (sub / "SKILL.md").is_file():
                    found.setdefault(sub.resolve(), sub / "SKILL.md")
    if declared is None and not (root / "skills").exists():
        if (root / "SKILL.md").is_file():
            found.setdefault(root.resolve(), root / "SKILL.md")
    return sorted(found.values())


def _index_record(
    plugin: str,
    skill_md: Path,
    state: str,
    source: str,
    root_skill: str | None = None,
) -> dict[str, Any]:
    try:
        text = skill_md.read_text(encoding="utf-8", errors="replace")
    except OSError:
        text = ""
    fm = _frontmatter(text)
    skill = root_skill or skill_md.parent.name
    return {
        "plugin": plugin,
        "skill": skill,
        "name": fm.get("name") or skill,
        "description": fm.get("description"),
        "when_to_use": fm.get("when_to_use"),
        "state": state,
        "source": source,
    }


def _plugin_state(
    pid: str,
    enabled: dict[str, dict[str, Any]],
    entry: dict[str, Any],
    manifest: dict[str, Any],
) -> str:
    """The winning `enabledPlugins` value for `pid`, else `defaultEnabled` from
    the marketplace entry, then plugin.json, then true."""
    for scope in _SETTINGS_PRECEDENCE:
        if pid in enabled[scope]:
            return "enabled" if enabled[scope][pid] else "disabled"
    for declared in (entry, manifest):
        if isinstance(declared.get("defaultEnabled"), bool):
            return "enabled" if declared["defaultEnabled"] else "disabled"
    return "enabled"


def _plugin_records(
    pid: str,
    root: Path,
    source: str,
    enabled: dict[str, dict[str, Any]] | None,
    entry: dict[str, Any],
) -> list[dict[str, Any]]:
    manifest = _load_json(root / ".claude-plugin" / "plugin.json")
    manifest = manifest if isinstance(manifest, dict) else {}
    state = (
        "not-installed"
        if enabled is None
        else _plugin_state(pid, enabled, entry, manifest)
    )
    declared_name = manifest.get("name")
    plugin_name = (
        declared_name
        if isinstance(declared_name, str) and declared_name
        else pid.rsplit("@", 1)[0]
    )
    top = root.resolve()
    return [
        _index_record(
            pid,
            md,
            state,
            source,
            plugin_name if md.parent.resolve() == top else None,
        )
        for md in _skill_files(root, manifest)
    ]


def skills_index(root: Path, project_root: Path) -> list[dict[str, Any]]:
    """One record per skill: installed plugins from the cache, the rest of each
    known marketplace from its checkout, and personal and project skills.

    A marketplace entry with a remote source and no cached copy becomes one
    plugin-level row with `skill: null`: its SKILL.md files are not on this
    machine, and the index makes no network fetch.
    """
    scopes = _settings_scopes(root, project_root)
    enabled, _ = _enabled_plugin_maps(scopes)
    cache = root / "plugins" / "cache"
    records: list[dict[str, Any]] = []
    catalogued: set[tuple[str, str]] = set()

    known = _load_json(root / "plugins" / "known_marketplaces.json")
    for market, meta in sorted((known if isinstance(known, dict) else {}).items()):
        loc = meta.get("installLocation") if isinstance(meta, dict) else None
        catalog = (
            _load_json(Path(loc) / ".claude-plugin" / "marketplace.json")
            if isinstance(loc, str)
            else None
        )
        entries = catalog.get("plugins") if isinstance(catalog, dict) else None
        for entry in entries if isinstance(entries, list) else []:
            name = entry.get("name") if isinstance(entry, dict) else None
            if not isinstance(name, str) or not name:
                continue
            catalogued.add((market, name))
            pid = f"{name}@{market}"
            cached = _cached_plugin_root(cache / market / name)
            if cached is not None:
                records += _plugin_records(pid, cached, "cache", enabled, entry)
            elif isinstance(entry.get("source"), str):
                records += _plugin_records(
                    pid, Path(loc) / entry["source"], "checkout", None, entry
                )
            else:
                description = entry.get("description")
                records.append(
                    {
                        "plugin": pid,
                        "skill": None,
                        "name": name,
                        "description": description
                        if isinstance(description, str)
                        else None,
                        "when_to_use": None,
                        "state": "not-installed",
                        "source": "marketplace-manifest",
                    }
                )

    for market_dir in _cache_marketplaces(cache):
        for plugin_dir in sorted(p for p in market_dir.iterdir() if p.is_dir()):
            if (market_dir.name, plugin_dir.name) in catalogued:
                continue
            cached = _cached_plugin_root(plugin_dir)
            if cached is not None:
                pid = f"{plugin_dir.name}@{market_dir.name}"
                records += _plugin_records(pid, cached, "cache", enabled, {})

    overrides = _skill_overrides(scopes)
    for plugin, base in (
        ("user", root / "skills"),
        ("project", project_root / ".claude" / "skills"),
    ):
        if not base.is_dir():
            continue
        for sub in sorted(base.iterdir()):
            if not (sub / "SKILL.md").is_file():
                continue
            rec = _index_record(plugin, sub / "SKILL.md", "enabled", "config-scope")
            if "off" in (overrides.get(rec["name"]), overrides.get(rec["skill"])):
                rec["state"] = "disabled"
            records.append(rec)
    return records


_BINARY_LANES = (
    ("builtin_commands", "command"),
    ("bundled_skills", "skill"),
    ("bundled_workflows", "workflow"),
    (AGENT_LANE, "agent"),
    (TOOL_LANE, "tool"),
)


def undetermined_fields(report: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, list[str]] = {
        "model_invocable_null": [],
        "user_invocable_null": [],
        "description_unresolved": [],
        "argument_hint_unresolved": [],
    }
    for lane, _ in _BINARY_LANES:
        for name, entry in (report.get(lane) or {}).items():
            for rec in registrations_of(entry):
                if rec.get("internal"):
                    continue
                if rec.get("model_invocable") is None:
                    out["model_invocable_null"].append(name)
                if rec.get("user_invocable") is None:
                    out["user_invocable_null"].append(name)
                if rec.get("description_source") == "unresolved":
                    out["description_unresolved"].append(name)
                if rec.get("argument_hint_source") == "unresolved":
                    out["argument_hint_unresolved"].append(name)
    return {k: {"count": len(v), "names": sorted(set(v))} for k, v in out.items()}


def extract_binary(src: str, meta: dict[str, Any]) -> dict[str, Any]:
    braces = build_brace_map(src)
    meta["brace_pairs"] = len(braces.pairs)
    commands = extract_builtin_commands(src, braces)
    skills, skill_notes = extract_bundled_skills(src, braces)
    workflows, workflow_notes = extract_bundled_workflows(src, braces)
    agents, agent_notes = extract_builtin_agents(src, braces)
    tools, tool_notes = extract_builtin_tools(src, braces)
    plugins, plugin_notes = extract_builtin_plugins(src, braces)
    plugin_notes["mods_flag_in_bundle"] = MODS_ROLLOUT_FLAG in src
    plugin_backed = extract_plugin_backed(src, braces)

    for name, plugin in plugin_backed.items():
        if name in commands:
            commands[name]["plugin_name"] = plugin
            commands[name]["source"] = "plugin-backed-builtin"
        elif name in skills:
            for registration in registrations_of(skills[name]):
                registration["plugin_name"] = plugin
                registration["source"] = "plugin-backed-builtin"

    for name in commands.keys() & skills.keys():
        del commands[name]

    out: dict[str, Any] = {
        "builtin_commands": commands,
        "bundled_skills": skills,
        "bundled_skill_notes": skill_notes,
        "bundled_workflows": workflows,
        "bundled_workflow_notes": workflow_notes,
        AGENT_LANE: agents,
        "builtin_agent_notes": agent_notes,
        TOOL_LANE: tools,
        "builtin_tool_notes": tool_notes,
        PLUGIN_LANE: plugins,
        "builtin_plugin_notes": plugin_notes,
        "plugin_backed": plugin_backed,
    }
    out["integrity"] = check_integrity(
        src,
        commands,
        skills,
        skill_notes,
        plugin_backed,
        int(meta.get("runs_below_floor", 0) or 0),
        workflows,
        workflow_notes,
        agents=agents,
        agent_notes=agent_notes,
        tools=tools,
        tool_notes=tool_notes,
        plugins=plugins,
        plugin_notes=plugin_notes,
    )
    out["integrity"]["undetermined"] = undetermined_fields(out)
    return out


def _read_with_parser(
    report: dict[str, Any],
    args: argparse.Namespace,
    src: str,
    meta: dict[str, Any],
    spans: list[tuple[int, int]],
    paths: dict[int, str] | None = None,
) -> None:
    mode = args.reader
    block: dict[str, Any] = {"name": mode}
    report["reader"] = block
    try:
        reader, info = parser_reader.open_reader(getattr(args, "deps_dir", None))
        with reader:
            started = time.perf_counter()
            unparsed = []
            reader.set_module_paths(src, paths or {})
            for start, end in spans:
                ok, error = reader.parse_module(src, start, end)
                if not ok:
                    unparsed.append({"offset": start, "error": error})
            info["parse_seconds"] = round(time.perf_counter() - started, 3)
            baseline = extract_binary(src, dict(meta)) if mode == "compare" else None
            started = time.perf_counter()
            with use_reader(reader):
                sections = extract_binary(src, meta)
            info["extract_seconds"] = round(time.perf_counter() - started, 3)
            info["binding_lookups"] = reader.lookups
            info["write_lookups"] = reader.write_lookups
            info["flow_lookups"] = reader.flow_lookups
    except parser_reader.ReaderBroken as exc:
        block.update(status="broken", reason=exc.reason, remediation=exc.command)
        report["sources"]["binary"] = {
            "available": False,
            **meta,
            "error": f"parser reader broken: {exc}",
        }
        return
    block.update(info, modules=len(spans), unparsed=unparsed)
    report.update(sections)
    report["sources"]["binary"] = {"available": True, **meta}
    problems = []
    if unparsed:
        problems.append(
            f"parser reader: {len(unparsed)} of {len(spans)} bundle modules do not "
            "parse, so the parser cannot answer for them"
        )
    if baseline is not None:
        block["compare"] = compare_reports(baseline, sections)
        if block["compare"]["failed"]:
            problems.append(
                f"reader compare: {block['compare']['disallowed']} value(s) differ "
                "between the regex and parser readers (value->value)"
            )
    block["status"] = "broken" if problems else "ok"
    if problems:
        report["integrity"]["problems"].extend(problems)
        report["integrity"]["status"] = "broken"


def build_report(args: argparse.Namespace) -> dict[str, Any]:
    report: dict[str, Any] = {
        "schema": 1,
        "host": {
            "platform": platform.system(),
            "python": platform.python_version(),
        },
        "sources": {},
    }

    if not args.disk_only:
        binary, how = pick_binary(args.binary)
        reader = getattr(args, "reader", "regex")
        if binary is None:
            report["sources"]["binary"] = {"available": False, "reason": how}
        else:
            spans: list[tuple[int, int]] | None = [] if reader != "regex" else None
            paths: dict[int, str] = {}
            src, meta = read_bundle(binary, spans, paths)
            meta["selected_by"] = how
            if src is None:
                report["sources"]["binary"] = {"available": False, **meta}
            elif spans is None:
                report.update(extract_binary(src, meta))
                report["sources"]["binary"] = {"available": True, **meta}
            else:
                _read_with_parser(report, args, src, meta, spans, paths)

    if getattr(args, "docs", False):
        report["docs_crosscheck"] = build_crosscheck(
            report,
            docs_file=args.docs_file,
            changelog_file=args.changelog_file,
            tools_file=getattr(args, "tools_docs_file", None),
        )

    if not args.binary_only:
        lookup = transcript_sources.lookup_report(
            args.sources_file,
            transcript_sources.retry_argv(__file__, args.argv),
            args.diagnostics_dir,
        )
        root = (
            Path(args.config_dir)
            if args.config_dir
            else transcript_sources.first_local_config_dir(lookup.sources)
        )
        report["header"] = lookup.header
        report["sources"]["disk"] = {"available": True}
        report["disk"] = scan_disk(root)

        project_root = Path(args.project_dir) if args.project_dir else Path.cwd()
        project_claude = project_root / ".claude"
        report["project"] = {
            "root": str(project_root),
            "present": project_claude.is_dir(),
            "components": scan_config_scope(project_claude)
            if project_claude.is_dir()
            else {},
        }
        report["instruction_files"] = instruction_files(
            git_toplevel(project_root), root, Path.home(), managed_policy_dir()
        )
        if PLUGIN_LANE in report:
            report["builtin_plugin_state"] = builtin_plugin_state(
                report[PLUGIN_LANE],
                root,
                project_root,
                report["builtin_plugin_notes"].get("mods_flag_in_bundle"),
                custom_config_dir(args.config_dir, lookup.sources, root),
            )

    return report


def main(argv: list[str] | None = None) -> int:
    if sys.version_info < MIN_PYTHON:
        print(
            f"python {MIN_PYTHON[0]}.{MIN_PYTHON[1]}+ required, running "
            f"{platform.python_version()}",
            file=sys.stderr,
        )
        return 2

    ap = argparse.ArgumentParser(
        description="Enumerate the Claude Code ecosystem on this machine (read-only)."
    )
    ap.add_argument(
        "--binary", help="path to the claude executable (default: auto-detect)"
    )
    ap.add_argument(
        "--config-dir",
        help="config dir (default: the first local source's, else $CLAUDE_CONFIG_DIR or ~/.claude)",
    )

    ap.add_argument(
        "--sources-file",
        default="",
        help="the transcript_sources_file option: the first local source is the config dir",
    )
    ap.add_argument(
        "--diagnostics-dir", help="write a lookup gap here as a diagnostics record"
    )
    ap.add_argument(
        "--project-dir", help="project root whose .claude tree to scan (default: cwd)"
    )
    ap.add_argument("--binary-only", action="store_true", help="skip the disk scan")
    ap.add_argument("--disk-only", action="store_true", help="skip reading the binary")
    ap.add_argument("--out", help="write JSON here instead of stdout")
    ap.add_argument(
        "--docs",
        action="store_true",
        help="cross-check the built-in surface against the live commands page and "
        "changelog (network; a fetch failure degrades the docs_crosscheck block only)",
    )
    ap.add_argument(
        "--docs-file", help="read the commands page from this file (implies --docs)"
    )
    ap.add_argument(
        "--changelog-file", help="read the changelog from this file (implies --docs)"
    )
    ap.add_argument(
        "--tools-docs-file",
        help="read the tools reference from this file (implies --docs)",
    )
    ap.add_argument(
        "--self-check",
        action="store_true",
        help="print only the integrity verdict; exit 0 ok, 1 broken, 3 degraded "
        "(2 stays argparse's usage error). For CI and scheduled drift checks.",
    )
    ap.add_argument(
        "--reader",
        choices=("regex", "parser", "compare"),
        default="regex",
        help="bundle reader: regex (default), the text reader; parser, which "
        "installs the pinned JavaScript parser on first use (needs node and "
        "npm) and fails closed without it; compare, which runs both and "
        "reports every difference",
    )
    ap.add_argument(
        "--deps-dir",
        help="install base for the parser's npm packages (default: "
        "$CLAUDE_PLUGIN_DATA, a checkout's .work/, or the plugin data directory)",
    )
    ap.add_argument(
        "--skills-index",
        action="store_true",
        help="print only a JSON array with one record per skill (installed, "
        "disabled and not installed), read from disk; the binary is not read",
    )
    ap.add_argument(
        "--exclude",
        help="with --skills-index, drop records in these comma-separated states: "
        + ", ".join(SKILL_STATES),
    )
    args = ap.parse_args(argv)
    args.argv = sys.argv[1:] if argv is None else list(argv)

    if args.exclude is not None and not args.skills_index:
        print("--exclude requires --skills-index", file=sys.stderr)
        return 2
    if args.skills_index:
        excluded = {s.strip() for s in (args.exclude or "").split(",") if s.strip()}
        unknown = sorted(excluded - set(SKILL_STATES))
        if unknown:
            print(f"--exclude: unknown state {', '.join(unknown)}", file=sys.stderr)
            return 2
        try:
            root = (
                Path(args.config_dir)
                if args.config_dir
                else transcript_sources.first_local_config_dir(
                    transcript_sources.lookup_report(args.sources_file, ()).sources
                )
            )
        except transcript_sources.SourcesError as exc:
            print(f"--sources-file: {exc}", file=sys.stderr)
            return 2
        project_root = Path(args.project_dir) if args.project_dir else Path.cwd()
        records = [
            r for r in skills_index(root, project_root) if r["state"] not in excluded
        ]
        return _emit(json.dumps(records, indent=1, sort_keys=True), args.out)

    if args.binary_only and args.disk_only:
        print("--binary-only and --disk-only are mutually exclusive", file=sys.stderr)
        return 2

    args.docs = bool(
        args.docs or args.docs_file or args.changelog_file or args.tools_docs_file
    )
    if args.self_check:
        args.disk_only = False
        args.binary_only = True
        args.docs = False

    try:
        report = build_report(args)
    except transcript_sources.SourcesError as exc:
        print(f"--sources-file: {exc}", file=sys.stderr)
        return 2

    if args.self_check:
        integrity = report.get("integrity")
        if integrity is None:
            binsrc = report.get("sources", {}).get("binary", {})
            reason = (
                binsrc.get("error")
                or binsrc.get("reason")
                or "binary source unavailable"
            )
            print(f"BROKEN: {reason}")
            return 1
        print(
            f"{integrity['status'].upper()}: cli {integrity['cli_version']}, "
            f"validated against {integrity['validated_against']}"
        )
        for lane, entry in (integrity.get("lanes") or {}).items():
            print(f"  lane {lane}: {entry['status']}")
        reader = report.get("reader")
        if reader:
            print(
                f"  reader {reader['name']}: {reader['status']}, "
                f"{reader['modules'] - len(reader['unparsed'])} of "
                f"{reader['modules']} modules parse"
            )
        for p in integrity["problems"]:
            print(f"  problem:  {p}")
        for a in integrity["advisories"]:
            print(f"  advisory: {a}")
        return {"ok": 0, "broken": 1, "degraded": 3}[integrity["status"]]

    return _emit(json.dumps(report, indent=1, sort_keys=True), args.out)


def _emit(text: str, out: str | None) -> int:
    if out:
        try:
            Path(out).write_text(text, encoding="utf-8")
        except OSError as exc:
            print(f"error: cannot write --out {out}: {exc}", file=sys.stderr)
            return 2
        print(f"wrote {out}", file=sys.stderr)
    else:
        print(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
