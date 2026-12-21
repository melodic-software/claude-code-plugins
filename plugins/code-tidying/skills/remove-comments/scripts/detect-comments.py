#!/usr/bin/env python3
"""Language-aware comment-residue detector for detect.sh.

Reads NUL-delimited target paths from stdin (files or directories), expands
directories while pruning .git, filters to code files (code-extensions.txt and
code-shebang.ere), applies optional --exclude-from globs and --added-since
hunks, extracts comments via lib/comment_lexer.py, classifies residue shapes,
and emits either detect.sh's text format or one JSON object (--json).

Strictly read-only.
"""

from __future__ import annotations

import argparse
import fnmatch
import importlib.util
import json
import multiprocessing
import os
import posixpath
import re
import shutil
import subprocess
import sys
from functools import lru_cache
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent


@lru_cache(maxsize=1)
def _lexer_module():
    spec = importlib.util.spec_from_file_location(
        "_comment_lexer", SCRIPT_DIR / "lib" / "comment_lexer.py"
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("comment_lexer.py unavailable")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


SCRIPTS_DIR = Path(__file__).resolve().parents[3] / "scripts"

CODE_EXT_PATH = SCRIPTS_DIR / "code-extensions.txt"
GENERATED_MARKER_PATH = SCRIPTS_DIR / "generated-marker.ere"
SHEBANG_PATH = SCRIPTS_DIR / "code-shebang.ere"

_SB = r"(?:^|[^a-z0-9])"
_EB = r"(?:[^a-z0-9]|$)"
_EV = r"(?:ships?|shipped|lands?|landed|releases?|released|merges?|merged|fix(?:es|ed)?|resolved|available|supports?|upgrades?|upgraded)"

_SANCTIONED_TODO_RE = re.compile(r"(?:^\s*|[,;:.]\s+|\(\s*)(?:TODO|FIXME|HACK|XXX)[(:]")
_LICENSE_RES = (
    re.compile(r"spdx-license-identifier|licensed\s+under|license:"),
    re.compile(r"copyright\s*(?:\(c\)|©|[0-9]{4})"),
    re.compile(r"^\s*copyright"),
    re.compile(r"\(c\)\s*[0-9]{4}"),
)
_WORKAROUND_CUE_RE = re.compile(
    r"(?:^|[^a-z0-9_])(?:work[-\s]?arounds?|works\s+around|working\s+around|worked\s+around)(?:[^a-z0-9_]|$)"
)
_WORKAROUND_JUST_RES = (
    re.compile(r"https?://|#[0-9]+|" + _SB + r"rfc[\s-]?[0-9]+"),
    re.compile(_SB + r"until(?:\s+[a-z]+){0,2}\s+v?[0-9]"),
    re.compile(_SB + r"until[^a-z0-9](?:.*[^a-z0-9])?" + _EV + _EB),
    re.compile(
        _SB
        + r"(?:remove|drop|delete|revert)(?:\s+[a-z0-9]+)?\s+(?:when|once|after)"
        + _EB
    ),
    re.compile(
        _SB
        + r"once"
        + _EB
        + r".*"
        + _SB
        + r"(?:ships|lands|releases|merges|is\s+(?:fixed|released|merged|resolved|available))"
        + _EB
    ),
)
_HISTORY_RES = (
    re.compile(_SB + r"(?:used\s+to|no\s+longer|previously|formerly)" + _EB),
    re.compile(
        _SB
        + r"(?:changed\s+(?:from|to)|renamed\s+(?:from|to)|refactored\s+(?:from|to|into))"
        + _EB
    ),
    re.compile(
        _SB
        + r"(?:we\s+(?:switched|changed|pivoted|migrated)|this\s+(?:used\s+to|was\s+(?:previously|formerly)))"
        + _EB
    ),
    re.compile(_SB + r"now\s+(?:(?:does|returns|handles|uses)" + _EB + r"|it\s)"),
)
_PLAN_RES = (
    re.compile(_SB + r"(?:per\s+the\s+plan|as\s+planned|replaces\s+the\s+old)" + _EB),
    re.compile(_SB + r"in\s+this\s+(?:pr|change|refactor|commit|session)" + _EB),
    re.compile(
        _SB + r"(?:task|plan|phase|step)\s+#?[0-9]+\s+(?:of|in)\s+the\s+plan" + _EB
    ),
)
_CONV_RES = (
    re.compile(
        _SB
        + r"(?:per\s+your\s+request|as\s+requested|per\s+our\s+(?:conversation|discussion|chat))"
        + _EB
    ),
    re.compile(
        _SB
        + r"as\s+(?:you|we)\s+(?:asked|requested|discussed|mentioned|said|wanted|decided)"
        + _EB
    ),
    re.compile(
        _SB + r"(?:you\s+(?:asked|wanted|mentioned|requested)|like\s+you\s+said)" + _EB
    ),
)
_ORIGIN_RES = (
    re.compile(
        r"(?:^\s*|[,;:]\s+|\(\s*)(?:ported|copied|migrated|adapted|borrowed|lifted|taken)\s+from"
        + _EB
    ),
    re.compile(
        r"(?:^\s*|[,;:]\s+)(?:added|merged|introduced|backported|ported)\s+(?:on\s+)?[0-9]{4}-[0-9]{2}-[0-9]{2}(?:t[0-9:]{4,8}z?)?"
        + _EB
    ),
)
_REPLACES_OLD_RE = re.compile(r"replaces\s+the\s+old")
_WEAK_RES = (
    re.compile(_SB + r"(?:as\s+before|always\s+used)" + _EB),
    re.compile(_SB + r"the\s+old\s+[a-z0-9]"),
    re.compile(_SB + r"phase\s+[0-9]+(?:[a-z]" + _EB + r"|\s*(?:[^a-z0-9\s]|$))"),
)
_TICKET_RES = (
    re.compile(
        r"see\s+(?:pr|mr|issue)"
        r"|(?:^|[^a-z0-9])(?:pr|issue|mr)\s*#?[0-9]"
        r"|github\.com/\S+/(?:pull|issues)/[0-9]+"
        r"|[a-z0-9_.-]+/[a-z0-9_.-]+#[0-9]+"
        r"|(?:^|[^a-z0-9_.-])[a-z0-9][a-z0-9_.-]{2,}#[0-9]+(?:[^a-z0-9]|$)"
        r"|from\s+branch"
        r"|from\s+(?:the\s+)?[a-z0-9][a-z0-9._/-]*\s+branch"
        r"|in\s+this\s+session(?:[^a-z0-9]|$)"
    ),
    re.compile(r"(?:ticket|issue|jira|linear)(?:\s#?[a-z0-9]*-?[0-9]|-[0-9])"),
)

_ANY_SHAPE_CUE_RE = re.compile(
    r"used\s+to|no\s+longer|previously|formerly|changed|renamed|refactored|"
    r"switched|pivoted|migrated|now\s+|plan|replaces|in\s+this|"
    r"request|conversation|discussion|chat|asked|discussed|mentioned|said|"
    r"wanted|decided|ported|copied|adapted|borrowed|lifted|taken|"
    r"added|merged|introduced|backported|before|always|old|phase|"
    r"work|#|github\.com|branch|session|ticket|issue|jira|linear|"
    r"(?:^|[^a-z0-9])(?:pr|mr)"
)

TIER_1_SHAPES = frozenset(
    {"history-narration", "plan-reference", "conversational-antecedent", "origin-note"}
)
TIER_2_SHAPES = frozenset(
    {"history-narration-weak", "ticket-pr-residue", "unjustified-workaround"}
)


@lru_cache(maxsize=1)
def _code_extensions() -> frozenset[str]:
    return frozenset(
        line.strip().lower()
        for line in CODE_EXT_PATH.read_text(encoding="utf-8").splitlines()
        if line.strip()
    )


@lru_cache(maxsize=1)
def _shebang_re() -> re.Pattern[str]:
    pat = SHEBANG_PATH.read_text(encoding="utf-8").strip()
    for posix, repl in (("[:blank:]", " \t"), ("[:space:]", r"\s")):
        pat = pat.replace(posix, repl)
    return re.compile(pat)


@lru_cache(maxsize=1)
def _generated_marker_res() -> tuple[re.Pattern[str], ...]:
    if not GENERATED_MARKER_PATH.is_file():
        return ()
    out = []
    posix_map = (
        ("[:blank:]", " \t"),
        ("[:space:]", r"\s"),
        ("[:alnum:]", "A-Za-z0-9"),
        ("[:punct:]", r"!\"#$%&'()*+,\-./:;<=>?@\[\\\]^_`{|}~"),
    )
    for raw in GENERATED_MARKER_PATH.read_text(encoding="utf-8").splitlines():
        pat = raw.strip()
        if not pat:
            continue
        for posix, repl in posix_map:
            pat = pat.replace(posix, repl)
        out.append(re.compile(pat, re.IGNORECASE))
    return tuple(out)


def _is_code_file(path: str, code_exts: frozenset[str]) -> bool:
    p = Path(path)
    name = p.name
    if "." in name:
        return name.rsplit(".", 1)[1].lower() in code_exts
    if not p.is_file():
        return False
    try:
        with p.open(encoding="utf-8", errors="replace") as fh:
            first = fh.readline()
    except OSError:
        return False
    return bool(_shebang_re().match(first))


def _trim_excerpt(line: str) -> str:
    s = line.replace("\r", "").lstrip()
    return s[:117] + "..." if len(s) > 120 else s


def _shape_tier(shape: str) -> int:
    if shape in TIER_1_SHAPES:
        return 1
    if shape in TIER_2_SHAPES:
        return 2
    return 3


def _has_license_cue(ct: str) -> bool:
    lc = ct.lower()
    return any(r.search(lc) for r in _LICENSE_RES)


def _has_workaround_cue(ct: str) -> bool:
    return bool(_WORKAROUND_CUE_RE.search(ct.lower()))


def _has_workaround_justification(ct: str) -> bool:
    lc = ct.lower()
    return any(r.search(lc) for r in _WORKAROUND_JUST_RES)


def _detect_shapes_text(
    ct: str,
    in_license_block: bool,
    in_justified_run: bool,
    trace_counter: list[int] | None = None,
) -> list[str]:
    if trace_counter is not None:
        trace_counter[0] += 1
    if not ct.strip():
        return []
    lc = ct.lower()
    if not _ANY_SHAPE_CUE_RE.search(lc):
        return []
    shapes: list[str] = []

    if any(r.search(lc) for r in _HISTORY_RES):
        shapes.append("history-narration")
    if any(r.search(lc) for r in _PLAN_RES):
        shapes.append("plan-reference")
    if any(r.search(lc) for r in _CONV_RES):
        shapes.append("conversational-antecedent")

    sanctioned = bool(_SANCTIONED_TODO_RE.search(ct))
    if (
        not sanctioned
        and not in_license_block
        and any(r.search(lc) for r in _ORIGIN_RES)
    ):
        shapes.append("origin-note")

    wk = _REPLACES_OLD_RE.sub(" ", lc)
    if any(r.search(wk) for r in _WEAK_RES):
        shapes.append("history-narration-weak")

    workaround = _has_workaround_cue(ct)
    if workaround and not in_justified_run and not _has_workaround_justification(ct):
        shapes.append("unjustified-workaround")

    if not workaround and not sanctioned and any(r.search(lc) for r in _TICKET_RES):
        shapes.append("ticket-pr-residue")

    return shapes


def _run_lines_with(
    n_lines: int, comment_text: dict[int, str], comment_only: set[int], pred
) -> set[int]:
    marked: set[int] = set()
    start = 0
    cue = False
    for ln in range(1, n_lines + 1):
        if ln in comment_only:
            if start == 0:
                start = ln
            if not cue and pred(comment_text.get(ln, "")):
                cue = True
        else:
            if start > 0 and cue:
                marked.update(range(start, ln))
            start = 0
            cue = False
    if start > 0 and cue:
        marked.update(range(start, n_lines + 1))
    return marked


def _audit_with_spans(
    file_path: str,
    lines: list[str],
    spans: tuple[dict[int, str], set[int]],
    added_lines: set[int] | None,
    trace_counter: list[int] | None,
) -> list[dict]:
    comment_text, comment_only = spans
    n_lines = len(lines)
    license_block = _run_lines_with(
        n_lines, comment_text, comment_only, _has_license_cue
    )
    justified_run = _run_lines_with(
        n_lines, comment_text, comment_only, _has_workaround_justification
    )

    def in_scope(*lns: int) -> bool:
        return added_lines is None or any(ln in added_lines for ln in lns)

    findings: list[dict] = []
    prev_line = ""
    prev_ct = ""
    prev_shapes: list[str] = []

    for ln, raw_line in enumerate(lines, 1):
        if not in_scope(ln - 1, ln, ln + 1) or (
            "comment-residue-ignore" in prev_line
            or "comment-residue-ignore" in raw_line
        ):
            prev_line = raw_line
            prev_ct = ""
            prev_shapes = []
            continue

        cur_raw_ct = comment_text.get(ln)
        shapes = (
            _detect_shapes_text(
                cur_raw_ct, ln in license_block, ln in justified_run, trace_counter
            )
            if cur_raw_ct is not None
            else []
        )

        ct = (
            cur_raw_ct.strip()
            if (ln in comment_only and cur_raw_ct is not None)
            else ""
        )
        if ct and prev_ct and in_scope(ln - 1, ln):
            joined_text = f"{prev_ct} {ct}"
            joined_shapes = _detect_shapes_text(
                joined_text, ln in license_block, ln in justified_run, trace_counter
            )
            if joined_shapes:
                joined_excerpt = _trim_excerpt(joined_text)
                seen = set(shapes) | set(prev_shapes)
                for shape in joined_shapes:
                    if shape in seen:
                        continue
                    findings.append(
                        {
                            "file": file_path,
                            "tier": _shape_tier(shape),
                            "shape": shape,
                            "line": ln - 1,
                            "excerpt": joined_excerpt,
                        }
                    )

        if shapes and in_scope(ln):
            excerpt = _trim_excerpt(raw_line)
            findings.extend(
                {
                    "file": file_path,
                    "tier": _shape_tier(shape),
                    "shape": shape,
                    "line": ln,
                    "excerpt": excerpt,
                }
                for shape in shapes
            )

        prev_line = raw_line
        prev_ct = ct
        prev_shapes = shapes

    return findings


def _is_upstream_generated(lines: list[str]) -> bool:
    marker_res = _generated_marker_res()
    return bool(marker_res) and any(
        r.search(line) for line in lines[:10] for r in marker_res
    )


def audit_file(
    display_path: str,
    fs_path: str,
    added_lines: set[int] | None = None,
    trace_counter: list[int] | None = None,
) -> tuple[list[dict], bool]:
    p = Path(fs_path)
    if not p.is_file():
        return [], False
    try:
        raw = p.read_bytes()
    except OSError:
        return [], False
    text = (
        raw.decode("utf-8", errors="replace").replace("\r\n", "\n").replace("\r", "\n")
    )
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    lexer = _lexer_module()
    kind, comment_text, comment_only = lexer.extract_comments(fs_path, text, len(lines))
    findings = _audit_with_spans(
        display_path, lines, (comment_text, comment_only), added_lines, trace_counter
    )
    if kind == "js_ts" and (findings or "`" in text):
        pyg = lexer.extract_pygments_comments(fs_path, text, len(lines))
        if pyg is not None:
            findings = _audit_with_spans(display_path, lines, pyg, added_lines, None)
    upstream = bool(findings) and _is_upstream_generated(lines)
    return findings, upstream


def _norm_posix(path: str) -> str:
    s = path.replace("\\", "/")
    if not s:
        return ""
    norm = posixpath.normpath(s)
    return "" if norm == "." else norm


def _strip_prefix(posix_path: str, prefixes: tuple[str, ...]) -> str | None:
    norm_path = _norm_posix(posix_path)
    cmp_path = norm_path.lower() if os.name == "nt" else norm_path
    for prefix in prefixes:
        if not prefix:
            continue
        p = _norm_posix(prefix).rstrip("/") + "/"
        cmp_p = p.lower() if os.name == "nt" else p
        if cmp_path.startswith(cmp_p):
            return norm_path[len(p) :]
    return None


@lru_cache(maxsize=256)
def _git_dir_prefix(dir_path: str) -> str | None:
    if not dir_path or not Path(dir_path).is_dir():
        return None
    git_exe = shutil.which("git")
    if git_exe is None:
        return None
    proc = subprocess.run(  # noqa: S603
        [git_exe, "-C", dir_path, "rev-parse", "--show-prefix"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout.strip().replace("\r", "")


def _repo_rel(
    display_path: str,
    fs_path: str,
    repo_roots: tuple[str, ...],
    real_repo_root: str,
) -> str:
    norm_disp = _norm_posix(display_path)
    norm_fs = _norm_posix(fs_path)
    fs_p = Path(fs_path)
    if not fs_p.is_absolute() and not norm_disp.startswith("/"):
        return norm_disp
    stripped = _strip_prefix(norm_disp, repo_roots) or _strip_prefix(
        norm_fs, repo_roots
    )
    if stripped is not None:
        return stripped
    if real_repo_root:
        try:
            real_p = _norm_posix(str(fs_p.resolve()))
        except (OSError, RuntimeError):
            real_p = norm_fs
        stripped_real = _strip_prefix(real_p, (real_repo_root,))
        if stripped_real is not None:
            return stripped_real
    prefix = _git_dir_prefix(str(fs_p.parent))
    if prefix is not None:
        return f"{prefix}{fs_p.name}"
    return norm_disp


def _is_excluded(
    display_path: str,
    fs_path: str,
    globs: list[str],
    prefixes: tuple[str, ...],
) -> bool:
    for candidate in (display_path, fs_path):
        rel = _strip_prefix(candidate, prefixes)
        if rel is None:
            rel = _norm_posix(candidate)
        if any(fnmatch.fnmatch(rel, g) for g in globs):
            return True
    return False


def _expand_targets(
    raw_targets: list[tuple[str, str]],
    code_exts: frozenset[str],
    exclude_globs: list[str],
    prefixes: tuple[str, ...],
) -> tuple[list[tuple[str, str]], int]:
    kept: dict[str, str] = {}
    excluded = 0

    def consider(display: str, fs_path: str) -> None:
        nonlocal excluded
        posix_disp = display.replace("\\", "/")
        posix_fs = fs_path.replace("\\", "/")
        if "/.git/" in f"/{posix_disp}/" or "/.git/" in f"/{posix_fs}/":
            return
        if not _is_code_file(fs_path, code_exts):
            return
        if exclude_globs and _is_excluded(display, fs_path, exclude_globs, prefixes):
            excluded += 1
        elif display not in kept:
            kept[display] = fs_path

    for display, fs_path in raw_targets:
        root_p = Path(fs_path)
        if root_p.is_dir():
            base_disp = display.rstrip("/\\")
            for dirpath, dirnames, filenames in os.walk(fs_path):
                dirnames[:] = [d for d in dirnames if d != ".git"]
                for fn in filenames:
                    full_p = Path(dirpath) / fn
                    rel_child = full_p.relative_to(root_p).as_posix()
                    child_disp = f"{base_disp}/{rel_child}" if base_disp else rel_child
                    consider(child_disp, str(full_p))
        else:
            consider(display, fs_path)

    return [(disp, kept[disp]) for disp in sorted(kept)], excluded


def _parse_added_rows(raw: str) -> dict[str, set[int]]:
    by_file: dict[str, set[int]] = {}
    for line in raw.splitlines():
        line = line.rstrip("\r")
        if not line:
            continue
        parts = line.split("\t", 2)
        if len(parts) != 3:
            continue
        start, count, rel = int(parts[0]), int(parts[1]), parts[2]
        by_file.setdefault(rel, set()).update(range(start, start + count))
    return by_file


def _audit_entry_worker(
    item: tuple[str, str, set[int] | None],
) -> tuple[str, list[dict], bool]:
    display, fs_path, added = item
    findings, upstream = audit_file(display, fs_path, added, None)
    return display, findings, upstream


def _read_stdin_inputs(
    args: argparse.Namespace,
) -> tuple[dict[str, set[int]] | None, list[tuple[str, str]]]:
    raw_stdin = sys.stdin.buffer.read()
    parts = raw_stdin.split(b"\0") if raw_stdin else []
    if parts and raw_stdin.endswith(b"\0"):
        parts.pop()
    added_by_rel: dict[str, set[int]] | None = None
    if args.has_added_rows:
        added_raw = parts[0].decode("utf-8", errors="replace") if parts else ""
        added_by_rel = _parse_added_rows(added_raw)
        parts = parts[1:]

    decoded = [p.decode("utf-8", errors="replace") for p in parts]
    if args.paired_targets:
        raw_targets = [
            (decoded[i], decoded[i + 1] or decoded[i])
            for i in range(0, len(decoded) - 1, 2)
            if decoded[i]
        ]
    else:
        raw_targets = [(p, p) for p in decoded if p]
    return added_by_rel, raw_targets


def _run_audits(
    work_items: list[tuple[str, str, set[int] | None]],
    trace_counter: list[int] | None,
) -> list[tuple[str, list[dict[str, Any]], bool]]:
    if len(work_items) > 256 and trace_counter is None and hasattr(os, "fork"):
        _lexer_module()
        _generated_marker_res()
        workers = min(8, os.cpu_count() or 4)
        try:
            ctx = multiprocessing.get_context("fork")
            with ctx.Pool(processes=workers) as pool:
                return pool.map(_audit_entry_worker, work_items, chunksize=64)
        except (OSError, PermissionError):
            pass
    return [
        (display, *audit_file(display, fs_path, added, trace_counter))
        for display, fs_path, added in work_items
    ]


def _print_text_file(
    display: str,
    findings: list[dict[str, Any]],
    upstream: bool,
    counts: tuple[int, int, int],
) -> None:
    t1, t2, t3 = counts
    for f in findings:
        print(
            f"File: {f['file']}\n"
            f"Finding tier: {f['tier']}\n"
            f"Finding shape: {f['shape']}\n"
            f"Finding line: {f['line']}\n"
            f"Finding excerpt: {f['excerpt']}\n---"
        )
    if upstream:
        print(f"Note: upstream (sync-managed or generated file) {display}")
    print(f"Summary file: {display} | T1={t1} T2={t2} T3={t3}")


def _emit_results(
    args: argparse.Namespace,
    results: list[tuple[str, list[dict[str, Any]], bool]],
    excluded_count: int,
    trace_counter: list[int] | None,
) -> None:
    all_findings: list[dict[str, Any]] = []
    file_summaries: list[dict[str, Any]] = []
    notes: list[str] = []
    total_t1 = total_t2 = total_t3 = 0

    for display, findings, upstream in results:
        t1 = sum(1 for f in findings if f["tier"] == 1)
        t2 = sum(1 for f in findings if f["tier"] == 2)
        t3 = sum(1 for f in findings if f["tier"] == 3)
        total_t1 += t1
        total_t2 += t2
        total_t3 += t3
        all_findings.extend(findings)
        file_summaries.append(
            {"file": display, "t1": t1, "t2": t2, "t3": t3, "upstream": upstream}
        )
        if upstream:
            notes.append(f"upstream (sync-managed or generated file) {display}")
        if not args.as_json:
            _print_text_file(display, findings, upstream, (t1, t2, t3))

    if not file_summaries and args.empty_note:
        notes.append(args.empty_note)
    if args.exclude_from:
        notes.append(f"excluded {excluded_count} file(s) by --exclude-from")

    if trace_counter is not None:
        print(f"detect-comments: shape_calls={trace_counter[0]}", file=sys.stderr)

    if args.as_json:
        payload = {
            "findings": all_findings,
            "files": file_summaries,
            "totals": {
                "files": len(file_summaries),
                "t1": total_t1,
                "t2": total_t2,
                "t3": total_t3,
            },
            "notes": notes,
        }
        print(json.dumps(payload, indent=2))
        return

    if not file_summaries:
        print("Summary total: files=0 T1=0 T2=0 T3=0")
        if args.empty_note:
            print(f"Note: {args.empty_note}")
        if args.exclude_from:
            print(f"Note: excluded {excluded_count} file(s) by --exclude-from")
        return

    if args.exclude_from:
        print(f"Note: excluded {excluded_count} file(s) by --exclude-from")
    print(
        f"Summary total: files={len(file_summaries)} T1={total_t1} T2={total_t2} T3={total_t3}"
    )


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    ap = argparse.ArgumentParser(description="Language-aware comment-residue detector")
    ap.add_argument("--json", action="store_true", dest="as_json")
    ap.add_argument("--has-added-rows", action="store_true")
    ap.add_argument("--paired-targets", action="store_true")
    ap.add_argument("--exclude-from", default="")
    ap.add_argument("--repo-root", default="")
    ap.add_argument("--repo-root-fs", default="")
    ap.add_argument("--invocation-cwd", default="")
    ap.add_argument("--invocation-cwd-fs", default="")
    ap.add_argument("--empty-note", default="")
    args = ap.parse_args(argv)

    added_by_rel, raw_targets = _read_stdin_inputs(args)

    exclude_globs: list[str] = []
    if args.exclude_from:
        with Path(args.exclude_from).open(encoding="utf-8", errors="replace") as fh:
            exclude_globs = [
                s for line in fh if (s := line.rstrip("\r\n")) and not s.startswith("#")
            ]

    repo_roots = tuple(p for p in (args.repo_root, args.repo_root_fs) if p)
    prefixes = tuple(
        p
        for p in (
            args.repo_root,
            args.repo_root_fs,
            args.invocation_cwd,
            args.invocation_cwd_fs,
        )
        if p
    )
    expanded, excluded_count = _expand_targets(
        raw_targets,
        _code_extensions(),
        exclude_globs,
        prefixes,
    )

    real_root_src = args.repo_root_fs or args.repo_root
    if real_root_src:
        try:
            real_repo_root = str(Path(real_root_src).resolve())
        except (OSError, RuntimeError):
            real_repo_root = real_root_src
    else:
        real_repo_root = ""
    if added_by_rel is not None:
        entries = [
            (rel, disp, fs_p)
            for disp, fs_p in expanded
            if (rel := _repo_rel(disp, fs_p, repo_roots, real_repo_root))
            in added_by_rel
        ]
    else:
        entries = [(disp, disp, fs_p) for disp, fs_p in expanded]

    trace_counter = [0] if os.environ.get("DETECT_TRACE_CALLS") == "1" else None
    work_items: list[tuple[str, str, set[int] | None]] = [
        (
            display,
            fs_path,
            added_by_rel.get(rel, set()) if added_by_rel is not None else None,
        )
        for rel, display, fs_path in entries
        if Path(fs_path).is_file()
    ]
    results = _run_audits(work_items, trace_counter)
    _emit_results(args, results, excluded_count, trace_counter)
    return 0


if __name__ == "__main__":
    sys.exit(main())
