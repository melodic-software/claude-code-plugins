#!/usr/bin/env python3
"""Report each use of a retired vocabulary sense in the files given.

The senses, their rules and their allowlists live in vocabulary-senses.json
beside this script. A rule is a `match` regex, plus an optional `near` regex
that must also match on the same line, so a word is reported only in the
context of its retired sense. An allowlist entry is a `path` glob or a
`phrase` regex on the same line, each with the reason the sense stays. All
regexes are case-insensitive.

Always excluded, even when named: docs/adr/, docs/upstream/, docs/standards/,
any CHANGELOG file, and this checker's own files, which quote the senses.

Usage:

    scripts/check-vocabulary.py [--sense <id>]... [<path>...]

With no --sense, every sense is checked; with no path, every tracked file in
the repository. A directory path checks the tracked files under it.

Output: `<path>:<line>: <sense>: <text>`, one row per matching line and sense.
Exit codes: 0 no match, 1 at least one match, 2 could not run.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from functools import partial
from pathlib import Path
from typing import Any

# `from __future__ import annotations` needs Python 3.7:
# https://docs.python.org/3/library/__future__.html
MIN_PYTHON = (3, 7)

SCRIPT = Path(__file__).resolve()
REPO_ROOT = SCRIPT.parent.parent
DATA = SCRIPT.parent / "vocabulary-senses.json"

EXCLUDED_PREFIXES = ("docs/adr/", "docs/upstream/", "docs/standards/")
SELF_FILES = frozenset(
    f"scripts/{name}"
    for name in (
        SCRIPT.name,
        DATA.name,
        "check-vocabulary.test.sh",
        "test_check_vocabulary.py",
        "vocabulary_allowlist_table.py",
    )
)
TEXT_LIMIT = 200
CHUNK = 1024
LINE_BOUND = re.compile(r"\(\?(?![:=]|<=)|[*+?}]\+|\\[AZzG]")


class UnusableError(Exception):
    pass


def glob_regex(glob: str):
    out = []
    i = 0
    while i < len(glob):
        if glob.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif glob.startswith("**", i):
            out.append(".*")
            i += 2
        elif glob[i] == "*":
            out.append("[^/]*")
            i += 1
        elif glob[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(glob[i]))
            i += 1
    return re.compile("".join(out) + r"\Z")


def compile_regex(pattern, where: str):
    if not isinstance(pattern, str) or not pattern:
        raise UnusableError(f"{where}: expected a non-empty regex string")
    try:
        return re.compile(pattern, re.IGNORECASE)
    except re.error as exc:
        raise UnusableError(f"{where}: bad regex {pattern!r}: {exc}") from exc


def objects(parent: dict, key: str, where: str) -> list:
    items = parent.get(key) or []
    if not isinstance(items, list) or not all(isinstance(i, dict) for i in items):
        raise UnusableError(f"{where}: {key} must be a list of objects")
    return items


def _parse_allowlist(
    raw: dict[str, Any], sid: str
) -> tuple[list[re.Pattern[str]], list[re.Pattern[str]]]:
    paths: list[re.Pattern[str]] = []
    phrases: list[re.Pattern[str]] = []
    for k, entry in enumerate(objects(raw, "allow", sid)):
        where = f"{sid} allow {k}"
        reason = entry.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            raise UnusableError(f"{where}: missing reason")
        if ("path" in entry) == ("phrase" in entry):
            raise UnusableError(f"{where}: needs exactly one of path or phrase")
        if "path" in entry:
            if not isinstance(entry["path"], str) or not entry["path"]:
                raise UnusableError(f"{where}: expected a non-empty path glob")
            paths.append(glob_regex(entry["path"]))
        else:
            phrases.append(compile_regex(entry["phrase"], where))
    return paths, phrases


def load_senses(path: Path) -> list:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise UnusableError(f"cannot read {path.name}: {exc}") from exc
    if not isinstance(data, dict):
        raise UnusableError(f"{path.name}: expected a JSON object")
    senses = []
    seen = set()
    for n, raw in enumerate(objects(data, "senses", path.name)):
        sid = raw.get("id")
        if not isinstance(sid, str) or not sid or sid in seen:
            raise UnusableError(f"sense {n}: missing or duplicate id")
        seen.add(sid)
        rules = []
        for k, rule in enumerate(objects(raw, "rules", sid)):
            where = f"{sid} rule {k}"
            near = rule.get("near")
            rules.append(
                (
                    compile_regex(rule.get("match"), where),
                    compile_regex(near, where) if near is not None else None,
                )
            )
        if not rules:
            raise UnusableError(f"{sid}: no rules")
        paths, phrases = _parse_allowlist(raw, sid)
        prefilter = None
        if not any(LINE_BOUND.search(m.pattern) for m, _ in rules):
            prefilter = [
                re.compile(m.pattern, m.flags | re.MULTILINE) for m, _ in rules
            ]
        senses.append(
            {
                "id": sid,
                "rules": rules,
                "prefilter": prefilter,
                "paths": paths,
                "phrases": phrases,
            }
        )
    if not senses:
        raise UnusableError(f"{path.name} defines no senses")
    return senses


def excluded(rel: str) -> bool:
    return (
        rel.startswith(EXCLUDED_PREFIXES)
        or Path(rel).name.startswith("CHANGELOG")
        or rel in SELF_FILES
    )


def tracked(*pathspecs: str) -> list:
    git = shutil.which("git")
    if git is None:
        raise UnusableError("cannot list tracked files: git not found on PATH")
    try:
        listed = subprocess.run(  # noqa: S603
            [git, "-C", str(REPO_ROOT), "ls-files", "-z", "--", *pathspecs],
            check=True,
            capture_output=True,
        ).stdout.decode("utf-8", "surrogateescape")
    except (OSError, subprocess.CalledProcessError) as exc:
        raise UnusableError(f"cannot list tracked files: {exc}") from exc
    return [p for p in listed.split("\0") if p and (REPO_ROOT / p).is_file()]


def resolve_files(args: list) -> list:
    if not args:
        return sorted(tracked())
    files = set()
    for arg in args:
        target = Path(arg).resolve()
        try:
            rel = target.relative_to(REPO_ROOT).as_posix()
        except ValueError as exc:
            raise UnusableError(f"{arg}: outside the repository") from exc
        if target.is_dir():
            files.update(tracked(rel) if rel != "." else tracked())
        elif target.is_file():
            files.add(rel)
        else:
            raise UnusableError(f"{arg}: no such file or directory")
    return sorted(files)


def scan(rel: str, senses: list) -> list:
    active = [s for s in senses if not any(g.match(rel) for g in s["paths"])]
    if not active:
        return []
    data = (REPO_ROOT / rel).read_bytes()
    if b"\0" in data[:8192]:
        return []
    body = data.decode("utf-8", "replace")
    active = [
        s
        for s in active
        if s["prefilter"] is None or any(p.search(body) for p in s["prefilter"])
    ]
    if not active:
        return []
    findings = []
    lines = body.split("\n")
    for lineno, line in enumerate(lines, 1):
        for sense in active:
            hit = any(
                m.search(line) and (near is None or near.search(line))
                for m, near in sense["rules"]
            )
            if hit and not any(p.search(line) for p in sense["phrases"]):
                text = line.strip()[:TEXT_LIMIT]
                findings.append(f"{rel}:{lineno}: {sense['id']}: {text}")
    return findings


def main(argv: list) -> int:
    parser = argparse.ArgumentParser(
        prog="check-vocabulary", description="Report uses of retired vocabulary senses."
    )
    parser.add_argument("--sense", action="append", default=[], metavar="ID")
    parser.add_argument("paths", nargs="*")
    args = parser.parse_args(argv)
    try:
        senses = load_senses(DATA)
        known = [s["id"] for s in senses]
        unknown = [s for s in args.sense if s not in known]
        if unknown:
            raise UnusableError(
                f"unknown sense {', '.join(unknown)}; known: {', '.join(known)}"
            )
        if args.sense:
            senses = [s for s in senses if s["id"] in args.sense]
        files = [f for f in resolve_files(args.paths) if not excluded(f)]
    except UnusableError as exc:
        print(f"check-vocabulary: {exc}", file=sys.stderr)
        return 2
    cores = (
        len(os.sched_getaffinity(0))
        if hasattr(os, "sched_getaffinity")
        else os.cpu_count() or 1
    )
    workers = min(cores, -(-len(files) // CHUNK))
    if workers > 1:
        with ProcessPoolExecutor(workers) as pool:
            per_file = list(
                pool.map(partial(scan, senses=senses), files, chunksize=CHUNK)
            )
    else:
        per_file = [scan(rel, senses) for rel in files]
    findings = [f for found in per_file for f in found]
    for finding in findings:
        print(finding)
    if findings:
        print(
            f"check-vocabulary: {len(findings)} line(s) use a retired sense; "
            f"see {DATA.name} for each replacement.",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
