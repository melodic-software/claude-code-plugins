#!/usr/bin/env python3
"""Measure which repositories change together, for coupling:reduce at the repository altitude.

Usage:
  cross-repo-cochange.py [--ref REF] [--repos-from FILE] [--since WHEN]
                         [--window-hours N] [--exclude-author REGEX]...
                         [--all-authors] [--min-commits N] [--min-coupling FLOAT]
                         [--json] [--unattended] [REPO...]

REPO is a checkout path, or LABEL=PATH. Without a label, the label is the
`owner/name` its origin URL names, else the folder name. --repos-from reads more
REPOs, one per line, from FILE (`-` is stdin). At least two are needed. Each
repository's history is read with `git log REF` (default `origin/HEAD`, else
`HEAD`) from its object store only: the working tree is never read, nothing is
fetched, and nothing is written.

Commits are the non-merge commits since --since (any `git log --since` value,
default `90 days ago`), less those whose `name <email>` matches an excluded
author: a generic bot pattern unless --all-authors, plus each case-insensitive
--exclude-author REGEX.

A commit in repository A co-changes with repository B when B has a commit that
  - has the same author (same name or email, case-folded) within
    --window-hours (default 48) of it, or
  - cites the same issue or PR at any time: `owner/name#N`, an
    `.../owner/name/issues/N` or `/pull/N` URL, or a bare `#N`, which names an
    issue of the citing repository's own `owner/name` label.
For each pair:
  cochange      min(A commits that co-change with B, B commits that co-change with A)
  coupling      cochange / min(commits A, commits B)
  shared_refs   distinct issue or PR references both repositories cite
  lockstep      co-changing commit pairs where both commits are pin bumps (subject
                says bump, pin, upgrade or release, or a lock file changed)
A pair whose repositories each have at least --min-commits (default 5) commits
and whose coupling reaches --min-coupling (default 0.30) is a candidate.

Authors are matched, never printed: no output names or counts a person.

Rows, tab-separated:
  ref       LABEL  REF                     the ref each repository was read at
  cochange  A  B  COMMITS_A  COMMITS_B  COCHANGE  COUPLING  SHARED_REFS  LOCKSTEP
                                           a candidate pair
  below     (same fields)                  a pair under a threshold
  gap       CODE  SURFACE  DETAIL          what the run could not read

--json prints one candidate-handoff/v1 envelope instead (Rung 2 candidates,
`human_gated`), exit 0 whatever its status. --unattended is accepted for that
contract; the script never prompts. Exit 2 on a usage error, or in row output
with fewer than 2 readable repositories.
"""

from __future__ import annotations

import argparse
import bisect
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

DEFAULT_BOTS = (
    r"\[bot\]|(^|[^a-z0-9])bot([^a-z0-9]|$)|dependabot|renovate|github-actions"
)
QUALIFIED_REF = re.compile(
    r"(?<![\w./-])([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#(\d+)\b"
    r"|/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/(?:issues|pull|pulls)/(\d+)\b"
)
BARE_REF = re.compile(r"(?:^|[\s(\[])#(\d+)\b")
BUMP_SUBJECT = re.compile(r"\b(bump|pin|upgrade|release)\b", re.I)
LOCK_FILE = re.compile(r"(^|[-_.])lock([-_.]|$)", re.I)
NOREPLY = re.compile(r"^\d+\+(.+)@users\.noreply\.")
DIMENSION = "cross-repo-cochange"
GIT_ENV = {**os.environ, "GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0"}


def git(path: str, *args: str) -> tuple[int, str]:
    git_bin = shutil.which("git") or "git"
    r = subprocess.run(  # noqa: S603  # fixed git CLI invocation over repo path
        [git_bin, "-C", path, *args], capture_output=True, env=GIT_ENV
    )
    return r.returncode, r.stdout.decode("utf-8", "replace")


def strip_userinfo(url: str) -> str:
    if "://" in url:
        parts = urlsplit(url)
        host = re.sub(r":\d+$", "", parts.netloc.rsplit("@", 1)[-1])
        return urlunsplit((parts.scheme, host, parts.path, "", ""))
    return re.sub(r"^[^/]+@(?=[^/:]+:)", "", url)


def label_for(path: str) -> str:
    rc, out = git(path, "remote", "get-url", "origin")
    if rc == 0:
        m = re.search(r"[:/]([^/:]+/[^/]+?)(\.git)?/?$", strip_userinfo(out.strip()))
        if m:
            return m.group(1)
    return Path(path).resolve().name


def resolve_ref(path: str, ref: str | None) -> str | None:
    for cand in [ref] if ref else ["origin/HEAD", "HEAD"]:
        rc, _ = git(
            path, "rev-parse", "--verify", "-q", "--end-of-options", cand + "^{commit}"
        )
        if rc == 0:
            return cand
    return None


class Commit:
    __slots__ = ("bump", "refs", "when", "who")

    def __init__(self, when: int, who: set[str], refs: set[str], bump: bool) -> None:
        self.when, self.who, self.refs, self.bump = when, who, refs, bump


def identity(name: str, email: str) -> set[str]:
    email = email.strip().lower()
    m = NOREPLY.match(email)
    keys = {"n:" + name.strip().lower()} if name.strip() else set()
    if email:
        keys.add("e:" + (m.group(1) if m else email))
    return keys


def references(message: str, label: str) -> set[str]:
    refs = set()
    for m in QUALIFIED_REF.finditer(message):
        refs.add(f"{(m.group(1) or m.group(3)).lower()}#{m.group(2) or m.group(4)}")
    if "/" in label:
        refs.update(f"{label.lower()}#{n}" for n in BARE_REF.findall(message))
    return refs


def read_commits(
    path: str, label: str, ref: str, since: str, excluded: re.Pattern[str] | None
) -> list[Commit] | None:
    rc, out = git(
        path,
        "log",
        "--no-merges",
        f"--since={since}",
        "--name-only",
        "--format=%x1e%ct%x1f%an%x1f%ae%x1f%B%x1d",
        "--end-of-options",
        ref,
    )
    if rc != 0:
        return None
    commits = []
    for rec in out.split("\x1e")[1:]:
        when, name, email, rest = rec.split("\x1f", 3)
        if excluded is not None and excluded.search(f"{name} <{email}>"):
            continue
        message, _, files = rest.partition("\x1d")
        subject = message.split("\n", 1)[0]
        bump = bool(BUMP_SUBJECT.search(subject)) or any(
            LOCK_FILE.search(Path(f).name) for f in files.split("\n") if f
        )
        commits.append(
            Commit(int(when), identity(name, email), references(message, label), bump)
        )
    return commits


def measure(a: list[Commit], b: list[Commit], window: int) -> dict[str, int]:
    b_sorted = sorted(range(len(b)), key=lambda i: b[i].when)
    b_times = [b[i].when for i in b_sorted]
    b_by_ref: dict[str, list[int]] = {}
    for j, c in enumerate(b):
        for r in c.refs:
            b_by_ref.setdefault(r, []).append(j)
    hit_a, hit_b, lock_a, lock_b = set(), set(), set(), set()

    def link(i: int, j: int) -> None:
        hit_a.add(i)
        hit_b.add(j)
        if a[i].bump and b[j].bump:
            lock_a.add(i)
            lock_b.add(j)

    for i, c in enumerate(a):
        lo = bisect.bisect_left(b_times, c.when - window)
        hi = bisect.bisect_right(b_times, c.when + window)
        for j in b_sorted[lo:hi]:
            if c.who & b[j].who:
                link(i, j)
        for r in c.refs:
            for j in b_by_ref.get(r, ()):
                link(i, j)
    refs_a = set().union(*(c.refs for c in a))
    refs_b = set().union(*(c.refs for c in b))
    return {
        "cochange": min(len(hit_a), len(hit_b)),
        "shared_refs": len(refs_a & refs_b),
        "lockstep": min(len(lock_a), len(lock_b)),
    }


def unit_float(val: str) -> float:
    try:
        num = float(val)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid float: {val!r}") from exc
    if not 0.0 <= num <= 1.0:
        raise argparse.ArgumentTypeError("must be between 0.0 and 1.0")
    return num


def positive_int(val: str) -> int:
    try:
        num = int(val)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid integer: {val!r}") from exc
    if num < 1:
        raise argparse.ArgumentTypeError("must be at least 1")
    return num


def read_specs(a: argparse.Namespace) -> list[str]:
    specs = list(a.repos)
    if a.repos_from:
        text = (
            sys.stdin.read()
            if a.repos_from == "-"
            else Path(a.repos_from).read_text(encoding="utf-8")
        )
        specs += [
            ln.strip()
            for ln in text.splitlines()
            if ln.strip() and not ln.startswith("#")
        ]
    return specs


def candidate(row: dict[str, object], a: argparse.Namespace) -> dict[str, object]:
    la, lb = row["a"], row["b"]
    corroborated = row["shared_refs"] or row["lockstep"]
    return {
        "id": f"{DIMENSION}:{la}+{lb}",
        "dimension": DIMENSION,
        "summary": f"{la} and {lb} change together (coupling {row['coupling']:.2f})",
        "locations": [{"path": "."}],
        "evidence": (
            f"{row['cochange']} of min({row['commits_a']}, {row['commits_b']}) commits since "
            f"{a.since} co-change: same author within {a.window_hours}h or a shared issue "
            f"or PR reference; {row['shared_refs']} shared references, "
            f"{row['lockstep']} lockstep pin bumps"
        ),
        "rung": 2,
        "confidence": "medium-high" if corroborated else "medium-low",
        "metrics": {
            **{k: v for k, v in row.items() if k not in ("a", "b")},
            "repos": [la, lb],
            "since": a.since,
            "window_hours": a.window_hours,
        },
        "human_gated": True,
    }


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--ref")
    ap.add_argument("--repos-from")
    ap.add_argument("--since", default="90 days ago")
    ap.add_argument("--window-hours", type=positive_int, default=48)
    ap.add_argument("--exclude-author", action="append", default=[])
    ap.add_argument("--all-authors", action="store_true")
    ap.add_argument("--min-commits", type=positive_int, default=5)
    ap.add_argument("--min-coupling", type=unit_float, default=0.30)
    ap.add_argument("--json", action="store_true", dest="as_json")
    ap.add_argument("--unattended", action="store_true")
    ap.add_argument("repos", nargs="*")
    return ap.parse_args()


def load_history(
    specs: list[str], a: argparse.Namespace, excluded: re.Pattern[str] | None
) -> tuple[list[tuple[str, str]], list[dict[str, str]], dict[str, list[Commit]]]:
    refs: list[tuple[str, str]] = []
    gaps: list[dict[str, str]] = []
    history: dict[str, list[Commit]] = {}
    for spec in specs:
        label, sep, path = spec.partition("=")
        if not sep:
            label, path = "", spec
        if not path or not Path(path).is_dir():
            gaps.append(
                {
                    "code": "not-a-repository",
                    "surface": label or path or spec or "(empty)",
                    "detail": (
                        f"{path} is not a directory"
                        if path
                        else f"{spec!r} has no repository path"
                    ),
                }
            )
            continue
        label = label or label_for(path)
        if label in history:
            gaps.append(
                {
                    "code": "duplicate-label",
                    "surface": label,
                    "detail": f"{path} repeats label {label}",
                }
            )
            continue
        used = resolve_ref(path, a.ref)
        commits = read_commits(path, label, used, a.since, excluded) if used else None
        if commits is None:
            want = a.ref or "origin/HEAD or HEAD"
            gaps.append(
                {
                    "code": "not-a-repository",
                    "surface": label,
                    "detail": f"{path} has no readable {want} history",
                }
            )
            continue
        if git(path, "rev-parse", "--is-shallow-repository")[1].strip() == "true":
            gaps.append(
                {
                    "code": "history-shallow",
                    "surface": label,
                    "detail": f"{path} is a shallow clone, so its commit counts cover only the fetched history",
                }
            )
        refs.append((label, used))
        history[label] = commits
    return refs, gaps, history


def build_rows(
    history: dict[str, list[Commit]], a: argparse.Namespace
) -> list[dict[str, object]]:
    rows: list[dict[str, object]] = []
    labels = sorted(history)
    window = a.window_hours * 3600
    for x, la in enumerate(labels):
        for lb in labels[x + 1 :]:
            na, nb = len(history[la]), len(history[lb])
            m = measure(history[la], history[lb], window)
            coupling = m["cochange"] / min(na, nb) if min(na, nb) else 0.0
            ok = (
                min(na, nb) >= a.min_commits
                and m["cochange"]
                and coupling >= a.min_coupling
            )
            rows.append(
                {
                    "kind": "cochange" if ok else "below",
                    "a": la,
                    "b": lb,
                    "commits_a": na,
                    "commits_b": nb,
                    "cochange": m["cochange"],
                    "coupling": round(coupling, 2),
                    "shared_refs": m["shared_refs"],
                    "lockstep": m["lockstep"],
                }
            )
    rows.sort(key=lambda r: (r["kind"] != "cochange", -r["coupling"], r["a"], r["b"]))
    return rows


def main() -> int:
    started = time.monotonic()
    a = parse_args()

    patterns = ([] if a.all_authors else [DEFAULT_BOTS]) + a.exclude_author
    try:
        excluded = (
            re.compile("|".join(f"(?:{p})" for p in patterns), re.I)
            if patterns
            else None
        )
        specs = read_specs(a)
    except (re.error, OSError) as e:
        print(f"cross-repo-cochange.py: {e}", file=sys.stderr)
        return 2
    if len(specs) < 2:
        print("cross-repo-cochange.py: need at least 2 repositories", file=sys.stderr)
        return 2

    refs, gaps, history = load_history(specs, a, excluded)
    labels = sorted(history)
    rows = build_rows(history, a)

    if a.as_json:
        envelope = {
            "schema_version": "candidate-handoff/v1",
            "producer": {
                "plugin": "coupling",
                "skill": "reduce",
                "script": "skills/reduce/scripts/cross-repo-cochange.py",
            },
            "repo": " + ".join(labels) if labels else " + ".join(specs),
            "status": "gap" if len(history) < 2 else ("partial" if gaps else "ok"),
            "elapsed_ms": int((time.monotonic() - started) * 1000),
            "candidates": [
                candidate({k: v for k, v in r.items() if k != "kind"}, a)
                for r in rows
                if r["kind"] == "cochange"
            ],
            "gaps": gaps,
        }
        print(json.dumps(envelope, indent=2))
        return 0

    for label, used in refs:
        print(f"ref\t{label}\t{used}")
    for r in rows:
        print(
            f"{r['kind']}\t{r['a']}\t{r['b']}\t{r['commits_a']}\t{r['commits_b']}\t{r['cochange']}\t{r['coupling']:.2f}\t{r['shared_refs']}\t{r['lockstep']}"
        )
    for g in gaps:
        print(f"gap\t{g['code']}\t{g['surface']}\t{g['detail']}")
    if len(history) < 2:
        print(
            "cross-repo-cochange.py: need at least 2 readable repositories",
            file=sys.stderr,
        )
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
