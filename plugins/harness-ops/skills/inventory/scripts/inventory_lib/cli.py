"""CLI argument parsing, `--skills-index`, and `--self-check` formatting."""

from __future__ import annotations

import argparse
import json
import platform
import sys
from pathlib import Path
from typing import Any

import transcript_sources

from inventory_lib.binary_report import build_report
from inventory_lib.constants import MIN_PYTHON, SKILL_STATES
from inventory_lib.runtime import resolve_hook
from inventory_lib.skills_index import skills_index

_SELF_CHECK_EXIT_CODES = {"ok": 0, "broken": 1, "degraded": 3}


def _build_arg_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Enumerate the Claude Code ecosystem on this machine (read-only)."
    )
    ap.add_argument(
        "--binary", help="path to the claude executable (default: auto-detect)"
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
    ap.add_argument("--binary-only", action="store_true", help="skip the disk scan")
    ap.add_argument("--disk-only", action="store_true", help="skip reading the binary")
    ap.add_argument("--out", help="write JSON here instead of stdout")
    ap.add_argument(
        "--docs",
        action="store_true",
        help="cross-check the built-in surface against the live commands page and "
        "changelog (network; a fetch failure degrades the docs_crosscheck block only)",
    )
    ap.add_argument(
        "--docs-file", help="read the commands page from this file (implies --docs)"
    )
    ap.add_argument(
        "--changelog-file", help="read the changelog from this file (implies --docs)"
    )
    ap.add_argument(
        "--tools-docs-file",
        help="read the tools reference from this file (implies --docs)",
    )
    ap.add_argument(
        "--self-check",
        action="store_true",
        help="print only the integrity verdict; exit 0 ok, 1 broken, 3 degraded "
        "(2 stays argparse's usage error). For CI and scheduled drift checks.",
    )
    ap.add_argument(
        "--reader",
        choices=("regex", "parser", "compare"),
        default="regex",
        help="bundle reader: regex (default), the text reader; parser, which "
        "installs the pinned JavaScript parser on first use (needs node and "
        "npm) and fails closed without it; compare, which runs both and "
        "reports every difference",
    )
    ap.add_argument(
        "--deps-dir",
        help="install base for the parser's npm packages (default: "
        "$CLAUDE_PLUGIN_DATA, a checkout's .work/, or the plugin data directory)",
    )
    ap.add_argument(
        "--skills-index",
        action="store_true",
        help="print only a JSON array with one record per skill (installed, "
        "disabled and not installed), read from disk; the binary is not read",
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
    index_fn = resolve_hook("skills_index", skills_index)
    records = [r for r in index_fn(root, project_root) if r["state"] not in excluded]
    return _emit(json.dumps(records, indent=1, sort_keys=True), args.out)


def _print_self_check(report: dict[str, Any]) -> int:
    integrity = report.get("integrity")
    if integrity is None:
        binsrc = report.get("sources", {}).get("binary", {})
        reason = (
            binsrc.get("error") or binsrc.get("reason") or "binary source unavailable"
        )
        print(f"BROKEN: {reason}")
        return 1
    print(
        f"{integrity['status'].upper()}: cli {integrity['cli_version']}, "
        f"validated against {integrity['validated_against']}"
    )
    for lane, entry in (integrity.get("lanes") or {}).items():
        print(f"  lane {lane}: {entry['status']}")
    reader = report.get("reader")
    if reader:
        print(
            f"  reader {reader['name']}: {reader['status']}, "
            f"{reader['modules'] - len(reader['unparsed'])} of "
            f"{reader['modules']} modules parse"
        )
    for problem in integrity["problems"]:
        print(f"  problem:  {problem}")
    for advisory in integrity["advisories"]:
        print(f"  advisory: {advisory}")
    return _SELF_CHECK_EXIT_CODES[integrity["status"]]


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
    if args.binary_only and args.disk_only:
        print("--binary-only and --disk-only are mutually exclusive", file=sys.stderr)
        return 2

    args.docs = bool(
        args.docs or args.docs_file or args.changelog_file or args.tools_docs_file
    )
    if args.self_check:
        args.disk_only = False
        args.binary_only = True
        args.docs = False

    report_fn = resolve_hook("build_report", build_report)
    try:
        report = report_fn(args)
    except transcript_sources.SourcesError as exc:
        print(f"--sources-file: {exc}", file=sys.stderr)
        return 2

    if args.self_check:
        return _print_self_check(report)
    return _emit(json.dumps(report, indent=1, sort_keys=True), args.out)
