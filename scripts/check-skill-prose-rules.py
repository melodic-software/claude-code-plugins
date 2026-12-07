"""Check shipped SKILL.md files against enforceable prose rules.

Exit codes:
  0  Clean within scripts/skill-prose-rules-baseline.txt
  1  Findings or stale/over-counted baseline entries (reported on stderr)
  2  Environment or usage error (reported on stderr)
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

TARGET_RE = re.compile(r"(?<![\w/.-])/([a-z0-9-]+):([a-z0-9-]+)")
SECTION_RE = re.compile(r"^## (.+?)[ \t]*$")
FENCE_RE = re.compile(r"^\s*(```|~~~)")
IF_ENABLED_RE = re.compile(r"\s*\(if enabled\)")
BANNED_H2_RE = re.compile(
    r"^##[ \t]+(Boundaries|Siblings|Routing|Handoff|Composition|Integration)[ \t]*$"
)
CROSS_PATH_RE = re.compile(r"plugins/([a-z0-9-]+)/skills/([a-z0-9-]+)/SKILL\.md")
BASELINE_LINE_RE = re.compile(r"^([^\s]+\.md)\s+([1-9][0-9]*)$")


def die(message: str) -> None:
    print(f"check-skill-prose-rules: {message}", file=sys.stderr)
    sys.exit(2)


def load_baseline(path: Path) -> dict[str, int]:
    if not path.exists():
        return {}
    entries: dict[str, int] = {}
    try:
        raw_lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as err:
        die(f"cannot read {path}: {err}")
    for lineno, raw in enumerate(raw_lines, 1):
        stripped = raw.split("#", 1)[0].strip()
        if not stripped:
            continue
        match = BASELINE_LINE_RE.match(stripped)
        if not match:
            die(f'{path}:{lineno}: "{stripped}" is not "<markdown path> <count>"')
        entries[match.group(1)] = int(match.group(2))
    return entries


def load_dependencies(manifest: Path) -> set[str]:
    if not manifest.exists():
        return set()
    try:
        data = json.loads(manifest.read_text(encoding="utf-8"))
    except (OSError, ValueError) as err:
        die(f"cannot read {manifest}: {err}")
    if not isinstance(data, dict):
        die(f"{manifest}: not a JSON object")
    deps: set[str] = set()
    for dep in data.get("dependencies") or []:
        name = dep.get("name") if isinstance(dep, dict) else dep
        if isinstance(name, str):
            deps.add(name.split("@", 1)[0])
    return deps


def body_lines(text: str) -> list[tuple[int, str]]:
    lines = text.splitlines()
    start = 0
    if lines and lines[0].strip() == "---":
        for idx in range(1, len(lines)):
            if lines[idx].strip() == "---":
                start = idx + 1
                break
    return [(n + 1, lines[n]) for n in range(start, len(lines))]


def scan_skill(
    skill_md: Path,
    own: str,
    plugins: set[str],
    declared: set[str],
) -> list[tuple[int, str]]:
    try:
        text = skill_md.read_text(encoding="utf-8")
    except (OSError, ValueError) as err:
        die(f"cannot read {skill_md}: {err}")

    findings: list[tuple[int, str]] = []
    fenced = False
    section: str | None = None
    for lineno, line in body_lines(text):
        if FENCE_RE.match(line):
            fenced = not fenced
            continue
        if fenced:
            continue
        sec_match = SECTION_RE.match(line)
        if sec_match:
            section = sec_match.group(1)
            if BANNED_H2_RE.match(line):
                findings.append(
                    (
                        lineno,
                        f'retired routing heading "{line.strip()}"; fold into ## Next, ## Related, or ## What this skill does not do',
                    )
                )
            continue
        for match in CROSS_PATH_RE.finditer(line):
            if match.group(1) != own:
                findings.append(
                    (
                        lineno,
                        f"cross-plugin path citation {match.group(0)}; cite /{match.group(1)}:{match.group(2)} instead",
                    )
                )
        if section not in ("Next", "Related"):
            for match in TARGET_RE.finditer(line):
                plugin = match.group(1)
                if plugin == own or plugin in declared or plugin not in plugins:
                    continue
                end = match.end()
                if match.start() > 0 and line[match.start() - 1] == "`":
                    close = line.find("`", end)
                    end = close + 1 if close != -1 else end
                if not IF_ENABLED_RE.match(line, end):
                    findings.append(
                        (
                            lineno,
                            f'optional-plugin mention {match.group(0)} lacks "(if enabled)"',
                        )
                    )
    return findings


def main() -> None:
    if len(sys.argv) != 2:
        die("usage: check-skill-prose-rules.py <repository root>")
    root = Path(sys.argv[1])
    plugins_dir = root / "plugins"
    if not plugins_dir.is_dir():
        die(f"no plugins directory under {root}")

    baseline_env = os.environ.get("SKILL_PROSE_RULES_BASELINE")
    baseline_path = (
        Path(baseline_env)
        if baseline_env
        else root / "scripts" / "skill-prose-rules-baseline.txt"
    )
    baseline = load_baseline(baseline_path)
    plugins = {p.name for p in plugins_dir.iterdir() if p.is_dir()}

    skill_files = sorted(plugins_dir.glob("*/skills/*/SKILL.md"))
    hits: dict[str, list[tuple[int, str]]] = {}
    for skill_md in skill_files:
        own = skill_md.parts[-4]
        rel = skill_md.relative_to(root).as_posix()
        declared = load_dependencies(
            plugins_dir / own / ".claude-plugin" / "plugin.json"
        )
        file_hits = scan_skill(skill_md, own, plugins, declared)
        if file_hits:
            hits[rel] = file_hits

    offenders: list[str] = []
    for rel, file_hits in sorted(hits.items()):
        count = len(file_hits)
        allowed = baseline.get(rel, 0)
        if count > allowed:
            for lineno, msg in file_hits:
                offenders.append(f"{rel}:{lineno}: {msg}")
            if allowed > 0:
                offenders.append(
                    f"{rel}: baseline allows {allowed} hit(s) and the file has {count}"
                )
        elif count < allowed:
            offenders.append(
                f"{rel}: lower baseline count in {baseline_path.name} from {allowed} to {count}"
            )

    for rel in sorted(baseline):
        if rel not in hits:
            offenders.append(
                f"{rel}: remove stale entry from {baseline_path.name}; 0 hits remain"
            )

    if offenders:
        for line in offenders:
            print(line, file=sys.stderr)
        print(
            f"check-skill-prose-rules: {len(offenders)} finding(s).",
            file=sys.stderr,
        )
        sys.exit(1)

    print(
        f"check-skill-prose-rules: {len(skill_files)} skill(s) checked, "
        f"0 new findings outside {len(baseline)} baselined file(s)."
    )


if __name__ == "__main__":
    main()
