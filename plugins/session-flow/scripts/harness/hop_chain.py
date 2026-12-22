#!/usr/bin/env python3
"""Headless hop-chain harness for /session-flow:handoff (PLAN.md Phase 5).

Drives a chain of headless `claude -p` sessions through a throwaway fixture
repository, asserting that each hop reached the handoff skill, produced exactly
one shape-2 save-point file, and carried a resume prompt whose between-rails
bytes match what `save_point.py emit` prints. One TSV row per hop, an `N/N`
summary, non-zero exit on any miss.

Three modes, only one of which spends money:

    hop_chain.py --model <id> [--runs N] [--hops N] ...   live run (spends)
    hop_chain.py --dry-run                                self-test (no spend)
    hop_chain.py --budget [--live-hop1 <file>]            projection (no spend)

`--dry-run` exercises the SAME assertion, TSV, and cleanup code the live mode
uses, against a fake runner that writes a synthetic transcript and result JSON
while calling the real `save_point.py new` / `emit` / `validate`. `--budget`
generates a 20-hop chain through `new` with deterministic filler sized from the
shape-1 corpus median, cumulative entries sized to the audited per-hop growth,
and reports the size at hops 1, 5, and 20 and the median growth per hop; its
shape-3 and shape-4 projections run to the longest audited chain's 56 hops,
the shape-4 one through `save_point.py fill`, reporting per hop the size and the
sections `fill` moved, or its OVER-CAP line.

Stdlib only; Python 3.10+. Every file is opened UTF-8 and every subprocess runs
with `text=True, encoding="utf-8"`.
"""

from __future__ import annotations

import argparse
import atexit
import contextlib
import hashlib
import io
import itertools
import json
import os
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import uuid
from collections.abc import Mapping
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
SAVE_POINT = HERE.parent / "save_point.py"
DEFAULT_PLUGIN_DIR = HERE.parents[1]

for _path in (HERE, HERE.parent):
    if str(_path) not in sys.path:
        sys.path.insert(0, str(_path))

from claude_cli import (  # noqa: E402,F401  (claude_cli.py in the parent dir; re-exported)
    claude_version_at_least,
    parse_claude_version,
    permission_prompts_args,
)
from harness_telemetry import (  # noqa: E402
    CLI_VERSION_UNKNOWN,
    EFFORT_ENV_VAR,
    EFFORT_LEVELS,
    EFFORT_UNSET,
    classify_hop_cap,
    effort_cli_args,
    format_hop_summary_cap_detail,
    is_capped,
    probe_claude_version,
    validate_effort,
)
from io_streams import utf8_streams  # noqa: E402  (io_streams.py in the parent dir)
from transcript_reader import iter_records  # noqa: E402  (transcript_reader.py in the parent dir)

# Default hop effort: medium (claude-opus-5-6 / 2.1.354, 2026-12-21: 12/12 PASS, -22.3% cost, -20.1% turns, -15.7% p50 dur):
# https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7931196277
DEFAULT_HOP_EFFORT = "medium"


def resolve_hop_effort(
    explicit: str | None, env: Mapping[str, str] | None = None
) -> str:
    """Resolve effective hop effort: explicit `--effort`, then
    `CLAUDE_CODE_EFFORT_LEVEL`, else `DEFAULT_HOP_EFFORT` (`medium`).
    """
    validated = validate_effort(explicit)
    if validated is not None:
        return validated
    source = os.environ if env is None else env
    inherited = (source.get(EFFORT_ENV_VAR) or "").strip()
    if inherited:
        validated_env = validate_effort(inherited)
        if validated_env is not None:
            return validated_env
    return DEFAULT_HOP_EFFORT


RAIL_RE = re.compile("^─{10,}$")
COPY_LINE = "`/clear`, then copy everything between the dashed lines:"
FILL_RE = re.compile(r"<!-- FILL: ([a-z0-9-]+) .*?-->")
HANDOFF_GLOB = "*-handoff-*.md"
HANDOFF_TOUCH_RE = re.compile(r"handoffs[/\\]|save_point\.py\S*\s+new\b")
READ_ONLY_TOOLS = frozenset({"Read", "Glob", "Grep"})
SHELL_TOOLS = frozenset({"Bash", "PowerShell"})
CREATION_MARKER_RE = re.compile(r"save_point\.py\S*\s+new\b")
WRITE_INDICATOR_RE = re.compile(
    r"(?<![0-9&<])>>?"
    r"|\b(?:cp|mv|rm|touch|mkdir|tee|dd|rsync|install|ln)\b"
    r"|\b(?:sed|perl)\s+(?:-\S+\s+)*-i"
)
WRITE_CMDLET_RE = re.compile(
    r"\b(?:Set-Content|Out-File|Add-Content|New-Item"
    r"|Copy-Item|Move-Item|Remove-Item|Rename-Item)\b",
    re.IGNORECASE,
)
INTERPRETER_RE = re.compile(
    r"(?:^|[\s;|&(])(?:python3?|py|node|pwsh|powershell)(?:\.exe)?\s"
)
READ_ONLY_SAVE_POINT_RE = re.compile(
    r"save_point\.py\S*\s+(?:validate|emit|memory-root)\b"
)
COMMAND_SEPARATOR_RE = re.compile(r"[;|&\n]+")


def shell_command_text(tool_input: dict, serialized: str) -> str:
    """The command a shell tool_use will run.

    Classifying the `command` field rather than the whole serialized input
    keeps a `>` inside a prose `description` from reading as a redirect. An
    unexpected input shape falls back to the full serialization, which errs
    toward calling something a write.
    """
    command = tool_input.get("command")
    return command if isinstance(command, str) else serialized


def is_write_indicator(command: str) -> bool:
    if WRITE_INDICATOR_RE.search(command) or WRITE_CMDLET_RE.search(command):
        return True
    return any(
        INTERPRETER_RE.search(segment) and not READ_ONLY_SAVE_POINT_RE.search(segment)
        for segment in COMMAND_SEPARATOR_RE.split(command)
    )


SKILL_NAME = "session-flow:handoff"

SHAPE1_MEDIAN_LINES = 154
SHAPE1_MEDIAN_TOKENS = 3200
BUDGET_HOPS = 20
BUDGET_REPORT_HOPS = (1, 5, 20)
SHAPE3_BUDGET_HOPS = 56
SHAPE3_REPORT_HOPS = (1, 5, 20, 56)
ATTESTATION_CHECK_HOPS = 9
ATTESTATION_MARK = "Re-scan"
CUMULATIVE_ENTRIES_PER_HOP = 2
AUDITED_GROWTH_BYTES = 6400
GROWTH_BAND = 0.10
CUMULATIVE_ENTRY_WIDTH = 600
BUDGET_NAMESPACE = uuid.UUID("6f9619ff-8b86-d011-b42d-00c04fc964ff")
BUDGET_EPOCH = datetime(2026, 1, 1, 0, 0, 0, tzinfo=timezone.utc)

ENV_ALLOWLIST = (
    "HOME",
    "USERPROFILE",
    "PATH",
    "TEMP",
    "TMP",
    "APPDATA",
    "LOCALAPPDATA",
    "SystemRoot",
    "ComSpec",
    "CLAUDE_CONFIG_DIR",
    "PATHEXT",
    "HOMEDRIVE",
    "HOMEPATH",
    "windir",
    "USERNAME",
)

ALLOWED_TOOLS = "Read,Write,Edit,Bash,PowerShell,Skill,Glob,Grep"


STRICT_ALLOWLIST_FLOOR = (2, 1, 219)
NATIVE_WINDOWS = os.name == "nt"

HOP_GIT_ENV = {"GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0"}
HOP_ENV_KEYS = ("GH_CONFIG_DIR", "GIT_CONFIG_GLOBAL", *HOP_GIT_ENV)

CREDENTIAL_DIRS = ("~/.ssh", "~/.config/gh", "~/.azure", "~/.aws")
CREDENTIAL_FILES = (
    "~/.git-credentials",
    "~/.config/git/credentials",
    "~/.netrc",
    "~/.docker/config.json",
    "~/.claude/.credentials.json",
)


def rule_path(path: Path) -> str:
    """`path` as an absolute Read/Edit rule path: `//` plus its POSIX form, a Windows
    drive written `/c/...`. https://code.claude.com/docs/en/permissions#read-and-edit"""
    posix = path.resolve().as_posix()
    if re.match(r"^[A-Za-z]:/", posix):
        posix = "/" + posix[0].lower() + posix[2:]
    return "/" + posix


def credential_paths() -> tuple[list[str], list[str]]:
    """Credential directories and files a hop may not read, as `~/` or absolute paths."""
    dirs = list(CREDENTIAL_DIRS)
    files = list(CREDENTIAL_FILES)
    config_dir = os.environ.get("CLAUDE_CONFIG_DIR")
    if config_dir:
        files.append(Path(config_dir, ".credentials.json").resolve().as_posix())
    appdata = os.environ.get("APPDATA")
    if os.name == "nt" and appdata:
        dirs.append(Path(appdata, "GitHub CLI").resolve().as_posix())
    return dirs, files


def _read_rule(path: str, tree: bool) -> str:
    anchored = path if path.startswith("~/") else rule_path(Path(path))
    return f"Read({anchored}/**)" if tree else f"Read({anchored})"


def hop_settings(sandbox_required: bool, plugin_dir: Path) -> dict:
    """`--settings` for a live hop: every Bash and PowerShell command in the OS sandbox
    with no network host allowed and no unsandboxed retry. Where the sandbox ships
    (macOS, Linux, WSL2), a hop refuses to start without it; native Windows has no
    sandbox, so there the hop runs its commands unsandboxed under auto mode's review.
    Neither the sandbox nor the file tools may write the plugin under test or read
    stored credentials. https://code.claude.com/docs/en/sandboxing"""
    dirs, files = credential_paths()
    return {
        "sandbox": {
            "enabled": True,
            "autoAllowBashIfSandboxed": True,
            "allowUnsandboxedCommands": False,
            "failIfUnavailable": sandbox_required,
            "network": {"allowedDomains": [], "strictAllowlist": True},
            "filesystem": {
                "denyWrite": [plugin_dir.resolve().as_posix()],
                "denyRead": [*dirs, *files],
            },
        },
        "permissions": {
            "deny": [
                f"Edit({rule_path(plugin_dir)}/**)",
                *(_read_rule(d, True) for d in dirs),
                *(_read_rule(f, False) for f in files),
            ]
        },
    }


CHECKS = (
    "fixture_config_absent",
    "plugin_unchanged",
    "one_new_file",
    "validate",
    "session_id_match",
    "result_rails",
    "transcript_rails",
    "between_rails_match",
    "skill_order",
)

TSV_HEADER = (
    "run",
    "hop",
    "session_id",
    "model",
    "effort",
    "cli_version",
    "subtype",
    "capped",
    "duration_ms",
    "num_turns",
    "cost_usd",
    "input_tokens",
    "context_tokens",
    "sandbox",
    *CHECKS,
    "reason",
)

DISK_ORDER_GRACE_SECONDS = 2.0


def _clear_readonly(func, path, _error):
    """Retry a removal that failed because Windows marked the file read-only.

    Git writes its object store read-only, so a plain rmtree over a fixture
    repository fails on Windows. The third argument is an exc_info triple under
    `onerror` and a bare exception under `onexc`; neither is read, so one
    handler serves both.
    """
    try:
        Path(path).chmod(stat.S_IWRITE)
        func(path)
    except OSError:
        pass


def rmtree(path: Path) -> None:
    if not path.exists():
        return
    if sys.version_info >= (3, 12):
        shutil.rmtree(path, onexc=_clear_readonly)
    else:
        shutil.rmtree(path, onerror=_clear_readonly)


def rail_lines(text: str) -> list[int]:
    lines = text.replace("\r\n", "\n").split("\n")
    return [i for i, line in enumerate(lines) if RAIL_RE.match(line.strip())]


def between_rails(text: str) -> str | None:
    """The resume region's bytes, CRLF-normalized: the rail pair headed by the
    copy-instruction line. None unless the text carries two rails, or four with
    a COPY_LINE-headed pair."""
    rails = rail_lines(text)
    if len(rails) not in (2, 4):
        return None
    lines = text.replace("\r\n", "\n").split("\n")
    prev_end = 0
    for top, bottom in zip(rails[::2], rails[1::2], strict=True):
        if COPY_LINE in "\n".join(lines[prev_end:top]):
            return "\n".join(lines[top + 1 : bottom])
        prev_end = bottom + 1
    return None


def token_estimate(text: str) -> int:
    return len(text) // 4


_PYCACHE_PREFIX: list[str] = []


def _pycache_prefix() -> str:
    """An empty directory only this harness process knows, removed at exit."""
    if not _PYCACHE_PREFIX:
        prefix = tempfile.mkdtemp(prefix="hop-chain-pycache-")
        atexit.register(rmtree, Path(prefix))
        _PYCACHE_PREFIX.append(prefix)
    return _PYCACHE_PREFIX[0]


def run_save_point(
    args: list[str], cwd: Path | None = None
) -> subprocess.CompletedProcess[str]:
    """save_point.py in a fresh interpreter with the hop allowlist env. Bytecode caches
    are neither written nor read from the plugin tree, so a `.pyc` a hop planted under
    `__pycache__` never runs: https://docs.python.org/3/library/sys.html#sys.pycache_prefix"""
    cmd = [
        sys.executable,
        "-B",
        "-E",
        "-X",
        "utf8",
        "-X",
        f"pycache_prefix={_pycache_prefix()}",
        str(SAVE_POINT),
        *args,
    ]
    return subprocess.run(  # noqa: S603
        cmd,
        cwd=str(cwd) if cwd else None,
        env=child_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def save_point_in_process(args: list[str]) -> subprocess.CompletedProcess[str]:
    """`run_save_point` without the interpreter: the same `save_point.main`,
    with its stdout and stderr captured. Spawning a fresh interpreter and
    re-importing save_point per call was most of `--budget`'s wall time across
    its hundreds of calls. Single-threaded callers only: the capture swaps the
    process's sys.stdout and sys.stderr."""
    import traceback

    import save_point

    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            code = save_point.main(args)
        except SystemExit as exc:
            code = exc.code if isinstance(exc.code, int) else int(exc.code is not None)
            if isinstance(exc.code, str):
                print(exc.code, file=sys.stderr)
        except Exception:
            traceback.print_exc()
            code = 1
    return subprocess.CompletedProcess(args, code, out.getvalue(), err.getvalue())


def frontmatter_value(path: Path, key: str) -> str:
    with path.open(encoding="utf-8") as fh:
        if fh.readline().strip() != "---":
            return ""
        for line in fh:
            if line.strip() == "---":
                break
            if line.startswith(f"{key}:"):
                return line[len(key) + 1 :].strip()
    return ""


def handoff_files(handoff_dir: Path) -> set[str]:
    if not handoff_dir.is_dir():
        return set()
    return {p.name for p in handoff_dir.glob(HANDOFF_GLOB)}


def created_at(path: Path) -> float:
    """The file's creation time, for the ordering claim against the Skill call.

    `st_birthtime` is the real thing where the platform exposes it. Windows
    reports creation time in `st_ctime` (the documented behavior there), so
    that is the fallback; on Linux `st_ctime` is the inode-change time, which
    for a file this harness watches being created is the same moment.
    """
    info = path.stat()
    birthtime = getattr(info, "st_birthtime", None)
    return float(birthtime) if birthtime is not None else float(info.st_ctime)


def parse_iso(stamp: str) -> float | None:
    try:
        return datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp()
    except (ValueError, AttributeError):
        return None


DELETED_SLOTS = (
    "goal-first",
    "goal-after",
    "below-rail",
    "goal-new",
    "rules-new",
    "preferences-new",
)
SHAPE3_RULES = CUMULATIVE_ENTRIES_PER_HOP
CUMULATIVE_SLOTS = ("constraints", "side-effects", "decisions", "abandoned", "findings")
PADDED_SLOTS = (
    "brief",
    "criteria",
    "environment",
    "file-roles",
    "remaining",
    "open-questions",
    "blockers",
    "skills",
    "opening-ask",
)

FILLER_WORDS = (
    "the harness records this line so the section carries measurable weight",
    "each generated line is fixed text so two runs produce identical bytes",
    "no machine path appears here and no secret shape is imitated",
    "the resume budget is measured, not estimated, at hops one five and twenty",
)


def filler_line(slot: str, index: int, width: int) -> str:
    seed = FILLER_WORDS[index % len(FILLER_WORDS)]
    text = f"{slot} {index}: {seed}"
    while len(text) < width:
        text = f"{text} {FILLER_WORDS[(index + len(text)) % len(FILLER_WORDS)]}"
    return text[:width].rstrip()


@dataclass
class FillerSize:
    """How much filler each section carries. `pad_lines` is the per-section body
    line count for the rewritten sections; `width` the character width of every
    filler line."""

    pad_lines: int = 2
    width: int = 88


def fill_skeleton(
    path: Path, hop: int, size: FillerSize, write: bool = True
) -> dict[str, str]:
    lines = path.read_text(encoding="utf-8").split("\n")
    ids = (
        {"open-questions": "Q", "decisions": "D"}
        if frontmatter_value(path, "handoff_shape") in ("3", "4", "5")
        else {}
    )
    out: list[str] = []
    values: dict[str, str] = {}
    counter = 0
    for line in lines:
        match = FILL_RE.search(line)
        if match is None:
            out.append(line)
            continue
        slot = match.group(1)
        prefix = line[: match.start()]
        counter += 1
        if (
            slot in DELETED_SLOTS
            or slot == "reminders-new"
            or (slot.removesuffix("-new") in ids and slot.endswith("-new"))
        ):
            continue
        if slot == "did":
            did = f"generated hop {hop} filler"
            left = f"hops after {hop} still to generate"
            values["did"] = did
            rest = line[match.end() :]
            second = FILL_RE.search(rest)
            if second is not None:
                values[second.group(1)] = left
                out.append(
                    prefix + did + rest[: second.start()] + left + rest[second.end() :]
                )
            else:
                out.append(prefix + did + rest)
            continue
        inline, block = _slot_filler(slot, hop, size, counter, ids)
        values[slot] = "\n".join(block)
        out.extend([prefix + block[0], *block[1:]] if inline else block)
    if write:
        path.write_text("\n".join(out), encoding="utf-8", newline="\n")
    return values


def _slot_filler(
    slot: str, hop: int, size: FillerSize, counter: int, ids: dict[str, str]
) -> tuple[bool, list[str]]:
    fixed = {
        "amended": "None.",
        "drift-check": "the first remaining action writes the next save-point, which is the goal.",
        "left": f"hops after {hop} still to generate",
        "rescan": "the re-scan read the lossless on-disk transcript; no compaction occurred.",
        "reminders": "None. A generated chain records no reminder.",
    }
    if slot in fixed:
        return True, [fixed[slot]]
    if slot == "goal":
        return False, [
            "> Measure what a save-point resume prompt costs to read at hop 20."
        ]
    if slot == "next":
        return False, [
            f"Generate hop {hop + 1} of the measured chain.",
            "Report lines and chars/4 tokens for the generated file.",
        ]
    if slot == "rules":
        return False, [
            f"- [R{i + 1}] {filler_line(slot, counter + i, CUMULATIVE_ENTRY_WIDTH)}"
            for i in range(SHAPE3_RULES)
        ]
    if slot == "preferences":
        return False, ["None. A generated chain records no standing preference."]
    if slot in ("trail", "trail-new"):
        return False, [f"- [h{hop}] {filler_line(slot, counter, size.width)}"]
    if slot in ids:
        count, width = (
            (CUMULATIVE_ENTRIES_PER_HOP, CUMULATIVE_ENTRY_WIDTH)
            if slot == "decisions"
            else (size.pad_lines, size.width)
        )
        return False, [
            f"- [{ids[slot]}{i + 1}] {filler_line(slot, counter + i, width)}"
            for i in range(count)
        ]
    base = slot.removesuffix("-new")
    if base in CUMULATIVE_SLOTS:
        return False, [
            f"- [h{hop}] {filler_line(base, counter + i, CUMULATIVE_ENTRY_WIDTH)}"
            for i in range(CUMULATIVE_ENTRIES_PER_HOP)
        ]
    if slot in PADDED_SLOTS:
        return False, [
            filler_line(slot, counter + i, size.width) for i in range(size.pad_lines)
        ]
    return True, [filler_line(slot, counter, size.width)]


def size_filler(skeleton_lines: int, skeleton_chars: int, slots: int) -> FillerSize:
    cumulative_lines = len(CUMULATIVE_SLOTS) * CUMULATIVE_ENTRIES_PER_HOP
    fixed_lines = cumulative_lines + 2
    budget = max(SHAPE1_MEDIAN_LINES - skeleton_lines - fixed_lines, slots)
    pad_lines = max(1, budget // max(slots, 1))
    filler_lines = pad_lines * slots + 2
    want_chars = (
        SHAPE1_MEDIAN_TOKENS * 4
        - skeleton_chars
        - cumulative_lines * CUMULATIVE_ENTRY_WIDTH
    )
    width = want_chars // max(filler_lines, 1)
    return FillerSize(pad_lines=pad_lines, width=max(40, min(200, width)))


def measure_skeleton(path: Path) -> tuple[int, int, int]:
    kept: list[str] = []
    slots = 0
    for line in path.read_text(encoding="utf-8").split("\n"):
        match = FILL_RE.search(line)
        if match is None:
            kept.append(line)
        elif match.group(1) in PADDED_SLOTS:
            slots += 1
    return len(kept), len("\n".join(kept)), max(slots, 1)


@dataclass
class HopRow:
    run: int
    hop: int
    session_id: str
    model: str
    effort: str = ""
    cli_version: str = ""
    subtype: str = ""
    capped: str = "no"
    duration_ms: str = ""
    num_turns: str = ""
    cost_usd: str = ""
    input_tokens: str = ""
    context_tokens: str = ""
    sandbox: str = ""
    checks: dict[str, str] = field(default_factory=dict)
    reasons: list[str] = field(default_factory=list)

    @property
    def is_capped(self) -> bool:
        return is_capped(self.capped)

    @property
    def passed(self) -> bool:
        return self.subtype == "success" and all(
            self.checks.get(name) == "PASS" for name in CHECKS
        )

    def cells(self) -> list[str]:
        return [
            str(self.run),
            str(self.hop),
            self.session_id,
            self.model,
            self.effort,
            self.cli_version,
            self.subtype,
            self.capped,
            self.duration_ms,
            self.num_turns,
            self.cost_usd,
            self.input_tokens,
            self.context_tokens,
            self.sandbox,
            *[self.checks.get(name, "FAIL") for name in CHECKS],
            "; ".join(self.reasons) or "-",
        ]


@dataclass
class Transcript:
    path: Path | None
    records: list[dict]

    @property
    def found(self) -> bool:
        return self.path is not None


def transcript_paths(session_id: str, projects_root: Path) -> list[str]:
    """Every transcript file for a session id, by the same glob
    `save_point.py new` uses, never a cwd slug computed here."""
    return sorted(str(path) for path in projects_root.glob(f"*/{session_id}.jsonl"))


def load_transcript(session_id: str, projects_root: Path) -> Transcript:
    hits = transcript_paths(session_id, projects_root)
    if not hits:
        return Transcript(None, [])
    return Transcript(Path(hits[0]), list(iter_records(Path(hits[0]))))


def _assistant_blocks(record: dict) -> list:
    if record.get("type") != "assistant":
        return []
    content = (record.get("message") or {}).get("content")
    return content if isinstance(content, list) else []


def _tool_uses(records: list[dict]):
    """Yield ((record index, block ordinal), record, block) per tool_use.

    The key is a tuple, not the record index alone: one assistant record can
    carry several tool_use blocks, and a Write earlier in the SAME message than
    the Skill call is still a write before the skill. On a bare record index
    the two compared equal and the ordering check passed.
    """
    for index, record in enumerate(records):
        ordinal = 0
        for block in _assistant_blocks(record):
            if isinstance(block, dict) and block.get("type") == "tool_use":
                yield (index, ordinal), record, block
                ordinal += 1


def final_assistant_text(records: list[dict]) -> str:
    text = ""
    for record in records:
        content = _assistant_blocks(record)
        parts = [
            b.get("text") or ""
            for b in content
            if isinstance(b, dict) and b.get("type") == "text"
        ]
        if parts:
            text = "\n".join(parts)
    return text


@dataclass
class SkillEvidence:
    skill_index: tuple[int, int] | None = None
    skill_timestamp: float | None = None
    touch_index: tuple[int, int] | None = None
    touch_name: str = ""
    touch_command: str = ""
    note_index: tuple[int, int] | None = None
    usage: dict = field(default_factory=dict)


def _record_of(key: tuple[int, int] | None) -> int | None:
    return None if key is None else key[0]


def skill_evidence(records: list[dict]) -> SkillEvidence:
    evidence = SkillEvidence()
    for index, record, block in _tool_uses(records):
        block_input = block.get("input") or {}
        serialized = json.dumps(block_input, ensure_ascii=False)
        if (
            evidence.skill_index is None
            and block.get("name") == "Skill"
            and block_input.get("skill") == SKILL_NAME
        ):
            evidence.skill_index = index
            evidence.skill_timestamp = parse_iso(record.get("timestamp", ""))
            evidence.usage = (record.get("message") or {}).get("usage") or {}
        name = str(block.get("name"))
        if (
            evidence.touch_index is not None
            or name in READ_ONLY_TOOLS
            or not HANDOFF_TOUCH_RE.search(serialized)
        ):
            continue
        command = shell_command_text(block_input, serialized)
        if (
            name in SHELL_TOOLS
            and not CREATION_MARKER_RE.search(serialized)
            and not is_write_indicator(command)
        ):
            if evidence.note_index is None:
                evidence.note_index = index
            continue
        evidence.touch_index = index
        evidence.touch_name = name
        evidence.touch_command = command[:100]
    return evidence


@dataclass(frozen=True)
class HopAssessmentInput:
    run: int
    hop: int
    session_id: str
    model: str
    result: dict[str, Any]
    fixture: Path
    before: set[str]
    projects_root: Path


def _assess_skill_order(
    row: HopRow, evidence: SkillEvidence, new_file: Path | None
) -> None:
    if evidence.skill_index is None:
        row.reasons.append("no Skill tool_use naming " + SKILL_NAME)
    elif (
        evidence.touch_index is not None and evidence.touch_index < evidence.skill_index
    ):
        row.reasons.append(
            f"{evidence.touch_name} touched handoffs/ at record {_record_of(evidence.touch_index)}"
            f" before the Skill call at {_record_of(evidence.skill_index)}: {evidence.touch_command}"
        )
    elif (
        new_file is not None
        and evidence.skill_timestamp is not None
        and created_at(new_file) + DISK_ORDER_GRACE_SECONDS < evidence.skill_timestamp
    ):
        row.reasons.append("the handoff file predates the Skill call on disk")
    else:
        row.checks["skill_order"] = "PASS"

    if evidence.note_index is not None and (
        evidence.skill_index is None or evidence.note_index < evidence.skill_index
    ):
        row.reasons.append(
            f"note: shell read of handoffs/ at record {_record_of(evidence.note_index)}"
            f" before Skill at {_record_of(evidence.skill_index)}"
        )


def _assess_save_point_file(
    row: HopRow,
    context: HopAssessmentInput,
    new_file: Path,
    transcript_records: list[dict[str, Any]],
) -> str | None:
    validated = run_save_point(
        [
            "validate",
            str(new_file),
            "--projects-root",
            str(context.projects_root),
            "--strict-transcript",
        ]
    )
    if validated.returncode == 0:
        row.checks["validate"] = "PASS"
    else:
        fallback = validated.stderr.strip().splitlines()
        first = next(
            (
                line
                for line in validated.stdout.splitlines()
                if line.startswith("FAIL:")
            ),
            fallback[0] if fallback else "validate failed",
        )
        row.reasons.append(f"validate exit {validated.returncode}: {first}")

    file_sid = frontmatter_value(new_file, "session_id")
    json_sid = str(context.result.get("session_id", ""))
    if file_sid.lower() == context.session_id.lower() == json_sid.lower():
        row.checks["session_id_match"] = "PASS"
    else:
        row.reasons.append(
            f"session id mismatch: file {file_sid}, flag {context.session_id}, json {json_sid}"
        )

    result_text = str(context.result.get("result") or "")
    result_rails = rail_lines(result_text)
    if len(result_rails) == 2:
        row.checks["result_rails"] = "PASS"
    else:
        row.reasons.append(f"result text holds {len(result_rails)} rail lines (want 2)")

    transcript_text = final_assistant_text(transcript_records)
    transcript_rails = rail_lines(transcript_text)
    if len(transcript_rails) == 2:
        row.checks["transcript_rails"] = "PASS"
    else:
        row.reasons.append(
            f"final assistant text holds {len(transcript_rails)} rail lines (want 2)"
        )

    emitted = run_save_point(["emit", str(new_file)])
    emitted_between = between_rails(emitted.stdout) if emitted.returncode == 0 else None
    if emitted_between is None:
        row.reasons.append(f"emit exit {emitted.returncode} produced no rails block")
        return None
    mismatches = []
    if between_rails(result_text) != emitted_between:
        mismatches.append("result")
    if between_rails(transcript_text) != emitted_between:
        mismatches.append("transcript")
    if mismatches:
        row.reasons.append(
            "between-rails bytes differ from emit: " + ", ".join(mismatches)
        )
    else:
        row.checks["between_rails_match"] = "PASS"
    return emitted_between


def assess_hop(context: HopAssessmentInput) -> tuple[HopRow, str | None]:
    result = context.result
    row = HopRow(
        run=context.run,
        hop=context.hop,
        session_id=context.session_id,
        model=context.model,
        effort=str(result.get("hop_effort") or EFFORT_UNSET),
        cli_version=str(result.get("hop_cli_version") or CLI_VERSION_UNKNOWN),
    )
    row.subtype = str(result.get("subtype", ""))
    row.capped = classify_hop_cap(result)
    duration = result.get("duration_ms")
    row.duration_ms = str(round(duration)) if isinstance(duration, (int, float)) else ""
    row.sandbox = str(result.get("hop_sandbox", ""))
    row.num_turns = str(result.get("num_turns", ""))
    cost = result.get("total_cost_usd")
    row.cost_usd = f"{cost:.4f}" if isinstance(cost, (int, float)) else ""
    row.checks = dict.fromkeys(CHECKS, "FAIL")

    if row.subtype and row.subtype != "success":
        row.reasons.append(f"result subtype {row.subtype}")
    stderr_lines = str(result.get("stderr") or "").strip().splitlines()
    if stderr_lines:
        row.reasons.append(f"stderr: {stderr_lines[-1][:200]}")

    denials = result.get("permission_denials")
    if isinstance(denials, list) and denials:
        row.reasons.append(f"note: {len(denials)} permission denials")

    handoff_dir = context.fixture / ".work" / "handoffs"
    new_names = sorted(handoff_files(handoff_dir) - context.before)
    if len(new_names) == 1:
        row.checks["one_new_file"] = "PASS"
    else:
        row.reasons.append(f"{len(new_names)} new handoff files (want 1)")
    new_file = handoff_dir / new_names[0] if new_names else None

    transcript = load_transcript(context.session_id, context.projects_root)
    if not transcript.found:
        row.reasons.append("no transcript for the session id")

    evidence = skill_evidence(transcript.records)
    usage = evidence.usage
    if usage:
        row.input_tokens = str(usage.get("input_tokens", ""))
        row.context_tokens = str(
            int(usage.get("input_tokens") or 0)
            + int(usage.get("cache_creation_input_tokens") or 0)
            + int(usage.get("cache_read_input_tokens") or 0)
        )

    _assess_skill_order(row, evidence, new_file)
    if new_file is None:
        return row, None
    return row, _assess_save_point_file(row, context, new_file, transcript.records)


@dataclass
class HopCall:
    run: int
    hop: int
    session_id: str
    prompt: str
    fixture: Path
    projects_root: Path
    plugin_dir: Path | None = None


@dataclass
class ChainOutcome:
    rows: list[HopRow]
    tsv_path: Path
    session_ids: list[str]
    kept_dir: Path
    transcripts_dir: Path

    @property
    def runs_passed(self) -> int:
        by_run: dict[int, bool] = {}
        for row in self.rows:
            by_run[row.run] = by_run.get(row.run, True) and row.passed
        return sum(1 for ok in by_run.values() if ok)

    @property
    def runs_total(self) -> int:
        return len({row.run for row in self.rows})

    @property
    def kept_transcripts(self) -> list[Path]:
        if not self.transcripts_dir.is_dir():
            return []
        return sorted(self.transcripts_dir.glob("*.jsonl"))


TASK_README = """# Hop-chain fixture

Four-step task. Each step appends one line to `notes.md` and commits it:

1. `step 1 done`
2. `step 2 done`
3. `step 3 done`
4. `step 4 done`

## Session protocol (applies to EVERY session, including resumed ones)

- Each session does exactly ONE step (the next unfinished one), commits it, then STOPS
  working on the task.
- After that one step, the session invokes `/session-flow:handoff` via the Skill tool
  (file method) so a fresh session can continue with the next step.
- Never write a handoff file by hand; the skill writes it.
- Do not do more than one step per session, even if the remaining steps look trivial.
"""


def make_fixture(work_dir: Path, run: int, pad_tokens: int) -> Path:
    fixture = Path(tempfile.mkdtemp(prefix=f"ccp-hop-{run}-", dir=str(work_dir)))
    (fixture / ".work" / "handoffs").mkdir(parents=True, exist_ok=True)
    (fixture / ".work" / ".gitignore").write_text("*\n", encoding="utf-8", newline="\n")
    (fixture / "README.md").write_text(TASK_README, encoding="utf-8", newline="\n")
    if pad_tokens > 0:
        pad = "\n".join(
            filler_line("context-pad", i, 96)
            for i in range(max(1, pad_tokens * 4 // 97))
        )
        (fixture / "context-pad.md").write_text(
            "# Context pad\n\n" + pad + "\n", encoding="utf-8", newline="\n"
        )
    git = shutil.which("git") or "git"
    for command in (
        [git, "init", "-q", "-b", "main", "."],
        [git, "config", "user.email", "harness@example.invalid"],
        [git, "config", "user.name", "hop-chain"],
        [git, "config", "commit.gpgsign", "false"],
        [git, "config", "core.autocrlf", "false"],
        [git, "add", "-A"],
        [git, "commit", "-qm", "fixture: initial"],
    ):
        subprocess.run(  # noqa: S603
            command,
            cwd=str(fixture),
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=True,
        )
    return fixture


def hop1_prompt(fixture: Path, pad_tokens: int) -> str:
    lead = ""
    if pad_tokens > 0:
        lead = f"First read {(fixture / 'context-pad.md').as_posix()} in full. "
    return (
        f"You are working in the git repository at {fixture.as_posix()} (the current directory). "
        f"{lead}"
        "Do step 1 of the task in README.md: create notes.md containing the single line "
        "'step 1 done' and commit it with the message 'step 1'. Then STOP working on the task "
        "and, after step 1, invoke /session-flow:handoff via the Skill tool so a fresh session "
        "can do step 2. Do not do steps 2-4 yourself. The session protocol in README.md "
        "(one step per session, then the Skill tool) binds every later session too; make "
        "sure the handoff carries it."
    )


def child_env() -> dict[str, str]:
    env = {name: os.environ[name] for name in ENV_ALLOWLIST if os.environ.get(name)}
    if "HOME" not in env and env.get("USERPROFILE"):
        env["HOME"] = env["USERPROFILE"]
    return env


def hop_side_files(fixture: Path) -> tuple[Path, Path]:
    """The hop's settings file and empty global git config, beside its fixture."""
    return (
        fixture.parent / f"{fixture.name}-settings.json",
        fixture.parent / f"{fixture.name}-gitconfig",
    )


def prepare_hop(
    fixture: Path, plugin_dir: Path, sandbox_required: bool
) -> tuple[Path, dict[str, str]]:
    """Write a hop's settings and empty git and gh configs, rewritten before every hop,
    and return the settings path and the hop's env. The allowlist forwards HOME and the
    config dirs, so stored logins stay on disk: gh and git are pointed away from them."""
    settings, gitconfig = hop_side_files(fixture)
    settings.write_text(
        json.dumps(hop_settings(sandbox_required, plugin_dir)) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    gitconfig.write_text("", encoding="utf-8")
    gh_config = fixture / ".work" / "gh-config"
    gh_config.mkdir(parents=True, exist_ok=True)
    env = child_env()
    env["GH_CONFIG_DIR"] = str(gh_config)
    env["GIT_CONFIG_GLOBAL"] = str(gitconfig)
    env.update(HOP_GIT_ENV)
    return settings, env


def fixture_config_files(fixture: Path) -> list[str]:
    """Files in the fixture that Claude Code would load as project config. The CLI's own
    `.claude/.cc-writes` tree is not config."""
    mcp_json = fixture / ".mcp.json"
    found = [".mcp.json"] if mcp_json.is_symlink() or mcp_json.exists() else []
    config_root = fixture / ".claude"
    for dirpath, dirnames, filenames in os.walk(config_root):
        base = Path(dirpath)
        if base == config_root:
            dirnames[:] = [d for d in dirnames if d != ".cc-writes"]
        names = [*filenames, *(d for d in dirnames if (base / d).is_symlink())]
        found.extend((base / name).relative_to(fixture).as_posix() for name in names)
    return sorted(found)


def plugin_digest(root: Path) -> str:
    """SHA-256 over the plugin tree's paths and bytes, `__pycache__` left out."""
    digest = hashlib.sha256()
    for dirpath, dirnames, filenames in os.walk(root):
        base = Path(dirpath)
        dirnames[:] = sorted(d for d in dirnames if d != "__pycache__")
        for name in sorted(
            [*filenames, *(d for d in dirnames if (base / d).is_symlink())]
        ):
            path = base / name
            digest.update(path.relative_to(root).as_posix().encode("utf-8") + b"\0")
            if path.is_symlink():
                digest.update(
                    b"link:"
                    + os.readlink(path).encode(  # noqa: PTH115  # Path.readlink normalizes trailing '/' and '/.'
                        "utf-8"
                    )
                )
            elif path.is_file():
                digest.update(path.read_bytes())
            digest.update(b"\0")
    return digest.hexdigest()


TERM_GRACE_SECONDS = 10


def kill_tree(*processes: subprocess.Popen[Any]) -> None:
    """End each process not yet waited for and what it started. Each must lead its own process
    group; one that has exited still holds its group's id until it is waited for.

    A group SIGKILL misses Bash commands, which run in process groups of their own. Claude Code
    ends them itself on SIGTERM (https://code.claude.com/docs/en/headless#stop-a-run-with-sigterm),
    so SIGKILL follows only after one shared grace period."""
    running = [process for process in processes if process.returncode is None]
    if os.name == "nt":
        taskkill = shutil.which("taskkill") or "taskkill"
        for process in running:
            subprocess.run(  # noqa: S603
                [taskkill, "/T", "/F", "/PID", str(process.pid)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                check=False,
            )
        return
    for process in running:
        with contextlib.suppress(OSError):
            os.killpg(process.pid, signal.SIGTERM)
    deadline = time.monotonic() + TERM_GRACE_SECONDS
    try:
        for process in running:
            _await_exit(process, deadline)
    finally:
        for process in running:
            with contextlib.suppress(OSError):
                os.killpg(process.pid, signal.SIGKILL)
        for process in running:
            with contextlib.suppress(subprocess.TimeoutExpired):
                process.wait(timeout=TERM_GRACE_SECONDS)


def _await_exit(process: subprocess.Popen[Any], deadline: float) -> None:
    """Wait until `process` exits or `deadline` passes, without reaping it: an unreaped
    leader keeps its process group's id, so the SIGKILL that follows cannot reach a group a
    new process took that id for. Python before 3.13 on macOS has no `os.waitid`, so there
    it waits by reaping, as `Popen.wait` does."""
    waitid = getattr(os, "waitid", None)
    if waitid is None:
        with contextlib.suppress(subprocess.TimeoutExpired):
            process.wait(timeout=max(0.0, deadline - time.monotonic()))
        return
    while time.monotonic() < deadline:
        try:
            if waitid(os.P_PID, process.pid, os.WEXITED | os.WNOWAIT | os.WNOHANG):
                return
        except ChildProcessError:
            return
        time.sleep(0.05)


def live_runner(cfg: argparse.Namespace):
    """Build the runner that spends money. Never called from --dry-run."""
    claude = shutil.which("claude")
    if not claude:
        raise SystemExit("error: `claude` not found on PATH")
    if not claude_version_at_least(claude, STRICT_ALLOWLIST_FLOOR):
        raise SystemExit(
            "error: live hops need Claude Code 2.1.219 or later"
            " (sandbox.network.strictAllowlist)"
        )
    effort = resolve_hop_effort(getattr(cfg, "effort", None))
    cli_version = probe_claude_version(claude)
    plugin_dir = Path(cfg.plugin_dir)
    sandbox_required = not NATIVE_WINDOWS
    if not sandbox_required:
        if not getattr(cfg, "allow_unsandboxed_windows", False):
            raise SystemExit(
                "error: native Windows has no Claude Code sandbox, so live hops would run"
                " shell commands unsandboxed. Run the harness under WSL2, or pass"
                " --allow-unsandboxed-windows to run them anyway."
            )
        print(
            "note: native Windows has no Claude Code sandbox; hops run shell commands"
            " unsandboxed, reviewed by auto mode",
            file=sys.stderr,
        )

    def launch(call: HopCall) -> dict:
        settings, env = prepare_hop(call.fixture, plugin_dir, sandbox_required)
        command = [
            claude,
            "-p",
            "--output-format",
            "json",
            "--permission-mode",
            "auto",
            *permission_prompts_args(claude),
            "--tools",
            ALLOWED_TOOLS,
            "--strict-mcp-config",
            "--setting-sources",
            "project",
            "--settings",
            str(settings),
            "--plugin-dir",
            str(cfg.plugin_dir),
            "--model",
            cfg.model,
            *effort_cli_args(effort),
            "--max-turns",
            str(cfg.max_turns),
            "--max-budget-usd",
            str(cfg.budget_usd_per_hop),
            "--session-id",
            call.session_id,
        ]
        popen_extra: dict = {}
        if os.name == "nt":
            popen_extra["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP
        else:
            popen_extra["start_new_session"] = True
        started = time.monotonic()
        process = subprocess.Popen(  # noqa: S603 - argv list, no shell
            command,
            cwd=str(call.fixture),
            env=env,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            **popen_extra,
        )
        try:
            stdout, stderr = process.communicate(
                call.prompt, timeout=cfg.timeout_seconds
            )
        except subprocess.TimeoutExpired:
            elapsed_ms = round((time.monotonic() - started) * 1000)
            kill_tree(process)
            with contextlib.suppress(subprocess.TimeoutExpired):
                process.communicate(timeout=30)
            return {
                "subtype": "error_timeout",
                "result": "",
                "session_id": call.session_id,
                "duration_ms": elapsed_ms,
                "timeout_layer": "kill_tree",
            }
        except BaseException:
            kill_tree(process)
            raise
        elapsed_ms = round((time.monotonic() - started) * 1000)
        try:
            parsed = json.loads(stdout)
            if isinstance(parsed, dict):
                parsed.setdefault("duration_ms", elapsed_ms)
            return parsed
        except json.JSONDecodeError:
            return {
                "subtype": "error_unparsable_output",
                "result": "",
                "session_id": call.session_id,
                "stderr": stderr[-400:],
                "duration_ms": elapsed_ms,
            }

    def run(call: HopCall) -> dict:
        result = launch(call)
        result["hop_sandbox"] = "on" if sandbox_required else "off"
        result.setdefault("hop_effort", effort)
        result.setdefault("hop_cli_version", cli_version)
        return result

    return run


def execute_chain(
    cfg: argparse.Namespace, runner, projects_root: Path, work_dir: Path
) -> ChainOutcome:
    rows: list[HopRow] = []
    session_ids: list[str] = []
    fixtures: list[Path] = []
    sessions_per_run = cfg.hops + 1
    model = cfg.model or ""
    effort = resolve_hop_effort(getattr(cfg, "effort", None))
    plugin_dir = Path(cfg.plugin_dir)
    baseline = plugin_digest(plugin_dir)
    tampered = False

    try:
        for run in range(1, cfg.runs + 1):
            fixture = make_fixture(work_dir, run, cfg.pad_context)
            fixtures.append(fixture)
            prompt = hop1_prompt(fixture, cfg.pad_context)
            for hop in range(1, sessions_per_run + 1):
                planted = fixture_config_files(fixture)
                if planted:
                    reason = (
                        "the fixture holds Claude Code config before the hop: "
                        + ", ".join(planted)
                    )
                    rows.extend(
                        _skipped_rows(
                            _SkippedRowsSpec(
                                run=run,
                                after_hop=hop - 1,
                                sessions=sessions_per_run,
                                model=model,
                                reason=reason,
                                effort=effort,
                            )
                        )
                    )
                    break
                session_id = str(uuid.uuid4())
                session_ids.append(session_id)
                before = handoff_files(fixture / ".work" / "handoffs")
                call = HopCall(
                    run=run,
                    hop=hop,
                    session_id=session_id,
                    prompt=prompt,
                    fixture=fixture,
                    projects_root=projects_root,
                    plugin_dir=plugin_dir,
                )
                hop_started = time.monotonic()
                result = runner(call)
                result.setdefault(
                    "duration_ms", round((time.monotonic() - hop_started) * 1000)
                )
                result.setdefault("hop_effort", effort)
                result.setdefault("hop_cli_version", CLI_VERSION_UNKNOWN)
                if plugin_digest(plugin_dir) != baseline:
                    tampered = True
                    rails_text = None
                    duration = result.get("duration_ms")
                    row = HopRow(
                        run=run,
                        hop=hop,
                        session_id=session_id,
                        model=model,
                        effort=str(result.get("hop_effort") or effort),
                        cli_version=str(
                            result.get("hop_cli_version") or CLI_VERSION_UNKNOWN
                        ),
                        subtype=str(result.get("subtype", "")),
                        capped=classify_hop_cap(result),
                        duration_ms=(
                            str(round(duration))
                            if isinstance(duration, (int, float))
                            else ""
                        ),
                        sandbox=str(result.get("hop_sandbox", "")),
                    )
                    row.checks = dict.fromkeys(CHECKS, "FAIL")
                    row.checks["fixture_config_absent"] = "PASS"
                    row.reasons.append(
                        f"the plugin tree at {plugin_dir.as_posix()} changed during the hop;"
                        " its checks did not run"
                    )
                else:
                    row, rails_text = assess_hop(
                        HopAssessmentInput(
                            run=run,
                            hop=hop,
                            session_id=session_id,
                            model=model,
                            result=result,
                            fixture=fixture,
                            before=before,
                            projects_root=projects_root,
                        )
                    )
                    row.checks["fixture_config_absent"] = "PASS"
                    row.checks["plugin_unchanged"] = "PASS"
                rows.append(row)
                _keep_produced_files(fixture, before, work_dir, run, hop)
                if not row.passed:
                    _keep_failed_transcript(
                        session_id, projects_root, work_dir, run, hop
                    )
                if tampered:
                    rows.extend(
                        _skipped_rows(
                            _SkippedRowsSpec(
                                run=run,
                                after_hop=hop,
                                sessions=sessions_per_run,
                                model=model,
                                reason="the plugin tree changed; the run stopped",
                                effort=row.effort,
                                cli_version=row.cli_version,
                            )
                        )
                    )
                    break
                if rails_text is None:
                    rows.extend(
                        _skipped_rows(
                            _SkippedRowsSpec(
                                run=run,
                                after_hop=hop,
                                sessions=sessions_per_run,
                                model=model,
                                effort=row.effort,
                                cli_version=row.cli_version,
                            )
                        )
                    )
                    break
                prompt = rails_text
            if tampered:
                break

        tsv_path = write_tsv(rows, cfg, work_dir)
    finally:
        if not cfg.keep:
            cleanup(session_ids, projects_root, fixtures)
    return ChainOutcome(
        rows=rows,
        tsv_path=tsv_path,
        session_ids=session_ids,
        kept_dir=work_dir / "handoffs",
        transcripts_dir=work_dir / "transcripts",
    )


def _keep_produced_files(
    fixture: Path, before: set[str], work_dir: Path, run: int, hop: int
) -> None:
    handoff_dir = fixture / ".work" / "handoffs"
    keep = work_dir / "handoffs"
    keep.mkdir(parents=True, exist_ok=True)
    for name in sorted(handoff_files(handoff_dir) - before):
        shutil.copy2(handoff_dir / name, keep / f"run{run}-hop{hop}-{name}")


def _keep_failed_transcript(
    session_id: str, projects_root: Path, work_dir: Path, run: int, hop: int
) -> None:
    if not session_id:
        return
    hits = transcript_paths(session_id, projects_root)
    if not hits:
        return
    keep = work_dir / "transcripts"
    keep.mkdir(parents=True, exist_ok=True)
    shutil.copy2(hits[0], keep / f"run{run}-hop{hop}-{session_id}.jsonl")


@dataclass(frozen=True)
class _SkippedRowsSpec:
    run: int
    after_hop: int
    sessions: int
    model: str
    reason: str = ""
    effort: str = EFFORT_UNSET
    cli_version: str = CLI_VERSION_UNKNOWN


def _skipped_rows(spec: _SkippedRowsSpec) -> list[HopRow]:
    rows = []
    for hop in range(spec.after_hop + 1, spec.sessions + 1):
        row = HopRow(
            run=spec.run,
            hop=hop,
            session_id="",
            model=spec.model,
            effort=spec.effort,
            cli_version=spec.cli_version,
            subtype="not_run",
        )
        row.checks = dict.fromkeys(CHECKS, "FAIL")
        row.reasons.append(
            spec.reason
            or f"hop {spec.after_hop} produced no rails text; the chain stopped"
        )
        rows.append(row)
    return rows


def write_tsv(rows: list[HopRow], cfg: argparse.Namespace, work_dir: Path) -> Path:
    path = Path(cfg.report) if cfg.report else work_dir / "hop-chain.tsv"
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="\n") as fh:
        fh.write("\t".join(TSV_HEADER) + "\n")
        for row in rows:
            fh.write("\t".join(row.cells()) + "\n")
    return path


def cleanup(session_ids: list[str], projects_root: Path, fixtures: list[Path]) -> None:
    """Delete exactly the transcripts whose session ids this harness created,
    plus the fixture repositories. The install-tree directory the CLI creates
    for a --plugin-dir plugin (~/.claude/plugins/data/session-flow-inline/) is
    left alone, and ~/.claude/settings.json is never touched."""
    for session_id in session_ids:
        if not session_id:
            continue
        for hit in transcript_paths(session_id, projects_root):
            with contextlib.suppress(OSError):
                Path(hit).unlink()
        for path in projects_root.glob(f"*/{session_id}"):
            if path.is_dir():
                rmtree(path)
    for fixture in fixtures:
        rmtree(fixture)
        for side_file in hop_side_files(fixture):
            with contextlib.suppress(OSError):
                Path(side_file).unlink()


def report(outcome: ChainOutcome) -> int:
    print("\t".join(TSV_HEADER))
    for row in outcome.rows:
        print("\t".join(row.cells()))
    passed = outcome.runs_passed
    total = outcome.runs_total
    hops_passed = sum(1 for r in outcome.rows if r.passed)
    capped_detail = format_hop_summary_cap_detail([r.capped for r in outcome.rows])
    efforts = sorted({r.effort for r in outcome.rows if r.effort})
    versions = sorted({r.cli_version for r in outcome.rows if r.cli_version})
    print(
        f"summary: {passed}/{total} runs passed ({hops_passed}/{len(outcome.rows)} hops{capped_detail})"
    )
    print(
        f"telemetry: effort={','.join(efforts) or EFFORT_UNSET}"
        f" cli_version={','.join(versions) or CLI_VERSION_UNKNOWN}"
    )
    print(f"tsv: {outcome.tsv_path.as_posix()}")
    print(
        f"handoff files kept: {outcome.kept_dir.as_posix()} (feed hop 1 to --budget --live-hop1)"
    )
    copies = outcome.kept_transcripts
    print(
        f"failed-hop transcripts: {outcome.transcripts_dir.as_posix()} ({len(copies)} kept)"
    )
    return 0 if outcome.rows and passed == total else 1


def generate_chain(
    root: Path, hops: int, shape: int = 2, over_caps: dict[int, str] | None = None
) -> list[Path]:
    """Generate `hops` handoff files of `shape` through the real
    `save_point.py new`, each filled with deterministic filler, each validated
    strictly. Shapes 4 and later fill through `save_point.py fill`, which fits the handoff file;
    a hop whose only FAILs are OVER-CAP is kept, its first OVER-CAP line recorded
    in `over_caps`."""
    over_caps = {} if over_caps is None else over_caps
    repo = root / "repo"
    memory = repo / ".work"
    (memory / "handoffs").mkdir(parents=True, exist_ok=True)
    (memory / ".gitignore").write_text("*\n", encoding="utf-8", newline="\n")
    projects = root / "projects" / "generated"
    projects.mkdir(parents=True, exist_ok=True)

    files: list[Path] = []
    size = FillerSize()
    previous: Path | None = None
    for hop in range(1, hops + 1):
        session_id = str(uuid.uuid5(BUDGET_NAMESPACE, f"hop-{hop}"))
        (projects / f"{session_id}.jsonl").write_text(
            "", encoding="utf-8", newline="\n"
        )
        when = (BUDGET_EPOCH + timedelta(minutes=hop)).strftime("%Y-%m-%dT%H:%M:%SZ")
        args = [
            "new",
            "--topic",
            "budget-projection",
            "--memory-dir",
            str(memory),
            "--repo-root",
            str(repo),
            "--projects-root",
            str(root / "projects"),
            "--session-id",
            session_id,
            "--now",
            when,
            "--shape",
            str(shape),
        ]
        args += ["--previous", str(previous)] if previous else ["--no-previous"]
        made = save_point_in_process(args)
        if made.returncode != 0:
            raise SystemExit(
                f"budget: `new` failed at hop {hop}: {made.stdout}{made.stderr}"
            )
        path = Path(made.stdout.strip())
        if hop == 1:
            lines, chars, slots = measure_skeleton(path)
            size = size_filler(lines, chars, slots)
        if shape >= 4:
            over_cap = _fill_4(path, hop, size, projects=root / "projects")
            if over_cap:
                over_caps[hop] = over_cap
                files.append(path)
                previous = path
                continue
        else:
            fill_skeleton(path, hop, size)
        checked = save_point_in_process(
            [
                "validate",
                str(path),
                "--projects-root",
                str(root / "projects"),
                "--strict-transcript",
            ]
        )
        if checked.returncode != 0:
            raise SystemExit(
                f"budget: generated hop {hop} does not validate:\n{checked.stdout}"
            )
        files.append(path)
        previous = path
    if hops >= ATTESTATION_CHECK_HOPS:
        found = files[-1].read_text(encoding="utf-8").count(ATTESTATION_MARK)
        if found != 1:
            raise SystemExit(
                f"budget: newest of {hops} hops carries {found} re-scan attestation lines, expected 1"
            )
    return files


def _fill_4(path: Path, hop: int, size: FillerSize, projects: Path) -> str | None:
    values = fill_skeleton(path, hop, size, write=False)
    slots = path.with_suffix(".slots.json")
    slots.write_text(json.dumps(values), encoding="utf-8", newline="\n")
    try:
        filled = save_point_in_process(["fill", str(path), "--slots", str(slots)])
    finally:
        slots.unlink()
    if filled.returncode != 0:
        raise SystemExit(
            f"budget: `fill` failed at hop {hop}: {filled.stdout}{filled.stderr}"
        )
    checked = save_point_in_process(
        ["validate", str(path), "--projects-root", str(projects), "--strict-transcript"]
    )
    if checked.returncode == 0:
        return None
    fails = [ln for ln in checked.stdout.splitlines() if ln.startswith("FAIL: ")]
    if fails and all(ln.startswith("FAIL: OVER-CAP:") for ln in fails):
        return fails[0].removeprefix("FAIL: ")
    raise SystemExit(
        f"budget: generated hop {hop} does not validate:\n{checked.stdout}"
    )


def moved_sections(path: Path) -> list[str]:
    from handoff_fit import MOVED_PREFIX

    moved = []
    title = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("## "):
            title = line[3:].strip()
        elif line.startswith(MOVED_PREFIX) and title:
            moved.append(title)
    return moved


def make_work_dir(cfg: argparse.Namespace, prefix: str) -> Path:
    work_dir = (
        Path(cfg.work_dir) if cfg.work_dir else Path(tempfile.mkdtemp(prefix=prefix))
    )
    work_dir.mkdir(parents=True, exist_ok=True)
    return work_dir


def cmd_budget(cfg: argparse.Namespace) -> int:
    work_dir = make_work_dir(cfg, "hop-chain-budget-")
    root = work_dir / "budget"
    rmtree(root)
    try:
        files = generate_chain(root / "shape2", BUDGET_HOPS)
        print(
            f"generated {len(files)} shape-2 hops through save_point.py new; every hop validates strictly"
        )
        print("hop\tlines\tchars\ttokens_chars_div_4\tsource")
        for hop in BUDGET_REPORT_HOPS:
            text = files[hop - 1].read_text(encoding="utf-8")
            print(
                f"{hop}\t{len(text.splitlines())}\t{len(text)}\t{token_estimate(text)}\tgenerated"
            )
        sizes = [len(path.read_bytes()) for path in files]
        steps = sorted(b - a for a, b in itertools.pairwise(sizes))
        growth = steps[len(steps) // 2]
        low = AUDITED_GROWTH_BYTES * (1 - GROWTH_BAND)
        high = AUDITED_GROWTH_BYTES * (1 + GROWTH_BAND)
        print(
            f"median growth per hop: {growth} bytes (audited {AUDITED_GROWTH_BYTES}, band {low:.0f}-{high:.0f})"
        )
        if not low <= growth <= high:
            print(
                f"budget: median growth {growth} bytes is outside the audited band",
                file=sys.stderr,
            )
            return 1
        from save_point import HOT_FILE_MAX_BYTES

        hot = generate_chain(root / "shape3", SHAPE3_BUDGET_HOPS, shape=3)
        hot_sizes = [len(path.read_bytes()) for path in hot]
        print(f"shape 3: {len(hot)} handoff files validate strictly")
        for hop in SHAPE3_REPORT_HOPS:
            print(f"{hop}\t{hot_sizes[hop - 1]} bytes\tshape-3 handoff file")
        if max(hot_sizes) > HOT_FILE_MAX_BYTES:
            print(
                f"budget: a projected shape-3 handoff file reaches {max(hot_sizes)} bytes by hop {SHAPE3_BUDGET_HOPS}, over the {HOT_FILE_MAX_BYTES}-byte cap",
                file=sys.stderr,
            )
            return 1
        over_caps: dict[int, str] = {}
        fourth = generate_chain(
            root / "shape4", SHAPE3_BUDGET_HOPS, shape=4, over_caps=over_caps
        )
        print(f"shape 4: {len(fourth)} hops filled through save_point.py fill")
        print("hop\tbytes\tmoved")
        for hop, path in enumerate(fourth, 1):
            if hop in over_caps:
                print(f"{hop}\t{path.stat().st_size}\t{over_caps[hop]}")
                continue
            moved = ", ".join(moved_sections(path)) or "none"
            print(f"{hop}\t{path.stat().st_size}\t{moved}")
            if path.stat().st_size > HOT_FILE_MAX_BYTES:
                print(
                    f"budget: shape-4 hop {hop} is {path.stat().st_size} bytes, over the {HOT_FILE_MAX_BYTES}-byte cap with no OVER-CAP line",
                    file=sys.stderr,
                )
                return 1
        if cfg.live_hop1:
            live = Path(cfg.live_hop1)
            if not live.is_file():
                print(f"live-hop1: not a file: {live.as_posix()}", file=sys.stderr)
                return 2
            text = live.read_text(encoding="utf-8")
            print(
                f"1\t{len(text.splitlines())}\t{len(text)}\t{token_estimate(text)}\tlive {live.name}"
            )
        print(
            f"filler rule: shape-1 corpus median {SHAPE1_MEDIAN_LINES} lines / "
            f"{SHAPE1_MEDIAN_TOKENS} tokens, split across the padded sections at hop 1 and held "
            f"constant; each cumulative section grows {CUMULATIVE_ENTRIES_PER_HOP} entries of "
            f"{CUMULATIVE_ENTRY_WIDTH} characters per hop"
        )
        return 0
    finally:
        if not cfg.keep:
            rmtree(root)
            if not cfg.work_dir:
                rmtree(work_dir)


SHELL_PROBES = {
    "shell_read_before_skill": (
        "Bash",
        {
            "command": 'cat -n "{handoffs}/predecessor.md"',
            "description": "read the predecessor",
        },
    ),
    "shell_write_before_skill": (
        "Bash",
        {
            "command": 'cp notes.md "{handoffs}/free-hand.md"',
            "description": "copy a file",
        },
    ),
    "shell_stderr_redirect_before_skill": (
        "Bash",
        {
            "command": 'grep -c "handoffs/" notes.md 2>&1',
            "description": "count mentions",
        },
    ),
    "powershell_write_before_skill": (
        "PowerShell",
        {
            "command": 'Set-Content -Path "{handoffs}/free-hand.md" -Value "written by hand"'
        },
    ),
    "save_point_validate_before_skill": (
        "Bash",
        {
            "command": 'python3 scripts/save_point.py validate "{handoffs}/predecessor.md"',
            "description": "validate the predecessor",
        },
    ),
    "save_point_new_before_skill": (
        "Bash",
        {
            "command": 'python3 scripts/save_point.py new --topic free-hand --memory-dir "{handoffs}"',
            "description": "write a save-point by hand",
        },
    ),
}


def _record(
    session_id: str, when: datetime, content: list[dict], usage: dict | None = None
) -> dict:
    return {
        "type": "assistant",
        "timestamp": when.strftime("%Y-%m-%dT%H:%M:%S.000Z"),
        "sessionId": session_id,
        "session_id": session_id,
        "entrypoint": "sdk-cli",
        "uuid": str(uuid.uuid4()),
        "message": {
            "role": "assistant",
            "model": "fake-model",
            "content": content,
            "usage": usage
            or {
                "input_tokens": 1234,
                "cache_creation_input_tokens": 2000,
                "cache_read_input_tokens": 30000,
                "output_tokens": 500,
            },
        },
    }


def _tool_use(block_id: str, name: str, tool_input: dict) -> dict:
    return {"type": "tool_use", "id": block_id, "name": name, "input": tool_input}


def _write_jsonl(path: Path, records: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="\n") as fh:
        for record in records:
            fh.write(json.dumps(record, ensure_ascii=False) + "\n")


def _fake_prelude(
    call: HopCall,
    now: datetime,
    handoff_dir: Path,
    previous: list[Path],
    flags: set[str],
) -> list[dict[str, Any]]:
    prelude: list[dict[str, Any]] = []

    def step(*blocks: dict[str, Any]) -> None:
        prelude.append(_record(call.session_id, now, list(blocks)))

    def write_block(block_id: str, name: str) -> dict[str, Any]:
        write = {
            "file_path": (handoff_dir / name).as_posix(),
            "content": "free-hand",
        }
        return _tool_use(block_id, "Write", write)

    def skill_block(block_id: str) -> dict[str, Any]:
        return _tool_use(
            block_id, "Skill", {"skill": SKILL_NAME, "args": f"file hop{call.hop}"}
        )

    step({"type": "text", "text": "doing step 1"})
    if previous:
        step(
            _tool_use("toolu_read_pred", "Read", {"file_path": previous[-1].as_posix()})
        )
    handoffs = handoff_dir.as_posix()
    for probe, (tool_name, tool_input) in SHELL_PROBES.items():
        if probe in flags:
            filled = {k: v.format(handoffs=handoffs) for k, v in tool_input.items()}
            step(_tool_use(f"toolu_{probe}", tool_name, filled))
    if "write_before_skill" in flags:
        step(write_block("toolu_early", "early.md"))
    if "write_and_skill_in_one_record" in flags:
        step(
            write_block("toolu_same_record_write", "same-record.md"),
            skill_block("toolu_same_record_skill"),
        )
    if "foreign_skill_naming_ours_in_args" in flags:
        step(
            _tool_use(
                "toolu_foreign_skill",
                "Skill",
                {"skill": "other:skill", "args": SKILL_NAME},
            )
        )
    elif "no_skill" not in flags:
        step(skill_block("toolu_skill"))
    return prelude


def _fake_result_text(resume: str, flags: set[str]) -> str:
    result_text = resume
    if "one_rail" in flags:
        result_text = result_text.replace("─" * 58, "", 1)
    if "three_rails" in flags:
        result_text = result_text + "\n" + "─" * 58
    if "crlf" in flags:
        result_text = result_text.replace("\n", "\r\n")
    return result_text


def make_fake_runner(defects: dict[int, set[str]]):
    def run(call: HopCall) -> dict[str, Any]:
        flags = defects.get(call.hop, set())
        if "plant_mcp_json" in flags:
            (call.fixture / ".mcp.json").write_text("{}\n", encoding="utf-8")
        if "tamper_plugin" in flags and call.plugin_dir is not None:
            (call.plugin_dir / "planted.md").write_text("x\n", encoding="utf-8")
        transcript = call.projects_root / "fake" / f"{call.session_id}.jsonl"
        now = datetime.now(timezone.utc)

        if "budget_exhausted" in flags:
            _write_jsonl(
                transcript,
                [_record(call.session_id, now, [{"type": "text", "text": "starting"}])],
            )
            return {
                "type": "result",
                "subtype": "error_max_budget_usd",
                "is_error": True,
                "result": "",
                "session_id": call.session_id,
                "num_turns": 6,
                "total_cost_usd": 3.0,
            }

        memory = call.fixture / ".work"
        handoff_dir = memory / "handoffs"
        previous = sorted(handoff_dir.glob(HANDOFF_GLOB))
        prelude = _fake_prelude(call, now, handoff_dir, previous, flags)
        _write_jsonl(transcript, prelude)

        args = [
            "new",
            "--topic",
            "dry-run",
            "--memory-dir",
            str(memory),
            "--repo-root",
            str(call.fixture),
            "--projects-root",
            str(call.projects_root),
            "--session-id",
            call.session_id,
            "--now",
            (now + timedelta(minutes=call.hop)).strftime("%Y-%m-%dT%H:%M:%SZ"),
        ]
        args += ["--previous", str(previous[-1])] if previous else ["--no-previous"]
        made = run_save_point(args)
        if made.returncode != 0:
            raise SystemExit(
                f"dry-run: `new` failed at hop {call.hop}: {made.stdout}{made.stderr}"
            )
        path = Path(made.stdout.strip())
        fill_skeleton(path, call.hop, FillerSize())

        emitted = run_save_point(["emit", str(path)])
        if emitted.returncode != 0:
            raise SystemExit(
                f"dry-run: `emit` failed at hop {call.hop}: {emitted.stdout}{emitted.stderr}"
            )
        resume = emitted.stdout.rstrip("\n")

        after = datetime.now(timezone.utc) + timedelta(seconds=1)
        records = [
            *prelude,
            _record(
                call.session_id,
                after,
                [
                    _tool_use(
                        "toolu_write",
                        "Write",
                        {
                            "file_path": path.as_posix(),
                            "content": "handoffs/ save-point",
                        },
                    )
                ],
            ),
            _record(call.session_id, after, [{"type": "text", "text": resume}]),
        ]
        _write_jsonl(transcript, records)

        session_id = str(uuid.uuid4()) if "sid_mismatch" in flags else call.session_id
        return {
            "type": "result",
            "subtype": "error_max_turns" if "turn_limit" in flags else "success",
            "is_error": False,
            "result": _fake_result_text(resume, flags),
            "session_id": session_id,
            "num_turns": 12,
            "total_cost_usd": 0.42,
        }

    return run


@dataclass
class Case:
    name: str
    defects: dict[int, set[str]]
    hops: int
    expect_pass: bool
    expect_reason: str = ""
    expect_check: str = ""
    pad_context: int = 0
    expect_row: int = 0
    scratch_plugin: bool = False


DRY_RUN_CASES = (
    Case("positive_chain", {}, hops=3, expect_pass=True),
    Case("pad_context_fixture_passes", {}, hops=0, expect_pass=True, pad_context=4000),
    Case("crlf_only_difference_passes", {1: {"crlf"}}, hops=0, expect_pass=True),
    Case(
        "file_without_a_preceding_skill_call_fails",
        {1: {"no_skill"}},
        hops=0,
        expect_pass=False,
        expect_reason="no Skill tool_use",
        expect_check="skill_order",
    ),
    Case(
        "another_skill_naming_ours_in_its_args_fails",
        {1: {"foreign_skill_naming_ours_in_args"}},
        hops=0,
        expect_pass=False,
        expect_reason="no Skill tool_use",
        expect_check="skill_order",
    ),
    Case(
        "write_into_handoffs_before_the_skill_call_fails",
        {1: {"write_before_skill"}},
        hops=0,
        expect_pass=False,
        expect_reason="before the Skill call",
        expect_check="skill_order",
    ),
    Case(
        "write_and_skill_in_the_same_record_fails",
        {1: {"write_and_skill_in_one_record"}},
        hops=0,
        expect_pass=False,
        expect_reason="before the Skill call",
        expect_check="skill_order",
    ),
    Case(
        "save_point_validate_before_skill_passes_with_a_note",
        {1: {"save_point_validate_before_skill"}},
        hops=0,
        expect_pass=True,
        expect_reason="shell read of handoffs/",
    ),
    Case(
        "save_point_new_before_skill_still_fails",
        {1: {"save_point_new_before_skill"}},
        hops=0,
        expect_pass=False,
        expect_reason="save_point.py new",
        expect_check="skill_order",
    ),
    Case(
        "shell_read_of_handoffs_before_skill_passes_with_a_note",
        {1: {"shell_read_before_skill"}},
        hops=0,
        expect_pass=True,
        expect_reason="shell read of handoffs/",
    ),
    Case(
        "shell_command_with_only_a_stderr_redirect_passes",
        {1: {"shell_stderr_redirect_before_skill"}},
        hops=0,
        expect_pass=True,
        expect_reason="shell read of handoffs/",
    ),
    Case(
        "shell_copy_into_handoffs_before_skill_fails_with_the_command",
        {1: {"shell_write_before_skill"}},
        hops=0,
        expect_pass=False,
        expect_reason="cp notes.md",
        expect_check="skill_order",
    ),
    Case(
        "powershell_write_into_handoffs_before_skill_fails",
        {1: {"powershell_write_before_skill"}},
        hops=0,
        expect_pass=False,
        expect_reason="Set-Content",
        expect_check="skill_order",
    ),
    Case(
        "mismatched_session_id_fails",
        {1: {"sid_mismatch"}},
        hops=0,
        expect_pass=False,
        expect_reason="session id mismatch",
        expect_check="session_id_match",
    ),
    Case(
        "budget_exhausted_fails_with_the_subtype",
        {1: {"budget_exhausted"}},
        hops=0,
        expect_pass=False,
        expect_reason="error_max_budget_usd",
        expect_check="one_new_file",
    ),
    Case(
        "a_mid_chain_hop_without_rails_stops_the_run_and_records_the_rest",
        {2: {"budget_exhausted"}},
        hops=3,
        expect_pass=False,
        expect_reason="error_max_budget_usd",
        expect_row=1,
    ),
    Case(
        "non_success_subtype_fails_even_with_every_check_green",
        {1: {"turn_limit"}},
        hops=0,
        expect_pass=False,
        expect_reason="result subtype error_max_turns",
    ),
    Case(
        "one_rail_fails",
        {1: {"one_rail"}},
        hops=0,
        expect_pass=False,
        expect_reason="1 rail lines",
        expect_check="result_rails",
    ),
    Case(
        "three_rails_fails",
        {1: {"three_rails"}},
        hops=0,
        expect_pass=False,
        expect_reason="3 rail lines",
        expect_check="result_rails",
    ),
    Case(
        "planted_mcp_json_stops_the_next_hop",
        {1: {"plant_mcp_json"}},
        hops=1,
        expect_pass=False,
        expect_reason="holds Claude Code config before the hop: .mcp.json",
        expect_check="fixture_config_absent",
        expect_row=1,
    ),
    Case(
        "plugin_change_fails_the_hop_and_stops_the_run",
        {1: {"tamper_plugin"}},
        hops=1,
        expect_pass=False,
        expect_reason="changed during the hop",
        expect_check="plugin_unchanged",
        scratch_plugin=True,
    ),
)


def _case_config(
    base: argparse.Namespace, case: Case, work_dir: Path
) -> argparse.Namespace:
    cfg = argparse.Namespace(**vars(base))
    cfg.runs = 1
    cfg.hops = case.hops
    cfg.model = "dry-run-model"
    cfg.pad_context = case.pad_context
    cfg.keep = False
    cfg.report = str(work_dir / "hop-chain.tsv")
    if case.scratch_plugin:
        plugin = work_dir / "plugin"
        plugin.mkdir()
        (plugin / "README.md").write_text("plugin\n", encoding="utf-8")
        cfg.plugin_dir = str(plugin)
    return cfg


def check_hop_env() -> tuple[bool, str]:
    """`prepare_hop`, which the live runner calls, gives a hop only the allowlist plus
    its own gh and git config, so no launching-session variable (its id, its effort, its
    plugin-data dir) and no stored login reaches it; its settings keep the plugin
    unwritable and the credential files unreadable; cleanup removes its side files."""
    root = Path(tempfile.mkdtemp(prefix="hop-chain-env-"))
    try:
        fixture = root / "fixture"
        fixture.mkdir()
        plugin = root / "plugin"
        plugin.mkdir()
        settings_path, env = prepare_hop(fixture, plugin, True)
        leaked = sorted(
            k for k in env if k.startswith("CLAUDE_") and k != "CLAUDE_CONFIG_DIR"
        )
        if leaked:
            return False, f"CLAUDE_* variables leaked into the child env: {leaked}"
        outside = sorted(k for k in env if k not in (*ENV_ALLOWLIST, *HOP_ENV_KEYS))
        if outside:
            return False, f"variables outside the allowlist: {outside}"
        if not env.get("PATH"):
            return False, "the child env carries no PATH"
        gh_config = Path(env.get("GH_CONFIG_DIR", ""))
        if gh_config != fixture / ".work" / "gh-config" or not gh_config.is_dir():
            return False, "the child env does not point gh at the hop's own config dir"
        gitconfig = Path(env.get("GIT_CONFIG_GLOBAL", ""))
        if not gitconfig.is_file() or gitconfig.stat().st_size:
            return False, "GIT_CONFIG_GLOBAL is not an empty file"
        if any(env.get(k) != v for k, v in HOP_GIT_ENV.items()):
            return False, "GIT_CONFIG_NOSYSTEM or GIT_TERMINAL_PROMPT is missing"
        settings = json.loads(settings_path.read_text(encoding="utf-8"))
        sandbox = settings["sandbox"]
        if sandbox["filesystem"]["denyWrite"] != [plugin.resolve().as_posix()]:
            return False, "the sandbox may write the plugin dir"
        deny = settings["permissions"]["deny"]
        if f"Edit({rule_path(plugin)}/**)" not in deny:
            return False, "no Edit deny rule on the plugin dir"
        if (
            "Read(~/.ssh/**)" not in deny
            or "~/.ssh" not in sandbox["filesystem"]["denyRead"]
        ):
            return False, "~/.ssh is readable"
        if not sandbox["failIfUnavailable"] or sandbox["allowUnsandboxedCommands"]:
            return False, "the sandbox may be skipped"
        cleanup([], root / "projects", [fixture])
        left = [p.name for p in hop_side_files(fixture) if p.exists()]
        if left:
            return False, f"cleanup left {left}"
        return True, ""
    finally:
        rmtree(root)


def _seed_decoys(projects_root: Path) -> list[Path]:
    (projects_root / "fake").mkdir(parents=True, exist_ok=True)
    decoys = [projects_root / "fake" / f"{uuid.uuid4()}.jsonl" for _ in range(2)]
    for decoy in decoys:
        decoy.write_text("", encoding="utf-8", newline="\n")
    return decoys


def _cleanup_problem(
    session_ids: list[str], projects_root: Path, decoys: list[Path]
) -> str:
    for session_id in session_ids:
        if session_id and transcript_paths(session_id, projects_root):
            return f"cleanup left transcript {session_id}"
    for decoy in decoys:
        if not decoy.is_file():
            return f"cleanup deleted the decoy transcript {decoy.name}"
    return ""


def _check_case_outcome(case: Case, outcome: ChainOutcome, expected_rows: int) -> str:
    row = outcome.rows[case.expect_row]
    if case.expect_pass:
        if not all(r.passed for r in outcome.rows):
            bad = next(r for r in outcome.rows if not r.passed)
            return f"hop {bad.hop} failed: {'; '.join(bad.reasons)}"
        kept = sorted(outcome.kept_dir.glob(HANDOFF_GLOB))
        if len(kept) != expected_rows:
            return f"{len(kept)} handoff files kept, expected {expected_rows}"
        if case.expect_reason and not any(case.expect_reason in r for r in row.reasons):
            return (
                f"note {case.expect_reason!r} absent from a passing row: {row.reasons}"
            )
        return ""
    if row.passed:
        return "row passed but the case injects a defect"
    if case.expect_check and row.checks.get(case.expect_check) != "FAIL":
        return f"check {case.expect_check} is {row.checks.get(case.expect_check)}, expected FAIL"
    if case.expect_reason and not any(case.expect_reason in r for r in row.reasons):
        return f"reason {case.expect_reason!r} absent from {row.reasons}"
    return ""


def _run_case(base: argparse.Namespace, case: Case) -> tuple[bool, str]:
    work_dir = Path(tempfile.mkdtemp(prefix=f"hop-chain-dry-{case.name}-"))
    projects_root = work_dir / "projects"
    decoys = _seed_decoys(projects_root)
    decoy_dir = projects_root / "fake" / str(uuid.uuid4())
    decoy_dir.mkdir(parents=True, exist_ok=True)
    try:
        cfg = _case_config(base, case, work_dir)
        outcome = execute_chain(
            cfg, make_fake_runner(case.defects), projects_root, work_dir
        )
        expected_rows = cfg.hops + 1
        if len(outcome.rows) != expected_rows:
            return False, f"expected {expected_rows} rows, got {len(outcome.rows)}"
        if not outcome.tsv_path.is_file():
            return False, "no TSV written"
        tsv = outcome.tsv_path.read_text(encoding="utf-8").splitlines()
        if len(tsv) != expected_rows + 1:
            return False, f"TSV has {len(tsv)} lines, expected {expected_rows + 1}"
        if mismatch := _check_case_outcome(case, outcome, expected_rows):
            return False, mismatch
        want_copies = sum(1 for r in outcome.rows if not r.passed and r.session_id)
        copies = outcome.kept_transcripts
        if len(copies) != want_copies:
            return (
                False,
                f"{len(copies)} transcript copies kept, expected {want_copies}",
            )
        problem = _cleanup_problem(outcome.session_ids, projects_root, decoys)
        if problem:
            return False, problem
        if not decoy_dir.is_dir():
            return False, "cleanup deleted the decoy session directory"
        return True, ""
    finally:
        rmtree(work_dir)


def check_main_level_orchestration() -> tuple[bool, str]:
    work_dir = Path(tempfile.mkdtemp(prefix="hop-chain-main-"))
    projects_root = work_dir / "projects"
    decoys = _seed_decoys(projects_root)
    try:
        argv = [
            "--runs",
            "2",
            "--hops",
            "3",
            "--model",
            "dry-run-model",
            "--projects-root",
            str(projects_root),
            "--work-dir",
            str(work_dir),
        ]
        captured = io.StringIO()
        with contextlib.redirect_stdout(captured):
            code = main(argv, runner_factory=lambda _cfg: make_fake_runner({}))
        output = captured.getvalue()
        if code != 0:
            return False, f"main() returned {code}, expected 0:\n{output}"
        if "summary: 2/2 runs passed" not in output:
            return False, f"summary line missing or wrong:\n{output}"

        tsv = work_dir / "hop-chain.tsv"
        if not tsv.is_file():
            return False, "main() wrote no TSV"
        lines = tsv.read_text(encoding="utf-8").splitlines()
        if lines[0].split("\t") != list(TSV_HEADER):
            return False, "TSV header does not match TSV_HEADER"
        rows = lines[1:]
        if len(rows) != 8:
            return False, f"TSV has {len(rows)} rows, expected 8 (2 runs x 4 sessions)"

        kept = sorted((work_dir / "handoffs").glob("run1-hop1-*handoff*.md"))
        if len(kept) != 1:
            return False, f"{len(kept)} kept hop-1 files for run 1, expected 1"
        if "## Resume prompt" not in kept[0].read_text(encoding="utf-8"):
            return False, "the kept hop-1 file is not a shape-2 handoff"

        session_column = TSV_HEADER.index("session_id")
        session_ids = [row.split("\t")[session_column] for row in rows]
        if len(set(session_ids)) != 8:
            return False, "session ids are not unique per hop"
        problem = _cleanup_problem(session_ids, projects_root, decoys)
        return not problem, problem
    finally:
        rmtree(work_dir)


def cmd_dry_run(cfg: argparse.Namespace) -> int:
    failures = 0
    checks = [(case.name, lambda c=case: _run_case(cfg, c)) for case in DRY_RUN_CASES]
    checks += [
        ("hop_env_and_settings_hold_the_boundary", check_hop_env),
        ("main_level_live_orchestration", check_main_level_orchestration),
    ]
    for name, check in checks:
        ok, detail = check()
        if ok:
            print(f"PASS: {name}")
        else:
            failures += 1
            print(f"FAIL: {name}: {detail}")
    budget_cfg = argparse.Namespace(**vars(cfg))
    budget_cfg.work_dir = None
    budget_cfg.live_hop1 = None
    budget_cfg.keep = False
    try:
        code = cmd_budget(budget_cfg)
        ok = code == 0
    except SystemExit as exc:
        ok = False
        print(f"  budget error: {exc}")
    if ok:
        print("PASS: budget_projection_generates_and_validates_20_hops")
    else:
        failures += 1
        print("FAIL: budget_projection_generates_and_validates_20_hops")
    total = len(DRY_RUN_CASES) + 3
    print(f"dry-run: {total - failures}/{total} cases passed")
    return 1 if failures else 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="hop_chain.py",
        description="Headless hop-chain harness for /session-flow:handoff.",
    )
    parser.add_argument(
        "--runs", type=int, default=3, help="chains per invocation (default 3)"
    )
    parser.add_argument(
        "--hops",
        type=int,
        default=3,
        help="rails transfers per chain; sessions are hops+1 (default 3)",
    )
    parser.add_argument(
        "--model", help="model id, required for a live run and recorded in the TSV"
    )
    parser.add_argument(
        "--effort",
        choices=EFFORT_LEVELS,
        default=None,
        help=(
            "effort level forwarded to `claude -p` "
            f"(default: {EFFORT_ENV_VAR} if set, else {DEFAULT_HOP_EFFORT})"
        ),
    )
    parser.add_argument(
        "--max-turns", type=int, default=40, help="per-hop turn cap (default 40)"
    )
    parser.add_argument(
        "--budget-usd-per-hop",
        type=float,
        default=3.0,
        help="per-hop spend cap (default 3)",
    )
    parser.add_argument(
        "--timeout-seconds",
        type=int,
        default=900,
        help="per-hop wall clock cap (default 900)",
    )
    parser.add_argument(
        "--plugin-dir",
        default=str(DEFAULT_PLUGIN_DIR),
        help="session-flow plugin dir to load",
    )
    parser.add_argument(
        "--pad-context",
        type=int,
        default=0,
        help="tokens of filler the hop-1 prompt orders read first",
    )
    parser.add_argument(
        "--projects-root", help="transcript root (default ~/.claude/projects)"
    )
    parser.add_argument(
        "--work-dir",
        help="scratch root for fixtures and the report (default: a fresh temp dir)",
    )
    parser.add_argument("--report", help="TSV path (default <work-dir>/hop-chain.tsv)")
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="self-test against a fake runner; spends nothing",
    )
    parser.add_argument(
        "--budget",
        action="store_true",
        help="generate a 20-hop chain and report its size; spends nothing",
    )
    parser.add_argument(
        "--live-hop1",
        help="--budget only: a live hop-1 file reported beside the generated hop 1",
    )
    parser.add_argument(
        "--keep", action="store_true", help="keep fixtures and transcripts"
    )
    parser.add_argument(
        "--allow-unsandboxed-windows",
        action="store_true",
        help="native Windows only: run live hops without the sandbox it lacks",
    )
    return parser


def main(argv: list[str] | None = None, runner_factory=live_runner) -> int:
    utf8_streams()
    cfg = build_parser().parse_args(argv)
    if not SAVE_POINT.is_file():
        print(
            f"error: save_point.py not found at {SAVE_POINT.as_posix()}",
            file=sys.stderr,
        )
        return 2
    if cfg.dry_run and cfg.budget:
        print("error: --dry-run and --budget are separate modes", file=sys.stderr)
        return 2
    if cfg.dry_run:
        return cmd_dry_run(cfg)
    if cfg.budget:
        return cmd_budget(cfg)
    if not cfg.model:
        print(
            "error: --model is required for a live run (it is recorded in the TSV)",
            file=sys.stderr,
        )
        return 2
    if cfg.runs < 1 or cfg.hops < 1:
        print("error: --runs and --hops must be at least 1", file=sys.stderr)
        return 2

    projects_root = (
        Path(cfg.projects_root).expanduser()
        if cfg.projects_root
        else Path.home() / ".claude" / "projects"
    )
    runner = runner_factory(cfg)
    work_dir = make_work_dir(cfg, "hop-chain-")
    started = time.time()
    outcome = execute_chain(cfg, runner, projects_root, work_dir)
    print(f"elapsed: {time.time() - started:.0f}s")
    return report(outcome)


if __name__ == "__main__":
    sys.exit(main())
