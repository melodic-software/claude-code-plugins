from __future__ import annotations

import argparse
import os

from handoff_chain import WRITABLE_SHAPES
from io_streams import utf8_streams
from save_point_amend import cmd_amend
from save_point_doc import RefusedError
from save_point_emit import cmd_chain, cmd_emit, cmd_read
from save_point_fill import cmd_fill
from save_point_launch import cmd_launch
from save_point_new import cmd_memory_root, cmd_new
from save_point_schema import HANDOFF_SHAPE
from save_point_validate import cmd_validate


def _add_new_parser(sub: argparse._SubParsersAction[argparse.ArgumentParser]) -> None:
    p_new = sub.add_parser(
        "new",
        help="write a skeleton (shape 3 by default) with every deterministic field filled",
    )
    p_new.add_argument("--topic", required=True, help="kebab slug for the filename")
    group = p_new.add_mutually_exclusive_group(required=True)
    group.add_argument(
        "--previous",
        help="predecessor handoff file (same task only; never auto-picked)",
    )
    group.add_argument(
        "--no-previous", action="store_true", help="first hop of a new task"
    )
    p_new.add_argument(
        "--memory-dir",
        help="memory root (default .work inside a git work tree; outside one, the plugin data dir's artifacts/); handoffs go to <root>/handoffs/",
    )
    p_new.add_argument(
        "--session-id", help="session UUID (default: $CLAUDE_CODE_SESSION_ID)"
    )
    p_new.add_argument(
        "--projects-root",
        help="transcript root (default $CLAUDE_CONFIG_DIR/projects, else ~/.claude/projects)",
    )
    p_new.add_argument(
        "--repo-root", help="repository root (default: git top level of the memory dir)"
    )
    p_new.add_argument(
        "--purpose",
        help="the invocation's purpose text: written as the Resumption brief's first line, and the skills slot is selected for it",
    )
    p_new.add_argument(
        "--settings-file",
        help='the session\'s plugin profile settings file (the `file` of `/plugin-profiles:profile launch --json`); the resume line then carries --settings "<file>"',
    )
    p_new.add_argument(
        "--start-command",
        nargs="?",
        const="claude",
        help="emit a new-session launch using the plugin-profiles command, or plain claude when given without a value",
    )
    p_new.add_argument(
        "--launch-dir",
        help="destination checkout for a new session (default: the producing checkout)",
    )
    p_new.add_argument("--now", help="ISO-8601 UTC timestamp override (tests)")
    p_new.add_argument(
        "--auth-status",
        default=os.environ.get("SESSION_FLOW_AUTH_STATUS") or None,
        help="file holding `claude auth status --json` output, read instead of running claude (tests; default $SESSION_FLOW_AUTH_STATUS)",
    )
    p_new.add_argument(
        "--shape",
        type=int,
        choices=WRITABLE_SHAPES,
        default=None,
        help=f"shape to write (default {HANDOFF_SHAPE}, or the predecessor's shape when newer; shape 2 builds no handoff file or archive)",
    )
    p_new.add_argument(
        "--standing-rules",
        action="store_true",
        help="role chain: `fill` keeps Current rules, Standing preferences and Decisions in force in the chain's standing-rules/<chain>.md and the retire pointers in archive/<chain>/retired-index.md, the handoff file holds a pointer to each, and the resume prompt loads the standing-rules file first; a successor of such a hop keeps it without the flag (shape 4 only)",
    )
    p_new.set_defaults(func=cmd_new)


def _add_edit_parsers(
    sub: argparse._SubParsersAction[argparse.ArgumentParser],
) -> None:
    p_fill = sub.add_parser(
        "fill",
        help="replace every <!-- FILL: … --> slot from one JSON object, in one write",
    )
    p_fill.add_argument("file")
    p_fill.add_argument(
        "--slots",
        required=True,
        help="path to a JSON file holding an object keyed by slot name, plus an optional retire [{ref, reason}]; an optional slot left out has its line deleted",
    )
    p_fill.set_defaults(func=cmd_fill)

    p_amend = sub.add_parser(
        "amend",
        help="fold a late event into a filled shape-3 handoff file and its archive file",
    )
    p_amend.add_argument("file")
    p_amend.add_argument(
        "--json",
        required=True,
        help="path to a JSON file holding an object with any of: sections {title: body}, append {title: [lines]}, goal-new / trail-new / rules-new / preferences-new (one string of lines added below that section), retire [{ref, reason}], next [lines], floors {key: n}",
    )
    p_amend.add_argument("--now", help="ISO-8601 UTC timestamp override (tests)")
    p_amend.add_argument(
        "--format",
        choices=("rails", "markdown", "mobile"),
        default="rails",
        help="the format of the prompt printed after the verdict, as emit takes it",
    )
    p_amend.set_defaults(func=cmd_amend)


def _add_inspect_parsers(
    sub: argparse._SubParsersAction[argparse.ArgumentParser],
) -> None:
    p_val = sub.add_parser(
        "validate", help="check a handoff file; PASS/WARN/FAIL lines on stdout"
    )
    p_val.add_argument("file")
    p_val.add_argument(
        "--projects-root",
        help="transcript root; an 'unresolved (…)' transcript is re-globbed here and the located path named in the finding",
    )
    p_val.add_argument(
        "--strict-transcript",
        action="store_true",
        help="an 'unresolved (…)' transcript fails instead of warning",
    )
    p_val.set_defaults(func=cmd_validate)

    p_emit = sub.add_parser(
        "emit", help="print the stored copy regions and any new-session launch command"
    )
    p_emit.add_argument("file")
    p_emit.add_argument(
        "--shell",
        choices=("posix", "powershell"),
        help="override the platform's launch shell",
    )
    p_emit.add_argument(
        "--format",
        choices=("rails", "markdown", "mobile"),
        default="rails",
        help="markdown: fenced blocks for a surface that renders markdown (Desktop, web); mobile: markdown with region lines wrapped for a phone and no terminal-only note; the file is untouched",
    )
    p_emit.add_argument(
        "--relay",
        action="store_true",
        help="opt-in sibling auto-launch: write <handoff>.prompt.txt and prepend a one-line pointer launch command",
    )
    p_emit.add_argument(
        "--checkout",
        help="absolute destination checkout for --relay (defaults to the handoff's git toplevel)",
    )
    p_emit.add_argument(
        "--start-command",
        default=None,
        help="override the start command under --relay (defaults to saved launch command, else claude)",
    )
    p_emit.set_defaults(func=cmd_emit)

    p_launch = sub.add_parser(
        "launch", help="print a new-session command for a prepared prompt-only file"
    )
    p_launch.add_argument("file")
    p_launch.add_argument(
        "--checkout", required=True, help="absolute destination checkout"
    )
    p_launch.add_argument(
        "--start-command",
        default="claude",
        help="the command returned by plugin-profiles",
    )
    p_launch.add_argument("--shell", choices=("posix", "powershell"))
    p_launch.add_argument(
        "--relay",
        action="store_true",
        help="pass a short pointer prompt telling the new session to read the prompt file instead of inlining it in argv",
    )
    p_launch.set_defaults(func=cmd_launch)

    p_read = sub.add_parser(
        "read",
        help="print one section's body; a section moved to its archive file is read from there",
    )
    p_read.add_argument("file")
    p_read.add_argument("--section", required=True, help="the heading, without '## '")
    p_read.set_defaults(func=cmd_read)

    p_chain = sub.add_parser(
        "chain",
        help="the file's chain: each handoff file reached, and each hop's sections from handoff or archive files",
    )
    p_chain.add_argument("file")
    p_chain.add_argument("--json", action="store_true", help="print JSON")
    p_chain.set_defaults(func=cmd_chain)

    p_root = sub.add_parser(
        "memory-root", help="print the memory root `new` uses without --memory-dir"
    )
    p_root.set_defaults(func=cmd_memory_root)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="save_point.py",
        description="Handoff save-point engine: new / fill / amend / validate / emit.",
    )
    sub = parser.add_subparsers(dest="command", required=True)
    _add_new_parser(sub)
    _add_edit_parsers(sub)
    _add_inspect_parsers(sub)
    return parser


def main(argv: list[str] | None = None) -> int:
    utf8_streams()
    args = build_parser().parse_args(argv)
    try:
        return int(args.func(args))
    except RefusedError as refused:
        return refused.report()
