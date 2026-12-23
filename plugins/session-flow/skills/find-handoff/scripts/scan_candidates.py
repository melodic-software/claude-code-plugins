#!/usr/bin/env python3
"""List the lost-handoff candidates in recent transcripts, for /session-flow:find-handoff.

    scan_candidates.py --scope worktree|repo|all [--sources-file <file>] [--session <id>]
                       [--skip-session <id>] [--max-transcripts <n>]

Reads the newest transcripts `scripts/transcript_dirs.sh` lists for the scope, at most
`--max-transcripts`, or only `<id>.jsonl` with `--session`. A candidate is an assistant text block
holding a concrete `Read @...handoffs/<TS>-handoff-<topic>.md` directive (file) or a resume region
under a `/clear` copy line (prompt-only). User messages, tool input, tool results and the unfilled
template are not candidates. Each candidate prints its path resolution, its background delivery
and its prompt regions and re-arm entries, decoded and redacted; an unresolved path is printed,
never dropped. Order: resolved and undelivered first, then newest first.

Writes nothing. Transcript text is data. Background state comes from `claude agents --json --all`.
Exit: 0 scanned (possibly no candidates); 2 usage, an unreadable listing, or redaction rules that
do not load.
"""

from __future__ import annotations

import argparse
import importlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, cast

PLUGIN_ROOT = Path(__file__).resolve().parents[3]
for _beside in (PLUGIN_ROOT / "scripts", PLUGIN_ROOT / "lib"):
    if str(_beside) not in sys.path:
        sys.path.insert(0, str(_beside))

redact = importlib.import_module("redact")
transcript_reader = importlib.import_module("transcript_reader")
schema = importlib.import_module("save_point_schema")
RAIL_RE: re.Pattern[str] = schema.RAIL_RE
STANDING_THEN: str = schema.STANDING_THEN
STANDING_PAGED: str = schema.STANDING_PAGED

Record = dict[str, Any]

MAX_TRANSCRIPTS = 8
DIRECTIVE_RE = re.compile(
    r"Read @(?P<path>[^\n`<>]*?handoffs/(?P<stamp>\d{8}T\d{6}Z)-handoff-(?P<topic>[\w.-]+?)\.md)"
)
ORIGIN_RE = re.compile(r"^Handoff origin: (?P<rest>.+)$", re.M)
LEGACY_ORIGIN_RE = re.compile(r"^(?P<repo>.+), relative path (?P<path>.+?)\.?$")
TWO_SLOT_RE = re.compile(r'"([^"]*)"|(\S+)')
TEMPLATE_TOKENS = ("<handoffs-dir>", "<TS>-handoff-<topic>", "Prior session: <UUID>")
REARM_RE = re.compile(r"^Re-arm (?P<i>\d+) of (?P<n>\d+) — (?P<lines>\d+) lines:$")
USERINFO_RE = re.compile(r"(?<=://)[^/\s]+@")
OPAQUE_USERINFO_RE = re.compile(r"(?<=://)[^/:\s]+@")
LAUNCH_RE = re.compile(r"\bclaude\b[^\n]*\s--bg\b")
LAUNCH_NAME_RE = re.compile(r"--name[= ]+[\"']?(continue-[\w.-]+)")
LAUNCH_ID_RE = re.compile(r"backgrounded\W+([0-9a-f]{6,})\b")
RUNNING_STATES = {"working", "blocked"}
ENDED_STATES = {"failed", "stopped"}
SKIP_DIRS = {".git", "node_modules"}


@dataclass
class Candidate:
    transcript: Path
    time: str
    cwd: str
    regions: list[tuple[str, str]]
    directive: str = ""
    stamp: str = ""
    topic: str = ""
    origin: str = ""
    rearms: list[str] = field(default_factory=list[str])
    rearms_expected: int = 0
    path: str = ""
    matches: list[str] = field(default_factory=list[str])
    delivery: str = ""
    delivered: bool = False

    @property
    def file(self) -> str:
        """The handoff file, without the standing-rules file a role chain's directive reads first."""
        return self.directive.rsplit(STANDING_THEN, 1)[-1]


@dataclass
class Launch:
    name: str
    payload: str
    tool_id: str
    short_id: str = ""


def region_kind(line: str) -> str:
    if line.startswith("Type `/goal `"):
        return "goal"
    if line.startswith(("`/clear`, then copy", "Run `/clear`, then paste")):
        return "resume"
    return ""


def region_end(lines: list[str], start: int) -> int | None:
    """Index of the line closing the rail or fence opened at `start`."""
    opened = lines[start].strip()
    if RAIL_RE.match(opened):
        closes = RAIL_RE.match
    elif opened.startswith("```"):
        ticks = len(opened) - len(opened.lstrip("`"))
        closes = re.compile(rf"^`{{{ticks},}}$").match
    else:
        return None
    return next(
        (i for i in range(start + 1, len(lines)) if closes(lines[i].strip())), None
    )


def regions_of(lines: list[str]) -> tuple[list[tuple[str, str]], int]:
    """The prompt regions in emitted order, and the index after the last one."""
    found: list[tuple[str, str]] = []
    kind, at, after = "", 0, 0
    while at < len(lines):
        line = lines[at].strip()
        end = region_end(lines, at) if kind else None
        if end is not None:
            found.append((kind, "\n".join(lines[at + 1 : end]).strip("\n")))
            kind, at, after = "", end + 1, end + 1
            continue
        if region_kind(line):
            kind = region_kind(line)
        elif line:
            kind = ""
        at += 1
    return found, after


def rearms_of(lines: list[str]) -> tuple[list[str], int]:
    """Re-arm entries read by their line count, so prompt text never ends an entry."""
    entries: list[str] = []
    expected = at = 0
    while at < len(lines):
        header = REARM_RE.match(lines[at].strip())
        at += 1
        if header is None:
            continue
        expected = int(header["n"])
        size = int(header["lines"])
        entries.append("\n".join(lines[at : at + size]))
        if at + size > len(lines):
            entries[-1] += "\n(cut short: the transcript ends inside this entry)"
        at += size
    return entries, expected


def candidate_in(text: str, record: Record, transcript: Path) -> Candidate | None:
    lines = text.split("\n")
    regions, after = regions_of(lines)
    resume = next((body for kind, body in regions if kind == "resume"), None)
    directive = DIRECTIVE_RE.search(text if resume is None else resume)
    if directive is None and (
        resume is None or any(token in resume for token in TEMPLATE_TOKENS)
    ):
        return None
    origin = ORIGIN_RE.search(text)
    found = Candidate(
        transcript=transcript,
        time=str(record.get("timestamp") or ""),
        cwd=str(record.get("cwd") or ""),
        regions=regions if resume is not None else [],
        origin=USERINFO_RE.sub("", origin["rest"].strip()) if origin else "",
    )
    if resume is not None:
        found.rearms, found.rearms_expected = rearms_of(lines[after:])
    if directive is not None:
        found.directive = directive["path"]
        found.stamp, found.topic = directive["stamp"], directive["topic"]
    return found


def records_in(value: Any) -> list[Record]:
    items = cast("list[Any]", value if isinstance(value, list) else [value])
    return [cast("Record", item) for item in items if isinstance(item, dict)]


def blocks_of(record: Record) -> list[Record]:
    content = next((m.get("content") for m in records_in(record.get("message"))), None)
    if isinstance(content, str):
        return [{"type": "text", "text": content}]
    return records_in(content)


def json_entries(text: str) -> Iterator[Record]:
    decoder = json.JSONDecoder()
    at = 0
    while (
        at := min(
            (i for i in (text.find("[", at), text.find("{", at)) if i >= 0), default=-1
        )
    ) >= 0:
        try:
            value, at = decoder.raw_decode(text, at)
        except ValueError:
            at += 1
            continue
        yield from records_in(value)


def note_launch_id(launches: list[Launch], record: Record) -> None:
    """Record the short id a launch command printed. A later listing's name proves nothing: names repeat."""
    tool_id = transcript_reader.tool_result_id(record)
    launch = next((x for x in launches if tool_id and x.tool_id == tool_id), None)
    shown = LAUNCH_ID_RE.search(transcript_reader.tool_result_text(record))
    if launch and shown:
        launch.short_id = shown[1]


def read_transcript(path: Path) -> tuple[list[Candidate], list[Launch]]:
    candidates: list[Candidate] = []
    launches: list[Launch] = []
    written = ""
    for record in transcript_reader.iter_records(path):
        if record.get("type") == "user":
            note_launch_id(launches, record)
            continue
        if record.get("type") != "assistant":
            continue
        for block in blocks_of(record):
            text = block.get("text")
            if block.get("type") == "text" and isinstance(text, str):
                found = candidate_in(text, record, path)
                if found is not None:
                    candidates.append(found)
            given = block.get("input")
            if block.get("type") != "tool_use" or not isinstance(given, dict):
                continue
            given = cast("Record", given)
            if block.get("name") == "Write":
                written = str(given.get("content") or "")
            command = str(given.get("command") or "")
            name = LAUNCH_NAME_RE.search(command)
            if name and LAUNCH_RE.search(command):
                launches.append(
                    Launch(name[1], f"{written}\n{command}", str(block.get("id")))
                )
    return candidates, launches


def output_of(program: str, *arguments: str) -> str | None:
    """A read-only command's stdout; None when it is missing or fails."""
    found = shutil.which(program)
    if found is None:
        return None
    try:
        run = subprocess.run(  # noqa: S603 -- resolved git, bash or claude with fixed read-only arguments
            [found, *arguments],
            stdout=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            timeout=60,
            check=True,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return run.stdout


def background_agents() -> dict[str, Record] | None:
    listing = output_of("claude", "agents", "--json", "--all")
    if listing is None:
        return None
    return {str(e["id"]): e for e in json_entries(listing) if e.get("id")}


def resume_body(candidate: Candidate) -> str:
    return next((body for kind, body in candidate.regions if kind == "resume"), "")


def settle_delivery(
    candidate: Candidate, launches: list[Launch], agents: dict[str, Record] | None
) -> None:
    """Match launches by the prompt they carried, never by order or topic slug."""
    key = candidate.directive or resume_body(candidate).strip()
    launch = next((x for x in reversed(launches) if key and key in x.payload), None)
    if launch is None:
        return
    label = f"background launch {launch.name}"
    if not launch.short_id:
        candidate.delivery = (
            f"UNKNOWN: {label}, but its output shows no session id; kept"
        )
        return
    entry = (agents or {}).get(launch.short_id)
    label += f", id {launch.short_id}"
    if entry is None:
        why = (
            "`claude agents` could not be read"
            if agents is None
            else "absent even from --all"
        )
        candidate.delivery = f"UNKNOWN: {label} is {why}, which is not a failure; kept"
        return
    state, status = entry.get("state"), entry.get("status")
    if state == "done":
        candidate.delivery = (
            f"COMPLETED: {label}; read that session's output, do not rerun"
        )
        candidate.delivered = True
    elif state in ENDED_STATES:
        candidate.delivery = (
            f"ENDED ({state}): {label} did not complete; kept as the restart point"
        )
    elif state in RUNNING_STATES or (status and not state):
        candidate.delivery = f"LIVE ({state or status}): {label}; see `claude agents`"
        candidate.delivered = True
    else:
        candidate.delivery = (
            f"UNKNOWN: {label} reports state {state!r}, not one this scan knows; kept"
        )


def git_root(path: str) -> Path | None:
    if not path or not Path(path).is_dir():
        return None
    top = output_of("git", "-C", path, "rev-parse", "--show-toplevel")
    return Path(top.strip()) if top else None


def origin_path(origin: str) -> str:
    legacy = LEGACY_ORIGIN_RE.match(origin)
    if legacy:
        return legacy["path"].strip()
    slots = [a or b for a, b in TWO_SLOT_RE.findall(origin)]
    return slots[1] if len(slots) > 1 else ""


def named_below(root: Path, name: str) -> Iterator[str]:
    for folder, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        if name in files:
            yield (Path(folder) / name).as_posix()


def resolve_path(candidate: Candidate, roots: list[Path]) -> None:
    """Try the path as written, the origin's relative path, then the file name under known git roots."""
    given = Path(candidate.file)
    rooted = given.is_absolute() or re.match(r"^[A-Za-z]:/", candidate.file)
    tries = [given if rooted else Path(candidate.cwd or ".") / given]
    here = git_root(candidate.cwd)
    known = [*roots, *([here] if here and here not in roots else [])]
    relative = origin_path(candidate.origin)
    if relative:
        tries += [root / relative for root in known]
    hit = next((t for t in tries if t.is_file()), None)
    if hit is None:
        found = dict.fromkeys(
            m for root in known for m in named_below(root, given.name)
        )
        candidate.matches = list(found)
        hit = Path(candidate.matches[0]) if len(found) == 1 else None
    candidate.path = hit.as_posix() if hit else ""


def listed_transcripts(args: argparse.Namespace) -> list[Path]:
    lister = PLUGIN_ROOT / "scripts" / "transcript_dirs.sh"
    listed = output_of(
        "bash", str(lister), "--scope", args.scope, "--sources-file", args.sources_file
    )
    if listed is None:
        print("scan_candidates: transcript_dirs.sh failed", file=sys.stderr)
        raise SystemExit(2)
    files = [f for d in listed.splitlines() if d for f in Path(d).glob("*.jsonl")]
    if args.session:
        return [f for f in files if f.stem == args.session]
    files = [f for f in files if f.stem not in args.skip_session]
    return sorted(files, key=lambda f: f.stat().st_mtime, reverse=True)[
        : args.max_transcripts
    ]


def gather(paths: list[Path], roots: list[Path]) -> tuple[list[Candidate], list[str]]:
    kept: dict[tuple[str, str], Candidate] = {}
    unread: list[str] = []
    agents: dict[str, Record] | None = None
    asked = False
    for path in paths:
        try:
            candidates, launches = read_transcript(path)
        except OSError as error:
            unread.append(f"{path}: {error.strerror}")
            continue
        if launches and candidates and not asked:
            agents, asked = background_agents(), True
        for found in candidates:
            settle_delivery(found, launches, agents)
            key = (found.file, "" if found.file else resume_body(found))
            best = kept.get(key)
            if best is None or (bool(found.regions), found.time) > (
                bool(best.regions),
                best.time,
            ):
                kept[key] = found
    ranked = sorted(kept.values(), key=lambda c: c.time, reverse=True)
    for found in ranked:
        if found.directive:
            resolve_path(found, roots)
    ranked.sort(key=lambda c: (c.delivered, bool(c.directive and not c.path)))
    return ranked, unread


def render(number: int, c: Candidate) -> str:
    out = [f"=== candidate {number}: {'file' if c.directive else 'prompt-only'} ==="]
    if c.path:
        out.append(f"path: {c.path}")
    elif c.directive:
        rooted = c.file.startswith("/") or re.match(r"^[A-Za-z]:/", c.file)
        tried = (
            "nothing at this absolute path on this machine"
            if rooted
            else f"the path has no root; tried under cwd {c.cwd or 'unknown'}"
        )
        out.append(f"path: UNRESOLVED: {tried}")
        out += [f"possible match: {m}" for m in c.matches]
    if c.directive:
        out += [
            f"directive: Read @{c.directive}",
            f"topic: {c.topic}",
            f"written: {c.stamp}",
        ]
    if c.origin:
        out.append(f"origin: {c.origin}")
    out += [f"session: {c.transcript.stem}", f"emitted: {c.time}"]
    if c.delivery:
        out.append(f"delivery: {c.delivery}")
    for kind, body in c.regions:
        out += [f"--- {kind} region", body]
    for i, body in enumerate(c.rearms, 1):
        out += [f"--- /loop re-arm {i} of {c.rearms_expected}", body]
    if len(c.rearms) < c.rearms_expected:
        out.append(
            f"re-arm entries missing: {len(c.rearms)} of {c.rearms_expected} found"
        )
    return "\n".join(out)


def main(argv: list[str]) -> int:
    for stream in (sys.stdout, sys.stderr):
        if isinstance(stream, io.TextIOWrapper):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(
        prog="scan_candidates.py", description=(__doc__ or "").splitlines()[0]
    )
    parser.add_argument(
        "--scope", choices=("worktree", "repo", "all"), default="worktree"
    )
    parser.add_argument(
        "--sources-file", default="", help="the transcript_sources_file option"
    )
    parser.add_argument(
        "--session", default="", help="read only this session's transcript"
    )
    parser.add_argument(
        "--skip-session", action="append", default=[], help="a session id to leave out"
    )
    parser.add_argument("--max-transcripts", type=int, default=MAX_TRANSCRIPTS)
    args = parser.parse_args(argv)
    if args.sources_file.startswith("${"):
        args.sources_file = ""
    redactor = redact.load_redactor()
    if redactor.fail_closed:
        print(
            "scan_candidates: the redaction rules did not load; nothing printed",
            file=sys.stderr,
        )
        return 2
    paths = listed_transcripts(args)
    here = git_root(str(Path.cwd()))
    candidates, unread = gather(paths, [here] if here else [])
    for number, found in enumerate(candidates, 1):
        print(redact_keeping_paths(redactor, render(number, found), found))
    for line in unread:
        print(f"unreadable: {line}")
    print(
        f"scanned: {len(paths)} transcripts, scope {args.scope}; {len(candidates)} candidates"
    )
    return 0


def redact_keeping_paths(redactor: Any, text: str, c: Candidate) -> str:
    """Redact text, keeping the home directory only in the candidate's own paths.

    A path is kept when the redactor changes nothing in it but the home directory, so a path that
    holds a secret is redacted like any other text. URL userinfo goes too: a lone token before the
    `@` first, so the host stays readable, then the user name beside a redacted password.
    """
    homes: list[str] = []
    named = c.directive.replace(STANDING_PAGED, "").split(STANDING_THEN)
    for path in {c.path, c.cwd, *named, *c.matches}:
        clean = redactor.redact(path)
        if clean.startswith("~") and clean != path and path.endswith(clean[1:]):
            homes.append(path)
    homes.sort(key=len, reverse=True)
    text = OPAQUE_USERINFO_RE.sub("", text)
    if homes:
        known = "|".join(map(re.escape, homes))
        text = re.sub(
            rf"(?<![\w.~-])(?:{known})(?![\w-])",
            lambda m: f"\x00{homes.index(m[0])}\x00",
            text,
        )
    text = redactor.redact(text)
    for i, path in enumerate(homes):
        text = text.replace(f"\x00{i}\x00", path)
    return USERINFO_RE.sub("<redacted:url-credential>@", text)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
