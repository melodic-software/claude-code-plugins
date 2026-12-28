#!/usr/bin/env python3
"""Step-away state, return report, report check and hook entry for session-flow.

One absence is keyed by the Claude Code session id and lives in `<plugin data>/away/<session>/`:
`state.json` (replaced whole through a temp file), `refused.jsonl` (append-only, one refused
action per line with its `R<n>` id) and a `lock` file that serializes every read-modify-write.
`deliver` removes that directory, and `away/` once it is empty, keeping the report: one kept in
the directory moves to `<plugin data>/away-reports/` first.

CLI, every command keyed by `--session <id>`:

    start --kind bed|break|trip|until [--until ISO] [--scope TEXT] [--task-file PATH]
    status | refresh | check | end | deliver
    stale [--clear [--yes]]   (no --session: every entry under away/)
    hook PermissionRequest|Elicitation|Stop|UserPromptSubmit   (hook input on stdin)

Settings come from `--setting key=value`, else `CLAUDE_PLUGIN_OPTION_<KEY>`, else the defaults
below. The plugin root is the directory above this script. The data root is `--data-root` when
given (skills pass the hooks' `CLAUDE_PLUGIN_DATA`, which the Bash tool's environment lacks), else
`plugin_paths.data_root`. An active absence whose report-by time passed more than EXPIRES_AFTER
ago is expired: its hooks stay silent as if it had no state, and only `stale --clear --yes`
removes it, so no hook deletes state on its own. `hook` always exits 0 and prints nothing unless
the session is away; every hook decision refuses, declines, records or holds the run, and none
grants a permission.
Exit codes elsewhere: 0 done, 1 refused move or failed check, 2 usage or no data root.
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from collections.abc import Callable, Mapping
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, NamedTuple

sys.path.insert(0, str((SCRIPT := Path(__file__).resolve()).parent))
import away_report
import away_stale
import plugin_paths
from away_files import scan_files as scan_files
from away_launch import launch_warnings
from away_redact import WITHHELD as WITHHELD
from away_redact import clean as clean
from away_redact import describe_tail as describe_tail
from away_redact import describe_tool as describe_tool
from away_redact import join_continued as join_continued
from away_redact import one_line as one_line
from away_redact import redact as redact
from away_schedule import AwayError as AwayError
from away_schedule import local_report_by as local_report_by
from away_schedule import next_report_by as next_report_by
from away_schedule import parse_instant as parse_instant
from away_state import COMMAND_READ_LIMIT as COMMAND_READ_LIMIT
from away_state import DEFAULT_PLUGIN_ROOT as DEFAULT_PLUGIN_ROOT
from away_state import DETAIL_LIMIT as DETAIL_LIMIT
from away_state import EXPIRES_AFTER as EXPIRES_AFTER
from away_state import FIELD_LIMIT as FIELD_LIMIT
from away_state import GIT_TIMEOUT_SECONDS as GIT_TIMEOUT_SECONDS
from away_state import LIST_LIMIT as LIST_LIMIT
from away_state import LISTING_RESERVE_SECONDS as LISTING_RESERVE_SECONDS
from away_state import LOCK_WAIT_SECONDS as LOCK_WAIT_SECONDS
from away_state import MOVES as MOVES
from away_state import REPORTS_DIR as REPORTS_DIR
from away_state import RULES as RULES
from away_state import SCAN_BUDGET_SECONDS as SCAN_BUDGET_SECONDS
from away_state import SESSION_RE as SESSION_RE
from away_state import TRANSCRIPT_BUDGET_SECONDS as TRANSCRIPT_BUDGET_SECONDS
from away_state import Paths as Paths
from away_state import Status as Status
from away_state import append_refusals as append_refusals
from away_state import clear_held as _clear_held
from away_state import config_dir as config_dir
from away_state import expired as expired
from away_state import git_toplevel as git_toplevel
from away_state import locked as locked
from away_state import move as move
from away_state import now_iso as now_iso
from away_state import read_refused as read_refused
from away_state import read_state as read_state
from away_state import realpath as _realpath
from away_state import remove_dirs as _remove_dirs
from away_state import report_name as report_name
from away_state import run_git as _git
from away_state import session_paths as session_paths
from away_state import status_of as status_of
from away_state import update_state as update_state
from away_state import valid_session as valid_session
from away_state import write_atomic as write_atomic
from away_state import write_state as write_state

KINDS = ("bed", "break", "trip", "until")

SETTING_DEFAULTS = {
    "away_night_start": "21:00",
    "away_report_by_workday": "09:00",
    "away_report_by_day_off": "10:00",
    "away_days_off": "Sat,Sun",
    "away_watched_folders": "",
    "away_orchestrate": "false",
}
POSTURE_KEY = "away_orchestrate"
POSTURE_NOTE = (
    "Orchestrator posture is on: invoke /session-flow:orchestrate if its imperatives are not in context, "
    "and follow the Orchestrator posture section of the away rules."
)


def resolve_settings(env: Mapping[str, str], pairs: list[str]) -> dict[str, str]:
    settings = dict(SETTING_DEFAULTS)
    for key in SETTING_DEFAULTS:
        value = env.get(f"CLAUDE_PLUGIN_OPTION_{key.upper()}", "")
        if _given(value):
            settings[key] = value
    for pair in pairs:
        key, sep, value = pair.partition("=")
        if not sep or key not in SETTING_DEFAULTS:
            raise AwayError(
                f"--setting takes key=value with a key from: {', '.join(SETTING_DEFAULTS)}"
            )
        if _given(value):
            settings[key] = value
    return settings


def posture_choice(pairs: list[str]) -> str | None:
    """The posture a `start` names with --setting away_orchestrate, or None when it names none, so
    a start that leaves the setting out keeps the posture already stored."""
    choice = None
    for pair in pairs:
        key, _, value = pair.partition("=")
        if key == POSTURE_KEY and _given(value):
            choice = posture_of(value)
    return choice


def posture_of(value: str) -> str:
    flag = value.strip().lower()
    if flag not in ("true", "false"):
        raise AwayError(f"{POSTURE_KEY} takes true or false, not {value!r}")
    return "orchestrator" if flag == "true" else "off"


def _given(value: str) -> bool:
    return bool(value.strip()) and not value.startswith("${")


data_root = plugin_paths.data_root


def choose_report_path(launch_root: Path | None, state_dir: Path, session: str) -> Path:
    if launch_root is not None:
        relative = f".work/away/{report_name(session)}"
        ignored = _git(launch_root, "check-ignore", "-q", "--", relative)
        if ignored is not None and ignored.returncode == 0:
            return launch_root / relative
    return state_dir / "report.md"


def watched_folders(settings: Mapping[str, str]) -> list[str]:
    folders = [
        part.strip()
        for part in settings["away_watched_folders"].split(",")
        if part.strip()
    ]
    return [str(Path(folder).expanduser()) for folder in folders] or [str(Path.home())]


def _start_offsets(session: str) -> dict[str, int]:
    transcript = away_report.find_transcript(os.environ, session)
    return {} if transcript is None else away_report.start_offsets(transcript)


def cmd_start(args: argparse.Namespace, paths: Paths) -> int:
    settings = resolve_settings(os.environ, args.setting)
    posture = posture_choice(args.setting)
    resolved_posture = posture_of(settings[POSTURE_KEY])
    if args.kind == "until" and not args.until:
        raise AwayError("--kind until needs --until <ISO time>")
    if args.until:
        report_by = parse_instant(args.until)
    elif args.kind == "trip":
        report_by = None
    else:
        report_by = local_report_by(settings)
    cwd = Path.cwd()
    task_file = str((cwd / args.task_file).resolve()) if args.task_file else None
    paths.dir.mkdir(mode=0o700, parents=True, exist_ok=True)

    with locked(paths.lock):
        state = read_state(paths) or {}
        reconciling = status_of(state) is Status.ACTIVE
        move(state, Status.ACTIVE)
        if not reconciling:
            offsets = _start_offsets(args.session)
            launch_root = git_toplevel(cwd)
            state.clear()
            state.update(
                session_id=args.session,
                status=Status.ACTIVE.value,
                started=datetime.now().astimezone().isoformat(),
                report_path=str(
                    choose_report_path(launch_root, paths.dir, args.session)
                ),
                launch_root=str(launch_root) if launch_root else None,
                transcript_path=None,
                scan_offsets=offsets,
                last_block_digest=None,
                mode_warned=False,
                scope=None,
                task_file=None,
                posture=resolved_posture,
            )
        state.update(
            kind=args.kind, report_by=report_by.isoformat() if report_by else None
        )
        state["watched"] = watched_folders(settings)
        if args.scope:
            state["scope"] = args.scope
        if task_file:
            state["task_file"] = task_file
        if posture:
            state["posture"] = posture
        report = Path(state["report_path"])
        report.parent.mkdir(parents=True, exist_ok=True)
        state.setdefault("report_dir", _realpath(report.parent))

        if reconciling and report.exists():
            text = report.read_text(encoding="utf-8")
            updated = away_report.rewrite_header(text, state)
            if updated != text:
                write_atomic(report, updated)
        else:
            write_atomic(report, away_report.skeleton(state))
        write_state(paths, state)
    print(f"status={state['status']}")
    print(f"report={state['report_path']}")
    print(f"report_by={state['report_by'] or 'none'}")
    print(f"posture={state.get('posture') or 'off'}")
    project = Path(state["launch_root"]) if state.get("launch_root") else cwd
    for warning in launch_warnings(config_dir(os.environ), project):
        print(f"warning={warning}")
    return 0


def require_state(paths: Paths) -> dict:
    state = read_state(paths)
    if state is None:
        raise AwayError("no away state for this session; run start first")
    return state


def cmd_status(args: argparse.Namespace, paths: Paths) -> int:
    state = read_state(paths) or {"session_id": args.session, "status": "none"}
    if state["status"] != "none":
        state["refused_count"] = len(read_refused(paths))
    print(json.dumps(state, indent=2))
    return 0


def cmd_check(_args: argparse.Namespace, paths: Paths) -> int:
    result = away_report.check_report(require_state(paths), paths)
    for name, ok in result.criteria.items():
        print(f"criterion={name} status={'pass' if ok else 'fail'}")
    print(f"open={len(result.open_items)}")
    return 0 if result.passed else 1


def cmd_refresh(args: argparse.Namespace, paths: Paths) -> int:
    away_report.refresh(require_state(paths), paths, files=args.files)
    return 0


def cmd_end(_args: argparse.Namespace, paths: Paths) -> int:
    state = require_state(paths)
    move(state, Status.ENDED)
    if status_of(state) is Status.ENDED:
        return 0

    def change(current: dict) -> None:
        move(current, Status.ENDED)
        current["status"] = Status.ENDED.value
        current["ended"] = datetime.now().astimezone().isoformat()

    update_state(paths, change)
    away_report.refresh(state, paths, files=True)
    report, beside = Path(state["report_path"]), paths.dir / "report.md"
    if report.exists() and _realpath(report) != _realpath(beside):
        write_atomic(beside, report.read_text(encoding="utf-8"))
    print(f"status=ended\nreport={report}")
    return 0


def sweep_delivered(root: Path, plugin_root: Path) -> None:
    try:
        entries = sorted((root / "away").iterdir())
    except OSError:
        return
    for entry in entries:
        if not valid_session(entry.name) or not (entry / "state.json").is_file():
            continue
        paths = session_paths(root, entry.name, plugin_root)
        try:
            with locked(paths.lock, wait=0):
                state = read_state(paths)
                if status_of(state) is not Status.DELIVERED:
                    continue
                _clear_held(paths, state)
            _remove_dirs(paths)
        except (OSError, ValueError) as exc:
            _log(f"left {entry.name} in place", exc)


def cmd_deliver(_args: argparse.Namespace, paths: Paths) -> int:
    if not paths.state.exists():
        print("status=none")
        return 0
    with locked(paths.lock):
        state = read_state(paths)
        if state is None:
            print("status=none")
            return 0
        move(state, Status.DELIVERED)
        report = _clear_held(paths, state)
    _remove_dirs(paths)
    sweep_delivered(paths.root, paths.plugin_root)
    print(f"status=delivered\nreport={report}")
    return 0


COMMANDS: dict[str, Callable[[argparse.Namespace, Paths], int]] = {
    "start": cmd_start,
    "status": cmd_status,
    "refresh": cmd_refresh,
    "check": cmd_check,
    "end": cmd_end,
    "deliver": cmd_deliver,
}


class Hook(NamedTuple):
    payload: dict[str, Any]
    paths: Paths
    state: dict[str, Any]

    @property
    def status(self) -> Status:
        return Status(self.state["status"])

    @property
    def command(self) -> str:
        return f'{plugin_paths.python_name(sys.executable)} "{SCRIPT}"'

    @property
    def session(self) -> str:
        return self.payload["session_id"]

    @property
    def target(self) -> str:
        """The arguments that reach this absence from the Bash tool, whose environment has no data root."""
        return f'--session {self.session} --data-root "{self.paths.root}"'


def _record_refusal(
    hook: Hook, event: str, tool_name: object, detail: str
) -> str | None:
    entry = {"event": event, "tool_name": clean(tool_name), "detail": detail}
    if isinstance(hook.payload.get("agent_id"), str):
        entry["agent_id"] = clean(hook.payload["agent_id"])
    try:
        [rid] = append_refusals(hook.paths, [entry])
    except OSError as exc:
        _log(f"{event} refusal not recorded", exc)
        return None
    return rid


def on_permission_request(hook: Hook) -> dict | None:
    if hook.status is not Status.ACTIVE:
        return None
    tool = hook.payload.get("tool_name")
    rid = _record_refusal(
        hook,
        "PermissionRequest",
        tool,
        describe_tool(tool, hook.payload.get("tool_input")),
    )
    label = f"{rid}: refused" if rid else "Refused (not recorded)"
    message = (
        f"{label} because the person is away and nothing that prompts may run until they are back. "
        "Do not retry this action another way; it waits in the away report. Continue with other work."
    )
    return {
        "hookSpecificOutput": {
            "hookEventName": "PermissionRequest",
            "decision": {"behavior": "deny", "message": message},
        }
    }


def on_elicitation(hook: Hook) -> dict | None:
    if hook.status is not Status.ACTIVE:
        return None
    server = clean(hook.payload.get("mcp_server_name"))
    detail = redact(
        f"{server}: {hook.payload.get('message', '')} (mode {clean(hook.payload.get('mode', 'form'))})"
    )
    _record_refusal(hook, "Elicitation", f"MCP server {server}", detail)
    return {"hookSpecificOutput": {"hookEventName": "Elicitation", "action": "decline"}}


def _block(reason: str) -> dict:
    return {"decision": "block", "reason": reason}


def _format_duration(seconds: float) -> str:
    total_minutes = int(max(0.0, seconds) // 60)
    hours, minutes = divmod(total_minutes, 60)
    if hours:
        return f"{hours}h{minutes:02d}m"
    if minutes:
        return f"{minutes}m"
    return "<1m"


def time_context(
    started_raw: object, due_raw: object, now: datetime | None = None
) -> str:
    current = (now or datetime.now().astimezone()).astimezone()
    bits: list[str] = []
    if isinstance(started_raw, str) and started_raw.strip():
        try:
            started_dt = parse_instant(started_raw)
            elapsed = max(0.0, (current - started_dt).total_seconds())
            bits.append(f"Elapsed: {_format_duration(elapsed)}")
        except ValueError:
            pass
    if isinstance(due_raw, str) and due_raw.strip():
        try:
            due_dt = parse_instant(due_raw)
            remaining = (due_dt - current).total_seconds()
            if remaining >= 0:
                bits.append(
                    f"remaining until report_by ({due_raw}): {_format_duration(remaining)}"
                )
            else:
                bits.append(
                    f"past report_by ({due_raw}) by {_format_duration(-remaining)}"
                )
        except ValueError:
            pass
    return "; ".join(bits) + "." if bits else ""


def _stop_block_reason(state: dict[str, Any], paths: Paths, result: Any) -> str:
    parts = ["Away mode: the work is not finished."]
    timing = time_context(state.get("started"), state.get("report_by"))
    if timing:
        parts.append(timing)
    if result.open_items:
        shown = "; ".join(result.open_items[:LIST_LIMIT])
        more = (
            f" (and {len(result.open_items) - LIST_LIMIT} more)"
            if len(result.open_items) > LIST_LIMIT
            else ""
        )
        parts.append(f"Open items in {state.get('task_file')}: {shown}{more}.")
        parts.append(
            "Work the next one, or mark it parked in the task file once it waits on the person."
        )
    failed = [name for name, ok in result.criteria.items() if not ok]
    if failed:
        parts.append(f"Report checks failing: {', '.join(failed)}.")
    if "needs_you" in failed:
        parts.append(
            "Under Needs you write `None.`, or one top-level `-` bullet per item with `Options:` and "
            "`Recommendation:`."
        )
    if "blocks_fresh" in failed:
        parts.append(
            "Keep each `<!-- away:... -->` marker exactly once; this hook rewrites what lies between them."
        )
    parts.append(f"Re-read {paths.rules} if the away rules are not in context.")
    if state.get("posture") == "orchestrator":
        parts.append(POSTURE_NOTE)
    return " ".join(parts)


def on_stop(hook: Hook) -> dict | None:
    if hook.status is not Status.ACTIVE:
        return None
    payload, paths = hook.payload, hook.paths
    mode = payload.get("permission_mode")
    transcript = payload.get("transcript_path")

    def first_look(state: dict) -> tuple[bool, dict]:
        if isinstance(transcript, str) and transcript and not payload.get("agent_id"):
            state["transcript_path"] = transcript
        warn = isinstance(mode, str) and mode != "auto" and not state.get("mode_warned")
        if warn:
            state["mode_warned"] = True
        return warn, dict(state)

    warn, state = update_state(paths, first_look)
    if warn and mode == "bypassPermissions":
        return _block(
            "Away mode: this session's permission mode is bypassPermissions, where almost nothing prompts, "
            "so the away hooks refuse almost nothing and actions run unreviewed. Tell the person now, before "
            "they leave, and offer to continue in auto mode. Then carry on."
        )
    if warn:
        return _block(
            f"Away mode: this session's permission mode is {mode}, not auto, so every action that would "
            "prompt is refused instead of judged by auto mode. Tell the person now, before they leave, and "
            "offer to continue in auto mode. Then carry on."
        )
    try:
        away_report.refresh(state, paths, files=False)
    except Exception as exc:
        _log("stop refresh failed", exc)
    if payload.get("background_tasks"):
        return None
    now_digest = away_report.digest(state["report_path"], state.get("task_file"))
    if payload.get("stop_hook_active") is True and now_digest == state.get(
        "last_block_digest"
    ):
        return None
    result = away_report.check_report(state, paths)
    if result.passed:
        return None
    update_state(paths, lambda state: state.update(last_block_digest=now_digest))
    return _block(_stop_block_reason(state, paths, result))


def on_user_prompt_submit(hook: Hook) -> dict | None:
    state, status = hook.state, hook.status
    if status is Status.DELIVERED:
        return None
    if status is Status.ACTIVE:
        transcript = hook.payload.get("transcript_path")
        if (
            isinstance(transcript, str)
            and transcript
            and transcript != state.get("transcript_path")
        ):
            update_state(
                hook.paths, lambda current: current.update(transcript_path=transcript)
            )
        due = state.get("report_by") or "when the person is back"
        timing = time_context(state.get("started"), state.get("report_by"))
        timing_part = f" {timing}" if timing else ""
        text = (
            f"Away mode is on for this session: report due {due}, report at {state['report_path']}.{timing_part} "
            f"Re-read {hook.paths.rules} if the away rules are not in context. "
            f"Run `{hook.command} end {hook.target}` only when this message reads as the person "
            "being back: subagent reports, /loop and cron prompts and other sessions' messages also arrive here."
        )
        if state.get("posture") == "orchestrator":
            text += f" {POSTURE_NOTE}"
    else:
        text = (
            f"The person is back. Show them the away report at {state['report_path']} once, leading with "
            f"Needs you, then run `{hook.command} deliver {hook.target}` so later turns do not "
            "show it again."
        )
    return {
        "hookSpecificOutput": {
            "hookEventName": "UserPromptSubmit",
            "additionalContext": text,
        }
    }


HANDLERS: dict[str, Callable[[Hook], dict | None]] = {
    "PermissionRequest": on_permission_request,
    "Elicitation": on_elicitation,
    "Stop": on_stop,
    "UserPromptSubmit": on_user_prompt_submit,
}


def _log(what: str, exc: BaseException) -> None:
    sys.stderr.write(f"away.py: {what}: {type(exc).__name__}: {exc}\n")


def hook_state(env: Mapping[str, str], session: str) -> tuple[Paths, dict] | None:
    """This session's away state for a hook. A hook launched without CLAUDE_PLUGIN_DATA would stay
    silent, and a --plugin-dir load has no derivable root, so without the variable every
    session-flow data directory under the config dir is tried; a state found there can only make
    a hook refuse."""
    roots = [data_root(env, DEFAULT_PLUGIN_ROOT)]
    if not env.get("CLAUDE_PLUGIN_DATA"):
        name = plugin_paths.PLUGIN_NAME
        found = (config_dir(env) / "plugins" / "data").glob(f"{name}*")
        roots += sorted(
            p
            for p in found
            if p.is_dir() and (p.name == name or p.name.startswith(f"{name}-"))
        )
    for root in roots:
        if root is None:
            continue
        paths = session_paths(root, session, DEFAULT_PLUGIN_ROOT)
        try:
            state = read_state(paths)
        except (OSError, ValueError):
            continue
        if state is not None:
            return paths, state
    return None


def run_hook(argv: list[str]) -> int:
    """Answer one hook event. Exits 0 on every path; stdout carries only the decision JSON."""
    try:
        parser = argparse.ArgumentParser(prog="away.py hook", add_help=False)
        parser.add_argument("event")
        args, _ = parser.parse_known_args(argv)
        handler = HANDLERS.get(args.event)
        if handler is None:
            return 0
        payload = json.loads(sys.stdin.read() or "null")
        if not isinstance(payload, dict) or not valid_session(
            payload.get("session_id")
        ):
            return 0
        found = hook_state(os.environ, payload["session_id"])
        if found is None:
            return 0
        paths, state = found
        if expired(state, datetime.now(timezone.utc)):
            return 0
        output = handler(Hook(payload, paths, state))
        if output is not None:
            sys.stdout.write(json.dumps(output) + "\n")
    except (Exception, SystemExit) as exc:
        _log("hook failed open", exc)
    return 0


def _session_arg(value: str) -> str:
    if not valid_session(value):
        raise argparse.ArgumentTypeError(
            "a session id is 1-128 letters, digits, '_' or '-'"
        )
    return value


def _add_data_root(parser: argparse.ArgumentParser) -> None:
    parser.add_argument(
        "--data-root",
        default="",
        help="the plugin data directory the hooks use; skills pass it",
    )


def build_parser() -> argparse.ArgumentParser:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--session", required=True, type=_session_arg)
    common.add_argument("--setting", action="append", default=[], metavar="KEY=VALUE")
    _add_data_root(common)
    parser = argparse.ArgumentParser(
        prog="away.py", description=__doc__.split("\n\n", 1)[0]
    )
    commands = parser.add_subparsers(dest="command", required=True)
    start = commands.add_parser("start", parents=[common])
    start.add_argument("--kind", required=True, choices=KINDS)
    start.add_argument("--until")
    start.add_argument("--scope")
    start.add_argument("--task-file")
    refresh_parser = commands.add_parser("refresh", parents=[common])
    refresh_parser.add_argument(
        "--files", action="store_true", help="also rescan the watched folders now"
    )
    for name in ("status", "check", "end", "deliver"):
        commands.add_parser(name, parents=[common])
    stale = commands.add_parser("stale", help="list leftover away entries")
    _add_data_root(stale)
    stale.add_argument(
        "--clear",
        action="store_true",
        help="remove the listed entries, keeping their reports",
    )
    stale.add_argument(
        "--yes", action="store_true", help="the person confirmed the clear"
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    if argv[:1] == ["hook"]:
        return run_hook(argv[1:])
    args = build_parser().parse_args(argv)
    if _given(args.data_root):
        root = data_root({"CLAUDE_PLUGIN_DATA": args.data_root}, None)
        if root is None:
            print(
                f"away.py: --data-root {args.data_root!r} is not a {plugin_paths.PLUGIN_NAME} data directory",
                file=sys.stderr,
            )
            return 2
    else:
        root = data_root(os.environ, DEFAULT_PLUGIN_ROOT)
    if root is None:
        print(
            "away.py: no data root: CLAUDE_PLUGIN_DATA does not name session-flow and this script is not in an "
            "installed plugin cache",
            file=sys.stderr,
        )
        return 2
    if args.command == "stale":
        return away_stale.cmd_stale(args, root)
    paths = session_paths(root, args.session, DEFAULT_PLUGIN_ROOT)
    try:
        return COMMANDS[args.command](args, paths)
    except (AwayError, OSError) as exc:
        print(f"away.py {args.command}: {exc}", file=sys.stderr)
        return 1
    except ValueError as exc:
        print(f"away.py {args.command}: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
