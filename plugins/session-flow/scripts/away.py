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
import contextlib
import json
import os
import re
import sys
from collections.abc import Callable, Iterator, Mapping
from datetime import date, datetime, timedelta, timezone, tzinfo
from enum import Enum
from pathlib import Path
from typing import Any, NamedTuple, TypeVar

SCRIPT = Path(__file__).resolve()
sys.path.insert(0, str(SCRIPT.parent))
import plugin_paths  # noqa: E402
from away_files import scan_files as scan_files  # noqa: E402
from away_launch import launch_warnings  # noqa: E402

DEFAULT_PLUGIN_ROOT = SCRIPT.parent.parent
RULES = Path("skills") / "step-away" / "reference" / "rules.md"
REPORTS_DIR = "away-reports"
SESSION_RE = re.compile(r"[A-Za-z0-9_-]{1,128}")
LOCK_WAIT_SECONDS = 10.0
GIT_TIMEOUT_SECONDS = 10
DETAIL_LIMIT = 300
FIELD_LIMIT = 200
LIST_LIMIT = 10
SCAN_BUDGET_SECONDS = 60.0
TRANSCRIPT_BUDGET_SECONDS = 20.0
LISTING_RESERVE_SECONDS = 5.0
COMMAND_READ_LIMIT = 4096
EXPIRES_AFTER = timedelta(days=1)

KINDS = ("bed", "break", "trip", "until")


class Status(str, Enum):
    ACTIVE = "active"
    ENDED = "ended"
    DELIVERED = "delivered"


MOVES: dict[Status | None, frozenset[Status]] = {
    None: frozenset({Status.ACTIVE}),
    Status.ACTIVE: frozenset({Status.ACTIVE, Status.ENDED}),
    Status.ENDED: frozenset({Status.ACTIVE, Status.ENDED, Status.DELIVERED}),
    Status.DELIVERED: frozenset({Status.ACTIVE, Status.DELIVERED}),
}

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
DAY_NAMES = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
CLOCK_RE = re.compile(r"([01]?\d|2[0-3]):([0-5]\d)")

T = TypeVar("T")


class AwayError(Exception):
    """A CLI request this absence cannot carry out; the message is printed for the caller."""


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
    """An empty value, or a placeholder the host left unsubstituted, means unset."""
    return bool(value.strip()) and not value.startswith("${")


def parse_clock(value: str, key: str = "time") -> timedelta:
    match = CLOCK_RE.fullmatch(value.strip())
    if not match:
        raise AwayError(f"{key} must be HH:MM, got {value!r}")
    return timedelta(hours=int(match[1]), minutes=int(match[2]))


def parse_days(value: str) -> frozenset[int]:
    days = set()
    for name in filter(None, (part.strip().lower()[:3] for part in value.split(","))):
        if name not in DAY_NAMES:
            raise AwayError(
                f"away_days_off takes day names such as Sat,Sun, got {value!r}"
            )
        days.add(DAY_NAMES.index(name))
    return frozenset(days)


def _report_by_on(
    day: date,
    settings: Mapping[str, str],
    days_off: frozenset[int],
    tz: tzinfo | None = None,
) -> datetime:
    key = (
        "away_report_by_day_off"
        if day.weekday() in days_off
        else "away_report_by_workday"
    )
    return datetime.combine(day, datetime.min.time(), tzinfo=tz) + parse_clock(
        settings[key], key
    )


def next_report_by(now: datetime, settings: Mapping[str, str]) -> datetime | None:
    tz = now.tzinfo
    days_off = parse_days(settings["away_days_off"])
    due = _report_by_on(now.date(), settings, days_off, tz)
    if due <= now:
        due = _report_by_on(now.date() + timedelta(days=1), settings, days_off, tz)
    opens = datetime.combine(due.date(), datetime.min.time(), tzinfo=tz) + parse_clock(
        settings["away_night_start"]
    )
    if opens >= due:
        opens -= timedelta(days=1)
    return due if opens <= now else None


def local_report_by(
    settings: Mapping[str, str], now: datetime | None = None
) -> datetime | None:
    """Next report deadline as an aware instant in the machine-local zone.

    The schedule runs on naive local wall-clock time, and only the final
    deadline is made aware. ``astimezone()`` then applies the local zone rules
    for the deadline's own date, so a DST change between now and the deadline
    does not move the configured report time by an hour.
    """
    wall = (now or datetime.now().astimezone()).astimezone().replace(tzinfo=None)
    due = next_report_by(wall, settings)
    return due.astimezone() if due else None


def parse_instant(value: str) -> datetime:
    parsed = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    return parsed if parsed.tzinfo else parsed.astimezone()


data_root = plugin_paths.data_root


class Paths(NamedTuple):
    dir: Path
    state: Path
    refused: Path
    lock: Path
    plugin_root: Path
    root: Path

    @property
    def rules(self) -> Path:
        return self.plugin_root / RULES


def session_paths(root: Path, session: str, plugin_root: Path) -> Paths:
    directory = root / "away" / session
    return Paths(
        directory,
        directory / "state.json",
        directory / "refused.jsonl",
        directory / "lock",
        plugin_root,
        root,
    )


def valid_session(value: object) -> bool:
    return isinstance(value, str) and SESSION_RE.fullmatch(value) is not None


@contextlib.contextmanager
def locked(path: Path, wait: float = LOCK_WAIT_SECONDS) -> Iterator[None]:
    with plugin_paths.file_lock(path, wait) as held:
        if not held:
            raise TimeoutError(f"{path} stayed locked for {wait} seconds")
        yield


def write_atomic(path: Path, text: str) -> None:
    if not plugin_paths.write_atomic(path, text):
        raise OSError(
            f"{path} stayed held by another reader through every replace retry"
        )


def write_state(paths: Paths, state: Mapping) -> None:
    write_atomic(paths.state, json.dumps(state, indent=2) + "\n")


def read_state(paths: Paths) -> dict | None:
    try:
        state = json.loads(paths.state.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return None
    return state if isinstance(state, dict) else None


def update_state(paths: Paths, change: Callable[[dict], T]) -> T:
    with locked(paths.lock):
        state = read_state(paths)
        if state is None:
            raise AwayError("no away state for this session")
        result = change(state)
        write_state(paths, state)
        return result


def status_of(state: Mapping | None) -> Status | None:
    return Status(state["status"]) if state else None


def expired(state: Mapping, now: datetime) -> bool:
    """Active with a report-by time more than EXPIRES_AFTER past; hooks/away-gate.mjs mirrors this."""
    if state.get("status") != Status.ACTIVE.value or not isinstance(
        state.get("report_by"), str
    ):
        return False
    try:
        return parse_instant(state["report_by"]) + EXPIRES_AFTER < now
    except ValueError:
        return False


def move(state: Mapping | None, target: Status) -> None:
    current = status_of(state)
    if target not in MOVES[current]:
        raise AwayError(
            f"cannot move an absence from {current.value if current else 'none'} to {target.value}"
        )


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def read_refused(paths: Paths) -> list[dict]:
    try:
        lines = paths.refused.read_text(encoding="utf-8").splitlines()
    except FileNotFoundError:
        return []
    entries = []
    for line in lines:
        with contextlib.suppress(ValueError):
            entry = json.loads(line)
            if isinstance(entry, dict) and isinstance(entry.get("id"), str):
                entries.append(entry)
    return entries


def _id_number(entry: Mapping) -> int:
    match = re.fullmatch(r"R(\d+)", str(entry.get("id", "")))
    return int(match[1]) if match else 0


def append_refusals(
    paths: Paths, entries: list[dict], unless_seen: str | None = None
) -> list[str]:
    with locked(paths.lock):
        existing = read_refused(paths)
        seen = {entry.get(unless_seen) for entry in existing} if unless_seen else set()
        number = max((_id_number(entry) for entry in existing), default=0)
        ids, lines = [], []
        for entry in entries:
            if unless_seen and entry.get(unless_seen) in seen:
                continue
            number += 1
            record = {"id": f"R{number}", "ts": now_iso(), **entry}
            ids.append(record["id"])
            lines.append(json.dumps(record) + "\n")
        if lines:
            if not paths.refused.exists():
                write_atomic(paths.refused, "")
            with paths.refused.open("a", encoding="utf-8") as handle:
                handle.write("".join(lines))
                handle.flush()
                os.fsync(handle.fileno())
        return ids


_REDACTOR = None


WITHHELD = "(withheld: the redaction rules did not load)"


def _redactor():
    global _REDACTOR
    if _REDACTOR is None:
        import redact as redact_module

        _REDACTOR = redact_module.load_redactor()
    return _REDACTOR


def redact(text: str, limit: int = DETAIL_LIMIT) -> str:
    excerpt = _redactor().excerpt(" ".join(text.split()), limit)
    return excerpt if excerpt is not None else WITHHELD


def one_line(value: object) -> str:
    """A name from outside (a file name, an agent label) as one report line: control characters
    and line separators escaped."""

    def escaped(match: re.Match[str]) -> str:
        code = ord(match.group())
        return f"\\x{code:02x}" if code < 0x100 else f"\\u{code:04x}"

    return re.sub(r"[\x00-\x1f\x7f\x85\u2028\u2029]", escaped, str(value))


def clean(value: object, limit: int = FIELD_LIMIT) -> str | None:
    return None if value is None else redact(str(value), limit)


def _redact_leaves(value: object) -> object:
    if isinstance(value, str):
        return _redactor().redact(value) if not _redactor().fail_closed else WITHHELD
    if isinstance(value, dict):
        return {key: _redact_leaves(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_redact_leaves(item) for item in value]
    return value


_QUOTED_PART = r"""'[^'\n]{0,200}'|"(?:[^"\\\n]|\\.){0,200}"|\\."""
_EXPANSION = (
    r"""\$\{[^}]*?(?:\$\(|`).*|\$\{(?:[^}'"\\\n]|"""
    + _QUOTED_PART
    + r"""){0,200}\}|\$\{.*"""
    r"""|\$\(.*"""
    r"""|`(?:[^`]*(?<=\\)`.*|[^`]*(?:`|$))"""
)
_SHELL_WORD = (
    r"""(?:\$\$|\\"(?:[^\\]|\\[^"])*(?:\\")?|\\'(?:[^\\]|\\[^'])*(?:\\')?"""
    r"""|\$'(?:[^'\\]|\\.)*(?:'|\\?$)|'[^']*(?:'|$)|"(?:[^"\\]|\\.)*?(?:\$[({]|`).*|"(?:[^"\\]|\\.)*(?:"|\\?$)|"""
    + _EXPANSION
    + r"""|\\\\[;&|]|\\.|[^\s'"\\;&|])+"""
)
_CUT_URL_LOGIN = re.compile(
    r"(?i)(?<![a-z0-9+.-])([a-z][a-z0-9+.-]{0,30}://)[^\s:/@]*(?::\S*)?(?!\S)"
)
_EXPANDS = re.compile(r"[^\s;&|]*?(?:\$[({]|`)")
_GAP = r"""(?:[\s=]|\\\n|(?(q)(?<=[\w-])(?P=q)(?=[\s=])|(?!)))"""
_FLAG_START = r"""\s(?P<q>['"](?=-))?"""


def _credential_flags(flags: str) -> re.Pattern[str]:
    return re.compile(rf"(?={_FLAG_START}(?:{flags})(?P<v>{_SHELL_WORD}))", re.S)


_CREDENTIALS = (
    (
        re.compile(""),
        _credential_flags(
            rf"--(?i:[\w-]{{0,31}}(?:password|passwd|passphrase|token|otp|secret|key|credential)s?|proxy-user){_GAP}+"
        ),
    ),
    (
        re.compile(r"\bcurl\b"),
        _credential_flags(
            rf"-[aBfgGiIjJklLMnNOpqRsSvVZ0-9#]{{0,10}}[EUu]{_GAP}*"
            rf"|--(?:user|oauth2-bearer|(?:proxy-)?(?:pass|cert|tlspassword)){_GAP}+"
        ),
    ),
    (
        re.compile(r"\bgh\b.{0,2000}?\ssecret\b", re.S),
        _credential_flags(rf"-b{_GAP}*|--body{_GAP}+"),
    ),
    (
        re.compile(r"\baz\b.{0,2000}?\ssecret\s+set\b", re.S),
        _credential_flags(rf"--value{_GAP}+"),
    ),
    (
        re.compile(r"\baz\b.{0,2000}?\ssecret\s+set\b", re.S),
        re.compile(
            rf"(?={_FLAG_START}--secrets{_GAP}+(?P<v>{_SHELL_WORD}(?:[ \t]+(?![-&|;]){_SHELL_WORD})*))",
            re.S,
        ),
    ),
    (
        re.compile(r"\baws\b.{0,2000}?\s(?:secretsmanager|ssm)\b", re.S),
        _credential_flags(
            rf"--(?:secret-string|secret-binary|value|cli-input-json|cli-input-yaml){_GAP}+"
        ),
    ),
    (
        re.compile(r"\b(?:kubectl|oc)\b.{0,2000}?\screate\b", re.S),
        _credential_flags(rf"--from-literal{_GAP}+"),
    ),
    (
        re.compile(r"\baws\b.{0,2000}?\sconfigure\s+set\b", re.S),
        _credential_flags(rf"[\w.]{{0,40}}(?:secret|token)[\w.]{{0,40}}{_GAP}+"),
    ),
    (
        re.compile(
            r"\bsshpass\b|\b(?:docker|podman|helm|az|oc|cf)\b.{0,2000}?\slogin\b", re.S
        ),
        _credential_flags(rf"-v*p{_GAP}*"),
    ),
)


_CONTINUED = re.compile(r"(?<!\\)((?:\\\\)*)\\\n")


def join_continued(command: str) -> str:
    """The command with each continued line joined the way bash joins it: with nothing between."""
    return _CONTINUED.sub(r"\1", command)


def _tool_start(tool: re.Pattern[str], text: str, every_tool: bool) -> int | None:
    if every_tool:
        return 0
    named = tool.search(text)
    return None if named is None else named.start()


def _hide_credentials(
    command: str, limit: int = COMMAND_READ_LIMIT, every_tool: bool = False
) -> str:
    """Hide each credential passed by flag. A tool's own short flags are hidden from its first
    mention to the end, whatever runs after it: finding where a command ends means parsing shell
    quotes, and a wrong guess prints a password where this only hides a harmless value. All are
    found before any is hidden, so one value never hides the start of the next. The command is
    also read with its lines joined, where a tool or flag name split over two lines is whole.
    Only the first `limit` characters are read, and the rest is withheld. With `every_tool`, or
    when the read cuts the command, each tool's flags are hidden from the start, for text whose
    tool name or verb may have been cut out."""
    withheld = len(command) - limit
    every_tool = every_tool or withheld > 0
    command = command[:limit]
    dropped = {
        at
        for match in _CONTINUED.finditer(command)
        for at in (match.end() - 2, match.end() - 1)
    }
    kept = [at for at in range(len(command)) if at not in dropped]
    spans = sorted(
        (
            places[match.start("v")],
            len(command)
            if _EXPANDS.match(text, match.start("v"))
            else places[match.end("v") - 1] + 1,
        )
        for places in ([range(len(command)), kept] if dropped else [kept])
        for text in ["".join(command[at] for at in places)]
        for tool, flags in _CREDENTIALS
        if (start := _tool_start(tool, text, every_tool)) is not None
        for match in flags.finditer(text, start)
    )
    shown: list[str] = []
    at = 0
    for start, end in spans:
        if start >= at:
            shown += [command[at:start], "<redacted:flag-credential>"]
        at = max(at, end)
    if withheld <= 0:
        return "".join([*shown, command[at:]])
    rest = command[at:]
    end = len(rest) - rest.endswith("\n")
    rest_kept = [pos - at for pos in kept if pos >= at]
    cuts = [
        places[m.end(1) - 1] + 1
        for places in ([range(len(rest)), rest_kept] if dropped else [range(len(rest))])
        for text in ["".join(rest[pos] for pos in places)]
        for text_end in [len(text) - text.endswith("\n")]
        for m in _CUT_URL_LOGIN.finditer(text, 0, text_end)
        if m.end() == text_end
    ]
    if cuts:
        rest = rest[: min(cuts)] + "<redacted:url-credential>" + rest[end:]
    return "".join([*shown, rest, f" <withheld: {withheld} more characters>"])


def describe_tool(name: object, tool_input: object) -> str:
    tool = clean(name)
    if isinstance(tool_input, dict) and isinstance(tool_input.get("file_path"), str):
        return f"{tool} {redact(tool_input['file_path'])}"
    if isinstance(tool_input, dict) and isinstance(tool_input.get("command"), str):
        command = _hide_credentials(tool_input["command"])
        return redact(command.replace("\\\n", " "))
    return redact(f"{tool} {json.dumps(_redact_leaves(tool_input), sort_keys=True)}")


_TAIL_MARK = "\x1e"


def describe_tail(command: str) -> str:
    """The end of a command whose action only its last `COMMAND_READ_LIMIT` characters show, with
    credentials hidden as in the whole command's first and last parts. A command longer than both
    parts has its continued lines joined, and each part drops what the cut may have split: the head
    its last line, or its last word and everything from its first quote or expansion; the tail its
    first line, or its first fragment and the word after it, and up to its last quote or expansion
    close."""
    if len(command) > 2 * COMMAND_READ_LIMIT:
        command = join_continued(command)
    cut = len(command) > 2 * COMMAND_READ_LIMIT
    head = command[:COMMAND_READ_LIMIT]
    if cut:
        command = command.replace(_TAIL_MARK, " ")
        command = (
            f"{command[:COMMAND_READ_LIMIT]}{_TAIL_MARK}{command[-COMMAND_READ_LIMIT:]}"
        )
    hidden = _hide_credentials(command, len(command), every_tool=cut)
    if cut and _TAIL_MARK not in hidden:
        hidden = _hide_credentials(head, every_tool=True)
    elif cut:
        head, tail = hidden.split(_TAIL_MARK, 1)
        head = (
            head.rsplit("\n", 1)[0]
            if "\n" in head
            else re.sub(r"""(?:\s*\S*(?:['"`]|\$[({]).*)?\S*$""", "", head)
        )
        tail = (
            re.sub(r"""^(?:.*['"`)}])?""", "", tail.split("\n", 1)[1], flags=re.S)
            if "\n" in tail
            else re.sub(r"""^(?:\\.|\S)*(?:\s+(?:\\.|\S)*)?(?:.*['"`)}])?""", "", tail)
        )
        hidden = f"{head} … {tail}"
    text = _redactor().excerpt(" ".join(hidden.split()), len(hidden))
    return WITHHELD if text is None else "…" + text[-(DETAIL_LIMIT - 1) :]


def _git(directory: str | Path, *args: str):
    return plugin_paths.run_git(directory, *args, timeout=GIT_TIMEOUT_SECONDS)


def git_toplevel(cwd: Path) -> Path | None:
    result = _git(cwd, "rev-parse", "--show-toplevel")
    if result is None or result.returncode != 0 or not result.stdout.strip():
        return None
    return Path(result.stdout.strip())


def choose_report_path(launch_root: Path | None, state_dir: Path, session: str) -> Path:
    if launch_root is not None:
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        relative = f".work/away/{stamp}-{session[:8]}.md"
        ignored = _git(launch_root, "check-ignore", "-q", "--", relative)
        if ignored is not None and ignored.returncode == 0:
            return launch_root / relative
    return state_dir / "report.md"


def config_dir(env: Mapping[str, str]) -> Path:
    configured = env.get("CLAUDE_CONFIG_DIR", "")
    return Path(configured) if configured else Path.home() / ".claude"


def watched_folders(settings: Mapping[str, str]) -> list[str]:
    folders = [
        part.strip()
        for part in settings["away_watched_folders"].split(",")
        if part.strip()
    ]
    return [str(Path(folder).expanduser()) for folder in folders] or [str(Path.home())]


def _start_offsets(session: str) -> dict[str, int]:
    """Where each of the session's transcripts ends now, so a scan starts at the absence."""
    import away_report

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

    def change(state: dict) -> dict:
        move(state or None, Status.ACTIVE)
        if status_of(state or None) is not Status.ACTIVE:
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
        return state

    with locked(paths.lock):
        previous = read_state(paths)
        reconciling = status_of(previous) is Status.ACTIVE
        state = change(previous or {})
        report = Path(state["report_path"])
        report.parent.mkdir(parents=True, exist_ok=True)
        state.setdefault("report_dir", os.path.realpath(report.parent))
        import away_report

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


def cmd_check(args: argparse.Namespace, paths: Paths) -> int:
    import away_report

    result = away_report.check_report(require_state(paths), paths)
    for name, ok in result.criteria.items():
        print(f"criterion={name} status={'pass' if ok else 'fail'}")
    print(f"open={len(result.open_items)}")
    return 0 if result.passed else 1


def cmd_refresh(args: argparse.Namespace, paths: Paths) -> int:
    import away_report

    away_report.refresh(require_state(paths), paths, files=args.files)
    return 0


def cmd_end(args: argparse.Namespace, paths: Paths) -> int:
    import away_report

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
    if report.exists() and os.path.realpath(report) != os.path.realpath(beside):
        write_atomic(beside, report.read_text(encoding="utf-8"))
    print(f"status=ended\nreport={report}")
    return 0


def _clear_held(paths: Paths, state: Mapping) -> Path:
    """Remove a delivered absence's files while its lock is held; return where the report lasts.

    A report kept beside the state, or the end copy when the original is gone, moves to
    `<data root>/away-reports/` first, its new path written to the state before the move so a
    retried delivery reports where it went. On POSIX the lock file is unlinked while still held, so a
    process waiting on it then finds no state.
    """
    report, beside = Path(state["report_path"]), paths.dir / "report.md"
    inside = os.path.realpath(report.parent) == os.path.realpath(paths.dir)
    if (inside or not report.exists()) and beside.exists():
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        lasting = paths.root / REPORTS_DIR / f"{stamp}-{paths.dir.name[:8]}.md"
        lasting.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        write_state(paths, dict(state, report_path=str(lasting)))
        os.replace(beside, lasting)
        report = lasting
    for path in (
        beside,
        paths.refused,
        paths.state,
        *(() if os.name == "nt" else (paths.lock,)),
    ):
        with contextlib.suppress(FileNotFoundError):
            path.unlink()
    return report


def _remove_dirs(paths: Paths) -> None:
    if os.name == "nt":
        with contextlib.suppress(OSError):
            paths.lock.unlink()
    for directory in (paths.dir, paths.dir.parent):
        with contextlib.suppress(OSError):
            directory.rmdir()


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


def cmd_deliver(args: argparse.Namespace, paths: Paths) -> int:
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
    state: dict

    @property
    def status(self) -> Status:
        return Status(self.state["status"])

    @property
    def command(self) -> str:
        return f'python3 "{SCRIPT}"'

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
    import away_report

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
    parts = ["Away mode: the work is not finished."]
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
    return _block(" ".join(parts))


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
        text = (
            f"Away mode is on for this session: report due {due}, report at {state['report_path']}. "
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


def build_parser() -> argparse.ArgumentParser:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--session", required=True, type=_session_arg)
    common.add_argument("--setting", action="append", default=[], metavar="KEY=VALUE")
    common.add_argument(
        "--data-root",
        default="",
        help="the plugin data directory the hooks use; skills pass it",
    )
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
    stale.add_argument(
        "--data-root",
        default="",
        help="the plugin data directory the hooks use; skills pass it",
    )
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
        import away_stale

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
