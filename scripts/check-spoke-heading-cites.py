#!/usr/bin/env python3
"""Verify that skill spoke citations to SKILL.md headings and anchors resolve.

Usage:
    python3 -I scripts/check-spoke-heading-cites.py [--check [--strict-stale] | --write-baseline | --tighten-baseline]

Scans plugins/<plugin>/skills/<skill>/{context,actions,reference,references}/*.md
for `../SKILL.md#<anchor>` and `(?:../)?SKILL.md "<heading>"` citations and
enforces a per-plugin shrink-only baseline under
scripts/spoke-heading-cites-baselines/<plugin>.txt.

New broken cites or count increases fail strictly (exit 1). Stale baseline rows
(where a spoke now has fewer or zero broken cites, e.g. fixed by a sibling PR)
emit non-blocking warnings during default `--check` so parallel PRs do not break
each other; pass `--strict-stale` to fail on stale rows or `--tighten-baseline`
to shrink/prune them.
"""

from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path
from typing import NoReturn

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scripts.lib.sharded_baseline import (  # noqa: E402
    ShardedBaselineError,
    ShardFormat,
    guard_legacy_flat_baseline,
    is_single_file_mode,
    shard_name_for_path,
    write_sharded_baseline,
)

DEFAULT_BASELINE_DIR = "scripts/spoke-heading-cites-baselines"
LEGACY_BASELINE_FILE = "scripts/spoke-heading-cites-baseline.txt"

ANCHOR_RE = re.compile(r"(?<![A-Za-z0-9_./-])\.\./SKILL\.md#([A-Za-z0-9_-]+)")
HEADING_CITE_RE = re.compile(
    r"(?<![A-Za-z0-9_./-])(?:\.\./)?SKILL\.md`?[ \t\n]+\"([^\"]+)\""
)
HEADING_DEF_RE = re.compile(r"^#{1,6}[ \t]+(.+)$", re.MULTILINE)
FENCE_RE = re.compile(r"^[ \t]{0,3}(`{3,}|~{3,})")
BASELINE_ROW_RE = re.compile(
    r"^(plugins/[^/]+/skills/[^/]+/(?:context|actions|reference|references)/[^ ]+) ([1-9][0-9]*)$"
)
SPOKE_SUBDIRS = ("context", "actions", "reference", "references")


def die(msg: str) -> NoReturn:
    print(f"check-spoke-heading-cites: {msg}", file=sys.stderr)
    raise SystemExit(2)


def strip_fenced_blocks(text: str) -> str:
    out: list[str] = []
    fence_char = ""
    fence_len = 0
    for line in text.splitlines():
        m = FENCE_RE.match(line)
        if not fence_char:
            if m:
                fence_char = m.group(1)[0]
                fence_len = len(m.group(1))
                continue
            out.append(line)
        elif (
            m
            and m.group(1)[0] == fence_char
            and len(m.group(1)) >= fence_len
            and line[m.end() :].strip() == ""
        ):
            fence_char = ""
            fence_len = 0
    return "\n".join(out)


def slug(heading: str) -> str:
    s = heading.strip().lower()
    s = re.sub(r"[^a-z0-9 _-]", "", s)
    return s.replace(" ", "-")


def load_baseline_file(
    path: Path, expected_plugin: str | None = None
) -> dict[str, int]:
    listed: dict[str, int] = {}
    for lineno, raw in enumerate(
        path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        line = re.sub(r"(?:^|\s+)#.*$", "", raw).strip()
        if not line:
            continue
        m = BASELINE_ROW_RE.match(line)
        if not m:
            die(
                f"{path}:{lineno}: malformed row {raw!r}; "
                "expected '<spoke-path> <positive-int>'"
            )
        rel, count = m.group(1), int(m.group(2))
        if expected_plugin is not None:
            actual_plugin = shard_name_for_path(rel)
            if actual_plugin != expected_plugin:
                die(
                    f"{path}:{lineno}: row for {rel} belongs in "
                    f"{actual_plugin}.txt, not {path.name}"
                )
        if rel in listed:
            die(f"{path}:{lineno}: duplicate row for {rel}")
        listed[rel] = count
    return listed


def load_baseline(path: Path) -> tuple[dict[str, int], list[Path]]:
    if not path.exists():
        return {}, []
    if is_single_file_mode(path):
        return load_baseline_file(path), []
    listed: dict[str, int] = {}
    empty_files: list[Path] = []
    for file_path in sorted(path.glob("*.txt")):
        plugin_entries = load_baseline_file(file_path, expected_plugin=file_path.stem)
        if not plugin_entries:
            empty_files.append(file_path)
            continue
        for rel, count in plugin_entries.items():
            if rel in listed:
                die(f"{file_path}: duplicate row for {rel}")
            listed[rel] = count
    return listed, empty_files


def format_single_baseline(entries: dict[str, int]) -> str:
    header = (
        "# Shrink-only baseline of pre-existing broken spoke citations to SKILL.md\n"
        "# headings/anchors. Format: <spoke-path> <count>\n"
        "# Regenerate only when reducing counts; never add new files here.\n"
    )
    rows = [f"{rel} {entries[rel]}" for rel in sorted(entries)]
    return header + ("\n".join(rows) + "\n" if rows else "")


def format_plugin_baseline(plugin: str, entries: dict[str, int]) -> str:
    header = (
        f"# Shrink-only spoke heading-cite baseline for plugin `{plugin}`.\n"
        "# Format: <spoke-path> <count>\n"
        "# Regenerate only to shrink (--tighten-baseline); never add rows or raise counts.\n"
    )
    rows = [f"{rel} {entries[rel]}" for rel in sorted(entries)]
    return header + ("\n".join(rows) + "\n" if rows else "")


def write_baseline(baseline_path: Path, entries: dict[str, int]) -> int | None:
    fmt: ShardFormat[str, int] = ShardFormat(
        key_path=lambda rel: rel,
        format_single=format_single_baseline,
        format_shard=format_plugin_baseline,
    )
    return write_sharded_baseline(baseline_path, entries, fmt)


def scan_repo(root: Path) -> dict[str, list[str]]:
    details: dict[str, list[str]] = {}
    for skill_md in sorted(root.glob("plugins/*/skills/*/SKILL.md")):
        sdir = skill_md.parent
        body = strip_fenced_blocks(skill_md.read_text(encoding="utf-8"))
        headings = [m.group(1).strip() for m in HEADING_DEF_RE.finditer(body)]
        slugs = {slug(h) for h in headings}
        hlower = {h.lower() for h in headings}
        for sub in SPOKE_SUBDIRS:
            sub_dir = sdir / sub
            if not sub_dir.is_dir():
                continue
            for sp in sorted(sub_dir.glob("*.md")):
                rel = sp.relative_to(root).as_posix()
                txt = sp.read_text(encoding="utf-8")
                misses: list[str] = []
                for m in ANCHOR_RE.finditer(txt):
                    anchor = m.group(1)
                    if anchor.lower() not in slugs:
                        misses.append(f"#{anchor}")
                for m in HEADING_CITE_RE.finditer(txt):
                    hd = " ".join(m.group(1).split())
                    if hd.lower() not in hlower and slug(hd) not in slugs:
                        misses.append(f'"{hd}"')
                if misses:
                    details[rel] = misses
    return details


def find_findings(
    details: dict[str, list[str]],
    listed: dict[str, int],
    baseline_name: str,
) -> tuple[list[str], list[str]]:
    regressions: list[str] = []
    stale: list[str] = []

    for rel, misses in sorted(details.items()):
        n = len(misses)
        sample = ", ".join(misses[:3])
        if rel not in listed:
            regressions.append(
                f"{rel}: {n} broken SKILL.md cite(s) ({sample}); restore the heading/anchor in SKILL.md or update the spoke cite"
            )
        elif n > listed[rel]:
            regressions.append(
                f"{rel}: {n} broken SKILL.md cite(s) ({sample}), baseline allows {listed[rel]}; fix the new broken cite(s)"
            )
        elif n < listed[rel]:
            stale.append(
                f"{rel}: {n} broken SKILL.md cite(s), baseline lists {listed[rel]}; run --tighten-baseline to lower the baseline count to {n}"
            )

    stale.extend(
        f"{rel}: listed in {baseline_name} but has 0 broken SKILL.md cites; run --tighten-baseline to remove the stale entry"
        for rel in sorted(listed)
        if rel not in details
    )
    return regressions, stale


def format_empty_file_warnings(empty_files: list[Path], root: Path) -> list[str]:
    warnings: list[str] = []
    for file_path in empty_files:
        try:
            display = file_path.relative_to(root).as_posix()
        except ValueError:
            display = str(file_path)
        warnings.append(
            f"{display}: empty baseline file (0 rows); run --tighten-baseline to remove it"
        )
    return warnings


def _format_write_summary(
    verb: str, row_count: int, plugin_count: int | None, baseline_path: Path
) -> str:
    if plugin_count is None:
        return (
            f"check-spoke-heading-cites: {verb} {row_count} row(s) in {baseline_path}"
        )
    return (
        f"check-spoke-heading-cites: {verb} {row_count} row(s) "
        f"across {plugin_count} plugin file(s) in {baseline_path}"
    )


def _run_check(
    details: dict[str, list[str]],
    baseline_path: Path,
    root: Path,
    strict_stale: bool,
) -> int:
    listed, empty_files = load_baseline(baseline_path)
    regressions, stale = find_findings(details, listed, baseline_path.name)
    stale.extend(format_empty_file_warnings(empty_files, root))

    if strict_stale:
        offenders = regressions + stale
        if offenders:
            for msg in offenders:
                print(msg, file=sys.stderr)
            print(
                f"check-spoke-heading-cites: {len(offenders)} offender(s); fix the broken heading/anchor cite or run --tighten-baseline to update {baseline_path.name}.",
                file=sys.stderr,
            )
            return 1
    else:
        for msg in stale:
            print(f"warning: {msg}", file=sys.stderr)
        if regressions:
            for msg in regressions:
                print(msg, file=sys.stderr)
            print(
                f"check-spoke-heading-cites: {len(regressions)} regression(s); fix the broken heading/anchor cite(s).",
                file=sys.stderr,
            )
            return 1

    stale_suffix = f", {len(stale)} stale warning(s)" if stale else ""
    print(
        f"check-spoke-heading-cites: 0 unbaselined broken spoke SKILL.md heading/anchor cites ({len(listed)} baselined{stale_suffix})."
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Check spoke SKILL.md heading/anchor citations."
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--check", action="store_true", help="Validate against baseline (default)."
    )
    mode.add_argument(
        "--write-baseline",
        action="store_true",
        help="Write current findings to the baseline and exit 0.",
    )
    mode.add_argument(
        "--tighten-baseline",
        action="store_true",
        help="Lower existing baseline counts and remove 0-miss entries without adding or raising.",
    )
    parser.add_argument(
        "--strict-stale",
        action="store_true",
        help="Fail --check (exit 1) on stale baseline entries instead of warning.",
    )
    args = parser.parse_args()

    root = Path(os.environ.get("CHECK_DATA_ROOT") or REPO_ROOT).resolve()
    baseline_env = os.environ.get("SPOKE_HEADING_CITES_BASELINE")
    try:
        guard_legacy_flat_baseline(
            root, LEGACY_BASELINE_FILE, DEFAULT_BASELINE_DIR, baseline_env
        )
    except ShardedBaselineError as err:
        die(str(err))
    baseline_path = Path(baseline_env) if baseline_env else root / DEFAULT_BASELINE_DIR
    if not baseline_path.is_absolute():
        baseline_path = root / baseline_path

    details = scan_repo(root)

    if args.write_baseline:
        entries = {rel: len(misses) for rel, misses in details.items()}
        plugin_count = write_baseline(baseline_path, entries)
        print(
            _format_write_summary(
                "wrote baseline", len(entries), plugin_count, baseline_path
            )
        )
        return 0

    if args.tighten_baseline:
        listed, _ = load_baseline(baseline_path)
        tightened = {
            rel: min(ceiling, len(details[rel]))
            for rel, ceiling in listed.items()
            if rel in details
        }
        plugin_count = write_baseline(baseline_path, tightened)
        print(
            _format_write_summary(
                "tightened baseline to", len(tightened), plugin_count, baseline_path
            )
        )
        return 0

    return _run_check(details, baseline_path, root, args.strict_stale)


if __name__ == "__main__":
    sys.exit(main())
