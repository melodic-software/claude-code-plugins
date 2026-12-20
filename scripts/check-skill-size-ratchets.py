#!/usr/bin/env python3
"""Enforce shrink-only size ratchets for SKILL.md routers and spoke/reference files.

Usage:
    python3 -I scripts/check-skill-size-ratchets.py [--check | --write-baseline | --tighten-baseline]

Two caps are enforced:
  1. Router cap (tracked plugins/*/skills/*/SKILL.md): 5,000 tokens measured at 4 chars/token
     rounded up, matching plugins/skill-quality/scripts/check-skill.sh.
  2. Single-Read-page spoke cap (tracked .md under plugins/*/skills/** excluding
     SKILL.md, and plugins/*/reference/**): 20,000 estimated tokens at 2.64 bytes/token
     (calibrated from plugins/source-control/skills/pull-request/reference/create.md:
     77,975 B / 29,567 measured tokens = 2.64 B/tok; 20,000 est tokens = 52,800 B,
     leaving headroom below one Read page).
     - Pointer: https://code.claude.com/docs/en/tools-reference#large-files
     - As of: 2026-12-13
     - Recheck trigger: when Claude Code changes the Read tool per-call token or line
       limit on the linked Large files section.

Pre-existing offenders sit in scripts/skill-size-ratchet-baseline.txt and may only
shrink. Explicit spoke lookup-catalog / vendored exemptions sit in
scripts/spoke-size-exemptions.txt, each with a required reason.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Literal, NoReturn

Kind = Literal["router", "spoke"]

ROUTER_TOKEN_CAP = 5000
ROUTER_CHARS_PER_TOKEN = 4

SPOKE_TOKEN_CAP = 20000
SPOKE_BPT_NUMERATOR = 66
SPOKE_BPT_DENOMINATOR = 25

BASELINE_ROW_RE = re.compile(r"^(router|spoke)\s+(\S+)\s+([1-9][0-9]*)$")
EXEMPTION_ROW_RE = re.compile(r"^(\S+)\s+#\s*(.+)$")


def die(msg: str) -> NoReturn:
    print(f"check-skill-size-ratchets: {msg}", file=sys.stderr)
    raise SystemExit(2)


def cap_for(kind: Kind) -> int:
    return ROUTER_TOKEN_CAP if kind == "router" else SPOKE_TOKEN_CAP


def measure_router_tokens(path: Path) -> int:
    try:
        chars = len(path.read_bytes().decode("utf-8"))
    except (OSError, UnicodeDecodeError) as err:
        die(f"cannot read {path}: {err}")
    return (chars + ROUTER_CHARS_PER_TOKEN - 1) // ROUTER_CHARS_PER_TOKEN


def measure_spoke_tokens(path: Path) -> int:
    try:
        size_bytes = path.stat().st_size
    except OSError as err:
        die(f"cannot stat {path}: {err}")
    return (size_bytes * SPOKE_BPT_DENOMINATOR + SPOKE_BPT_NUMERATOR - 1) // (
        SPOKE_BPT_NUMERATOR
    )


def _list_plugin_markdown(root: Path) -> list[Path]:
    plugins_dir = root / "plugins"
    if not plugins_dir.is_dir():
        return []
    if not (root / ".git").exists():
        return sorted(plugins_dir.rglob("*.md"))
    git_bin = shutil.which("git")
    if git_bin is None:
        die(f"cannot run git ls-files under {root}: git is not on PATH")
    try:
        listed = subprocess.run(  # noqa: S603 - fixed git ls-files argv, no shell
            [git_bin, "-C", str(root), "ls-files", "-z", "--", "plugins/"],
            capture_output=True,
            check=False,
        )
    except OSError as err:
        die(f"cannot run git ls-files under {root}: {err}")
    if listed.returncode != 0:
        stderr = listed.stderr.decode("utf-8", errors="replace").strip()
        die(f"git ls-files failed under {root}: {stderr}")
    raw = listed.stdout.decode("utf-8", errors="surrogateescape")
    return [root / rel for rel in sorted(raw.split("\0")) if rel.endswith(".md")]


def scan_repo(root: Path) -> dict[tuple[Kind, str], int]:
    measured: dict[tuple[Kind, str], int] = {}
    for md_path in _list_plugin_markdown(root):
        if not md_path.is_file():
            continue
        rel = md_path.relative_to(root).as_posix()
        parts = rel.split("/")
        if (
            len(parts) == 5
            and parts[0] == "plugins"
            and parts[2] == "skills"
            and parts[4] == "SKILL.md"
        ):
            measured[("router", rel)] = measure_router_tokens(md_path)
            continue
        in_skills = (
            len(parts) >= 5
            and parts[0] == "plugins"
            and parts[2] == "skills"
            and parts[-1] != "SKILL.md"
        )
        in_ref = len(parts) >= 4 and parts[0] == "plugins" and parts[2] == "reference"
        if not (in_skills or in_ref):
            continue
        measured[("spoke", rel)] = measure_spoke_tokens(md_path)

    return measured


def load_baseline(path: Path) -> dict[tuple[Kind, str], int]:
    entries: dict[tuple[Kind, str], int] = {}
    if not path.exists():
        return entries
    for lineno, raw in enumerate(
        path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        line = re.sub(r"(?:^|\s+)#.*$", "", raw).strip()
        if not line:
            continue
        match = BASELINE_ROW_RE.match(line)
        if not match:
            die(
                f"{path}:{lineno}: malformed row {raw!r}; "
                "expected '<router|spoke> <path> <positive-int>'"
            )
        kind: Kind = "router" if match.group(1) == "router" else "spoke"
        rel = match.group(2)
        ceiling = int(match.group(3))
        if ceiling <= cap_for(kind):
            die(
                f"{path}:{lineno}: ceiling {ceiling} for {rel} is at or below "
                f"the {kind} cap ({cap_for(kind)}); remove the row"
            )
        key = (kind, rel)
        if key in entries:
            die(f"{path}:{lineno}: duplicate baseline row for {kind} {rel}")
        entries[key] = ceiling
    return entries


def load_exemptions(path: Path) -> dict[str, str]:
    exemptions: dict[str, str] = {}
    if not path.exists():
        return exemptions
    for lineno, raw in enumerate(
        path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        match = EXEMPTION_ROW_RE.match(stripped)
        if not match or not match.group(2).strip():
            die(
                f"{path}:{lineno}: malformed exemption {raw!r}; "
                "expected '<repo-relative-path> # <reason>'"
            )
        rel = match.group(1)
        reason = match.group(2).strip()
        if rel in exemptions:
            die(f"{path}:{lineno}: duplicate exemption for {rel}")
        exemptions[rel] = reason
    return exemptions


def format_baseline(entries: dict[tuple[Kind, str], int]) -> str:
    header = (
        "# Shrink-only baseline of pre-existing skill routers (> 5,000 tokens at 4 chars/tok)\n"
        "# and skill/reference spokes (> 20,000 est tokens at 2.64 B/tok, calibrated on create.md).\n"
        "# Upstream Read-page pointer: https://code.claude.com/docs/en/tools-reference#large-files\n"
        "# As of: 2026-12-13; recheck when Claude Code changes Read per-call limits.\n"
        "# Follow-up tracking: #19337 (router trimming), #21825 (spoke splitting).\n"
        "# Format: <router|spoke> <repo-relative-path> <ceiling-tokens>\n"
        "# Regenerate only to shrink (--tighten-baseline); never add rows or raise ceilings.\n"
    )
    rows = [
        f"{kind} {rel} {ceiling}" for (kind, rel), ceiling in sorted(entries.items())
    ]
    return header + ("\n".join(rows) + "\n" if rows else "")


def _evaluate_measured(
    measured: dict[tuple[Kind, str], int],
    baseline: dict[tuple[Kind, str], int],
    exemptions: dict[str, str],
) -> list[str]:
    offenders: list[str] = []
    for (kind, rel), tokens in sorted(measured.items()):
        cap = cap_for(kind)
        if kind == "spoke" and rel in exemptions:
            if (kind, rel) in baseline:
                offenders.append(
                    f"{rel}: listed in both baseline and spoke exemptions; remove from baseline"
                )
            continue
        if tokens <= cap:
            continue
        ceiling = baseline.get((kind, rel))
        if ceiling is None:
            offenders.append(
                f"{rel}: {kind} is {tokens} tokens (cap {cap}); trim or split under the cap"
            )
        elif tokens > ceiling:
            offenders.append(
                f"{rel}: {kind} grew to {tokens} tokens (baseline allows {ceiling}, cap {cap}); "
                "trim back to or below baseline"
            )
        elif tokens < ceiling:
            offenders.append(
                f"{rel}: {kind} shrank from {ceiling} to {tokens} tokens (cap {cap}); "
                "run --tighten-baseline to lower ceiling"
            )
    return offenders


def _evaluate_stale_baseline(
    measured: dict[tuple[Kind, str], int],
    baseline: dict[tuple[Kind, str], int],
    exemptions: dict[str, str],
) -> list[str]:
    offenders: list[str] = []
    for (kind, rel), ceiling in sorted(baseline.items()):
        if kind == "spoke" and rel in exemptions:
            continue
        tokens = measured.get((kind, rel))
        cap = cap_for(kind)
        if tokens is None:
            offenders.append(
                f"{rel}: remove stale {kind} baseline entry (file no longer exists)"
            )
        elif tokens <= cap:
            offenders.append(
                f"{rel}: remove stale {kind} baseline entry (now {tokens} <= cap {cap}; was {ceiling})"
            )
    return offenders


def _evaluate_stale_exemptions(
    measured: dict[tuple[Kind, str], int],
    exemptions: dict[str, str],
) -> list[str]:
    offenders: list[str] = []
    for rel in sorted(exemptions):
        tokens = measured.get(("spoke", rel))
        if tokens is None:
            offenders.append(
                f"{rel}: remove stale exemption (spoke file no longer exists)"
            )
        elif tokens <= SPOKE_TOKEN_CAP:
            offenders.append(
                f"{rel}: remove stale exemption (now {tokens} <= cap {SPOKE_TOKEN_CAP})"
            )
    return offenders


def evaluate(
    measured: dict[tuple[Kind, str], int],
    baseline: dict[tuple[Kind, str], int],
    exemptions: dict[str, str],
) -> list[str]:
    offenders = _evaluate_measured(measured, baseline, exemptions)
    offenders.extend(_evaluate_stale_baseline(measured, baseline, exemptions))
    offenders.extend(_evaluate_stale_exemptions(measured, exemptions))
    return offenders


def resolve_path(root: Path, env_var: str, default_rel: str) -> Path:
    env_val = os.environ.get(env_var)
    if not env_val:
        return root / default_rel
    candidate = Path(env_val)
    return candidate if candidate.is_absolute() else root / candidate


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Enforce shrink-only size ratchets for SKILL.md routers and spokes."
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--check", action="store_true", help="Validate against baseline (default)."
    )
    mode.add_argument(
        "--write-baseline",
        action="store_true",
        help="Write all current over-cap non-exempt files to the baseline.",
    )
    mode.add_argument(
        "--tighten-baseline",
        action="store_true",
        help="Lower existing baseline ceilings and remove compliant/missing entries without adding or raising.",
    )
    args = parser.parse_args()

    script_root = Path(__file__).resolve().parent.parent
    root = Path(os.environ.get("CHECK_DATA_ROOT") or script_root).resolve()
    baseline_path = resolve_path(
        root, "SKILL_SIZE_BASELINE", "scripts/skill-size-ratchet-baseline.txt"
    )
    exemptions_path = resolve_path(
        root, "SPOKE_SIZE_EXEMPTIONS", "scripts/spoke-size-exemptions.txt"
    )

    measured = scan_repo(root)
    exemptions = load_exemptions(exemptions_path)

    if args.write_baseline:
        next_entries: dict[tuple[Kind, str], int] = {
            (kind, rel): tokens
            for (kind, rel), tokens in measured.items()
            if tokens > cap_for(kind) and not (kind == "spoke" and rel in exemptions)
        }
        baseline_path.write_text(format_baseline(next_entries), encoding="utf-8")
        print(
            f"check-skill-size-ratchets: wrote {len(next_entries)} baseline row(s) to {baseline_path}"
        )
        return 0

    baseline = load_baseline(baseline_path)

    if args.tighten_baseline:
        tightened: dict[tuple[Kind, str], int] = {}
        for (kind, rel), ceiling in baseline.items():
            if kind == "spoke" and rel in exemptions:
                continue
            tokens = measured.get((kind, rel))
            if tokens is None or tokens <= cap_for(kind):
                continue
            tightened[(kind, rel)] = min(ceiling, tokens)
        baseline_path.write_text(format_baseline(tightened), encoding="utf-8")
        print(
            f"check-skill-size-ratchets: tightened baseline to {len(tightened)} row(s) in {baseline_path}"
        )
        return 0

    offenders = evaluate(measured, baseline, exemptions)
    if offenders:
        for msg in offenders:
            print(msg, file=sys.stderr)
        print(
            f"check-skill-size-ratchets: {len(offenders)} finding(s) "
            f"(router cap {ROUTER_TOKEN_CAP} tok @ {ROUTER_CHARS_PER_TOKEN} chars/tok; "
            f"spoke cap {SPOKE_TOKEN_CAP} est tok @ 2.64 B/tok).",
            file=sys.stderr,
        )
        return 1

    routers = sum(1 for k, _ in measured if k == "router")
    spokes = sum(1 for k, _ in measured if k == "spoke")
    print(
        f"check-skill-size-ratchets: {routers} router(s) and {spokes} spoke(s) checked; "
        f"0 regressions ({len(baseline)} baselined, {len(exemptions)} exempt)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
