#!/usr/bin/env python3
"""Rank files for a repo-wide comment pass: exposure times payload.

The output is a READING ORDER, not evidence. A high rank says a file is worth
looking at first; it never says a comment in it is wrong. The formula follows
what the defect-prediction literature actually supports and avoids what it
refutes:

  exposure = 0.45 r(churn/size) + 0.30 r(fan-in) + 0.15 r(churn) + 0.10 r(owner diffusion)
  payload  = r(residual comment volume)         comments beyond what size predicts
  score    = exposure^0.65 * payload^0.35        multiplicative: needs both

  r() is rank-normalization to [0,1]; every input here is power-law shaped,
  so a z-score would be owned by a handful of outliers.

Why these inputs: size-normalized churn is the one input with a hard result
behind it (Nagappan & Ball 2005, absolute churn R2 0.05 vs relative 0.81);
raw commit COUNT is deliberately not an input (Shrikanth & Menzies 2020 found
it replicates only sporadically); fan-in beat complexity at finding the code
developers call critical (Zimmermann & Nagappan 2008); owner diffusion is
one of the two practitioner beliefs that replicated.

Gates run before scoring, because a naive churn head is CHANGELOGs, manifests
and CI config (Spinellis et al. 2026 put 53.6% of hotspots in administrative
files; this repository reproduced that exactly): untracked, generated
(.gitattributes linguist-generated), vendored, lockfiles, CI workflow and
.claude trees, changelogs, files under the size floor, and bot-authored
commits are all dropped first. Byte-identical files collapse to one row
carrying an `instances` count, so a vendored copy kept in sync by a gate is
one target, not eighteen.

Optional drift column, bounded to the top N: how much older a file's comment
lines are than its code lines by git blame author-time. A comment whose code
has been rewritten under it is the highest-value candidate and no tool sells
this signal. git blame is O(file x history), so it never runs repo-wide.

Reading layers come from comment-census.py (scc, pygments). A shallow clone
cannot rank by history: the run says so and ranks by fan-in and payload only.

The administrative gate is the one gate a caller can lift. --allow-path GLOB
(repeatable) ranks matching administrative paths; --override-exclusions ranks
every administrative path, for a run whose HARD-exclusion posture is advisory.
The other gates stay (an untracked, generated, or sub-floor file is not a target
whatever the exclusions say).

Usage: rank-comment-targets.py [--repo DIR] [--top N] [--window-months M]
                               [--half-life-days D] [--min-lines L]
                               [--drift-top K] [--allow-path GLOB]
                               [--override-exclusions] [--json]
Exit: 0 ranked; 1 not a git repository; 3 no reading layer; 2 usage.
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import math
import os
import re
import shutil
import subprocess
import sys
import time
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
from pathlib import Path

EXIT_NOT_GIT = 1
EXIT_USAGE = 2
BOT = re.compile(r"\[bot\]|dependabot|renovate|github-actions", re.IGNORECASE)
ADMIN = re.compile(
    r"(^|/)(CHANGELOG[^/]*|\.github/workflows/.*|\.claude/.*|node_modules/.*|vendor/.*|dist/.*|build/.*|"
    r"[^/]*lock[^/]*\.(json|yaml|yml|toml))$",
    re.IGNORECASE,
)
CENSUS = Path(__file__).with_name("comment-census.py")
FAN_IN_EXTS = frozenset("sh py ts tsx js mjs cs yml yaml toml json md ps1".split())
_FAN_IN_TOKEN_RE = re.compile(rb"[A-Za-z0-9_.-]+")


def git(*args: str, input: str | None = None) -> str:
    return subprocess.run(
        ["git", *args], input=input, capture_output=True, text=True, check=False
    ).stdout


def rank_norm(values: dict[str, float]) -> dict[str, float]:
    if not values:
        return {}
    order = sorted(values, key=lambda k: (values[k], k))
    n = len(order)
    if n == 1:
        return {order[0]: 1.0}
    out: dict[str, float] = {}
    i = 0
    while i < n:
        j = i
        while j + 1 < n and values[order[j + 1]] == values[order[i]]:
            j += 1
        mean_rank = (i + j) / 2
        for k in order[i : j + 1]:
            out[k] = mean_rank / (n - 1)
        i = j + 1
    return out


def generated_paths(paths: list[str]) -> set[str]:
    if not paths:
        return set()
    stdin = "\0".join(paths) + "\0"
    attrs = git("check-attr", "--stdin", "-z", "linguist-generated", input=stdin)
    fields = attrs.split("\0")
    return {p for p, v in zip(fields[::3], fields[2::3]) if v in ("set", "true")}


def census_records() -> tuple[dict[str, dict], dict]:
    if shutil.which("scc") is not None:
        proc = subprocess.run(
            [
                sys.executable,
                str(CENSUS),
                ".",
                "--json",
                "--top",
                "0",
                "--layer",
                "scc",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode == 0:
            rep = json.loads(proc.stdout)
            if not rep["files"] or rep["sources"].get("lines") == "scc":
                return {os.path.normpath(r["path"]): r for r in rep["files"]}, rep[
                    "sources"
                ]
    proc = subprocess.run(
        [sys.executable, str(CENSUS), ".", "--json", "--top", "0"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        print(proc.stderr, file=sys.stderr, end="")
        raise SystemExit(proc.returncode)
    rep = json.loads(proc.stdout)
    return {os.path.normpath(r["path"]): r for r in rep["files"]}, rep["sources"]


def _parse_numstat(
    log: str, half_life_days: float, now: float
) -> tuple[dict[str, float], dict[str, float], dict[str, dict[str, int]]]:
    weighted: dict[str, float] = defaultdict(float)
    raw: dict[str, float] = defaultdict(float)
    authors: dict[str, dict[str, int]] = defaultdict(lambda: defaultdict(int))
    w = 0.0
    author = ""
    skip = False
    ln2 = math.log(2)
    for line in log.splitlines():
        if line.startswith("@"):
            ct, _, author = line[1:].partition("\t")
            skip = bool(BOT.search(author))
            age_days = max(0.0, (now - float(ct)) / 86400)
            w = math.exp(-ln2 * age_days / half_life_days)
            continue
        if skip or not line.strip():
            continue
        parts = line.split("\t")
        if len(parts) != 3 or parts[0] == "-":
            continue
        added, deleted, path = int(parts[0]), int(parts[1]), os.path.normpath(parts[2])
        weighted[path] += w * (added + deleted)
        raw[path] += added + deleted
        authors[path][author] += 1
    return weighted, raw, authors


def churn_inputs(
    window_months: int,
    half_life_days: float,
    now: float,
    pathspecs: list[str] | None = None,
):
    rev_out = git(
        "rev-list",
        "--no-merges",
        f"--since={window_months} months ago",
        "--format=%H\t%aN",
        "HEAD",
    )
    revs: list[str] = []
    for line in rev_out.splitlines():
        if line.startswith("commit ") or "\t" not in line:
            continue
        sha, _, author = line.partition("\t")
        if sha and not BOT.search(author):
            revs.append(sha)
    if not revs:
        return {}, {}, {}

    base_cmd = [
        "git",
        "diff-tree",
        "--stdin",
        "--root",
        "--numstat",
        "--no-renames",
        "--pretty=format:@%ct\t%aN",
    ]
    if pathspecs:
        base_cmd.extend(["--", *pathspecs])

    def run_slice(commit_slice: list[str]) -> str:
        return subprocess.run(
            base_cmd,
            input="\n".join(commit_slice) + "\n",
            capture_output=True,
            text=True,
            check=False,
        ).stdout

    if len(revs) <= 200:
        return _parse_numstat(run_slice(revs), half_life_days, now)

    workers = min(8, os.cpu_count() or 4)
    chunk = max(1, (len(revs) + workers - 1) // workers)
    slices = [revs[i : i + chunk] for i in range(0, len(revs), chunk)]
    weighted: dict[str, float] = defaultdict(float)
    raw: dict[str, float] = defaultdict(float)
    authors: dict[str, dict[str, int]] = defaultdict(lambda: defaultdict(int))
    with ThreadPoolExecutor(max_workers=workers) as pool:
        for chunk_log in pool.map(run_slice, slices):
            cw, cr, ca = _parse_numstat(chunk_log, half_life_days, now)
            for p, val in cw.items():
                weighted[p] += val
            for p, val in cr.items():
                raw[p] += val
            for p, auth_map in ca.items():
                dest = authors[p]
                for a, cnt in auth_map.items():
                    dest[a] += cnt
    return weighted, raw, authors


def fan_in(paths: list[str], tracked: list[str] | None = None) -> dict[str, int]:
    names = sorted({os.path.basename(p) for p in paths})
    if not names:
        return {}
    if tracked is None:
        tracked = [os.path.normpath(p) for p in git("ls-files", "-z").split("\0") if p]
    scan_files = [
        p
        for p in tracked
        if "." in os.path.basename(p)
        and os.path.basename(p).rsplit(".", 1)[1].lower() in FAN_IN_EXTS
    ]
    name_bytes = {n.encode("utf-8", "replace") for n in names}

    def scan_batch(batch: list[str]) -> Counter[bytes]:
        local: Counter[bytes] = Counter()
        for f in batch:
            try:
                with open(f, "rb") as fh:
                    data = fh.read()
                if b"\x00" in data[:8000]:
                    continue
            except OSError:
                continue
            for tok in _FAN_IN_TOKEN_RE.findall(data):
                if tok in name_bytes:
                    local[tok] += 1
        return local

    counts_b: Counter[bytes] = Counter()
    if len(scan_files) <= 256:
        counts_b.update(scan_batch(scan_files))
    else:
        workers = min(8, os.cpu_count() or 4)
        batch_size = max(128, (len(scan_files) + workers * 2 - 1) // (workers * 2))
        batches = [
            scan_files[i : i + batch_size]
            for i in range(0, len(scan_files), batch_size)
        ]
        with ThreadPoolExecutor(max_workers=workers) as pool:
            for local in pool.map(scan_batch, batches):
                counts_b.update(local)

    out = {}
    for p in paths:
        name = os.path.basename(p)
        nb = name.encode("utf-8", "replace")
        try:
            data = Path(p).read_bytes()
            own = sum(1 for tok in _FAN_IN_TOKEN_RE.findall(data) if tok == nb)
        except OSError:
            own = 0
        out[p] = max(0, counts_b[nb] - own)
    return out


@lru_cache(maxsize=None)
def _census():
    """Load comment-census once so drift lines match the census."""
    import importlib.util

    spec = importlib.util.spec_from_file_location("_comment_census", CENSUS)
    if spec is None or spec.loader is None:
        raise ImportError("comment-census.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def comment_line_numbers(path: str) -> set[int]:
    try:
        from pygments.lexers import get_lexer_for_filename
    except ImportError:
        return set()
    try:
        census = _census()
    except Exception:  # noqa: BLE001 - census import failed; no comment lines to report
        return set()
    try:
        lexer = get_lexer_for_filename(path, stripnl=False)
    except Exception:  # noqa: BLE001 - unknown extension means no comment lines to report
        return set()
    src = Path(path).read_text(encoding="utf-8", errors="replace")
    line, out = 1, set()
    try:
        stream = census.tokens(src, lexer)
    except Exception:  # noqa: BLE001 - an unreadable file has no comment lines to report
        return set()
    for tok, text in stream:
        if census.is_comment_token(tok) and text.strip():
            out.update(range(line, line + text.count("\n") + 1))
        line += text.count("\n")
    return out


def drift_days(path: str) -> float | None:
    blame = git("blame", "--line-porcelain", "-w", "--", path)
    times: dict[int, int] = {}
    lineno = 0
    for line in blame.splitlines():
        if line.startswith("author-time "):
            current = int(line.split()[1])
        elif line.startswith("\t"):
            lineno += 1
            times[lineno] = current
    comments = comment_line_numbers(path)
    ct = sorted(t for n, t in times.items() if n in comments)
    codet = sorted(t for n, t in times.items() if n not in comments)
    if not ct or not codet:
        return None
    return (codet[len(codet) // 2] - ct[len(ct) // 2]) / 86400


def admin_gate_lifted(path: str, allow: list[str], lift_all: bool) -> bool:
    if lift_all:
        return True
    posix = path.replace(os.sep, "/").lstrip("./")
    for raw in allow:
        pat = raw.replace(os.sep, "/").lstrip("./")
        if posix == pat or fnmatch.fnmatch(posix, pat):
            return True
        if pat.endswith("/**") and (posix == pat[:-3] or posix.startswith(pat[:-2])):
            return True
    return False


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument(
        "--repo",
        metavar="DIR",
        help="repository directory to rank (default: current directory)",
    )
    ap.add_argument("--top", type=int, default=25)
    ap.add_argument("--window-months", type=int, default=24)
    ap.add_argument("--half-life-days", type=float, default=90.0)
    ap.add_argument("--min-lines", type=int, default=30, help="size floor, in lines")
    ap.add_argument(
        "--drift-top",
        type=int,
        default=10,
        help="compute the blame drift column for this many top rows (0 disables)",
    )
    ap.add_argument(
        "--allow-path",
        action="append",
        default=[],
        metavar="GLOB",
        help="rank this administrative path or glob too (repeatable); "
        "use when only some HARD paths were lifted",
    )
    ap.add_argument(
        "--override-exclusions",
        action="store_true",
        help="rank every administrative path too (.claude, CI workflows, lockfiles, changelogs) "
        "instead of gating them out; the caller resolved hard_exclusions=advisory",
    )
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)
    if (
        args.top < 0
        or args.min_lines < 0
        or args.drift_top < 0
        or args.half_life_days <= 0
    ):
        print(
            "rank-comment-targets: arguments must be non-negative (half-life positive)",
            file=sys.stderr,
        )
        return EXIT_USAGE

    old_cwd = os.getcwd()
    if args.repo is not None:
        if not os.path.isdir(args.repo):
            print(
                f"rank-comment-targets: --repo is not a directory: {args.repo}",
                file=sys.stderr,
            )
            return EXIT_USAGE
        os.chdir(args.repo)
    try:
        return _run_in_repo(args)
    finally:
        if args.repo is not None:
            os.chdir(old_cwd)


def _run_in_repo(args: argparse.Namespace) -> int:
    if (
        subprocess.run(
            ["git", "rev-parse", "--is-inside-work-tree"],
            capture_output=True,
            check=False,
        ).returncode
        != 0
    ):
        return EXIT_NOT_GIT

    shallow = git("rev-parse", "--is-shallow-repository").strip() == "true"
    records, sources = census_records()
    tracked = [os.path.normpath(p) for p in git("ls-files", "-z").split("\0") if p]
    gated: dict[str, int] = defaultdict(int)
    code_tracked = [p for p in tracked if p in records]
    generated = generated_paths(code_tracked)
    candidates = []
    for p in tracked:
        r = records.get(p)
        if r is None:
            gated["not a code file"] += 1
            continue
        if ADMIN.search(p.replace(os.sep, "/")) and not admin_gate_lifted(
            p, args.allow_path, args.override_exclusions
        ):
            gated["administrative path"] += 1
            continue
        if p in generated:
            gated["generated"] += 1
            continue
        if r.get("lines", 0) < args.min_lines:
            gated["below size floor"] += 1
            continue
        candidates.append(p)

    by_hash: dict[str, list[str]] = defaultdict(list)
    for p in candidates:
        by_hash[records[p]["sha256"]].append(p)
    canonical = {min(v): len(v) for v in by_hash.values()}
    rows = sorted(canonical)
    gated["byte-identical copies collapsed"] = len(candidates) - len(rows)

    now = time.time()
    ext_specs = sorted(
        {
            f"*{os.path.splitext(os.path.basename(p))[1]}"
            for p in candidates
            if os.path.splitext(os.path.basename(p))[1]
        }
    )
    no_ext_specs = sorted(
        {p for p in candidates if not os.path.splitext(os.path.basename(p))[1]}
    )
    churn_specs = ext_specs + no_ext_specs
    if shallow:
        weighted, raw, authors = {}, {}, {}
        fin = fan_in(rows, tracked)
    else:
        with ThreadPoolExecutor(max_workers=2) as pool:
            churn_fut = pool.submit(
                churn_inputs, args.window_months, args.half_life_days, now, churn_specs
            )
            fin_fut = pool.submit(fan_in, rows, tracked)
            weighted, raw, authors = churn_fut.result()
            fin = fin_fut.result()

    ratio_by_lang: dict[str, list[float]] = defaultdict(list)
    for p in rows:
        r = records[p]
        if r.get("lines"):
            ratio_by_lang[r.get("language", "?")].append(
                r.get("comment_lines", 0) / r["lines"]
            )
    median = {k: sorted(v)[len(v) // 2] for k, v in ratio_by_lang.items()}

    inputs: dict[str, dict[str, float]] = {}
    for p in rows:
        r = records[p]
        lines = max(1, r.get("lines", 0))
        copies = by_hash[r["sha256"]]
        a = sum(weighted.get(q, 0.0) for q in copies)
        raw_a = sum(raw.get(q, 0.0) for q in copies)
        auth: Counter[str] = Counter()
        for q in copies:
            auth.update(authors.get(q, {}))
        total = sum(auth.values())
        diffusion = 1 - (max(auth.values()) / total) if total else 0.0
        expected = median.get(r.get("language", "?"), 0.0) * lines
        residual = max(0.0, r.get("comment_lines", 0) - expected)
        inputs[p] = {
            "churn_per_line": a / lines,
            "fan_in": float(fin.get(p, 0)),
            "churn": a,
            "raw_churn": raw_a,
            "owner_diffusion": diffusion,
            "residual_comment_lines": residual,
            "comment_lines": float(r.get("comment_lines", 0)),
            "lines": float(lines),
        }

    def norm(key):
        return rank_norm({p: v[key] for p, v in inputs.items()})

    r_cpl, r_fin, r_churn, r_own, r_res = (
        norm(k)
        for k in (
            "churn_per_line",
            "fan_in",
            "churn",
            "owner_diffusion",
            "residual_comment_lines",
        )
    )
    scored = []
    for p, v in inputs.items():
        if shallow:
            exposure = r_fin[p]
        else:
            exposure = (
                0.45 * r_cpl[p] + 0.30 * r_fin[p] + 0.15 * r_churn[p] + 0.10 * r_own[p]
            )
        payload = r_res[p] if v["comment_lines"] > 0 else 0.0
        score = (exposure**0.65) * (payload**0.35) if payload > 0 else 0.0
        scored.append(
            {
                "path": p,
                "score": round(score, 4),
                "instances": canonical[p],
                **{k: round(x, 3) for k, x in v.items()},
            }
        )
    scored.sort(key=lambda r: (-r["score"], r["path"]))
    top = scored[: args.top] if args.top else scored
    for row in top[: args.drift_top]:
        d = drift_days(row["path"])
        row["comment_age_vs_code_days"] = None if d is None else round(d, 1)

    report = {
        "reading_order_not_evidence": True,
        "shallow_clone": shallow,
        "sources": sources,
        "gated": dict(gated),
        "candidates": len(rows),
        "rows": top,
    }
    if args.json:
        print(json.dumps(report, indent=1, sort_keys=True))
        return 0
    print(
        "READING ORDER, NOT EVIDENCE: a rank says look here first; it never says a comment is wrong."
    )
    if shallow:
        print(
            "shallow clone: no usable history, ranking by fan-in and comment payload only"
        )
    print(
        f"layers: lines={sources.get('lines')} bytes={sources.get('bytes') or 'n/a'} complexity={sources.get('complexity') or 'n/a'}"
    )
    print(
        "gated out: "
        + ", ".join(f"{k}={v}" for k, v in sorted(gated.items()))
        + f"; candidates={len(rows)}"
    )
    print()
    print(
        "rank\tscore\tinst\tcomment_lines\tlines\tchurn\tfan_in\towners\tresidual\tdrift_days\tpath"
    )
    for i, r in enumerate(top, 1):
        drift = r.get("comment_age_vs_code_days")
        drift_s = "" if drift is None else f"{drift:+.0f}"
        print(
            f"{i}\t{r['score']:.3f}\t{r['instances']}\t{int(r['comment_lines'])}\t{int(r['lines'])}\t{r['churn']:.1f}\t{int(r['fan_in'])}\t{r['owner_diffusion']:.2f}\t{r['residual_comment_lines']:.0f}\t{drift_s}\t{r['path']}"
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
