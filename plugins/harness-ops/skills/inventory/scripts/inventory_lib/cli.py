"""CLI argument parsing and `--skills-index`."""

from __future__ import annotations

import argparse
import json
import platform
import sys
from pathlib import Path

import transcript_sources

from inventory_lib.constants import MIN_PYTHON, SKILL_STATES
from inventory_lib.report import build_report
from inventory_lib.skills_index import skills_index


def _build_arg_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Enumerate the Claude Code ecosystem on this machine (read-only)."
    )
    ap.add_argument(
        "--config-dir",
        help="config dir (default: the first local source's, else $CLAUDE_CONFIG_DIR or ~/.claude)",
    )
    ap.add_argument(
        "--sources-file",
        default="",
        help="the transcript_sources_file option: the first local source is the config dir",
    )
    ap.add_argument(
        "--diagnostics-dir", help="write a lookup gap here as a diagnostics record"
    )
    ap.add_argument(
        "--project-dir", help="project root whose .claude tree to scan (default: cwd)"
    )
    ap.add_argument("--builtins-only", action="store_true", help="skip the disk scan")
    ap.add_argument(
        "--disk-only", action="store_true", help="skip reading the docs pages"
    )
    ap.add_argument("--out", help="write JSON here instead of stdout")
    ap.add_argument("--docs-file", help="read the commands page from this file")
    ap.add_argument("--tools-docs-file", help="read the tools reference from this file")
    ap.add_argument("--agents-docs-file", help="read the subagents page from this file")
    ap.add_argument("--changelog-file", help="read the changelog from this file")
    ap.add_argument(
        "--skills-index",
        action="store_true",
        help="print only a JSON array with one record per skill (installed, "
        "disabled and not installed), read from disk; no docs page is read",
    )
    ap.add_argument(
        "--exclude",
        help="with --skills-index, drop records in these comma-separated states: "
        + ", ".join(SKILL_STATES),
    )
    return ap


def _run_skills_index(args: argparse.Namespace) -> int:
    excluded = {s.strip() for s in (args.exclude or "").split(",") if s.strip()}
    unknown = sorted(excluded - set(SKILL_STATES))
    if unknown:
        print(f"--exclude: unknown state {', '.join(unknown)}", file=sys.stderr)
        return 2
    try:
        root = (
            Path(args.config_dir)
            if args.config_dir
            else transcript_sources.first_local_config_dir(
                transcript_sources.lookup_report(args.sources_file, ()).sources
            )
        )
    except transcript_sources.SourcesError as exc:
        print(f"--sources-file: {exc}", file=sys.stderr)
        return 2
    project_root = Path(args.project_dir) if args.project_dir else Path.cwd()
    records = [
        r for r in skills_index(root, project_root) if r["state"] not in excluded
    ]
    return _emit(json.dumps(records, indent=1, sort_keys=True), args.out)


def _emit(text: str, out: str | None) -> int:
    if out:
        try:
            Path(out).write_text(text, encoding="utf-8")
        except OSError as exc:
            print(f"error: cannot write --out {out}: {exc}", file=sys.stderr)
            return 2
        print(f"wrote {out}", file=sys.stderr)
    else:
        print(text)
    return 0


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint for read-only Claude Code ecosystem inventory."""
    if sys.version_info < MIN_PYTHON:
        print(
            f"python {MIN_PYTHON[0]}.{MIN_PYTHON[1]}+ required, running "
            f"{platform.python_version()}",
            file=sys.stderr,
        )
        return 2

    args = _build_arg_parser().parse_args(argv)
    args.argv = sys.argv[1:] if argv is None else list(argv)

    if args.exclude is not None and not args.skills_index:
        print("--exclude requires --skills-index", file=sys.stderr)
        return 2
    if args.skills_index:
        return _run_skills_index(args)
    if args.builtins_only and args.disk_only:
        print("--builtins-only and --disk-only are mutually exclusive", file=sys.stderr)
        return 2

    try:
        report = build_report(args)
    except transcript_sources.SourcesError as exc:
        print(f"--sources-file: {exc}", file=sys.stderr)
        return 2
    return _emit(json.dumps(report, indent=1, sort_keys=True), args.out)
