"""Away report rendering, report checks, transcript scan and refresh for session-flow."""

from __future__ import annotations

import contextlib
import hashlib
import os
import re
import stat
import sys
import time
from collections.abc import Iterator, Mapping
from datetime import datetime
from pathlib import Path
from typing import Any, NamedTuple

import away
import dialect

FILES_LIMIT = 200
MTIME_SLACK_SECONDS = 2

NEEDS_YOU, FOUND, NOTES = "Needs you", "Found", "Additional notes"
HEADINGS = (
    NEEDS_YOU,
    "Decided while you were away",
    "Waiting on me",
    "Done",
    FOUND,
    NOTES,
)
BLOCKS = {
    "refused": "Refused actions",
    "externals": "External actions",
    "files": "Files written",
}
SCRIPT_OWNED_RE = re.compile(
    r"\A.*?(?=^## |\Z)|<!-- away:\w+:begin -->.*?<!-- away:\w+:end -->", re.S | re.M
)
EVENT_LABELS = {
    "PermissionRequest": "permission prompt",
    "Elicitation": "MCP question",
    "AutoModeDenial": "auto mode denial",
}

_FLAGS_AND_VALUES = r"(?:\s+-\S+(?:\s+[^\s-]\S*)?){0,5}"
_SAME_COMMAND = r"[^\n;&|]{0,2000}?"
GH_WRITE_RE = re.compile(
    rf"\bgh{_FLAGS_AND_VALUES}\s+(?:pr|issue|release|repo|label|workflow|run|secret|variable|gist|project|ruleset|cache)"
    rf"{_FLAGS_AND_VALUES}\s+"
    r"(?:create|edit|merge|close|reopen|comment|delete|review|ready|lock|unlock|transfer|pin|unpin|rename|"
    r"archive|unarchive|fork|set|enable|disable|cancel|rerun|run|upload|develop|add|remove|sync|item-\w+)\b"
)
GH_API_WRITE_RE = re.compile(
    r"\bgh\s+api\b(?=.*?\s(?:(?:-X|--method)[\s=]*['\"]?(?:POST|PUT|PATCH|DELETE)\b|-f\b|-F\b|--field\b|"
    r"--raw-field\b|--input\b))",
    re.I | re.S,
)
GIT_PUSH_RE = re.compile(
    r"\bgit(?:\s+-[Cc]\s+[^\s-]\S*|\s+--?\w[\w.-]*(?:=\S+)?)*\s+push\b"
)
CLOUD_CLI_RE = re.compile(
    r"(?:^|[\s;&|(`])(?:az|aws|gcloud|gsutil|bq|pulumi|terraform|tofu|kubectl|helm|doctl|flyctl|wrangler|"
    r"vercel|netlify|heroku|firebase|oci|ibmcloud)\s"
)
PUBLISH_RE = re.compile(
    rf"\b(?:npm|pnpm|yarn|bun|cargo)\b{_SAME_COMMAND}\spublish\b"
    rf"|\b(?:docker|podman)\b{_SAME_COMMAND}\s(?:--)?push\b"
)
REMOTE_SHELL_RE = re.compile(
    r"""(?:^|[\s;&|(`"'/])(?:ssh|scp|sftp)\s"""
    rf"|\brsync\b{_SAME_COMMAND}\s['\"]?[\w.@${{}}-]{{1,200}}:"
)
HTTP_WRITE_RE = re.compile(
    r"\bcurl\b(?=.*?\s(?:(?:-[a-z0-9#]*X|--request)[\s=]*['\"]?(?:POST|PUT|PATCH|DELETE)\b|-d\b|--data\S*|"
    r"-F\b|--form\b|-T\b|--upload-file\b|--json\b|(?-i:-[a-zA-Z0-9#]+[dFT])\b|"
    r"(?-i:-[a-zA-Z0-9#]{0,10}[dF][^\s=]{0,100}=)))"
    r"|\bwget\b(?=.*?\s--(?:post-data|post-file|method)\b)"
    r"|\b(?:Invoke-WebRequest|Invoke-RestMethod|iwr|irm)\b(?=.*?-Method\s+['\"]?(?:Post|Put|Patch|Delete)\b)"
    r"|\bhttps?\s+(?:POST|PUT|PATCH|DELETE)\b",
    re.I | re.S,
)
EXTERNAL_PATTERNS = (
    GH_WRITE_RE,
    GH_API_WRITE_RE,
    GIT_PUSH_RE,
    CLOUD_CLI_RE,
    PUBLISH_RE,
    REMOTE_SHELL_RE,
    HTTP_WRITE_RE,
)

TASK_RE = re.compile(r"^\s*[-*+]\s+\[([ xX])\]\s+(.*\S)\s*$")
PARKED_RE = re.compile(r"\bparked\b", re.I)
ITEM_RE = re.compile(r"^[-*+]\s")
OPTIONS_RE = re.compile(r"\boptions?\b\W{0,3}:", re.I)
RECOMMENDATION_RE = re.compile(r"\brecommendation\b\W{0,3}:", re.I)


def marker(name: str, edge: str) -> str:
    return f"<!-- away:{name}:{edge} -->"


def render_block(name: str, lines: list[str]) -> str:
    """The block between its markers; `<!--` in a line is escaped so listed text cannot end it."""
    body = (
        "\n".join(line.replace("<!--", "&lt;!--") for line in lines)
        if lines
        else "None."
    )
    return (
        f"{marker(name, 'begin')}\n### {BLOCKS[name]}\n\n{body}\n{marker(name, 'end')}"
    )


def header_lines(state: Mapping) -> dict[str, str]:
    return {
        "Report by": state["report_by"] or "until you are back",
        "Kind": state["kind"],
        "Scope": state.get("scope") or "not stated",
        "Task file": state.get("task_file") or "none",
    }


def rewrite_header(text: str, state: Mapping) -> str:
    split = text.find("\n## ")
    head, rest = (text, "") if split < 0 else (text[:split], text[split:])
    lines = head.split("\n")
    for label, value in header_lines(state).items():
        prefix = f"- {label}: "
        lines = [
            f"{prefix}{value}" if line.startswith(prefix) else line for line in lines
        ]
    return "\n".join(lines) + rest


def skeleton(state: Mapping) -> str:
    header = f"# Away report\n\n- Started: {state['started']}\n" + "".join(
        f"- {label}: {value}\n" for label, value in header_lines(state).items()
    )
    sections = []
    for heading in HEADINGS:
        if heading == FOUND:
            body = "\n\n".join(render_block(name, []) for name in BLOCKS)
        else:
            body = "None."
        sections.append(f"## {heading}\n\n{body}\n")
    return header + "\n" + "\n".join(sections)


def replace_block(text: str, name: str, rendered: str) -> str:
    begin, end = marker(name, "begin"), marker(name, "end")
    start = text.find(begin)
    stop = text.find(end, start + 1) if start >= 0 else -1
    if start >= 0 and stop >= 0:
        return text[:start] + rendered + text[stop + len(end) :]
    anchor = text.find(f"\n## {NOTES}")
    if anchor >= 0:
        return text[: anchor + 1] + rendered + "\n\n" + text[anchor + 1 :]
    return text.rstrip("\n") + "\n\n" + rendered + "\n"


def digest(report: str, task_file: str | None) -> str:
    """One digest over the report without the parts this script writes, and the task file; a
    path that is None or unreadable counts as absent. A scan cut short at another point then
    never reads as the run's own progress."""
    parts: list[str] = []
    for path, owned in ((report, True), (task_file, False)):
        try:
            data = Path(path).read_bytes() if path else b""
        except OSError:
            data = b""
        if owned:
            text = data.decode("utf-8", "surrogateescape")
            data = SCRIPT_OWNED_RE.sub("", text).encode("utf-8", "surrogateescape")
        parts.append(hashlib.sha256(data).hexdigest() if data else "")
    return " ".join(parts)


class Check(NamedTuple):
    criteria: dict[str, bool]
    open_items: list[str]

    @property
    def passed(self) -> bool:
        return all(self.criteria.values()) and not self.open_items


def _section(lines: list[str], heading: str) -> list[str] | None:
    try:
        start = lines.index(f"## {heading}")
    except ValueError:
        return None
    end = next(
        (i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")),
        len(lines),
    )
    return lines[start + 1 : end]


def _needs_you_ok(lines: list[str]) -> bool:
    section = _section(lines, NEEDS_YOU)
    if section is None:
        return False
    if not any(ITEM_RE.match(line) for line in section):
        return "".join(section).strip(" *_.").casefold() in ("", "none")
    items: list[list[str]] = []
    for line in section:
        if ITEM_RE.match(line):
            items.append([line])
        elif items:
            items[-1].append(line)
    return all(
        OPTIONS_RE.search(" ".join(item)) and RECOMMENDATION_RE.search(" ".join(item))
        for item in items
    )


def _since(
    state: Mapping[str, Any], entries: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    started = away.parse_instant(state["started"])
    return [
        entry
        for entry in entries
        if _instant_or_none(entry.get("ts"))
        and away.parse_instant(entry["ts"]) >= started
    ]


def _instant_or_none(value: object) -> datetime | None:
    if not isinstance(value, str):
        return None
    try:
        return away.parse_instant(value)
    except ValueError:
        return None


def _blocks_fresh(text: str, refused: list[dict]) -> bool:
    for name in BLOCKS:
        if (
            text.count(marker(name, "begin")) != 1
            or text.count(marker(name, "end")) != 1
        ):
            return False
    listed = text.split(marker("refused", "begin"), 1)[1].split(
        marker("refused", "end"), 1
    )[0]
    return all(f"- {entry['id']} " in listed for entry in refused)


def open_tasks(task_file: str | None) -> list[str]:
    if not task_file:
        return []
    try:
        lines = Path(task_file).read_text(encoding="utf-8").splitlines()
    except OSError:
        return [f"(task file not readable: {task_file})"]
    open_items = []
    for line in lines:
        match = TASK_RE.match(line)
        if match and match[1] == " " and not PARKED_RE.search(match[2]):
            open_items.append(match[2])
    return open_items


def check_report(state: Mapping, paths: away.Paths) -> Check:
    try:
        text = Path(state["report_path"]).read_text(encoding="utf-8")
    except OSError:
        text = ""
    lines = [line.rstrip() for line in text.splitlines()]
    positions = [
        lines.index(f"## {h}") if lines.count(f"## {h}") == 1 else -1 for h in HEADINGS
    ]
    criteria = {
        "headings": -1 not in positions and positions == sorted(positions),
        "needs_you": bool(text) and _needs_you_ok(lines),
        "blocks_fresh": bool(text)
        and _blocks_fresh(text, _since(state, away.read_refused(paths))),
    }
    return Check(criteria, open_tasks(state.get("task_file")))


class ToolUse(NamedTuple):
    agent: str
    ts: str
    tool_use_id: str
    name: str
    input: object


class Scan(NamedTuple):
    uses: list[ToolUse]
    denials: list[dict]
    cwds: set[str]
    unread: list[str]
    offsets: dict[str, int]


def _transcripts(transcript: Path, since: datetime) -> Iterator[tuple[str, Path]]:
    """Each agent's label and transcript. A helper's file last written before `since` holds
    nothing from the absence, and a session can keep gigabytes of them, so it is left out."""
    import transcript_reader

    oldest = since.timestamp() - MTIME_SLACK_SECONDS

    yield "main", transcript
    helpers: list[tuple[float, str, Path]] = []
    for sub in transcript_reader.iter_subagents(transcript):
        kind = (sub.meta or {}).get("agentType")
        label = f"subagent {sub.path.stem}" + (
            f" ({kind})" if isinstance(kind, str) and kind else ""
        )
        helpers.append((sub.path.stat().st_mtime, label, sub.path))
    for agent in transcript_reader.iter_workflow_agents(transcript):
        label = f"workflow {agent.workflow} {agent.path.stem}"
        helpers.append((agent.path.stat().st_mtime, label, agent.path))
    for mtime, label, path in sorted(helpers, key=lambda helper: helper[0]):
        if mtime >= oldest:
            yield label, path


OFFSET_LOOKBACK = 1 << 16


def start_offsets(transcript: Path) -> dict[str, int]:
    """Where each transcript's last whole line ends now, by path: where a scan of the absence about
    to start begins."""
    offsets: dict[str, int] = {}
    for _, path in _transcripts(transcript, datetime.fromtimestamp(0).astimezone()):
        with contextlib.suppress(OSError), path.open("rb") as handle:
            size = handle.seek(0, os.SEEK_END)
            handle.seek(max(0, size - OFFSET_LOOKBACK))
            end = handle.read().rfind(b"\n")
            if end >= 0:
                offsets[str(path)] = max(0, size - OFFSET_LOOKBACK) + end + 1
    return offsets


def _records(path: Path, start: int) -> Iterator[tuple[dict[str, Any], int]]:
    """Each record from byte `start` on, with the offset just past it. A gzipped or JSON-array
    transcript is read whole, at offset 0."""
    import transcript_reader

    with path.open("rb") as handle:
        lead = handle.read(64)
        whole = lead[:2] == b"\x1f\x8b" or lead.lstrip()[:1] == b"["
        if not whole:
            handle.seek(start if 0 < start <= path.stat().st_size else 0)
            at = handle.tell()
            for line in handle:
                at += len(line)
                record: dict[str, Any] | None = transcript_reader.decode_line(
                    line.decode("utf-8", "replace")
                )
                if record is not None:
                    yield record, at
            return
    for record in transcript_reader.iter_records(path):
        yield record, 0


def scan_transcripts(
    transcript: Path, since: datetime, deadline: float, offsets: Mapping[str, int]
) -> Scan:
    """Tool calls, refusals and working folders since `since`, each transcript read from its offset
    in `offsets`. `offsets` in the result moves past records from before `since`, so the next scan
    skips them too. Past the `time.monotonic()` `deadline` the scan stops, and `unread` names each
    agent whose transcript it did not read to the end."""
    sys.path.insert(0, str(away.SCRIPT.parent))
    import transcript_reader

    uses: list[ToolUse] = []
    denials: list[dict] = []
    cwds: set[str] = set()
    moved = dict(offsets)
    agents = _transcripts(transcript, since)
    for agent, path in agents:
        by_id: dict[str, ToolUse] = {}
        before = True
        for record, end in _records(path, offsets.get(str(path), 0)):
            if time.monotonic() > deadline:
                unread = [agent, *(label for label, _ in agents)]
                return Scan(uses, denials, cwds, unread, moved)
            if isinstance(record.get("cwd"), str):
                cwds.add(record["cwd"])
            stamp = _instant_or_none(record.get("timestamp"))
            if stamp is None or stamp < since:
                if before and end:
                    moved[str(path)] = end
                continue
            before = False
            content = (
                (record.get("message") or {}).get("content")
                if isinstance(record.get("message"), dict)
                else None
            )
            if record.get("type") == "assistant" and isinstance(content, list):
                for block in content:
                    if (
                        isinstance(block, dict)
                        and block.get("type") == "tool_use"
                        and isinstance(block.get("name"), str)
                    ):
                        use = ToolUse(
                            agent,
                            record["timestamp"],
                            str(block.get("id", "")),
                            block["name"],
                            block.get("input"),
                        )
                        uses.append(use)
                        by_id[use.tool_use_id] = use
            event = transcript_reader.permission_event(record)
            if (
                event
                and event["outcome"] == "denied"
                and event.get("cause") == "classifier"
            ):
                use = by_id.get(event["tool_use_id"] or "")
                denials.append(
                    {
                        "event": "AutoModeDenial",
                        "tool_use_id": event["tool_use_id"],
                        "tool_name": away.clean(use.name) if use else None,
                        "detail": away.describe_tool(use.name, use.input)
                        if use
                        else "(tool call not found)",
                        "reason": away.clean(event.get("reason")),
                        "agent": agent,
                    }
                )
    return Scan(uses, denials, cwds, [], moved)


def _external_part(use: ToolUse) -> str | None:
    """Where a call shows an external action: `whole` for an MCP tool, `head` or `tail` for the
    first or last `COMMAND_READ_LIMIT` characters of a command, `head` too for a command no longer
    than both that shows one only across them, `long` for a command longer than both whose ends
    show none, and None otherwise."""
    if use.name.startswith("mcp__"):
        return "whole"
    command = use.input.get("command") if isinstance(use.input, dict) else None
    if not isinstance(command, str):
        return None
    limit = away.COMMAND_READ_LIMIT
    parts = [("head", command[:limit]), ("tail", command[-limit:])]
    if len(command) <= 2 * limit:
        parts.append(("head", command))
    for part, text in parts:
        forms = {text, away.join_continued(text), text.replace("\\\n", " ")}
        if any(pattern.search(form) for pattern in EXTERNAL_PATTERNS for form in forms):
            return part
    return "long" if len(command) > 2 * limit else None


def is_external(use: ToolUse) -> bool:
    return _external_part(use) in ("whole", "head", "tail")


def _detail(use: ToolUse, part: str) -> str:
    if part == "whole":
        return away.one_line(use.name)
    command = use.input["command"] if isinstance(use.input, dict) else ""
    text = (
        away.describe_tail(command)
        if part == "tail"
        else away.describe_tool(use.name, use.input)
    )
    if len(command) > 2 * away.COMMAND_READ_LIMIT:
        text += " (long command; only its start and end were read)"
    return text


def external_lines(uses: list[ToolUse], deadline: float) -> tuple[list[str], list[str]]:
    """The listed external actions in time order, at most `FILES_LIMIT` of them described, and
    the agents whose calls were not all checked by the `time.monotonic()` `deadline`."""
    ordered = sorted(uses, key=lambda use: use.ts)
    found = 0
    lines: list[str] = []
    for at, use in enumerate(ordered):
        if time.monotonic() > deadline:
            return lines, list(dict.fromkeys(u.agent for u in ordered[at:]))
        part = _external_part(use)
        if part is None:
            continue
        found += 1
        if found <= FILES_LIMIT:
            lines.append(
                f"- {away.one_line(use.ts)} {away.one_line(use.agent)}: {_detail(use, part)}"
            )
    if found > FILES_LIMIT:
        lines.append(f"- … and {found - FILES_LIMIT} more")
    return lines, []


def _repo_of(path: str) -> str | None:
    current = Path(path)
    for candidate in (current, *current.parents):
        if (candidate / ".git").exists():
            return str(candidate.resolve())
    return None


def run_roots(state: Mapping, cwds: set[str]) -> set[str]:
    roots = {repo for repo in map(_repo_of, cwds) if repo}
    launch = state.get("launch_root")
    if launch:
        roots.add(str(Path(launch).resolve()))
        listed = away._git(launch, "worktree", "list", "--porcelain")
        if listed is not None and listed.returncode == 0:
            for line in listed.stdout.splitlines():
                if line.startswith("worktree "):
                    roots.add(str(Path(line[len("worktree ") :]).resolve()))
    return roots


def _limited(lines: list[str], limit: int) -> list[str]:
    return (
        lines
        if len(lines) <= limit
        else [*lines[:limit], f"- … and {len(lines) - limit} more"]
    )


def find_transcript(env: Mapping[str, str], session: str) -> Path | None:
    """The session's main transcript under the config dir's projects folder. A background session
    armed from another session gets no prompt after `start`, and its Stop events do not record
    the path, so the hooks never learn it."""
    found = sorted((away.config_dir(env) / "projects").glob(f"*/{session}.jsonl"))
    return found[0] if found else None


def refresh(state: dict, paths: away.Paths, files: bool) -> None:
    started = away.parse_instant(state["started"])
    stopped: list[str] = []
    if state.get("transcript_path"):
        transcript = Path(state["transcript_path"])
    else:
        transcript = find_transcript(os.environ, state["session_id"])
    if transcript is not None and transcript.is_file():
        deadline = time.monotonic() + away.TRANSCRIPT_BUDGET_SECONDS
        scan = scan_transcripts(
            transcript,
            started,
            deadline - away.LISTING_RESERVE_SECONDS,
            state.get("scan_offsets") or {},
        )
        offsets = scan.offsets

        def keep_offsets(current: dict[str, Any]) -> None:
            current["scan_offsets"] = offsets

        away.update_state(paths, keep_offsets)
        away.append_refusals(paths, scan.denials, unless_seen="tool_use_id")
        listed, unchecked = external_lines(scan.uses, deadline)
        externals = [
            "Found by known command patterns, so an action of another shape can be missing.",
            "",
            *(listed or ["None."]),
        ]
        cwds = scan.cwds
        unread = list(dict.fromkeys([*scan.unread, *unchecked]))
        if unread:
            names = [away.one_line(a) for a in unread[: away.LIST_LIMIT]]
            more = len(unread) - len(names)
            names += [f"and {more} more"] if more > 0 else []
            stopped = [
                f"- Transcript scan stopped after {away.TRANSCRIPT_BUDGET_SECONDS:g} s; "
                f"incomplete. Not read to the end: {'; '.join(names)}."
            ]
            externals += stopped
    else:
        externals = [
            "- The transcript is not recorded yet; the next Stop or prompt records it."
        ]
        cwds = set()

    refused = []
    for entry in _since(state, away.read_refused(paths)):
        where = (
            f" in {away.one_line(entry['agent'])}"
            if entry.get("agent") not in (None, "main")
            else ""
        )
        where += f" in agent {entry['agent_id']}" if entry.get("agent_id") else ""
        reason = f" [{entry['reason']}]" if entry.get("reason") else ""
        label = EVENT_LABELS.get(entry.get("event"), entry.get("event"))
        refused.append(
            f"- {entry['id']} {label}{reason}{where}, {entry.get('tool_name')}: {entry.get('detail')}"
        )
    refused += stopped
    write_blocks(state, {"refused": refused, "externals": externals})

    if not files:
        return
    clock = time.monotonic()
    watched = state.get("watched") or [str(Path.home())]
    write_blocks(
        state,
        {
            "files": [
                "- Scan in progress; if this line stays, the scan was cut short and the list is incomplete."
            ]
        },
    )
    scan = away.scan_files(
        watched, started.timestamp(), run_roots(state, cwds), away.SCAN_BUDGET_SECONDS
    )
    seconds = time.monotonic() - clock
    file_lines = [
        "The list can include files other sessions wrote in the same folders during the absence.",
        f"Watched: {', '.join(watched)}, without dot folders or git repositories; scanned in {seconds:.1f} s.",
        "",
    ]
    file_lines += _limited(
        [f"- {away.one_line(path)}" for path in scan.files], FILES_LIMIT
    ) or ["None."]
    if not scan.complete:
        file_lines.append(
            f"- Scan stopped after {away.SCAN_BUDGET_SECONDS:g} s; the list is incomplete."
        )
    write_blocks(state, {"files": file_lines})


def guarded_report(state: Mapping) -> Path:
    """The report path, refused when its folder resolves elsewhere than at start or it is not a
    regular file, so a link planted by a sandboxed command is never read or written through."""
    report = Path(state["report_path"])
    expected = state.get("report_dir") or str(report.parent.resolve())
    try:
        mode = report.lstat().st_mode
    except FileNotFoundError:
        planted = False
    else:
        planted = not stat.S_ISREG(mode)
    if planted or str(report.parent.resolve()) != expected:
        raise OSError(f"{report} is not a regular file in {expected}; left untouched")
    return report


def write_blocks(state: Mapping, blocks: Mapping[str, list[str]]) -> None:
    report = guarded_report(state)
    report.parent.mkdir(parents=True, exist_ok=True)
    text = report.read_text(encoding="utf-8") if report.exists() else skeleton(state)
    for name, lines in blocks.items():
        text = replace_block(text, name, render_block(name, lines))
    away.write_atomic(
        report, dialect.americanize(text, report.parent, keep=SCRIPT_OWNED_RE)[0]
    )
