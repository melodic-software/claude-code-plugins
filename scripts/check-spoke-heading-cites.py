#!/usr/bin/env python3
"""Verify that skill section citations to SKILL.md and sibling spokes resolve.

Usage:
    python3 -I scripts/check-spoke-heading-cites.py [--check [--strict-stale] | --write-baseline | --tighten-baseline]

Scans plugins/<plugin>/skills/<skill>/{context,actions,reference,references}/*.md
for `../SKILL.md#<anchor>` and `(?:../)?SKILL.md "<heading>"` citations, and
those files plus SKILL.md for `<spoke>.md "<Section>"` citations of another
spoke of the same skill, where a section is a heading or a bold lead-in
(fenced templates included, since those are cited too), and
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
from collections import Counter, defaultdict
from pathlib import Path
from typing import NoReturn

DEFAULT_BASELINE_DIR = "scripts/spoke-heading-cites-baselines"
LEGACY_BASELINE_FILE = "scripts/spoke-heading-cites-baseline.txt"

ANCHOR_RE = re.compile(r"(?<![A-Za-z0-9_./-])\.\./SKILL\.md#([A-Za-z0-9_-]+)")
HEADING_CITE_RE = re.compile(
    r"(?<![A-Za-z0-9_./-])(?:\.\./)?SKILL\.md`?[ \t\n]+\"([^\"]+)\""
)
SPOKE_CITE_RE = re.compile(
    r"(?<![A-Za-z0-9_])([A-Za-z0-9_-]+\.md)(?:`?\]\([^)\s]+\))?`?,?[ \t\n]+\"([^a-z\"][^\"]*)\""
)
BOLD_RE = re.compile(r"\*\*([^*]+)\*\*")
LEADING_NUMBER_RE = re.compile(r"^\d+(?:\.\d+)*\.?[ \t]+")
HEADING_DEF_RE = re.compile(r"^#{1,6}[ \t]+(.+)$", re.MULTILINE)
FENCE_RE = re.compile(r"^[ \t]{0,3}(`{3,}|~{3,})")
BASELINE_ROW_RE = re.compile(
    r"^(plugins/[^/]+/skills/[^/]+/(?:context|actions|reference|references)/[^ ]+) ([1-9][0-9]*)$"
)
SPOKE_SUBDIRS = ("context", "actions", "reference", "references")


def die(msg: str) -> NoReturn:
    print(f"check-spoke-heading-cites: {msg}", file=sys.stderr)
    raise SystemExit(2)


def plugin_of(rel: str) -> str:
    parts = rel.split("/")
    if len(parts) < 3 or parts[0] != "plugins" or not parts[1]:
        die(f"cannot determine plugin name for baseline path {rel!r}")
    return parts[1]


def is_single_file_mode(path: Path) -> bool:
    return path.is_file() or (not path.exists() and path.suffix == ".txt")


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
            actual_plugin = plugin_of(rel)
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
    if is_single_file_mode(baseline_path):
        baseline_path.parent.mkdir(parents=True, exist_ok=True)
        content = format_single_baseline(entries)
        if (
            not baseline_path.exists()
            or baseline_path.read_text(encoding="utf-8") != content
        ):
            baseline_path.write_text(content, encoding="utf-8")
        return None

    baseline_path.mkdir(parents=True, exist_ok=True)
    grouped: dict[str, dict[str, int]] = defaultdict(dict)
    for rel, count in entries.items():
        grouped[plugin_of(rel)][rel] = count

    for plugin, plugin_entries in sorted(grouped.items()):
        target = baseline_path / f"{plugin}.txt"
        content = format_plugin_baseline(plugin, plugin_entries)
        if not target.exists() or target.read_text(encoding="utf-8") != content:
            target.write_text(content, encoding="utf-8")

    for existing in sorted(baseline_path.glob("*.txt")):
        if existing.stem not in grouped:
            existing.unlink()

    return len(grouped)


def section_slugs(text: str) -> set[str]:
    names = [LEADING_NUMBER_RE.sub("", h) for h in HEADING_DEF_RE.findall(text)]
    names += BOLD_RE.findall(text)
    return {slug(" ".join(n.split())) for n in names}


def spoke_misses(
    sources: dict[Path, str], spokes: dict[str, set[str]]
) -> dict[Path, list[str]]:
    """Name each `<spoke>.md "<Section>"` cite whose spoke has no section starting so."""
    misses: dict[Path, list[str]] = {}
    for path, text in sources.items():
        for m in SPOKE_CITE_RE.finditer(text):
            target, name = m.group(1), " ".join(m.group(2).split())
            if target == path.name or target not in spokes:
                continue
            if not any(s.startswith(slug(name)) for s in spokes[target]):
                misses.setdefault(path, []).append(f'{target} "{name}"')
    return misses


def scan_repo(root: Path) -> tuple[Counter[str], dict[str, list[str]]]:
    counts: Counter[str] = Counter()
    details: dict[str, list[str]] = {}
    for skill_md in sorted(root.glob("plugins/*/skills/*/SKILL.md")):
        sdir = skill_md.parent
        body = strip_fenced_blocks(skill_md.read_text(encoding="utf-8"))
        headings = [m.group(1).strip() for m in HEADING_DEF_RE.finditer(body)]
        slugs = {slug(h) for h in headings}
        hlower = {h.lower() for h in headings}
        spoke_text: dict[Path, str] = {}
        for sub in SPOKE_SUBDIRS:
            sub_dir = sdir / sub
            if not sub_dir.is_dir():
                continue
            for sp in sorted(sub_dir.glob("*.md")):
                rel = sp.relative_to(root).as_posix()
                txt = sp.read_text(encoding="utf-8")
                spoke_text[sp] = txt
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
                    counts[rel] = len(misses)
                    details[rel] = misses
        named = Counter(p.name for p in spoke_text)
        spokes = {
            p.name: section_slugs(t)
            for p, t in spoke_text.items()
            if named[p.name] == 1
        }
        sources = {skill_md: skill_md.read_text(encoding="utf-8"), **spoke_text}
        for path, found in spoke_misses(sources, spokes).items():
            rel = path.relative_to(root).as_posix()
            counts[rel] += len(found)
            details.setdefault(rel, []).extend(found)
    return counts, details


def find_findings(
    counts: Counter[str],
    details: dict[str, list[str]],
    listed: dict[str, int],
    baseline_name: str,
) -> tuple[list[str], list[str]]:
    regressions: list[str] = []
    stale: list[str] = []

    for rel, n in sorted(counts.items()):
        sample = ", ".join(details[rel][:3])
        if rel not in listed:
            regressions.append(
                f"{rel}: {n} broken section cite(s) ({sample}); restore the heading/anchor or update the cite"
            )
        elif n > listed[rel]:
            regressions.append(
                f"{rel}: {n} broken section cite(s) ({sample}), baseline allows {listed[rel]}; fix the new broken cite(s)"
            )
        elif n < listed[rel]:
            stale.append(
                f"{rel}: {n} broken section cite(s), baseline lists {listed[rel]}; run --tighten-baseline to lower the baseline count to {n}"
            )

    stale.extend(
        f"{rel}: listed in {baseline_name} but has 0 broken section cites; run --tighten-baseline to remove the stale entry"
        for rel in sorted(listed)
        if rel not in counts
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


def guard_legacy_flat_baseline(root: Path) -> None:
    if os.environ.get("SPOKE_HEADING_CITES_BASELINE"):
        return
    legacy = root / LEGACY_BASELINE_FILE
    if legacy.exists():
        die(
            f"legacy flat baseline {LEGACY_BASELINE_FILE} exists alongside per-plugin "
            f"{DEFAULT_BASELINE_DIR}/; remove {LEGACY_BASELINE_FILE}"
        )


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
    counts: Counter[str],
    details: dict[str, list[str]],
    baseline_path: Path,
    root: Path,
    strict_stale: bool,
) -> int:
    listed, empty_files = load_baseline(baseline_path)
    regressions, stale = find_findings(counts, details, listed, baseline_path.name)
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
        print(
            f"check-spoke-heading-cites: 0 unbaselined broken heading/anchor cites ({len(listed)} baselined)."
        )
        return 0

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
        f"check-spoke-heading-cites: 0 unbaselined broken heading/anchor cites ({len(listed)} baselined{stale_suffix})."
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Check skill section citations.")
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

    script_root = Path(__file__).resolve().parent.parent
    root = Path(os.environ.get("CHECK_DATA_ROOT") or script_root).resolve()
    guard_legacy_flat_baseline(root)
    baseline_env = os.environ.get("SPOKE_HEADING_CITES_BASELINE")
    baseline_path = Path(baseline_env) if baseline_env else root / DEFAULT_BASELINE_DIR
    if not baseline_path.is_absolute():
        baseline_path = root / baseline_path

    counts, details = scan_repo(root)

    if args.write_baseline:
        entries = dict(counts)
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
            rel: min(ceiling, counts[rel])
            for rel, ceiling in listed.items()
            if counts.get(rel, 0) > 0
        }
        plugin_count = write_baseline(baseline_path, tightened)
        print(
            _format_write_summary(
                "tightened baseline to", len(tightened), plugin_count, baseline_path
            )
        )
        return 0

    return _run_check(counts, details, baseline_path, root, args.strict_stale)


if __name__ == "__main__":
    sys.exit(main())
