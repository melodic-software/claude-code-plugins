#!/usr/bin/env python3
"""Exit codes: 0 report printed, 1 git or the hub could not be read, 2 usage."""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import re
import sys

sys.path.insert(
    0, str(pathlib.Path(__file__).resolve().parents[1] / "plugins/app-control/scripts")
)

import affected_features as af

HUB = "scripts/skills/control-claude-code-plugins/SKILL.md"
SKILL_GLOB = re.compile(r"plugins/([^/*?]+)/skills/\*/SKILL\.md")
WIDE_DIRS = ("skills", "scripts", "agents")
MERGED = re.compile(r"\(#(\d+)\)$|^Merge pull request #(\d+) ")


def widen(line: str) -> str:
    if not af.INDEX.match(line):
        return line
    fields = line[2:].split("|")
    if len(fields) < 4 or not fields[3].strip().startswith("sources:"):
        return line
    globs = [
        g.strip() for g in fields[3].strip()[len("sources:") :].split(",") if g.strip()
    ]
    wide: list[str] = []
    for glob in globs:
        m = SKILL_GLOB.fullmatch(glob)
        for new in [f"plugins/{m[1]}/{d}/**" for d in WIDE_DIRS] if m else [glob]:
            if new not in wide:
                wide.append(new)
    fields[3] = " sources: " + ", ".join(wide) + (" " if len(fields) > 4 else "")
    return "- " + "|".join(fields)


def merged_prs(top: str, ref: str, days: int) -> list[tuple[int, str, list[str]]]:
    out = af.git(
        top,
        "log",
        "--first-parent",
        "--diff-merges=first-parent",
        "--no-show-signature",
        f"--since={days} days ago",
        "--format=%x00%H%n%P%n%s",
        "--name-only",
        "--no-renames",
        "-z",
        "--no-ext-diff",
        "--no-textconv",
        "--end-of-options",
        ref,
        "--",
    )
    return parse_log(out)


def parse_log(out: bytes) -> list[tuple[int, str, list[str]]]:
    prs: list[tuple[int, str, list[str]]] = []
    for record in out.removeprefix(b"\0").split(b"\0\0") if out else []:
        header, *paths = record.split(b"\0")
        sha, parents, subject = header.decode(errors="replace").split("\n", 2)
        m = MERGED.search(subject)
        if not m:
            continue
        if not parents:
            raise af.RefusedError(f"commit {sha} has no parent here to compare with")
        files = {os.fsdecode(p.removeprefix(b"\n")) for p in paths if p}
        prs.append((int(m[1] or m[2]), sha, sorted(files)))
    return prs


def features(skill_dir: str, lines: list[str], files: list[str]) -> list[str]:
    mapper = af.Mapper(skill_dir, {f: f for f in files})
    mapper.visit(lines, files, frozenset())
    return sorted(mapper.features)


def count(repo: str, ref: str, days: int, hub: str) -> dict:
    top_path = pathlib.Path(
        os.fsdecode(af.git(repo, "rev-parse", "--show-toplevel").rstrip(b"\n"))
    ).resolve()
    top = str(top_path)
    hub_file = (top_path / hub).resolve()
    try:
        with hub_file.open(encoding="utf-8") as f:
            current = list(af.unfenced(f.read()))
    except OSError:
        raise af.RefusedError(f"control skill {hub} could not be read") from None
    wider = [widen(line) for line in current]
    skill_dir = str(hub_file.parent)
    rows = []
    for number, sha, files in merged_prs(top, ref, days):
        rows.append(
            {
                "pr": number,
                "commit": sha,
                "current": features(skill_dir, current, files),
                "wider": features(skill_dir, wider, files),
            }
        )
    totals = {
        name: {
            "prs_driven": sum(1 for r in rows if r[name]),
            "features_driven": sum(len(r[name]) for r in rows),
        }
        for name in ("current", "wider")
    }
    return {
        "ref": ref,
        "days": days,
        "hub": hub,
        "prs": len(rows),
        "totals": totals,
        "rows": rows,
    }


def report(result: dict) -> str:
    t, n = result["totals"], result["prs"]
    lines = [
        f"Pull requests merged on {result['ref']} in the last {result['days']} days: {n}",
        f"Control skill: {result['hub']}",
        "A driven pull request matches at least one feature; each one is one capture.",
        "",
    ]
    lines.extend(
        f"{name}: {t[name]['prs_driven']} of {n} pull requests driven, "
        f"{t[name]['features_driven']} feature drives"
        for name in ("current", "wider")
    )
    lines += [
        "",
        "Extra captures under the wider pattern: "
        f"{t['wider']['prs_driven'] - t['current']['prs_driven']} pull requests, "
        f"{t['wider']['features_driven'] - t['current']['features_driven']} feature drives",
    ]
    changed = [r for r in result["rows"] if r["current"] != r["wider"]]
    if changed:
        lines += ["", "Pull requests whose features change (current -> wider):"]
        for r in changed:
            lines.append(
                f"#{r['pr']}: {len(r['current'])} -> {len(r['wider'])} ({', '.join(r['wider'])})"
            )
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    p = argparse.ArgumentParser(prog="count-capture-sources.py")
    p.add_argument("--repo", default=".")
    p.add_argument("--ref", default="origin/main")
    p.add_argument("--days", type=int, default=14)
    p.add_argument("--hub", default=HUB)
    p.add_argument("--json", action="store_true")
    a = p.parse_args(argv[1:])
    if a.days < 1:
        p.error("--days takes a positive number")
    if a.ref.startswith("-"):
        p.error("--ref takes a ref")
    try:
        result = count(a.repo, a.ref, a.days, a.hub)
    except af.RefusedError as why:
        print(f"count-capture-sources.py: {why}", file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2) if a.json else report(result))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
