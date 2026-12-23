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
from functools import cache
from pathlib import Path
from typing import Any

EXIT_NOT_GIT = 1
EXIT_USAGE = 2
BOT = re.compile(r"\[bot\]|dependabot|renovate|github-actions", re.IGNORECASE)
ADMIN = re.compile(
    r"(^|/)(CHANGELOG[^/]*|\.github/workflows/.*|\.claude/.*|node_modules/.*|vendor/.*|dist/.*|build/.*|"
    r"[^/]*lock[^/]*\.(json|yaml|yml|toml))$",
    re.IGNORECASE,
)
CENSUS = Path(__file__).with_name("comment-census.py")
CODE_EXTS_FILE = Path(__file__).with_name("code-extensions.txt")
FAN_IN_EXTS = frozenset(
    [
        "sh",
        "py",
        "ts",
        "tsx",
        "js",
        "mjs",
        "cs",
        "yml",
        "yaml",
        "toml",
        "json",
        "md",
        "ps1",
    ]
)
FAN_IN_GLOBS = [f"*.{e}" for e in sorted(FAN_IN_EXTS)]
_SIMPLE_DOTTED_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]*\.[A-Za-z0-9_]+$")
_ERE_META_RE = re.compile(r"([.^$*+?{}\[\]\\|()])")
_SEP_RE = re.compile(r"[.-]")


def _git_bin() -> str:
    return shutil.which("git") or "git"


def git(*args: str, input: str | None = None) -> str:
    return subprocess.run(  # noqa: S603
        [_git_bin(), *args], input=input, capture_output=True, text=True, check=False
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
    return {
        p
        for p, v in zip(fields[::3], fields[2::3], strict=False)
        if v in ("set", "true")
    }


def census_records() -> tuple[dict[str, dict], dict]:
    if shutil.which("scc") is not None:
        proc = subprocess.run(  # noqa: S603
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
                return {str(Path(r["path"])): r for r in rep["files"]}, rep["sources"]
    proc = subprocess.run(  # noqa: S603
        [sys.executable, str(CENSUS), ".", "--json", "--top", "0"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        print(proc.stderr, file=sys.stderr, end="")
        raise SystemExit(proc.returncode)
    rep = json.loads(proc.stdout)
    return {str(Path(r["path"])): r for r in rep["files"]}, rep["sources"]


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
        added, deleted, path = int(parts[0]), int(parts[1]), str(Path(parts[2]))
        weighted[path] += w * (added + deleted)
        raw[path] += added + deleted
        authors[path][author] += 1
    return weighted, raw, authors


def _merge_numstat_chunks(
    chunks: list[str], half_life_days: float, now: float
) -> tuple[dict[str, float], dict[str, float], dict[str, dict[str, int]]]:
    weighted: dict[str, float] = defaultdict(float)
    raw: dict[str, float] = defaultdict(float)
    authors: dict[str, dict[str, int]] = defaultdict(lambda: defaultdict(int))
    for chunk_log in chunks:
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
        _git_bin(),
        "diff-tree",
        "-r",
        "--stdin",
        "--root",
        "--numstat",
        "--no-renames",
        "--no-textconv",
        "--no-ext-diff",
        "--pretty=format:@%ct\t%aN",
    ]
    if pathspecs:
        base_cmd.extend(["--", *pathspecs])

    def run_slice(commit_slice: list[str]) -> str:
        return subprocess.run(  # noqa: S603
            base_cmd,
            input="\n".join(commit_slice) + "\n",
            capture_output=True,
            text=True,
            check=False,
        ).stdout

    if len(revs) <= 200:
        return _parse_numstat(run_slice(revs), half_life_days, now)

    workers = min(8, os.cpu_count() or 4)
    slices = [revs[i::workers] for i in range(workers) if revs[i::workers]]
    with ThreadPoolExecutor(max_workers=len(slices)) as pool:
        chunks = list(pool.map(run_slice, slices))
    return _merge_numstat_chunks(chunks, half_life_days, now)


def _ere_escape(s: str) -> str:
    return _ERE_META_RE.sub(r"\\\1", s)


def _match_dotted(
    tok: str,
    dotted_names: set[str],
    out: Counter[str],
    skip_name: str | None = None,
) -> None:
    if not tok:
        return
    if tok in dotted_names and tok != skip_name:
        out[tok] += 1
    for m in _SEP_RE.finditer(tok):
        sub = tok[m.end() :]
        if "." not in sub:
            break
        if sub in dotted_names and sub != skip_name:
            out[sub] += 1


def _grep_fan_in_tokens(exts: set[str], fixed: set[str]) -> list[str]:
    branches: list[str] = []
    if exts:
        ext_alt = "|".join(sorted(_ere_escape(e) for e in exts))
        branches.append(rf"[A-Za-z0-9_][A-Za-z0-9_.-]*\.({ext_alt})")
    if fixed:
        branches.extend(_ere_escape(n) for n in sorted(fixed))
    if not branches:
        return []
    pattern = "(" + "|".join(branches) + ")" if len(branches) > 1 else branches[0]
    proc = subprocess.run(  # noqa: S603
        [
            _git_bin(),
            "-c",
            "color.ui=false",
            "-c",
            "color.grep=false",
            "grep",
            "-I",
            "-o",
            "-z",
            "-w",
            "-E",
            pattern,
            "--",
            *FAN_IN_GLOBS,
        ],
        capture_output=True,
        text=True,
        errors="replace",
        check=False,
    )
    return proc.stdout.splitlines()


def fan_in(
    paths: list[str],
    *,
    prefetched: tuple[set[str], set[str], list[str]] | None = None,
) -> dict[str, int]:
    names = sorted({Path(p).name for p in paths})
    if not names:
        return {}
    dotted_names = {n for n in names if _SIMPLE_DOTTED_RE.match(n)}
    fixed_names = {n for n in names if n not in dotted_names}
    self_name_by_posix = {p.replace(os.sep, "/"): Path(p).name for p in paths}

    needed_exts = {n.rsplit(".", 1)[1] for n in dotted_names}
    ere_fixed = {n for n in fixed_names if "." not in n and n[0].isalnum()}
    other_fixed = fixed_names - ere_fixed

    lines: list[str] = []
    if prefetched is not None:
        prefetched_exts, prefetched_fixed, prefetched_lines = prefetched
        lines.extend(prefetched_lines)
        missing_exts = needed_exts - prefetched_exts
        missing_fixed = ere_fixed - prefetched_fixed
        if missing_exts or missing_fixed:
            lines.extend(_grep_fan_in_tokens(missing_exts, missing_fixed))
    elif needed_exts or ere_fixed:
        lines = _grep_fan_in_tokens(needed_exts, ere_fixed)

    counts: Counter[str] = Counter()
    for line in lines:
        path, sep, tok = line.partition("\0")
        if not sep:
            continue
        skip = self_name_by_posix.get(path)
        if "." in tok:
            _match_dotted(tok, dotted_names, counts, skip)
        elif tok in ere_fixed and tok != skip:
            counts[tok] += 1

    if other_fixed:
        proc = subprocess.run(  # noqa: S603
            [
                _git_bin(),
                "-c",
                "color.ui=false",
                "-c",
                "color.grep=false",
                "grep",
                "-I",
                "-o",
                "-z",
                "-w",
                "-F",
                "-f",
                "-",
                "--",
                *FAN_IN_GLOBS,
            ],
            input="\n".join(sorted(other_fixed)) + "\n",
            capture_output=True,
            text=True,
            errors="replace",
            check=False,
        )
        for line in proc.stdout.splitlines():
            path, sep, tok = line.partition("\0")
            if sep and tok != self_name_by_posix.get(path):
                counts[tok] += 1

    return {p: counts[Path(p).name] for p in paths}


@cache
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
    import importlib.util

    if importlib.util.find_spec("pygments") is None:
        return set()
    try:
        census = _census()
    except Exception:
        return set()
    src = Path(path).read_text(encoding="utf-8", errors="replace")
    lexer = census.lexer_for(path, src)
    if lexer is None:
        return set()
    line, out = 1, set()
    try:
        stream = census.tokens(src, lexer)
    except Exception:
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

    old_cwd = Path.cwd()
    if args.repo is not None:
        if not Path(args.repo).is_dir():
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


def _filter_candidates(
    tracked: list[str],
    records: dict[str, dict],
    allow_path: list[str],
    override_exclusions: bool,
    min_lines: int,
) -> tuple[dict[str, int], dict[str, list[str]], dict[str, int], list[str]]:
    gated: dict[str, int] = defaultdict(int)
    generated = generated_paths([p for p in tracked if p in records])
    candidates = []
    for p in tracked:
        r = records.get(p)
        if r is None:
            gated["not a code file"] += 1
            continue
        if ADMIN.search(p.replace(os.sep, "/")) and not admin_gate_lifted(
            p, allow_path, override_exclusions
        ):
            gated["administrative path"] += 1
            continue
        if p in generated:
            gated["generated"] += 1
            continue
        if r.get("lines", 0) < min_lines:
            gated["below size floor"] += 1
            continue
        candidates.append(p)
    by_hash: dict[str, list[str]] = defaultdict(list)
    for p in candidates:
        by_hash[records[p]["sha256"]].append(p)
    canonical = {min(v): len(v) for v in by_hash.values()}
    rows = sorted(canonical)
    gated["byte-identical copies collapsed"] = len(candidates) - len(rows)
    return gated, by_hash, canonical, rows


def _is_shebang_file(path: str) -> bool:
    try:
        with Path(path).open("rb") as fh:
            return fh.read(2) == b"#!"
    except OSError:
        return False


def _collect_prefetch_specs(
    tracked: list[str], args: argparse.Namespace, shallow: bool
) -> tuple[set[str], set[str], list[str]]:
    code_exts = (
        {
            "." + line.strip().lower()
            for line in CODE_EXTS_FILE.read_text(encoding="utf-8").splitlines()
            if line.strip()
        }
        if CODE_EXTS_FILE.is_file()
        else set()
    )
    prefetch_exts: set[str] = set()
    prefetch_fixed: set[str] = set()
    churn_specs: list[str] = []
    if not shallow and not args.override_exclusions and not args.allow_path:
        churn_specs.extend([":!.github/workflows", ":!.claude"])
    seen_ext: set[str] = set()
    no_ext: list[str] = []
    for p in tracked:
        path_obj = Path(p)
        base = path_obj.name
        ext = path_obj.suffix
        if ext:
            if not code_exts or ext.lower() in code_exts:
                seen_ext.add(f"*{ext}")
                if _SIMPLE_DOTTED_RE.match(base):
                    prefetch_exts.add(ext[1:])
        elif _is_shebang_file(p):
            no_ext.append(p)
            if base and base[0].isalnum():
                prefetch_fixed.add(base)
    if not shallow:
        churn_specs.extend(sorted(seen_ext))
        churn_specs.extend(sorted(no_ext))
    return prefetch_exts, prefetch_fixed, churn_specs


def _score_inputs(
    inputs: dict[str, dict[str, float]], canonical: dict[str, int], shallow: bool
) -> list[dict[str, Any]]:
    def norm(key: str) -> dict[str, float]:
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
    scored: list[dict[str, Any]] = []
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
    return scored


def _attach_drift(top: list[dict[str, Any]], drift_top: int) -> None:
    drift_rows = top[:drift_top]
    if len(drift_rows) <= 1:
        for row in drift_rows:
            d = drift_days(row["path"])
            row["comment_age_vs_code_days"] = None if d is None else round(d, 1)
    else:
        with ThreadPoolExecutor(max_workers=min(8, len(drift_rows))) as pool:
            drifts = list(pool.map(drift_days, [r["path"] for r in drift_rows]))
        for row, d in zip(drift_rows, drifts, strict=True):
            row["comment_age_vs_code_days"] = None if d is None else round(d, 1)


def _print_table(
    top: list[dict[str, Any]],
    sources: dict[str, Any],
    gated: dict[str, int],
    n_candidates: int,
    shallow: bool,
) -> None:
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
        + f"; candidates={n_candidates}"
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


def _run_in_repo(args: argparse.Namespace) -> int:
    if (
        subprocess.run(  # noqa: S603
            [_git_bin(), "rev-parse", "--is-inside-work-tree"],
            capture_output=True,
            check=False,
        ).returncode
        != 0
    ):
        return EXIT_NOT_GIT

    shallow = git("rev-parse", "--is-shallow-repository").strip() == "true"
    tracked = [str(Path(p)) for p in git("ls-files", "-z").split("\0") if p]
    now = time.time()
    prefetch_exts, prefetch_fixed, churn_specs = _collect_prefetch_specs(
        tracked, args, shallow
    )

    with ThreadPoolExecutor(max_workers=2 if shallow else 3) as pool:
        census_fut = pool.submit(census_records)
        grep_fut = pool.submit(_grep_fan_in_tokens, prefetch_exts, prefetch_fixed)
        churn_fut = (
            None
            if shallow
            else pool.submit(
                churn_inputs, args.window_months, args.half_life_days, now, churn_specs
            )
        )
        records, sources = census_fut.result()
        gated, by_hash, canonical, rows = _filter_candidates(
            tracked,
            records,
            args.allow_path,
            args.override_exclusions,
            args.min_lines,
        )
        fin = fan_in(
            rows, prefetched=(prefetch_exts, prefetch_fixed, grep_fut.result())
        )
        weighted, raw, authors = (
            ({}, {}, {}) if churn_fut is None else churn_fut.result()
        )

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

    scored = _score_inputs(inputs, canonical, shallow)
    top = scored[: args.top] if args.top else scored
    _attach_drift(top, args.drift_top)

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
    _print_table(top, sources, gated, len(rows), shallow)
    return 0


if __name__ == "__main__":
    sys.exit(main())
