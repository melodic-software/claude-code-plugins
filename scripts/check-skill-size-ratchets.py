#!/usr/bin/env python3
"""Enforce shrink-only size ratchets for SKILL.md routers and spoke/reference files.

Usage:
    python3 -I scripts/check-skill-size-ratchets.py [--check [--strict-stale] | --write-baseline | --tighten-baseline]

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

Pre-existing offenders sit in per-plugin files under
scripts/skill-size-ratchet-baselines/<plugin>.txt and may only shrink.
Default `--check` enforces `actual <= baseline` strictly (failing exit 1 on any
unbaselined over-cap file or ceiling increase) while emitting non-blocking
warnings on stale/improved rows so refactors are not forced to synchronously
edit baseline files. Pass `--strict-stale` to fail on stale rows, or
`--tighten-baseline` to lower ceilings and prune cleared entries.
Explicit spoke lookup-catalog / vendored exemptions sit in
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

REPO_ROOT = Path(__file__).resolve().parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from scripts.lib.sharded_baseline import (  # noqa: E402
    ShardedBaselineError,
    ShardFormat,
    guard_legacy_flat_baseline,
    load_sharded_baseline,
    shard_name_for_path,
    write_sharded_baseline,
)

Kind = Literal["router", "spoke"]
BaselineKey = tuple[Kind, str]

ROUTER_TOKEN_CAP = 5000
ROUTER_CHARS_PER_TOKEN = 4

SPOKE_TOKEN_CAP = 20000
SPOKE_BPT_NUMERATOR = 66
SPOKE_BPT_DENOMINATOR = 25

DEFAULT_BASELINE_DIR = "scripts/skill-size-ratchet-baselines"
LEGACY_BASELINE_FILE = "scripts/skill-size-ratchet-baseline.txt"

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


def scan_repo(root: Path) -> dict[BaselineKey, int]:
    measured: dict[BaselineKey, int] = {}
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


def _parse_baseline_row(line: str, path: Path, lineno: int) -> tuple[BaselineKey, int]:
    match = BASELINE_ROW_RE.match(line)
    if not match:
        msg = (
            f"{path}:{lineno}: malformed row {line!r}; "
            "expected '<router|spoke> <path> <positive-int>'"
        )
        raise ShardedBaselineError(msg)
    kind: Kind = "router" if match.group(1) == "router" else "spoke"
    rel = match.group(2)
    ceiling = int(match.group(3))
    if ceiling <= cap_for(kind):
        msg = (
            f"{path}:{lineno}: ceiling {ceiling} for {rel} is at or below "
            f"the {kind} cap ({cap_for(kind)}); remove the row"
        )
        raise ShardedBaselineError(msg)
    return (kind, rel), ceiling


def load_baseline(path: Path) -> tuple[dict[BaselineKey, int], list[Path]]:
    try:
        return load_sharded_baseline(
            path,
            parse_row=_parse_baseline_row,
            key_path=lambda k: k[1],
        )
    except ShardedBaselineError as err:
        die(str(err))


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


def format_baseline(entries: dict[BaselineKey, int]) -> str:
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


def format_plugin_baseline(plugin: str, entries: dict[BaselineKey, int]) -> str:
    header = (
        f"# Shrink-only skill size ratchet baseline for plugin `{plugin}`.\n"
        "# Format: <router|spoke> <repo-relative-path> <ceiling-tokens>\n"
        "# Regenerate only to shrink (--tighten-baseline); never add rows or raise ceilings.\n"
    )
    rows = [
        f"{kind} {rel} {ceiling}" for (kind, rel), ceiling in sorted(entries.items())
    ]
    return header + ("\n".join(rows) + "\n" if rows else "")


def write_baseline(
    baseline_path: Path,
    entries: dict[BaselineKey, int],
    *,
    changed_shards: set[str] | None = None,
) -> int | None:
    fmt: ShardFormat[BaselineKey, int] = ShardFormat(
        key_path=lambda k: k[1],
        format_single=format_baseline,
        format_shard=format_plugin_baseline,
    )
    return write_sharded_baseline(
        baseline_path,
        entries,
        fmt,
        changed_shards=changed_shards,
    )


def _evaluate_measured(
    measured: dict[BaselineKey, int],
    baseline: dict[BaselineKey, int],
    exemptions: dict[str, str],
) -> tuple[list[str], list[str]]:
    regressions: list[str] = []
    stale: list[str] = []
    for (kind, rel), tokens in sorted(measured.items()):
        cap = cap_for(kind)
        if kind == "spoke" and rel in exemptions:
            if (kind, rel) in baseline:
                regressions.append(
                    f"{rel}: listed in both baseline and spoke exemptions; remove from baseline"
                )
            continue
        if tokens <= cap:
            continue
        ceiling = baseline.get((kind, rel))
        if ceiling is None:
            regressions.append(
                f"{rel}: {kind} is {tokens} tokens (cap {cap}); trim or split under the cap"
            )
        elif tokens > ceiling:
            regressions.append(
                f"{rel}: {kind} grew to {tokens} tokens (baseline allows {ceiling}, cap {cap}); "
                "trim back to or below baseline"
            )
        elif tokens < ceiling:
            stale.append(
                f"{rel}: {kind} shrank from {ceiling} to {tokens} tokens (cap {cap}); "
                "run --tighten-baseline to lower ceiling"
            )
    return regressions, stale


def _evaluate_stale_baseline(
    measured: dict[BaselineKey, int],
    baseline: dict[BaselineKey, int],
    exemptions: dict[str, str],
) -> list[str]:
    stale: list[str] = []
    for (kind, rel), ceiling in sorted(baseline.items()):
        if kind == "spoke" and rel in exemptions:
            continue
        tokens = measured.get((kind, rel))
        cap = cap_for(kind)
        if tokens is None:
            stale.append(
                f"{rel}: remove stale {kind} baseline entry (file no longer exists)"
            )
        elif tokens <= cap:
            stale.append(
                f"{rel}: remove stale {kind} baseline entry (now {tokens} <= cap {cap}; was {ceiling})"
            )
    return stale


def _evaluate_empty_baseline_files(empty_files: list[Path], root: Path) -> list[str]:
    stale: list[str] = []
    for file_path in empty_files:
        try:
            display = file_path.relative_to(root).as_posix()
        except ValueError:
            display = str(file_path)
        stale.append(
            f"{display}: remove empty baseline file (0 rows); run --tighten-baseline"
        )
    return stale


def _evaluate_stale_exemptions(
    measured: dict[BaselineKey, int],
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
    measured: dict[BaselineKey, int],
    baseline: dict[BaselineKey, int],
    exemptions: dict[str, str],
    empty_files: list[Path],
    root: Path,
) -> tuple[list[str], list[str]]:
    regressions, stale = _evaluate_measured(measured, baseline, exemptions)
    regressions.extend(_evaluate_stale_exemptions(measured, exemptions))
    stale.extend(_evaluate_stale_baseline(measured, baseline, exemptions))
    stale.extend(_evaluate_empty_baseline_files(empty_files, root))
    return regressions, stale


def resolve_path(root: Path, env_var: str, default_rel: str) -> Path:
    env_val = os.environ.get(env_var)
    if not env_val:
        return root / default_rel
    candidate = Path(env_val)
    return candidate if candidate.is_absolute() else root / candidate


def _format_write_summary(
    verb: str, row_count: int, plugin_count: int | None, baseline_path: Path
) -> str:
    if plugin_count is None:
        return (
            f"check-skill-size-ratchets: {verb} {row_count} row(s) in {baseline_path}"
        )
    return (
        f"check-skill-size-ratchets: {verb} {row_count} row(s) "
        f"across {plugin_count} plugin file(s) in {baseline_path}"
    )


def _run_check(
    measured: dict[BaselineKey, int],
    baseline_path: Path,
    exemptions: dict[str, str],
    root: Path,
    *,
    strict_stale: bool,
) -> int:
    baseline, empty_files = load_baseline(baseline_path)
    regressions, stale = evaluate(measured, baseline, exemptions, empty_files, root)
    cap_note = (
        f"(router cap {ROUTER_TOKEN_CAP} tok @ {ROUTER_CHARS_PER_TOKEN} chars/tok; "
        f"spoke cap {SPOKE_TOKEN_CAP} est tok @ 2.64 B/tok)."
    )

    if strict_stale:
        offenders = regressions + stale
        if offenders:
            for msg in offenders:
                print(msg, file=sys.stderr)
            print(
                f"check-skill-size-ratchets: {len(offenders)} finding(s) {cap_note}",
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
                f"check-skill-size-ratchets: {len(regressions)} regression(s) {cap_note}",
                file=sys.stderr,
            )
            return 1

    routers = sum(1 for k, _ in measured if k == "router")
    spokes = sum(1 for k, _ in measured if k == "spoke")
    stale_suffix = f", {len(stale)} stale warning(s)" if stale else ""
    print(
        f"check-skill-size-ratchets: {routers} router(s) and {spokes} spoke(s) checked; "
        f"0 regressions ({len(baseline)} baselined, {len(exemptions)} exempt{stale_suffix})."
    )
    return 0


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
    parser.add_argument(
        "--strict-stale",
        action="store_true",
        help="Fail --check (exit 1) on stale/improved baseline entries instead of warning.",
    )
    args = parser.parse_args()

    script_root = Path(__file__).resolve().parent.parent
    root = Path(os.environ.get("CHECK_DATA_ROOT") or script_root).resolve()
    try:
        guard_legacy_flat_baseline(
            root,
            LEGACY_BASELINE_FILE,
            DEFAULT_BASELINE_DIR,
            os.environ.get("SKILL_SIZE_BASELINE"),
        )
    except ShardedBaselineError as err:
        die(str(err))
    baseline_path = resolve_path(root, "SKILL_SIZE_BASELINE", DEFAULT_BASELINE_DIR)
    exemptions_path = resolve_path(
        root, "SPOKE_SIZE_EXEMPTIONS", "scripts/spoke-size-exemptions.txt"
    )

    measured = scan_repo(root)
    exemptions = load_exemptions(exemptions_path)

    if args.write_baseline:
        next_entries: dict[BaselineKey, int] = {
            (kind, rel): tokens
            for (kind, rel), tokens in measured.items()
            if tokens > cap_for(kind) and not (kind == "spoke" and rel in exemptions)
        }
        plugin_count = write_baseline(baseline_path, next_entries)
        print(
            _format_write_summary(
                "wrote baseline", len(next_entries), plugin_count, baseline_path
            )
        )
        return 0

    if args.tighten_baseline:
        baseline, _ = load_baseline(baseline_path)
        tightened: dict[BaselineKey, int] = {}
        changed_shards: set[str] = set()
        for (kind, rel), ceiling in baseline.items():
            shard = shard_name_for_path(rel)
            if kind == "spoke" and rel in exemptions:
                changed_shards.add(shard)
                continue
            tokens = measured.get((kind, rel))
            if tokens is None or tokens <= cap_for(kind):
                changed_shards.add(shard)
                continue
            next_ceiling = min(ceiling, tokens)
            if next_ceiling < ceiling:
                changed_shards.add(shard)
            tightened[(kind, rel)] = next_ceiling
        plugin_count = write_baseline(
            baseline_path, tightened, changed_shards=changed_shards
        )
        print(
            _format_write_summary(
                "tightened baseline to", len(tightened), plugin_count, baseline_path
            )
        )
        return 0

    return _run_check(
        measured, baseline_path, exemptions, root, strict_stale=args.strict_stale
    )


if __name__ == "__main__":
    raise SystemExit(main())
