"""CLI argument parsing and validation for audit-sessions sweep reports."""

from __future__ import annotations

import argparse
import re
from collections.abc import Callable
from dataclasses import dataclass
from datetime import date

STATE_KEY_RE = re.compile(r"[a-z0-9][a-z0-9._-]*(/[a-z0-9][a-z0-9._-]*)+")
REPO_RE = re.compile(r"[A-Za-z0-9._-]+/[A-Za-z0-9._-]+")


@dataclass(frozen=True)
class ParserDefaults:
    """Default values and validators injected from census into the sweep CLI parser."""

    canaries: str
    positive: Callable[[str], int]
    min_count: int
    versions: int
    session_floor: int


def parse_pattern(value: str) -> re.Pattern[str]:
    """Compile a CLI regular expression argument or raise an argparse type error."""
    try:
        return re.compile(value)
    except re.error as exc:
        raise argparse.ArgumentTypeError(f"not a regular expression: {exc}") from exc


def build_parser(defaults: ParserDefaults) -> argparse.ArgumentParser:
    """Build the argument parser for ``sweep.py``."""
    parser = argparse.ArgumentParser(
        description="Report session metrics and findings from the audit-sessions store."
    )
    parser.add_argument("--data-dir", required=True)
    parser.add_argument(
        "--since",
        type=date.fromisoformat,
        help="sessions starting on or after this UTC date",
    )
    parser.add_argument(
        "--until",
        type=date.fromisoformat,
        help="sessions starting on or before this UTC date",
    )
    parser.add_argument("--scope", choices=("machine", "project"), default="machine")
    parser.add_argument(
        "--state-key", help="lib/state-key.sh output; required with --scope project"
    )
    parser.add_argument(
        "--catalog",
        nargs="+",
        action="extend",
        help="installed skills; others render (not installed)",
    )
    parser.add_argument("--canaries", default=defaults.canaries)
    parser.add_argument(
        "--min-count", type=defaults.positive, default=defaults.min_count
    )
    parser.add_argument("--versions", type=defaults.positive, default=defaults.versions)
    parser.add_argument(
        "--session-floor", type=defaults.positive, default=defaults.session_floor
    )
    parser.add_argument("--format", choices=("json", "md"), default="json")
    parser.add_argument("--write-report", action="store_true")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--excerpts",
        action="store_true",
        help="print stored typed-turn excerpts as JSON lines",
    )
    mode.add_argument(
        "--correction-candidates",
        action="store_true",
        help="print the excerpts with a turn_id for the judge",
    )
    mode.add_argument(
        "--judged",
        help="the judge's verdict file, merged as a separate unranked section",
    )
    mode.add_argument(
        "--tickets",
        type=parse_pattern,
        help="print a per-key rollup, keys matched by this regular expression",
    )
    mode.add_argument(
        "--pr",
        type=defaults.positive,
        help="list the sessions that worked on this PR number",
    )
    parser.add_argument("--repo", help="with --pr, the PR's OWNER/REPO")
    parser.add_argument(
        "--branch",
        help="with --tickets, only the key this pattern matches in the branch name; with --pr, the PR's head branch",
    )
    parser.add_argument(
        "--session", nargs="+", action="extend", help="only these session ids"
    )
    parser.add_argument(
        "--sources-file",
        default="",
        help="the transcript_sources_file option, whose identifiers markdown redacts",
    )
    parser.add_argument(
        "--redact-identifiers",
        default="",
        help="the redact_identifiers option: more names and paths markdown redacts",
    )
    return parser


def validate_args(args: argparse.Namespace) -> str | None:
    """Validate mutually incompatible sweep CLI flags and return an error message if invalid."""
    if args.judged is not None and args.write_report:
        return "--judged findings quote excerpts, so --judged refuses --write-report"
    if args.session and args.write_report:
        return "--session reports are not kept, so --session refuses --write-report"
    if args.tickets is not None and (args.session or args.write_report):
        return "--tickets refuses --session and --write-report"
    if args.branch is not None and args.tickets is None and args.pr is None:
        return "--branch needs --tickets or --pr"
    if args.pr is not None and (args.session or args.write_report):
        return "--pr refuses --session and --write-report"
    if (args.pr is None) != (args.repo is None) or (
        args.repo is not None and not REPO_RE.fullmatch(args.repo)
    ):
        return "--pr and --repo OWNER/REPO go together"
    if args.scope == "project" and not (
        args.state_key and STATE_KEY_RE.fullmatch(args.state_key)
    ):
        return "--scope project needs --state-key <identity>/<worktree>"
    return None
