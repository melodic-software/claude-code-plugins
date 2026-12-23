"""Read the built-in surface from the official docs pages.

The commands page, the tools reference and the subagents page each list part
of what Claude Code ships, so every name here is a floor: a documented name,
never the full set. A page that does not read or no longer parses breaks only
its own lanes.

Python 3.11+, standard library only.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
from collections.abc import Callable
from pathlib import Path
from typing import Any

COMMANDS_URL = "https://code.claude.com/docs/en/commands.md"
CHANGELOG_URL = (
    "https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md"
)

_SECTION = "## All commands"
_ROW_RE = re.compile(r"\|\s*`/(?P<name>[a-z0-9][a-z0-9:_-]*)(?P<args>[^`]*)`\s*\|")
_KIND_RE = re.compile(r"^\*\*\[?(Skill|Workflow)\]?(?:\([^)]*\))?\.?\*\*\.?\s*")
_ALIAS_OF_RE = re.compile(r"^Alias (?:for|of) \[?`/([a-z0-9:_-]+)")
_TOKENS = r"((?:`/[a-z0-9:_-]+`(?:,\s*|\s+and\s+|,\s*and\s+)?)+)"
_ALIAS_LIST_RE = re.compile(r"\bAlias(?:es)?:\s*" + _TOKENS)
_ARE_ALIASES_RE = re.compile(_TOKENS + r"\s+are aliases\b")
_IS_ALIAS_RE = re.compile(r"`/([a-z0-9:_-]+)` is an alias\b")
_REMOVED_RE = re.compile(r"^Removed(?: in v?(\d+\.\d+\.\d+))?\b")
_LINK_RE = re.compile(r"\[([^\]]*)\]\([^)]*\)")

FLOOR = "names come from the docs pages, a floor and not the full set"

TOOLS_URL = "https://code.claude.com/docs/en/tools-reference.md"
AGENTS_URL = "https://code.claude.com/docs/en/sub-agents.md"
_TOOL_HEADER_RE = re.compile(r"^\|\s*Tool\s*\|\s*Description\s*\|")
_TOOL_ROW_RE = re.compile(r"\|\s*`(?P<name>[A-Za-z][A-Za-z0-9_]*)`\s*\|")

_AGENT_SECTION = "## Built-in subagents"
_AGENT_TAB_RE = re.compile(r"\[tab\]\s+(?P<name>[A-Za-z][\w-]*)\s*$")
_AGENT_HEADER_RE = re.compile(r"^\|\s*Agent\s*\|\s*Model\s*\|")
_AGENT_ROW_RE = re.compile(r"\|\s*`?(?P<name>[a-z][a-z0-9-]*)`?\s*\|")

_VERSION_RE = re.compile(r"^##\s+\[?v?(\d+\.\d+\.\d+)")
_EVENT_WORDS = (
    ("added", re.compile(r"\b(?:added|adds|introduc(?:ed|es))\b", re.I)),
    ("renamed", re.compile(r"\brenam(?:ed|es)\b", re.I)),
    ("removed", re.compile(r"\bremov(?:ed|es)\b", re.I)),
    ("deprecated", re.compile(r"\bdeprecat(?:ed|es|ion)\b", re.I)),
    ("alias", re.compile(r"\balias(?:es|ed)?\b", re.I)),
)
_EVENT_TEXT_MAX = 240
ROW_MAX = 8_000
_FETCH_MAX = 16_000_000


_FETCHER = Path(__file__).resolve().parents[3] / "scripts" / "fetch-docs.sh"
_FETCH_TIMEOUT = 300
_FETCH_REQUEST_MAX = 120
_FETCH_RETRY_WAIT = _FETCH_TIMEOUT - 2 * _FETCH_REQUEST_MAX


def _which(name: str) -> str | None:
    """`name` on PATH, from absolute entries only. On Windows `shutil.which`
    searches the current directory first, so a git or bash planted in an
    untrusted checkout would run."""
    exts = [""]
    if sys.platform == "win32":
        exts = os.environ.get("PATHEXT", ".EXE").lower().split(os.pathsep)
    for entry in os.environ.get("PATH", "").split(os.pathsep):
        if not entry or not Path(entry).is_absolute():
            continue
        for ext in exts:
            candidate = Path(entry) / f"{name}{ext}"
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return str(candidate)
    return None


def find_bash() -> str | None:
    """The bash that runs the shared fetcher. On Windows `which bash` can be the
    System32 WSL launcher, so a Git Bash beside git wins."""
    if sys.platform == "win32":
        git = _which("git")
        if git:
            for parent in Path(git).resolve().parents:
                candidate = parent / "bin" / "bash.exe"
                if candidate.is_file():
                    return str(candidate)
    return _which("bash")


def fetch_text(profile: str, url: str) -> tuple[str | None, str | None, dict[str, Any]]:
    """The page at `url` through the shared fetcher: (text, reason, extra source
    fields). The fetcher checks identity; a page it leaves unread has no text.
    The default cache lifetime applies; a cached page returns its age and
    whether it is stale, with the failed fetch's reason when it is.
    Never raises."""
    bash = find_bash()
    if bash is None:
        return None, "no-bash", {}
    env = {**os.environ, "PYTHONUTF8": "1"}
    with tempfile.TemporaryDirectory() as out:
        out_dir = Path(out).as_posix()
        cmd = [bash, _FETCHER.as_posix(), "--profile", profile, "--out", out_dir]
        if "FETCH_DOCS_FIXTURE_DIR" not in env or env.get("DOCS_CACHE_DIR"):
            cmd.append("--cache")
        cmd += ["--max-retry-wait", str(_FETCH_RETRY_WAIT)]
        cmd.append(url)
        detail = ""
        try:
            run = subprocess.run(  # noqa: S603
                cmd,
                env=env,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=_FETCH_TIMEOUT,
                check=False,
            )
            detail = run.stderr.strip()[:200]
            manifest = json.loads(
                (Path(out) / "manifest.json").read_text(encoding="utf-8")
            )
            page = manifest["pages"][0]
            if page.get("state") != "read":
                return None, str(page.get("reason") or "unread"), {}
            file = Path(page["file"])
            if file.stat().st_size > _FETCH_MAX:
                return None, f"page exceeds {_FETCH_MAX} bytes", {}
            extra: dict[str, Any] = {}
            if page.get("source") == "cache":
                extra["age_seconds"] = page.get("age_seconds")
                extra["stale"] = bool(page.get("stale"))
                if extra["stale"]:
                    extra["reason"] = page.get("reason")
            return file.read_text(encoding="utf-8", errors="replace"), None, extra
        except (OSError, ValueError, KeyError, IndexError, subprocess.SubprocessError):
            return None, f"fetch-failed: {detail}".rstrip(": "), {}


def _read_source(
    file: str | None, url: str, profile: str = "anthropic"
) -> tuple[str | None, str | None, dict[str, Any]]:
    if file:
        try:
            return Path(file).read_text(encoding="utf-8"), None, {"file": file}
        except OSError as exc:
            return None, f"{type(exc).__name__}: {exc}", {"file": file}
    text, err, extra = fetch_text(profile, url)
    return text, err, {"url": url, **extra}


def _stale(page: str, source: dict[str, Any]) -> list[str]:
    if not source.get("stale"):
        return []
    return [f"{page} page served stale ({source.get('reason') or 'unknown'})"]


def _row_rest(pattern: re.Pattern[str], line: str) -> tuple[re.Match[str], str] | None:
    m = pattern.match(line)
    rest = line[m.end() :].rstrip() if m else ""
    return (m, rest[:-1]) if m and rest.endswith("|") else None


def parse_tools_table(text: str) -> dict[str, dict[str, Any]]:
    """Rows of the tools reference's table (`| Tool | Description |`, with or
    without a `Permission required` column), keyed by tool name. Stops where the table ends, and at the
    next heading even when no row matched, so a later table never stands in
    for a table whose rows stopped matching."""
    rows: dict[str, dict[str, Any]] = {}
    in_table = has_permission = False
    for line in text.splitlines():
        if len(line) > ROW_MAX:
            continue
        if not in_table:
            in_table = bool(_TOOL_HEADER_RE.match(line))
            has_permission = in_table and "Permission required" in line
            continue
        if line.startswith("#"):
            break
        if not line.startswith("|"):
            if rows:
                break
            continue
        row = _row_rest(_TOOL_ROW_RE, line)
        if row and (not has_permission or "|" in row[1]):
            m, rest = row
            text, _, perm = rest.rpartition("|") if has_permission else (rest, "", "")
            rows[m.group("name")] = {
                "summary": _LINK_RE.sub(r"\1", text.strip())[:_EVENT_TEXT_MAX],
                "permission_required": perm.strip() or None,
            }
    return rows


def _slashes(tokens: str) -> list[str]:
    return re.findall(r"`/([a-z0-9:_-]+)`", tokens)


def parse_commands_table(text: str) -> dict[str, dict[str, Any]]:
    """Rows of the commands page's "All commands" table, keyed by name.

    Each row records its argument synopsis, kind (command, skill, workflow),
    whether the row itself is an alias (and of what), the aliases it declares,
    and whether it is marked removed. "Removed" counts only at the start of
    the row text: a row that says skills were "added or removed" is not.
    """
    start = text.find(_SECTION)
    if start < 0:
        return {}
    end = text.find("\n## ", start + len(_SECTION))
    rows: dict[str, dict[str, Any]] = {}
    for line in text[start : end if end > 0 else len(text)].splitlines():
        if len(line) > ROW_MAX:
            continue
        parsed = _row_rest(_ROW_RE, line)
        if not parsed:
            continue
        m, rest = parsed
        name = m.group("name")
        body = rest.strip().replace("\\|", "|")
        kind = "command"
        kind_m = _KIND_RE.match(body)
        if kind_m:
            kind, body = kind_m.group(1).lower(), body[kind_m.end() :]
        row: dict[str, Any] = {
            "args": m.group("args").replace("\\|", "|").strip() or None,
            "kind": kind,
            "alias_of": None,
            "is_alias": False,
            "aliases": [],
            "removed": False,
            "removed_version": None,
            "summary": _LINK_RE.sub(r"\1", body).split(". ")[0].strip()[:300],
        }
        alias_of = _ALIAS_OF_RE.match(body)
        if alias_of:
            row["is_alias"], row["alias_of"] = True, alias_of.group(1)
        removed = _REMOVED_RE.match(body)
        if removed:
            row["removed"], row["removed_version"] = True, removed.group(1)
        declared: list[str] = []
        for pattern in (_ALIAS_LIST_RE, _ARE_ALIASES_RE):
            for hit in pattern.finditer(body):
                declared += _slashes(hit.group(1))
        for hit in _IS_ALIAS_RE.finditer(body):
            if hit.group(1) == name:
                row["is_alias"] = True
            else:
                declared.append(hit.group(1))
        row["aliases"] = sorted(set(declared) - {name})
        rows[name] = row
    return rows


def _vkey(version: str) -> tuple[int, ...]:
    return tuple(int(p) for p in version.split("."))


def _event_version(event: dict[str, Any]) -> tuple[int, ...]:
    return _vkey(event["version"])


def parse_changelog(text: str, names: set[str]) -> dict[str, dict[str, Any]]:
    """Per name: the earliest version whose entry mentions `/name`, and the
    lines that also use an add, rename, remove, deprecate, or alias word.

    A heuristic: a mention is not proof of introduction, and a word match is
    not proof the line is about that change.
    """
    if not names:
        return {}
    token = re.compile(
        r"(?<![\w/.~:-])/("
        + "|".join(re.escape(n) for n in sorted(names, key=len, reverse=True))
        + r")(?![\w/-])"
    )
    out: dict[str, dict[str, Any]] = {}
    version: str | None = None
    for line in text.splitlines():
        v = _VERSION_RE.match(line)
        if v:
            version = v.group(1)
            continue
        if version is None:
            continue
        hits = set(token.findall(line))
        if not hits:
            continue
        kinds = [k for k, rx in _EVENT_WORDS if rx.search(line)]
        for name in hits:
            entry = out.setdefault(
                name, {"first_mentioned": version, "mentions": 0, "events": []}
            )
            entry["mentions"] += 1
            if _vkey(version) < _vkey(entry["first_mentioned"]):
                entry["first_mentioned"] = version
            if kinds:
                entry["events"].append(
                    {
                        "version": version,
                        "kinds": kinds,
                        "text": line.strip().lstrip("-* ").strip()[:_EVENT_TEXT_MAX],
                    }
                )
    for entry in out.values():
        entry["events"].sort(key=_event_version)
    return out


def parse_builtin_agents(text: str) -> dict[str, dict[str, Any]]:
    """Built-in subagents from the subagents page: one tab per main agent, its
    first paragraph the description, then the table of helper agents."""
    start = text.find(_AGENT_SECTION)
    if start < 0:
        return {}
    end = text.find("\n## ", start + len(_AGENT_SECTION))
    rows: dict[str, dict[str, Any]] = {}
    tab: str | None = None
    in_table = False
    for raw in text[start : end if end > 0 else len(text)].splitlines():
        line = raw.removeprefix(">").strip()
        if not line or len(line) > ROW_MAX:
            continue
        opened = _AGENT_TAB_RE.match(line)
        if opened:
            name = opened.group("name")
            tab = name.lower() if "-" in name else name
            continue
        if _AGENT_HEADER_RE.match(line):
            in_table, tab = True, None
            continue
        row = _row_rest(_AGENT_ROW_RE, line) if in_table else None
        if row:
            rows[row[0].group("name")] = {
                "summary": _summary(row[1].rpartition("|")[2]),
                "part": "helper table",
            }
        elif tab and not line.startswith("|"):
            rows[tab] = {"summary": _summary(line), "part": "tabs"}
            tab = None
    rows.pop("Other", None)
    return rows


def _summary(text: str) -> str:
    return _LINK_RE.sub(r"\1", text.strip())[:_EVENT_TEXT_MAX]


_COMMAND_LANES = {
    "command": "builtin_commands",
    "skill": "bundled_skills",
    "workflow": "bundled_workflows",
}


def _command_lanes(
    rows: dict[str, dict[str, Any]], changelog: dict[str, dict[str, Any]] | None
) -> dict[str, dict[str, Any]]:
    """The three command lanes plus `removed_commands`. A row that is only an
    alias of a listed command folds into that command's `aliases`."""
    aliases = {name: set(row["aliases"]) for name, row in rows.items()}
    folded = {n for n, row in rows.items() if row["alias_of"] in rows}
    for name in folded:
        aliases[rows[name]["alias_of"]].add(name)
    out: dict[str, dict[str, Any]] = {
        **{lane: {} for lane in _COMMAND_LANES.values()},
        "removed_commands": {},
    }
    for name, row in rows.items():
        if row["removed"]:
            out["removed_commands"][name] = {
                "version": row["removed_version"],
                "description": row["summary"],
            }
        elif name not in folded:
            out[_COMMAND_LANES[row["kind"]]][name] = {
                "name": name,
                "description": row["summary"],
                "argument_hint": row["args"],
                "aliases": sorted(aliases[name]),
                "user_invocable": True,
                "changelog": (changelog or {}).get(name),
            }
    return out


def _mark_missing_kinds(
    lanes: dict[str, dict[str, Any]],
    commands: dict[str, dict[str, dict[str, Any]]],
    agents: dict[str, dict[str, Any]],
) -> None:
    """Break a lane whose page parsed but whose own kind of row did not. An
    unread **Skill** or **Workflow** marker leaves its rows with the commands,
    so that lane says its count may include them."""
    empty = [
        lane
        for lane in _COMMAND_LANES.values()
        if lanes[lane]["status"] != "broken" and not commands[lane]
    ]
    for lane in empty:
        lanes[lane]["status"] = "broken"
        lanes[lane]["problems"] = [
            f"no {lane} row parsed from the commands page - its marker changed, or it lists none"
        ]
    if empty and "builtin_commands" not in empty:
        lanes["builtin_commands"]["advisories"].append(
            f"no {' or '.join(empty)} row parsed, so this lane may include theirs"
        )
    parts = {row["part"] for row in agents.values()}
    if agents and len(parts) == 1:
        missing = "helper table" if "tabs" in parts else "tabs"
        lanes["builtin_agents"]["status"] = "broken"
        lanes["builtin_agents"]["problems"] = [
            f"no row parsed from the {missing} of the agents page - its layout changed"
        ]


def read_builtins(files: dict[str, str | None] | None = None) -> dict[str, Any]:
    """The built-in lanes with their `integrity` and page `sources`. `files`
    names a local copy to read for `commands`, `tools`, `agents` or
    `changelog` in place of its URL."""
    given = files or {}
    sources: dict[str, Any] = {}
    lanes: dict[str, dict[str, Any]] = {}
    advisories = [FLOOR]

    def page(
        key: str, url: str, parse: Callable[[str], dict[str, Any]], names: list[str]
    ) -> dict[str, Any]:
        text, err, sources[key] = _read_source(given.get(key), url)
        rows = parse(text) if text is not None else {}
        sources[key]["rows"] = len(rows)
        problems: list[str] = []
        if text is None:
            sources[key]["error"] = err
            problems.append(f"{key} page unread: {err}")
        elif not rows:
            problems.append(f"no rows parsed from the {key} page - its layout changed")
        status = "broken" if problems else "degraded"
        for lane in names:
            lanes[lane] = {
                "status": status,
                "problems": problems,
                "advisories": _stale(key, sources[key]),
            }
        return rows

    commands = page(
        "commands", COMMANDS_URL, parse_commands_table, list(_COMMAND_LANES.values())
    )
    tools = page("tools", TOOLS_URL, parse_tools_table, ["builtin_tools"])
    agents = page("agents", AGENTS_URL, parse_builtin_agents, ["builtin_agents"])

    text, err, sources["changelog"] = _read_source(
        given.get("changelog"), CHANGELOG_URL, "generic"
    )
    history = None
    if text is None:
        sources["changelog"]["error"] = err
        advisories.append(f"changelog unread, no version history attached: {err}")
    else:
        advisories += _stale("changelog", sources["changelog"])
        history = parse_changelog(text, set(commands))

    command_lanes = _command_lanes(commands, history)
    _mark_missing_kinds(lanes, command_lanes, agents)
    broken = [lane for lane, state in lanes.items() if state["status"] == "broken"]
    return {
        **command_lanes,
        "builtin_tools": {
            name: {
                "name": name,
                "description": row["summary"],
                "permission_required": row["permission_required"],
                "user_invocable": False,
                "model_invocable": True,
            }
            for name, row in tools.items()
        },
        "builtin_agents": {
            name: {
                "name": name,
                "description": row["summary"],
                "user_invocable": True,
                "model_invocable": True,
            }
            for name, row in agents.items()
        },
        "integrity": {
            "status": "broken" if len(broken) == len(lanes) else "degraded",
            "lanes": lanes,
            "problems": list(
                dict.fromkeys(p for lane in broken for p in lanes[lane]["problems"])
            ),
            "advisories": advisories,
        },
        "sources": sources,
    }
