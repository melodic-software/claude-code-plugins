#!/usr/bin/env python3
"""Verify that skill spoke citations to SKILL.md headings and anchors resolve.

Usage: python3 -I scripts/check-spoke-heading-cites.py [--check] [--write-baseline]

Scans plugins/<plugin>/skills/<skill>/{context,actions,reference,references}/*.md
for `../SKILL.md#<anchor>` and `(?:../)?SKILL.md "<heading>"` citations and
enforces a shrink-only baseline at scripts/spoke-heading-cites-baseline.txt.
"""

import argparse
import os
import re
import sys
from collections import Counter
from pathlib import Path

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


def load_baseline(path: Path) -> dict[str, int]:
    listed: dict[str, int] = {}
    if not path.exists():
        return listed
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = re.sub(r"(?:^|\s+)#.*$", "", raw).strip()
        if not line:
            continue
        m = BASELINE_ROW_RE.match(line)
        if not m:
            print(
                f"check-spoke-heading-cites: {path}: malformed row {raw!r}; "
                f"expected '<spoke-path> <positive-int>'",
                file=sys.stderr,
            )
            sys.exit(2)
        rel, count = m.group(1), int(m.group(2))
        if rel in listed:
            print(
                f"check-spoke-heading-cites: {path}: duplicate row for {rel}",
                file=sys.stderr,
            )
            sys.exit(2)
        listed[rel] = count
    return listed


def scan_repo(root: Path) -> tuple[Counter[str], dict[str, list[str]]]:
    counts: Counter[str] = Counter()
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
                    counts[rel] = len(misses)
                    details[rel] = misses
    return counts, details


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Check spoke SKILL.md heading/anchor citations."
    )
    parser.add_argument(
        "--check", action="store_true", help="Validate against baseline (default)."
    )
    parser.add_argument(
        "--write-baseline",
        action="store_true",
        help="Write current findings to the baseline file and exit 0.",
    )
    args = parser.parse_args()

    script_root = Path(__file__).resolve().parent.parent
    root = Path(os.environ.get("CHECK_DATA_ROOT") or script_root).resolve()
    baseline_env = os.environ.get("SPOKE_HEADING_CITES_BASELINE")
    baseline_path = (
        Path(baseline_env)
        if baseline_env
        else root / "scripts" / "spoke-heading-cites-baseline.txt"
    )
    if not baseline_path.is_absolute():
        baseline_path = root / baseline_path

    counts, details = scan_repo(root)

    if args.write_baseline:
        header = (
            "# Shrink-only baseline of pre-existing broken spoke citations to SKILL.md\n"
            "# headings/anchors. Format: <spoke-path> <count>\n"
            "# Regenerate only when reducing counts; never add new files here.\n"
        )
        rows = [f"{rel} {counts[rel]}" for rel in sorted(counts)]
        baseline_path.write_text(
            header + ("\n".join(rows) + "\n" if rows else ""), encoding="utf-8"
        )
        print(
            f"check-spoke-heading-cites: wrote {len(rows)} baseline row(s) to {baseline_path}"
        )
        return 0

    listed = load_baseline(baseline_path)
    offenders = find_offenders(counts, details, listed, baseline_path.name)

    if not offenders:
        print(
            f"check-spoke-heading-cites: 0 unbaselined broken spoke SKILL.md heading/anchor cites ({len(listed)} baselined)."
        )
        return 0

    for msg in offenders:
        print(msg, file=sys.stderr)
    print(
        f"check-spoke-heading-cites: {len(offenders)} offender(s); fix the broken heading/anchor cite or lower/remove stale entries in {baseline_path.name}.",
        file=sys.stderr,
    )
    return 1


def find_offenders(
    counts: Counter[str],
    details: dict[str, list[str]],
    listed: dict[str, int],
    baseline_name: str,
) -> list[str]:
    offenders: list[str] = []

    for rel, n in sorted(counts.items()):
        sample = ", ".join(details[rel][:3])
        if rel not in listed:
            offenders.append(
                f"{rel}: {n} broken SKILL.md cite(s) ({sample}); restore the heading/anchor in SKILL.md or update the spoke cite"
            )
        elif n > listed[rel]:
            offenders.append(
                f"{rel}: {n} broken SKILL.md cite(s) ({sample}), baseline allows {listed[rel]}; fix the new broken cite(s)"
            )
        elif n < listed[rel]:
            offenders.append(
                f"{rel}: {n} broken SKILL.md cite(s), baseline lists {listed[rel]}; lower the baseline count to {n}"
            )

    offenders.extend(
        f"{rel}: listed in {baseline_name} but has 0 broken SKILL.md cites; remove the stale entry"
        for rel in sorted(listed)
        if rel not in counts
    )
    return offenders


if __name__ == "__main__":
    sys.exit(main())
