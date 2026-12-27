#!/usr/bin/env python3
"""Fail when a production script under plugins/ constructs a raw ~/.claude path without CLAUDE_CONFIG_DIR."""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

SCRIPT_EXTS = frozenset({".sh", ".bash", ".py", ".mjs", ".js", ".ts", ".tsx", ".cjs"})
EXCLUDED_PARTS = frozenset(
    {
        "tests",
        "test",
        "evals",
        "eval",
        "fixtures",
        "fixture",
        "docs",
        "references",
        "reference",
        "examples",
        "probes",
        "vendor",
    }
)
EXCLUDED_NAMES = frozenset({"conftest.py", "test-helpers.sh"})

EXEMPT_FILES: dict[str, str] = {
    "plugins/context-usage/hooks/post-compact-mark.sh": "published fixed-path context-usage reader contract (~/.claude/context-usage/context/<sid>.compacted)",
    "plugins/disk-hygiene/lib/install_authority.py": "security boundary: trusted_config_dir derives from the OS account profile home, not env vars",
    "plugins/disk-hygiene/lib/policy_cascade.py": "retired-path warning for legacy ~/.claude/disk-hygiene.json",
    "plugins/guardrails/hooks/block-root-delete-target-judge.sh": "guardrail matcher protecting ~/.claude from root deletion",
    "plugins/harness-config/skills/setup/scripts/wsl-profile.sh": "emits Windows-side WSL deny rules for /mnt/<drive>/Users/<user>/.claude/**",
    "plugins/rate-limits/hooks/levels.ts": "published fixed-path rate-limits reader contract (~/.claude/rate-limits/)",
    "plugins/rate-limits/hooks/record-rate-limit-stop.sh": "published fixed-path rate-limits reader contract (~/.claude/rate-limits/)",
    "plugins/rate-limits/hooks/register.tsx": "published fixed-path rate-limits reader contract (~/.claude/rate-limits/)",
    "plugins/source-control/skills/pull-request/scripts/parse-branch-issue.sh": "retired-path warning for legacy ~/.claude/source-control.md",
}

RAW_HOME_DOT_CLAUDE_RE = re.compile(
    r"""(?:\$HOME|\$\{HOME(?::-[^}]*)?\}|\$HOME_DIR|\$USER_HOME_DIR|\$home_dir|\$\{home_dir\}"""
    r"""|Path\.home\(\)|os\.homedir\(\)|homedir\(\)|expanduser\([^)]*~)"""
    r"""[^;\n#]*\.claude(?![-_a-zA-Z0-9])"""
)
EXEMPT_MARKER_RE = re.compile(r"(?:#|//)\s*claude-config-dir-ok:\s*\S")
PROSE_CALL_RE = re.compile(
    r"^\s*(?:echo|printf|note|warn|err|emit|help|cat\s+<<|return\s+[A-Z_]+,\s*[\"']|print\()"
)


def is_production_plugin_script(rel: str) -> bool:
    if not rel.startswith("plugins/"):
        return False
    path = Path(rel)
    if path.suffix not in SCRIPT_EXTS:
        return False
    if set(path.parts) & EXCLUDED_PARTS:
        return False
    name = path.name
    return not (
        name in EXCLUDED_NAMES
        or ".test." in name
        or "_test." in name
        or name.startswith("test_")
    )


def _is_comment_or_doc_line(stripped: str, in_heredoc: bool) -> bool:
    if in_heredoc or not stripped:
        return True
    return stripped.startswith(("#", "//", "/*", "*", '"""', "'''", '"', "'"))


def scan_text(rel: str, text: str) -> list[tuple[int, str]]:
    if rel in EXEMPT_FILES:
        return []
    lines = text.splitlines()
    has_config_dir_ref = any(
        "CLAUDE_CONFIG_DIR" in line or "claude_config_dir" in line for line in lines
    )
    if has_config_dir_ref:
        return []
    findings: list[tuple[int, str]] = []
    heredoc_delim: str | None = None
    for idx, line in enumerate(lines, 1):
        stripped = line.strip()
        if heredoc_delim is not None:
            if stripped == heredoc_delim:
                heredoc_delim = None
            continue
        hd = re.search(r"<<-?\s*['\"]?([A-Za-z_][A-Za-z0-9_]*)['\"]?", line)
        if hd and not stripped.startswith("#"):
            heredoc_delim = hd.group(1)
            continue
        if _is_comment_or_doc_line(stripped, False):
            continue
        if PROSE_CALL_RE.match(line):
            continue
        if not RAW_HOME_DOT_CLAUDE_RE.search(line):
            continue
        prev = lines[idx - 2] if idx >= 2 else ""
        if EXEMPT_MARKER_RE.search(line) or EXEMPT_MARKER_RE.search(prev):
            continue
        findings.append((idx, stripped))
    return findings


def tracked_plugin_scripts(root: Path) -> list[str]:
    git_bin = shutil.which("git")
    if git_bin is None:
        raise RuntimeError("git executable not found on PATH")
    proc = subprocess.run(  # noqa: S603  # false-positive: resolved git binary with fixed args
        [git_bin, "-C", str(root), "ls-files", "plugins/"],
        capture_output=True,
        text=True,
        check=True,
    )
    return [rel for rel in proc.stdout.splitlines() if is_production_plugin_script(rel)]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--root",
        default=str(ROOT),
        help="repository root (default: parent of scripts/)",
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="repo-relative files to check (default: all tracked production scripts under plugins/)",
    )
    args = parser.parse_args(argv)
    root = Path(args.root)
    targets = (
        [
            p.lstrip("./")
            for p in args.paths
            if is_production_plugin_script(p.lstrip("./"))
        ]
        if args.paths
        else tracked_plugin_scripts(root)
    )
    violations: list[tuple[str, int, str]] = []
    for rel in sorted(targets):
        full = root / rel
        if not full.is_file():
            continue
        text = full.read_text(encoding="utf-8", errors="replace")
        for lineno, snippet in scan_text(rel, text):
            violations.append((rel, lineno, snippet))
    if violations:
        for rel, lineno, snippet in violations:
            print(
                f"RAW_CLAUDE_DIR: {rel}:{lineno}: {snippet}",
                file=sys.stderr,
            )
        print(
            "\nProduction scripts under plugins/ must resolve the Claude config directory "
            "via CLAUDE_CONFIG_DIR (falling back to $HOME/.claude, Path.home() / '.claude', "
            "or join(homedir(), '.claude')). For intentional retired-path notices or "
            "OS-home guardrails, document an exemption with '# claude-config-dir-ok: <reason>' "
            "or add the file to EXEMPT_FILES in scripts/check-claude-config-dir.py.",
            file=sys.stderr,
        )
        return 1
    print(f"check-claude-config-dir: {len(targets)} production plugin script(s) clean.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
