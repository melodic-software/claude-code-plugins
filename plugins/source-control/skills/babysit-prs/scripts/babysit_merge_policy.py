#!/usr/bin/env python3
"""Policy for the unattended merge path of the babysit merge gate.

The readers here answer whether `babysit_merge.py --unattended` may merge in one
repository: the pipeline config at the base SHA, the effective rung, the kill
switch, the human-set rung cap, the demotion record, the agent identity, a pull
request's eligibility, and whether an earlier unattended merge is still in
flight. Every reader fails closed: an unreadable or unexpected answer is off,
refuse or not clear, never permissive.

`assess()` composes the readers for one pull request in the wiring order and
is what `babysit_merge.py --unattended` builds its decision on; it takes the
post-merge check as a callable, because that module depends on this one.
`resolve()` reads only the config, for the plain `--merge` refusal of the
agent identity.

`self_logins`, wherever a reader takes it, names only lane or bot self
identities. Every login in it is non-human, as the Design's "Human" definition
says, so a caller that passed the operator's own login would make the operator
non-human for opt-in, trust-hold removals and demotion clears.
"""

from __future__ import annotations

import base64
import binascii
import hashlib
import contextlib
import json
import ntpath
import os
import posixpath
import re
import subprocess
import sys
import tempfile
import time
import urllib.request
from collections import Counter
from collections.abc import (
    Callable,
    Collection,
    Iterable,
    Iterator,
    Mapping,
    Sequence,
)
from dataclasses import asdict, dataclass, field, fields, replace
from datetime import UTC, datetime, timedelta
from functools import partial
from pathlib import Path
from typing import Any
from urllib.parse import quote

import babysit_dependabot as dependabot
import babysit_merge_settings as merge_settings
import babysit_repo_config as repo_config
import babysit_run_cache as run_cache
import babysit_tracker_binding as tracker_binding
import babysit_whole_review as whole_review
from babysit_classify import (
    actor_kind,
    has_blocking_severity,
    has_blocking_text,
    is_dependency_author,
)
from babysit_gh import (
    flatten_paginated_items,
    gh_api_with_headers,
    gh_capture,
    gh_http_status,
    gh_timeout_seconds,
    is_owner_repo_pair,
    pull_request_commits_once,
    record_pull_request_total,
    single_attempt,
)
from diff_risk import (
    FLOOR_ROW_CLASSES,
    MEDIA_SUFFIXES,
    ChangedFile,
    Floor,
    FloorRowError,
    FloorRows,
    floor_for,
    floor_rows,
    glob_match,
    is_trusted_actors_path,
    is_workflow_path,
    is_manifest_path,
)
from babysit_util import (
    is_json_array,
    is_json_object,
    json_array,
    json_object,
    parse_timestamp,
    run_command,
)

AUTHORITY_UNCONFIGURED = "authority-unconfigured"
DEFAULT_BRANCH_UNREADABLE = "default-branch-unreadable"
NOT_ASSESSED = "not-assessed"

CONFIG_PATH = "docs/conventions/pr-pipeline.yaml"
FLOOR_PATHS_KEY = "merge.diff-check.floor-paths"
LOOP_MERGE_KEY = "babysit_loop_merge"
MAX_IN_FLIGHT_CEILING = 24
PARSER = Path(__file__).resolve().parents[3] / "lib" / "parse-concern-value.sh"

RUNG_RANK = {"off": 0, "C2": 2, "C3": 3}
RUNG_NAMES = {"merge": "C2", "merge-reviewed": "C3"}
LOOP_MERGE_RUNG = {
    "human-only": "off",
    "c2-mechanical": "C2",
    "c3-autonomous": "C3",
    "full-autonomy": "C3",
}
UNTRUSTED_PROVENANCE_LABEL = "provenance: untrusted"

OPT_IN_LABEL = "merge: agent-allowed"
# BEGIN merge-hold-labels MERGE_HOLD_LABELS: https://github.com/melodic-software/claude-code-plugins/blob/main/lib/merge-hold-labels.json
MERGE_HOLD_LABELS = (
    "do-not-merge",
    "pr-verify-failed",
    "security: outside-actor",
)
# END merge-hold-labels MERGE_HOLD_LABELS: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py


def merge_hold_labels(extra: Iterable[object] = ()) -> tuple[str, ...]:
    """`MERGE_HOLD_LABELS` joined to the tracker binding's
    `config.merge_hold_labels` (`extra`), as merge-holds.mjs
    `mergeHoldLabels` joins them: the binding adds labels, never removes one;
    blank and non-string entries drop, and so does a built-in label in any
    case."""
    known = {label.casefold() for label in MERGE_HOLD_LABELS}
    listed = (x.strip() for x in extra if isinstance(x, str) and x.strip())
    return (*MERGE_HOLD_LABELS, *(x for x in listed if x.casefold() not in known))


HOLD_SWITCHES = {
    "merge.diff-check.high-path-floor": False,
    "merge.diff-check.path-holds": False,
    "merge.pin-hold": False,
    "merge.vouch-provenance-hold": False,
}
_YAML_BOOLEANS = {
    "true": True,
    "True": True,
    "TRUE": True,
    "false": False,
    "False": False,
    "FALSE": False,
}


def hold_switch(key: str, value: str | None) -> bool:
    """merge-holds.mjs `switchOn` over its `HOLD_SWITCHES` row: on only when
    `value` reads true, off only when it reads false, else
    `HOLD_SWITCHES[key]`. hold-switches.test.mjs holds both tables equal."""
    return _YAML_BOOLEANS.get(value or "", HOLD_SWITCHES[key])


MAX_ADOPTION_IDLE_HOURS = 720
TRUSTED_ACTORS_PATH = ".github/standards/trusted-actors/trusted-actors.json"
STANDARDS_REPO_KEY = "standards_repository"
STANDARDS_TRUSTED_ACTORS = "components/trusted-actors/trusted-actors.json"
STANDARDS_SOURCE_KEY = "trusted_actors_source"
STANDARDS_SOURCES = ("repository", "standards")
RUNG_CAP_VARIABLE = "CLAUDE_LANES_MERGE_RUNG_CAP"
ORG_SWITCH = "CLAUDE_LANES_DISABLED"
REPO_SWITCH = "CLAUDE_LANES_REPO_DISABLED"
DEMOTION_KIND = "babysit-merge-demotion"
FAILURE_KIND = "post-merge-failure"
RECORD_SIGNALS = ("schedule", "dispatch", "canary", "revert", "read-back")
_RECORD_LINE = re.compile(
    rf"<!-- ({DEMOTION_KIND}|{FAILURE_KIND}) sha=([0-9a-f]{{40}}) "
    rf"signal=({'|'.join(RECORD_SIGNALS)}) -->"
)
DEMOTION_MARKER = f"<!-- {DEMOTION_KIND}"
DEMOTION_FILER = "github-actions[bot]"
LEASE_MARKER = "<!-- work-item-lease v1 "

IDENTITY_RE = re.compile(r"^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\[bot\]$")
SHARED_BOTS = frozenset({"github-actions", "dependabot"})
USER_LOGIN_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]{0,38}$")
AUTOMATION_LOGINS = frozenset({"github-actions"})
SHA_RE = re.compile(r"^[0-9a-f]{40}$")
_SEPARATOR = re.compile(r"[\x00-\x1f\x7f-\x9f\u2028\u2029]")
WRITE_PERMISSIONS = frozenset({"admin", "write"})
BLOCKER_ASSOCIATIONS = frozenset({"OWNER", "MEMBER", "COLLABORATOR"})
MERGED_PAGE_SIZE = 100
MERGED_PAGE_LIMIT = 30
ISSUES_PAGE_LIMIT = 10


class PolicyReadError(RuntimeError):
    """A policy input could not be read; callers fail closed."""


class StopReadError(PolicyReadError):
    """A read whose failure stops the path (`reason`), so the identity's
    queued entries leave."""

    def __init__(self, reason: str, message: str) -> None:
        super().__init__(message)
        self.reason = reason


class _SymlinkAt(PolicyReadError):
    """A clone holds a symlink where a file was asked for. The contents API
    follows an in-repository symlink, so the caller reads it there instead."""


@dataclass(frozen=True)
class UnattendedPolicy:
    """The unattended merge policy for one pull request.

    `reason` names the first refusal of an unattended merge; only None lets
    one proceed, and it has no default, so no policy permits a merge by
    omission. `enabled` (Design T20) means the path is configured and no
    identity, credential, kill-switch or post-merge refusal stands; left None
    it follows `reason`. `promoted` is the promotion-evidence read for the
    effective rung's cells, None when not read; a merge needs both.
    `agent_identity` is the configured `merge.agent-identity` login, stripped
    of surrounding whitespace, or None when unset or blank. `details` carries
    the readers' answers for the report; `inputs` carries what the later steps
    (evidence, score, enqueue) read, and is not reported.
    """

    reason: str | None
    agent_identity: str | None = None
    details: Mapping[str, Any] | None = None
    enabled: bool | None = None
    promoted: bool | None = None
    inputs: Mapping[str, Any] | None = None

    def __post_init__(self) -> None:
        identity = (self.agent_identity or "").strip() or None
        object.__setattr__(self, "agent_identity", identity)
        if self.enabled is None:
            object.__setattr__(self, "enabled", self.reason is None)

    def report(self) -> dict[str, Any]:
        return {
            "enabled": self.enabled,
            "promoted": self.promoted,
            "reason": self.reason,
            **(self.details or {}),
        }


def resolve(repo: str, number: int | None = None) -> UnattendedPolicy:
    """The configured agent identity, for the plain `--merge` refusal: the
    pipeline config at the pull request's base SHA combined with the default
    branch head's (the head's alone without a number). It never permits a
    merge. With a number, `details["agentIdentities"]` names every identity
    either side sets, so the plain path refuses each one's token. Raises
    `PolicyReadError` when a pipeline config cannot be read or parsed."""
    if number is None:
        _, sha = _default_branch_head(repo)
    else:
        sha = str(json_object(pull_request(repo, number).get("base")).get("sha"))
    config = read_config_at(repo, sha)
    if config.error:
        raise PolicyReadError(f"{CONFIG_PATH} at {sha}: {config.error}")
    configs = [config]
    if number is not None:
        configs.append(_default_branch_config(repo))
    identities: list[str] = []
    for c in configs:
        login = (c.agent_identity or "").strip()
        if login and login.casefold() not in {i.casefold() for i in identities}:
            identities.append(login)
    reason = NOT_ASSESSED if enabled_authority(config) else AUTHORITY_UNCONFIGURED
    return UnattendedPolicy(
        reason,
        identities[0] if identities else None,
        {"agentIdentities": identities} if number is not None else None,
        enabled=False,
    )


_SHELL_NAMES = frozenset({"bash.exe", "sh.exe", "bash", "sh"})


def _is_wsl_relay(path: str) -> bool:
    folded = path.replace("/", "\\").lower()
    return (
        folded.endswith("\\system32\\bash.exe")
        or folded.endswith("\\sysnative\\bash.exe")
        or "\\windowsapps\\" in folded
    )


def _accept_bash(
    path: str | None, windows: bool, exists: Callable[[str], bool]
) -> bool:
    if not path or not exists(path):
        return False
    base = (ntpath if windows else posixpath).basename(path).lower()
    return base in _SHELL_NAMES and not (windows and _is_wsl_relay(path))


def _path_candidates(env: Mapping[str, str], windows: bool) -> list[str]:
    raw = env.get("PATH")
    raw = env.get("Path", "") if raw is None else raw
    candidates = []
    for entry in raw.split(";" if windows else ":"):
        if windows:
            entry = re.sub(r'^"(.*)"$', r"\1", entry)
            if re.match(r"^(?:[A-Za-z]:)?[\\/]", entry):
                candidates.append(ntpath.join(entry, "bash.exe"))
        elif entry.startswith("/"):
            candidates.append(posixpath.join(entry, "bash"))
    return candidates


def resolve_bash(
    env: Mapping[str, str], platform: str, exists: Callable[[str], bool]
) -> str | None:
    """The bash to run the shared reader with, or None.

    On Windows: `CLAUDE_CODE_GIT_BASH_PATH` when it names bash.exe, sh.exe,
    bash or sh; then Git's `bin\\bash.exe` and `usr\\bin\\bash.exe` under
    Program Files, Program Files (x86) and LOCALAPPDATA\\Programs; then bash.exe
    in each absolute PATH entry. System32, Sysnative and WindowsApps are never
    accepted. Elsewhere: bash in each absolute PATH entry, then /bin/bash and
    /usr/bin/bash.
    """
    windows = platform == "win32"
    if windows:
        configured = env.get("CLAUDE_CODE_GIT_BASH_PATH")
        if _accept_bash(configured, windows, exists):
            return configured
        roots = [env.get("ProgramFiles"), env.get("ProgramFiles(x86)")]
        if env.get("LOCALAPPDATA"):
            roots.append(ntpath.join(env["LOCALAPPDATA"], "Programs"))
        candidates = [
            ntpath.join(root, "Git", *tail, "bash.exe")
            for root in roots
            if root
            for tail in (("bin",), ("usr", "bin"))
        ]
        candidates += _path_candidates(env, windows)
    else:
        candidates = [*_path_candidates(env, windows), "/bin/bash", "/usr/bin/bash"]
    return next((c for c in candidates if _accept_bash(c, windows, exists)), None)


def _shared_bash(tool: str) -> str:
    """This host's `resolve_bash`; raises `PolicyReadError` naming the shared
    YAML `tool` when there is none."""
    platform = "win32" if os.name == "nt" else sys.platform
    bash = resolve_bash(os.environ, platform, os.path.isfile)
    if bash is None:
        raise PolicyReadError(f"no usable bash found to run the shared YAML {tool}")
    return bash


_CONCERN_ANSWERS: dict[Any, dict[str, list[str]] | None] = {}


def _concern_values(
    text: str,
    keys: list[tuple[str, bool]],
    run: Callable[..., Any] | None = None,
) -> dict[str, list[str]] | None:
    """Each key's values from a YAML document through the shared reader,
    run through `run` (default `run_command`).

    None when the reader rejects the document (`--strict` exit 3). Any other
    failure raises. With the default runner an answer is read once per
    process (`_CONCERN_ANSWERS`, keyed by document, keys, reader script,
    runner and environment, of which it is a pure function), since
    `read_config_at` reads the same few texts at hundreds of commits per gate
    run; a rejection or failure is read again, so a one-off reader failure
    never sticks.
    """
    if run is not None:
        return _read_concern_values(text, keys, run)
    key = (
        text,
        tuple(keys),
        str(PARSER),
        run_command,
        tuple(sorted(os.environ.items())),
    )
    found = _CONCERN_ANSWERS.get(key)
    if found is None:
        found = _read_concern_values(text, keys, run_command)
        if found is None:
            return None
        _CONCERN_ANSWERS[key] = found
    return {k: list(v) for k, v in found.items()}


_PARSE_AS_READER = (
    'text="$(<"$1")"; LC_ALL=C awk -v STRICT=1 -f "$0" <<<"$text" || exit 3'
)


def _reader_lines(values: list[bytes]) -> list[str]:
    """The lines a text-mode `run` reads from the shared reader printing
    `values`, one per line: UTF-8, with `\\r\\n` and `\\r` read as `\\n`. Split
    at `\\n` alone, so U+0085 or U+2028 stays in a value for `_SEPARATOR`
    to refuse."""
    printed = b"".join(value + b"\n" for value in values).decode("utf-8")
    return printed.replace("\r\n", "\n").replace("\r", "\n").split("\n")


def _read_concern_values(
    text: str, keys: list[tuple[str, bool]], run: Callable[..., Any]
) -> dict[str, list[str]] | None:
    """`_concern_values`, read through the shared parser every time: one parse
    of the document, each key's values then selected from its records as
    `parse-concern-value.sh --strict [--list]` selects them.

    `_PARSE_AS_READER` gives the parser the script's own input, the document
    read by `$(<file)` through a here-string, so trailing newlines and NUL
    bytes reach yaml-subset.awk as they do there; any awk failure exits 3."""
    bash = _shared_bash("reader")
    if not keys:
        return {}
    with tempfile.TemporaryDirectory() as tmp:
        document = Path(tmp) / "concern.yaml"
        document.write_text(text, encoding="utf-8")
        awk = str(PARSER.with_name("yaml-subset.awk"))
        try:
            proc = run(
                [bash, "-c", _PARSE_AS_READER, awk, str(document)],
                allowed_executables=(bash,),
                check=False,
                binary=True,
            )
        except (RuntimeError, ValueError, OSError) as exc:
            raise PolicyReadError(f"the shared YAML reader failed: {exc}") from exc
    if proc.returncode == 3:
        return None
    if proc.returncode != 0:
        raise PolicyReadError(
            f"the shared YAML reader exited {proc.returncode}: {proc.stderr.strip()}"
        )
    records = [line.partition(b"\t") for line in proc.stdout.split(b"\n")]
    values: dict[str, list[str]] = {}
    for key, as_list in keys:
        name = key.encode()
        if as_list:
            item = re.compile(re.escape(name + b".") + rb"[0-9]+")
            raw = [value for found, _, value in records if item.fullmatch(found)]
        else:
            raw = next(([value] for found, _, value in records if found == name), [])
        kept = [stripped for value in raw if (stripped := value.removesuffix(b"/"))]
        try:
            lines = _reader_lines(kept)
        except ValueError as exc:
            raise PolicyReadError(f"the shared YAML reader failed: {exc}") from exc
        found = [line for line in lines if line]
        if any(_SEPARATOR.search(line) for line in found):
            return None
        values[key] = found
    return values


_FLOOR_ROWS: dict[str, FloorRows] = {}


def floor_paths_in(text: str) -> FloorRows:
    """The `merge.diff-check.floor-paths` rows of a pipeline document, read once
    per document from its `yaml_records`, since the shared reader's `--list`
    prints scalar items alone. Raises `FloorRowError` on a row the floor
    cannot use, and `PolicyReadError` when the parser cannot run or rejects
    the document."""
    if text not in _FLOOR_ROWS:
        _FLOOR_ROWS[text] = floor_rows(_records_below(text, FLOOR_PATHS_KEY))
    return _FLOOR_ROWS[text]


_ISSUE_STATUS: dict[str, IssueStatusConfig | None] = {}


def _issue_status_config(text: str) -> IssueStatusConfig | None:
    """The `models.issue-status` block of a pipeline document, read once per
    document from its `yaml_records`: None when it has none, and an
    `IssueStatusConfig` whose `error` names the fault when the block or the
    document cannot be read whole."""
    if "issue-status" not in text:
        return None
    if text not in _ISSUE_STATUS:
        try:
            rows = _records_below(text, ISSUE_STATUS_KEY)
            _ISSUE_STATUS[text] = _issue_status_rows(rows) if rows else None
        except PolicyReadError as exc:
            _ISSUE_STATUS[text] = IssueStatusConfig(0, (), (), (), str(exc))
    return _ISSUE_STATUS[text]


def _issue_status_rows(rows: Mapping[str, str]) -> IssueStatusConfig:
    """`_issue_status_config` of the block's records, keyed below
    `ISSUE_STATUS_KEY`."""

    def items(prefix: str) -> dict[str, str]:
        return {k[len(prefix) :]: v for k, v in rows.items() if k.startswith(prefix)}

    def listed(prefix: str, parts: tuple[str, ...] = ("",)) -> list[dict[str, str]]:
        found = items(prefix)
        count = len(found) // len(parts)
        keys = [f"{i}{f and '.'}{f}" for i in range(count) for f in parts]
        if sorted(found) != sorted(keys) or not all(found.values()):
            raise ValueError(f"{prefix.rstrip('.')} is not a list of {parts}")
        return [{f: found[f"{i}{f and '.'}{f}"] for f in parts} for i in range(count)]

    def ident(value: str) -> bool:
        return re.fullmatch(r"[1-9][0-9]*", value) is not None

    try:
        field_id = rows.get("field-id") or ""
        if not ident(field_id):
            raise ValueError(f"field-id {field_id!r} is not an id")
        options = tuple(items("options.").items())
        states = [state for _, state in options]
        if not options or not all(ident(o) and s for o, s in options):
            raise ValueError("options must map option ids to states")
        if len(set(states)) != len(states):
            raise ValueError("options map two option ids to one state")
        setters = (
            listed("bot-setters.", ("id", "login"))
            if any(k == "bot-setters" or k.startswith("bot-setters.") for k in rows)
            else None
        )
        if setters is not None and not all(ident(s["id"]) for s in setters):
            raise ValueError("a bot-setters id is not an id")
        if {k.rsplit(".", 1)[0] for k in items("labels.")} - set(states):
            raise ValueError("labels names a state no option maps")
        labels = tuple(
            (state, tuple(row[""] for row in listed(f"labels.{state}.")))
            for state in states
        )
        if not all(names for _, names in labels):
            raise ValueError("labels gives a mapped state no label")
        order = tuple(row[""] for row in listed("order."))
        if sorted(order) != sorted(states):
            raise ValueError("order must list every mapped state once")
        if "hold-states" in rows:
            raise ValueError("hold-states is not a list of states")
        holds = tuple(row[""] for row in listed("hold-states."))
        if set(holds) - set(states):
            raise ValueError("hold-states names a state no option maps")
        if any(k.startswith("ready-state.") for k in rows):
            raise ValueError("ready-state is not a state")
        ready = rows.get("ready-state") or ""
        if ready and ready not in states:
            raise ValueError("ready-state names a state no option maps")
        holds = holds or HOLD_STATES
        ready = ready or READY_STATE
    except ValueError as exc:
        return IssueStatusConfig(0, (), (), (), f"{ISSUE_STATUS_KEY}: {exc}")
    return IssueStatusConfig(
        int(field_id),
        options,
        labels,
        order,
        hold_states=holds,
        ready_state=ready,
        bot_setters=None
        if setters is None
        else tuple((int(s["id"]), s["login"]) for s in setters),
    )


def yaml_records(text: str) -> dict[str, str]:
    """A YAML document's `lib/yaml-subset.awk` records: each scalar's dotted
    key to its value. Raises `PolicyReadError` when the parser cannot run or
    rejects the document."""
    bash = _shared_bash("parser")
    with tempfile.TemporaryDirectory() as tmp:
        document = Path(tmp) / "concern.yaml"
        try:
            document.write_text(text, encoding="utf-8")
            proc = run_command(
                [bash, "-c", 'LC_ALL=C exec awk -f "$0" "$1"']
                + [str(PARSER.with_name("yaml-subset.awk")), str(document)],
                allowed_executables=(bash,),
                check=False,
            )
        except (RuntimeError, ValueError, OSError) as exc:
            raise PolicyReadError(f"the shared YAML parser failed: {exc}") from exc
    if proc.returncode != 0:
        raise PolicyReadError(f"the shared YAML parser exited {proc.returncode}")
    pairs = (line.partition("\t") for line in proc.stdout.split("\n") if line)
    return {key: value for key, _, value in pairs}


def _records_below(text: str, key: str) -> dict[str, str]:
    """The `yaml_records` of `text` at `key` and below it, each keyed by what
    follows `key.`."""
    return {
        k[len(key) + 1 :]: value
        for k, value in yaml_records(text).items()
        if k == key or k.startswith(f"{key}.")
    }


def _merge_names(text: str, key: str) -> bool:
    """Whether the top-level `merge` mapping holds `key` at all. The shared
    reader prints nothing for an empty or non-scalar value, as for an absent
    key; the document already parsed as the block-style subset."""
    lines = [
        line
        for line in text.splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    base = len(lines[0]) - len(lines[0].lstrip(" ")) if lines else 0
    entry = re.compile(r"""(\s*)(["']?)([^"':]+)\2\s*:(\s|$)""")
    inside, child = False, None
    for line in lines:
        found = entry.match(line)
        indent = len(line) - len(line.lstrip(" "))
        if indent <= base:
            inside = indent == base and found is not None and found[3] == "merge"
            child = None
        elif inside and found is not None:
            child = indent if child is None else child
            if indent == child and found[3] == key:
                return True
    return False


def _split_repo(repo: str) -> tuple[str, str]:
    owner, _, name = repo.partition("/")
    if not is_owner_repo_pair(owner, name):
        raise PolicyReadError(f"not an owner/repo pair: {repo!r}")
    return owner, name


def _get(endpoint: str, env: Mapping[str, str] | None = None) -> tuple[int | None, Any]:
    """(status, payload): 200 and the JSON on success; on failure the status gh
    reported, or None when it named none. `env` overrides gh's environment."""
    return _gh_api(["api", endpoint], env)


def _get_pages(
    endpoint: str, env: Mapping[str, str] | None = None
) -> tuple[int | None, Any]:
    """`_get` of the activity `endpoint` page by page, one payload entry per
    page (merge-holds.mjs `branchActivity`): the API ignores `page`, so each
    next page is `endpoint` plus the `after` cursor of the answer's Link
    rel="next", as the link spells it; a short page, or one that is no list,
    ends the read. A failed read on any page gives its status and None. A full
    page with no next link, a next link with no new cursor, or a full
    ACTIVITY_PAGES-th page raises with no further read. The pages share the
    one timeout a single call gets."""
    deadline = time.monotonic() + gh_timeout_seconds()
    pages: list[Any] = []
    cursors: set[str] = set()
    path = endpoint
    while len(cursors) < ACTIVITY_PAGES:
        left = deadline - time.monotonic()
        if left <= 0:
            return None, None
        try:
            proc, headers = gh_api_with_headers(
                ["api", path], timeout_seconds=left, env_overrides=env
            )
        except (RuntimeError, ValueError, OSError):
            return None, None
        if proc.returncode != 0:
            return gh_http_status(proc.stderr or ""), None
        try:
            page = json.loads(proc.stdout) if proc.stdout.strip() else None
        except ValueError:
            return None, None
        pages.append(page)
        if not is_json_array(page) or len(page) < 100:
            return 200, pages
        following = re.search(r'<([^>]*)>;\s*rel="next"', headers.get("link", ""))
        if following is None:
            raise PolicyReadError(
                "the branch's push history has a full page with no next link"
            )
        after = re.search(r"[?&]after=([^&#]+)", following[1])
        if after is None or after[1] in cursors:
            raise PolicyReadError("the branch's push history names no new page")
        cursors.add(after[1])
        path = f"{endpoint}&after={after[1]}"
    raise PolicyReadError(f"the branch's push history runs past {ACTIVITY_PAGES} pages")


def _gh_api(args: list[str], env: Mapping[str, str] | None) -> tuple[int | None, Any]:
    try:
        proc = gh_capture(args, **({"env_overrides": env} if env else {}))
    except (RuntimeError, ValueError, OSError):
        return None, None
    if proc.returncode != 0:
        return gh_http_status(proc.stderr or ""), None
    try:
        return 200, json.loads(proc.stdout) if proc.stdout.strip() else None
    except ValueError:
        return None, None


def _paginated(
    endpoint: str,
    label: str,
    items_key: str | None = None,
    env: Mapping[str, str] | None = None,
) -> list[dict[str, Any]]:
    try:
        proc = gh_capture(
            ["api", endpoint, "--paginate", "--slurp"],
            **({"env_overrides": env} if env else {}),
        )
    except (RuntimeError, ValueError, OSError) as exc:
        raise PolicyReadError(f"{label}: {exc}") from exc
    if proc.returncode != 0:
        raise PolicyReadError(
            f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
        )
    try:
        return flatten_paginated_items(
            json.loads(proc.stdout), label, items_key=items_key
        )
    except (ValueError, RuntimeError) as exc:
        raise PolicyReadError(f"{label}: {exc}") from exc


def names_nothing(text: Any, field: str) -> bool:
    """Whether a GraphQL answer says only that `repository.<field>` names
    nothing: null there, and every error a NOT_FOUND at that path, as GitHub
    answers `issueOrPullRequest` for a number that is no issue or pull
    request (a `Refs: #<n>` typo). gh exits nonzero on it."""
    try:
        payload = json.loads(text or "")
    except ValueError:
        return False
    if not is_json_object(payload):
        return False
    repository = json_object(payload.get("data")).get("repository")
    errors = payload.get("errors")
    return (
        is_json_object(repository)
        and field in repository
        and repository[field] is None
        and is_json_array(errors)
        and bool(errors)
        and all(
            is_json_object(e)
            and e.get("type") == "NOT_FOUND"
            and e.get("path") == ["repository", field]
            for e in errors
        )
    )


def _graphql(
    query: str, label: str, missing: str | None = None, **variables: str | int | None
) -> dict[str, Any]:
    """The query's data. A NOT_FOUND for `repository.<missing>` alone
    (`names_nothing`) reads as `missing` an empty object, so a null there
    without that error stays apart; any other error raises."""
    args = ["api", "graphql", "-f", f"query={query}"]
    for name, value in variables.items():
        if value is not None:
            args += ["-F" if isinstance(value, int) else "-f", f"{name}={value}"]
    try:
        proc = gh_capture(args)
    except (RuntimeError, ValueError, OSError) as exc:
        raise PolicyReadError(f"{label}: {exc}") from exc
    if missing and names_nothing(proc.stdout, missing):
        return {"repository": {missing: {}}}
    if proc.returncode != 0:
        raise PolicyReadError(
            f"{label}: {(proc.stderr or '').strip() or proc.returncode}"
        )
    try:
        payload = json.loads(proc.stdout)
    except ValueError as exc:
        raise PolicyReadError(f"{label}: {exc}") from exc
    if (
        not is_json_object(payload)
        or payload.get("errors")
        or not is_json_object(payload.get("data"))
    ):
        raise PolicyReadError(f"{label}: the response carried no data")
    return payload["data"]


def _login_key(login: Any) -> str:
    """A login compared across REST (`app[bot]`) and GraphQL (`app`) spellings."""
    return str(login or "").strip().casefold().removesuffix("[bot]")


def _time(value: Any) -> datetime:
    """A timestamp with an offset; anything else, a naive one included, raises
    `PolicyReadError` rather than a comparison `TypeError` later."""
    try:
        parsed = datetime.fromisoformat(str(value))
    except ValueError as exc:
        raise PolicyReadError(f"not a timestamp: {value!r}") from exc
    if parsed.utcoffset() is None:
        raise PolicyReadError(f"a timestamp without an offset: {value!r}")
    return parsed


def _stamp(moment: datetime) -> str:
    """`moment` to the second in UTC, as a `created=` qualifier names it."""
    return moment.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def _has_next_page(info: dict[str, Any], label: str) -> bool:
    """`pageInfo.hasNextPage`, which must be a boolean: only False ends a read."""
    more = info.get("hasNextPage")
    if not isinstance(more, bool):
        raise PolicyReadError(f"{label}: a page without a boolean hasNextPage")
    return more


def _rest_actor(actor: Any) -> dict[str, Any] | None:
    actor = json_object(actor)
    if not actor:
        return None
    return {"__typename": actor.get("type"), "login": actor.get("login")}


RISK_ESCALATION_MINUTES = 60
QUARANTINE_DAYS = 7
MAX_QUARANTINE_DAYS = 30
CONFIRM_WAIT_MINUTES = 55
MAX_CONFIRM_WAIT_MINUTES = 60
MAX_VERIFY_FAILS = 3
VERIFY_CAP_ATTEMPTS = 1
LATEST_PASS = "latest-pass"
SAME_CHANGE_CARRIES = "same-change-carries"
EARLIER_FAIL_SUPERSEDE_MODES = (LATEST_PASS, SAME_CHANGE_CARRIES)
QUEUE_EJECTION_INFRA_CAUSES = (
    "rate-limit",
    "read-floor",
    "verify-unreadable",
    "kill-switch",
    "lost-runner",
    "main-red",
)


@dataclass(frozen=True)
class PipelineConfig:
    """The merge config at one commit, `base_sha`. `rung` is "off" on any
    doubt; `error` names a pipeline-file parse error, which leaves every other
    key unread. The gate combines the base's with the default branch head's
    (`stricter_config`)."""

    @property
    def floor(self) -> Floor:
        return floor_for(self.floor_paths)

    base_sha: str
    rung: str
    authority: str | None
    agent_identity: str | None
    max_changed_lines: int | None
    denied_paths: tuple[str, ...]
    loop_merge: str | None
    error: str | None = None
    notes: tuple[str, ...] = ()
    report_only: bool = False
    require_verifier_verdict: bool = False
    dependabot_mode: str = "off"
    dependabot_majors: str = "hold"
    high_path_floor: bool = False
    floor_paths: FloorRows = ()
    path_holds: bool = False
    pin_hold: bool = False
    vouch_provenance_hold: bool = False
    max_changed_files: int | None = None
    max_in_flight: int = 1
    max_queue_ejections: int = 2
    queue_ejection_infra_causes: tuple[str, ...] = QUEUE_EJECTION_INFRA_CAUSES
    risk_escalation_minutes: int = RISK_ESCALATION_MINUTES
    max_verify_fails: int = MAX_VERIFY_FAILS
    verify_cap_attempts: int = VERIFY_CAP_ATTEMPTS
    earlier_fail_supersede: str = LATEST_PASS
    check_inputs: tuple[str, ...] = ()
    head_check_inputs: tuple[str, ...] = ()
    adoption_idle_hours: int | None = None
    spec_from_body_apps: tuple[int, ...] = ()
    self_merging_apps: tuple[int, ...] = ()
    quarantine_days: int = QUARANTINE_DAYS
    confirm_wait_minutes: int = CONFIRM_WAIT_MINUTES
    lane_prs: str | None = None
    issue_holds: tuple[str, ...] = ()
    issue_status: IssueStatusConfig | None = None
    baseline_file: str | None = None
    synced_copy_apps: tuple[int, ...] = ()
    synced_copy_branch: str | None = None


HOLD_STATES = (
    "needs-human",
    "needs-owner-decision",
    "needs-reporter-info",
    "needs-spec",
)
READY_STATE = "agent-ready"


@dataclass(frozen=True)
class IssueStatusConfig:
    """`models.issue-status` (`ISSUE_STATUS_KEY`): the field id, each option
    id with its state, each state's labels, and the collapse order. `error` names a malformed block, which
    `issue_status` refuses to read. `hold_states` and `ready_state` are the
    block's `hold-states` and `ready-state`, else `HOLD_STATES` and
    `READY_STATE`. `bot_setters` is the block's `bot-setters` (id, login)
    pairs, None when it has none."""

    field_id: int
    options: tuple[tuple[str, str], ...]
    labels: tuple[tuple[str, tuple[str, ...]], ...]
    order: tuple[str, ...]
    error: str | None = None
    hold_states: tuple[str, ...] = HOLD_STATES
    ready_state: str = READY_STATE
    bot_setters: tuple[tuple[int, str], ...] | None = None


ISSUE_STATUS_KEY = "models.issue-status"
ACTIONS_BOT = (41898282, "github-actions[bot]")
STATUS_LANES_APP = "melodic-automation-lanes[bot]"
# The one App whose field values count for every state, read only from the
# operator's settings: https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/hook-config-delivery/README.md
LANES_APP_LOGIN = merge_settings.load().issue_status_app_login


LANE_PRS_MODES = ("native", "gate")
ISSUE_HOLDS_KEY = "activities.resolve-issue.applies-when.labels-absent"


MAX_QUEUE_EJECTIONS_LIMIT = 20

LOCAL_BABYSIT = "local-babysit"
PR_MERGE = "pr-merge"
DEPENDABOT_MODES = ("off", "report", "enforce")
DEPENDABOT_MAJORS = ("hold", "review")
MAJOR_HELD = "dependabot-major-held"


def enabled_authority(config: PipelineConfig) -> str | None:
    """The unattended authority the config enables, or None: local-babysit
    as named, or pr-merge (also the meaning of an absent authority) once an
    agent identity is set, since an unset identity leaves that path inert."""
    authority = config.authority or PR_MERGE
    if authority == LOCAL_BABYSIT or (authority == PR_MERGE and config.agent_identity):
        return authority
    return None


def _file_at(
    owner: str, name: str, path: str, sha: str, *, probe: bool = True
) -> str | None:
    """The file's text at `sha`, or None when absent from a readable tree;
    with `probe` False, None on any 404."""
    status, payload = _get(f"repos/{owner}/{name}/contents/{path}?ref={sha}")
    if status == 404 and not probe:
        return None
    if status == 404:
        root, _ = _get(f"repos/{owner}/{name}/contents?ref={sha}")
        if root == 200:
            return None
        raise PolicyReadError(
            f"{path} answered 404 and the repository contents at {sha} are not "
            "readable, so the file may exist but be hidden from this token"
        )
    if status != 200:
        raise PolicyReadError(f"{path} at {sha} could not be read (status {status})")
    try:
        if not (
            is_json_object(payload)
            and payload.get("type") == "file"
            and payload.get("encoding") == "base64"
        ):
            raise ValueError("response is not a base64 file payload")
        return base64.b64decode(str(payload.get("content") or "")).decode("utf-8")
    except (ValueError, binascii.Error) as exc:
        raise PolicyReadError(f"{path} at {sha} is unreadable: {exc}") from exc


def _team_loop_merge(text: str) -> tuple[str | None, str | None]:
    """(`babysit_loop_merge` from the team YAML or None when it sets none,
    a note when the file cannot be trusted). A file the shared reader
    rejects, or an empty, non-scalar or unknown value, is a note."""
    path = repo_config.YAML_CONFIG_PATH
    values = _concern_values(text, [(LOOP_MERGE_KEY, False)])
    if values is None:
        return None, f"{path}: the shared YAML reader rejects it"
    found = values[LOOP_MERGE_KEY]
    if not found:
        if re.search(rf"^{LOOP_MERGE_KEY}[ \t]*:", text, re.M):
            return None, f"{path}: {LOOP_MERGE_KEY} is not a scalar value"
        return None, None
    if found[0] not in LOOP_MERGE_RUNG:
        return None, f"{path}: {LOOP_MERGE_KEY} {found[0]!r} is not a known value"
    return found[0], None


def _resolve_loop_merge(
    file_at: Callable[[str, str], str | None], base_sha: str, notes: list[str]
) -> str | None:
    """`babysit_loop_merge` from the team YAML at `base_sha`, or None (off)
    when it sets none. A YAML that is unreadable or untrustworthy yields None
    (off) with a note. The retired `.claude/source-control.md` is not read."""
    try:
        team_text = file_at(repo_config.YAML_CONFIG_PATH, base_sha)
    except PolicyReadError as exc:
        notes.append(f"{repo_config.YAML_CONFIG_PATH} unreadable: {exc}")
        return None
    team, note = _team_loop_merge(team_text) if team_text is not None else (None, None)
    if note:
        notes.append(note)
        return None
    return team


def read_config_at(
    repo: str,
    base_sha: str,
    file_at: Callable[[str, str], str | None] | None = None,
) -> PipelineConfig:
    """`merge:` from `docs/conventions/pr-pipeline.yaml` and `babysit_loop_merge`
    (`_resolve_loop_merge`: `docs/conventions/source-control.yaml`), all read
    at `base_sha` through
    `file_at(path, sha)` (text, or None when absent), by default a local clone
    holding `base_sha` (`_clones_holding`), else a checkout of `base_sha`
    (`_config_checkout`), else the contents API. A pipeline
    file the shared reader rejects is off; an absent one has no merge block
    (rung off, authority unset). Raises `PolicyReadError` when the pipeline
    file cannot be read.
    """
    owner, name = _split_repo(repo)
    if not SHA_RE.fullmatch(base_sha or ""):
        raise PolicyReadError(f"base SHA is not a 40-hex commit id: {base_sha!r}")
    if file_at is None:
        root = next(_clones_holding(base_sha), None)
        checkout = _config_checkout(base_sha)

        def file_at(path: str, sha: str) -> str | None:
            if root is not None:
                try:
                    return _git_file_at(root, path, sha)
                except _SymlinkAt:
                    pass
            if checkout is not None and sha == base_sha:
                try:
                    return _git_file_at(checkout, path, sha)
                except PolicyReadError:
                    pass
            return _file_at(owner, name, path, sha)

    notes: list[str] = []
    loop_merge = _resolve_loop_merge(file_at, base_sha, notes)

    text = file_at(CONFIG_PATH, base_sha)
    off = PipelineConfig(base_sha, "off", None, None, None, (), loop_merge)
    if text is None:
        return off
    values = _concern_values(
        text,
        [
            ("merge.rung", False),
            ("merge.authority", False),
            ("merge.agent-identity", False),
            ("merge.diff-check.max-changed-lines", False),
            ("merge.diff-check.max-changed-files", False),
            ("merge.diff-check.high-path-floor", False),
            ("merge.diff-check.path-holds", False),
            ("merge.pin-hold", False),
            ("merge.vouch-provenance-hold", False),
            ("merge.diff-check.c2-contradictions", False),
            ("merge.diff-check.denied-paths", True),
            ("merge.report-only", False),
            ("merge.require-verifier-verdict", False),
            ("merge.dependabot.mode", False),
            ("merge.dependabot.majors", False),
            ("merge.max-in-flight", False),
            ("merge.max-queue-ejections", False),
            ("merge.queue-ejection-infra-causes", True),
            ("merge.risk-escalation-minutes", False),
            ("merge.max-verify-fails", False),
            ("merge.verify-cap-attempts", False),
            ("merge.earlier-fail-supersede", False),
            ("merge.check-inputs", True),
            ("adoption.idle-hours", False),
            ("adoption.spec-from-body-apps", True),
            ("adoption.self-merging-apps", True),
            ("merge.quarantine-days", False),
            ("red-main.confirm-wait-minutes", False),
            ("merge.lane-prs", False),
            ("merge.baseline-file", False),
            ("merge.synced-copy.apps", True),
            ("merge.synced-copy.branch", False),
            (ISSUE_HOLDS_KEY, True),
        ],
    )
    if values is None:
        return PipelineConfig(
            base_sha, "off", None, None, None, (), loop_merge, "config-parse-error"
        )

    def scalar(key: str) -> str | None:
        found = values[key]
        return found[0] if found else None

    rung = rung_code(scalar("merge.rung")) or "off"
    if rung not in RUNG_RANK:
        notes.append(
            f"merge.rung {rung!r} is not off, merge (C2) or merge-reviewed (C3)"
        )
        rung = "off"
    lines = scalar("merge.diff-check.max-changed-lines")
    if lines is not None and not re.fullmatch(r"[0-9]+", lines):
        notes.append(f"merge.diff-check.max-changed-lines {lines!r} is not a count")
        rung, lines = "off", None
    files = scalar("merge.diff-check.max-changed-files")
    if files is not None and not re.fullmatch(r"[0-9]+", files):
        notes.append(f"merge.diff-check.max-changed-files {files!r} is not a count")
        rung, files = "off", None

    try:
        floor_paths = floor_paths_in(text)
    except FloorRowError as exc:
        notes.append(f"merge.diff-check.floor-paths: {exc}")
        rung, floor_paths = "off", ()

    def switch(key: str) -> bool:
        value = scalar(key)
        if value not in (None, "true", "false"):
            notes.append(f"{key} {value!r} is not true or false")
        return value not in (None, "false")

    def hold(key: str) -> bool:
        value = scalar(key)
        if value is not None and value not in _YAML_BOOLEANS:
            notes.append(f"{key} {value!r} is not true or false")
        return hold_switch(key, value)

    high_path_floor = hold("merge.diff-check.high-path-floor")
    path_holds = hold("merge.diff-check.path-holds")
    pin_hold = hold("merge.pin-hold")
    vouch_provenance_hold = hold("merge.vouch-provenance-hold")
    if scalar("merge.diff-check.c2-contradictions") not in (None, "false"):
        notes.append(
            "merge.diff-check.c2-contradictions is retired and has no effect:"
            " no work class is read"
        )

    def choice(key: str, allowed: tuple[str, ...], problem: str) -> str:
        """`key`'s value when `allowed` holds it, else `allowed[0]`, with a
        note when the value was set."""
        value = scalar(key) or allowed[0]
        if value not in allowed:
            notes.append(f"{key} {value!r} {problem}")
            return allowed[0]
        return value

    def bounded(
        key: str, pattern: str, ceiling: int | None, problem: str
    ) -> str | None:
        """`key`'s value, or None with a note when it does not fullmatch
        `pattern` or exceeds `ceiling`."""
        value = scalar(key)
        if value is None or (
            re.fullmatch(pattern, value) and (ceiling is None or int(value) <= ceiling)
        ):
            return value
        notes.append(f"{key} {value!r} {problem}")
        return None

    def app_ids(key: str, consequence: str) -> tuple[int, ...]:
        """`key`'s App ids, or none with a note when an entry is not an id."""
        ids = values[key]
        if all(re.fullmatch(r"[1-9][0-9]*", i) for i in ids):
            return tuple(int(i) for i in ids)
        notes.append(
            f"{key} {ids!r} holds an entry that is not an account id; {consequence}"
        )
        return ()

    report_only = switch("merge.report-only")
    verdict = switch("merge.require-verifier-verdict")
    dependabot_mode = choice(
        "merge.dependabot.mode", DEPENDABOT_MODES, "is not off, report or enforce"
    )
    dependabot_majors = choice(
        "merge.dependabot.majors", DEPENDABOT_MAJORS, "is not hold or review"
    )
    in_flight_cap = bounded(
        "merge.max-in-flight",
        r"[1-9][0-9]*",
        MAX_IN_FLIGHT_CEILING,
        f"is not a count from 1 to {MAX_IN_FLIGHT_CEILING}",
    )
    ejections = bounded(
        "merge.max-queue-ejections",
        r"[1-9][0-9]?",
        MAX_QUEUE_EJECTIONS_LIMIT,
        f"is not a count from 1 to {MAX_QUEUE_EJECTIONS_LIMIT}",
    )
    infra_causes = QUEUE_EJECTION_INFRA_CAUSES
    if _merge_names(text, "queue-ejection-infra-causes"):
        named = values["merge.queue-ejection-infra-causes"]
        infra_causes = tuple(c for c in named if c in QUEUE_EJECTION_INFRA_CAUSES)
        if unknown := [c for c in named if c not in QUEUE_EJECTION_INFRA_CAUSES]:
            notes.append(
                f"merge.queue-ejection-infra-causes {unknown!r} is not among "
                f"{list(QUEUE_EJECTION_INFRA_CAUSES)!r}; those ejections count"
            )
    escalation_minutes = bounded(
        "merge.risk-escalation-minutes",
        r"0|[1-9][0-9]*",
        None,
        "is not a whole number of minutes",
    )
    verify_fails = scalar("merge.max-verify-fails")
    if verify_fails is None and _merge_names(text, "max-verify-fails"):
        verify_fails = ""
    if verify_fails is not None and not re.fullmatch(r"[1-9][0-9]*", verify_fails):
        notes.append(
            f"merge.max-verify-fails {verify_fails!r} is not a count of 1 or more"
        )
        verify_fails = "1"
    cap_attempts = scalar("merge.verify-cap-attempts")
    if cap_attempts is None and _merge_names(text, "verify-cap-attempts"):
        cap_attempts = ""
    if cap_attempts is not None and not re.fullmatch(r"0|[1-9][0-9]*", cap_attempts):
        notes.append(
            f"merge.verify-cap-attempts {cap_attempts!r} is not a whole number"
        )
        cap_attempts = "0"
    supersede = scalar("merge.earlier-fail-supersede")
    if supersede is None:
        named = _merge_names(text, "earlier-fail-supersede")
        supersede = "" if named else LATEST_PASS
    if supersede not in EARLIER_FAIL_SUPERSEDE_MODES:
        notes.append(
            f"merge.earlier-fail-supersede {supersede!r} is not "
            f"{LATEST_PASS} or {SAME_CHANGE_CARRIES}; an earlier FAIL carries"
        )
        supersede = SAME_CHANGE_CARRIES
    idle_hours = bounded(
        "adoption.idle-hours",
        r"[1-9][0-9]{0,2}",
        MAX_ADOPTION_IDLE_HOURS,
        f"is not a whole number from 1 to {MAX_ADOPTION_IDLE_HOURS}; "
        "nothing is adopted",
    )
    body_apps = app_ids(
        "adoption.spec-from-body-apps", "every App needs a closing issue"
    )
    self_merging = app_ids(
        "adoption.self-merging-apps", "every App gets its reasons comment"
    )
    synced_apps = app_ids(
        "merge.synced-copy.apps", "no App's pull request skips pr-verify"
    )
    quarantine_days = bounded(
        "merge.quarantine-days",
        r"[1-9][0-9]?",
        MAX_QUARANTINE_DAYS,
        f"is not a count from 1 to {MAX_QUARANTINE_DAYS}",
    )
    confirm_wait = bounded(
        "red-main.confirm-wait-minutes",
        r"0|[1-9][0-9]?",
        MAX_CONFIRM_WAIT_MINUTES,
        f"is not a whole number from 0 to {MAX_CONFIRM_WAIT_MINUTES}",
    )
    lane_prs: str | None = scalar("merge.lane-prs") or "native"
    if lane_prs not in LANE_PRS_MODES:
        notes.append(f"merge.lane-prs {lane_prs!r} is not native or gate")
        lane_prs = None
    issue_status = _issue_status_config(text)
    if issue_status is not None and issue_status.error:
        notes.append(f"{issue_status.error}; every linked issue is held")
    return PipelineConfig(
        base_sha=base_sha,
        rung=rung,
        authority=scalar("merge.authority"),
        agent_identity=scalar("merge.agent-identity"),
        max_changed_lines=int(lines) if lines else None,
        denied_paths=tuple(values["merge.diff-check.denied-paths"]),
        loop_merge=loop_merge,
        notes=tuple(notes),
        report_only=report_only,
        require_verifier_verdict=verdict,
        dependabot_mode=dependabot_mode,
        dependabot_majors=dependabot_majors,
        high_path_floor=high_path_floor,
        floor_paths=floor_paths,
        path_holds=path_holds,
        pin_hold=pin_hold,
        vouch_provenance_hold=vouch_provenance_hold,
        max_changed_files=int(files) if files else None,
        max_in_flight=int(in_flight_cap) if in_flight_cap else 1,
        max_queue_ejections=int(ejections) if ejections else 2,
        queue_ejection_infra_causes=infra_causes,
        risk_escalation_minutes=int(escalation_minutes)
        if escalation_minutes is not None
        else RISK_ESCALATION_MINUTES,
        max_verify_fails=int(verify_fails) if verify_fails else MAX_VERIFY_FAILS,
        verify_cap_attempts=int(cap_attempts)
        if cap_attempts is not None
        else VERIFY_CAP_ATTEMPTS,
        earlier_fail_supersede=supersede,
        check_inputs=tuple(values["merge.check-inputs"]),
        adoption_idle_hours=int(idle_hours) if idle_hours else None,
        spec_from_body_apps=body_apps,
        self_merging_apps=self_merging,
        quarantine_days=int(quarantine_days) if quarantine_days else QUARANTINE_DAYS,
        confirm_wait_minutes=int(confirm_wait)
        if confirm_wait is not None
        else CONFIRM_WAIT_MINUTES,
        lane_prs=lane_prs,
        issue_holds=tuple(values[ISSUE_HOLDS_KEY]),
        issue_status=issue_status,
        baseline_file=scalar("merge.baseline-file") or None,
        synced_copy_apps=synced_apps,
        synced_copy_branch=scalar("merge.synced-copy.branch") or None,
    )


AUTHORITY_CONFLICT = "base-and-default-branch-differ"
AUTHORITY_DIFFERS = "authority-differs"


def _cap(a: int | None, b: int | None) -> int | None:
    """The smaller cap, None being no cap."""
    return b if a is None else a if b is None else min(a, b)


def _union(a: tuple[Any, ...], b: tuple[Any, ...]) -> tuple[Any, ...]:
    return a + tuple(x for x in b if x not in a)


BASE_KEPT_FIELDS: dict[str, str] = {
    "base_sha": "names the commit the base config was read at",
    "agent_identity": "a mismatch raises or switches `authority` off instead",
    "error": "a default branch head parse error raises before this merge",
    "check_inputs": "main's additions go to `head_check_inputs` instead",
    "risk_escalation_minutes": "timing only, so it tightens nothing",
    "quarantine_days": "post-merge reads it per commit through `read_config_at`",
    "confirm_wait_minutes": "read from the head's config or `read_config_at`",
    "lane_prs": "post-merge reads it per commit through `read_config_at`",
}


def stricter_config(base: PipelineConfig, main: PipelineConfig) -> PipelineConfig:
    """The stricter of the config at the pull request's base and at the
    default branch head, per setting. GitHub never moves a base SHA as the
    default branch advances, so a tightening on main reaches open pull
    requests here, and a pull request still cannot drop its base's
    declaration. Each field in `BASE_KEPT_FIELDS` keeps the base's value
    for the reason listed there; every other field is combined here.
    An identity set on one side only switches the lane off, as a different
    authority does; raises `StopReadError` when both are set and differ."""
    identities = {(c.agent_identity or "").strip().casefold() for c in (base, main)}
    if "" not in identities and len(identities) > 1:
        raise StopReadError(
            AUTHORITY_DIFFERS,
            f"merge.agent-identity is {base.agent_identity!r} at the base "
            f"{base.base_sha} and {main.agent_identity!r} at the default branch "
            f"head {main.base_sha}",
        )

    def loop_rank(value: str | None) -> int:
        return RUNG_RANK[LOOP_MERGE_RUNG.get(value or "", "off")]

    return replace(
        base,
        rung=min(base.rung, main.rung, key=RUNG_RANK.__getitem__),
        authority=base.authority
        if enabled_authority(base) == enabled_authority(main) and len(identities) == 1
        else AUTHORITY_CONFLICT,
        max_changed_lines=_cap(base.max_changed_lines, main.max_changed_lines),
        denied_paths=_union(base.denied_paths, main.denied_paths),
        loop_merge=min(base.loop_merge, main.loop_merge, key=loop_rank),
        notes=base.notes + tuple(f"default branch head: {n}" for n in main.notes),
        report_only=base.report_only or main.report_only,
        require_verifier_verdict=base.require_verifier_verdict
        or main.require_verifier_verdict,
        dependabot_mode=min(
            base.dependabot_mode, main.dependabot_mode, key=DEPENDABOT_MODES.index
        ),
        dependabot_majors="hold"
        if "hold" in (base.dependabot_majors, main.dependabot_majors)
        else base.dependabot_majors,
        high_path_floor=base.high_path_floor or main.high_path_floor,
        floor_paths=_union(base.floor_paths, main.floor_paths),
        path_holds=base.path_holds or main.path_holds,
        pin_hold=base.pin_hold or main.pin_hold,
        vouch_provenance_hold=base.vouch_provenance_hold or main.vouch_provenance_hold,
        max_changed_files=_cap(base.max_changed_files, main.max_changed_files),
        max_queue_ejections=min(base.max_queue_ejections, main.max_queue_ejections),
        queue_ejection_infra_causes=tuple(
            c
            for c in base.queue_ejection_infra_causes
            if c in main.queue_ejection_infra_causes
        ),
        max_verify_fails=min(base.max_verify_fails, main.max_verify_fails),
        verify_cap_attempts=min(base.verify_cap_attempts, main.verify_cap_attempts),
        earlier_fail_supersede=SAME_CHANGE_CARRIES
        if SAME_CHANGE_CARRIES
        in (base.earlier_fail_supersede, main.earlier_fail_supersede)
        else LATEST_PASS,
        head_check_inputs=tuple(
            p for p in main.check_inputs if p not in base.check_inputs
        ),
        max_in_flight=min(base.max_in_flight, main.max_in_flight),
        adoption_idle_hours=main.adoption_idle_hours,
        spec_from_body_apps=main.spec_from_body_apps,
        self_merging_apps=main.self_merging_apps,
        issue_holds=_union(base.issue_holds, main.issue_holds),
        issue_status=main.issue_status or base.issue_status,
        baseline_file=base.baseline_file
        if base.baseline_file == main.baseline_file
        else None,
        synced_copy_apps=tuple(
            a for a in base.synced_copy_apps if a in main.synced_copy_apps
        ),
        synced_copy_branch=base.synced_copy_branch
        if base.synced_copy_branch == main.synced_copy_branch
        else None,
    )


DEFAULT_BRANCH_CONFIG_SECTION = "default-branch-config"
SHARED_HEAD_CONFIGS: dict[str, str] = {}


def _cached_config(value: Any) -> PipelineConfig | None:
    """A saved config, or None (a miss, read again) for anything a config
    read could not have produced."""
    if (
        not isinstance(value, dict)
        or "floor_paths" not in value
        or "issue_status" not in value
    ):
        return None
    try:
        c = PipelineConfig(
            **{
                k: tuple(v) if isinstance(v, list) else v
                for k, v in value.items()
                if k != "issue_status"
            },
            issue_status=_cached_issue_status(value.get("issue_status")),
        )
        c = replace(c, floor_paths=tuple(tuple(row) for row in c.floor_paths))

        def texts(t: Any) -> bool:
            return isinstance(t, tuple) and all(isinstance(x, str) for x in t)

        def count(v: Any, least: int) -> bool:
            return type(v) is int and v >= least

        ok = (
            isinstance(c.base_sha, str)
            and SHA_RE.fullmatch(c.base_sha)
            and c.error is None
            and c.rung in RUNG_RANK
            and all(
                v is None or isinstance(v, str)
                for v in (c.authority, c.agent_identity, c.loop_merge, c.baseline_file)
            )
            and all(
                v is None or count(v, 0)
                for v in (c.max_changed_lines, c.max_changed_files)
            )
            and all(
                texts(t)
                for t in (
                    c.denied_paths,
                    c.notes,
                    c.check_inputs,
                    c.head_check_inputs,
                    c.issue_holds,
                    c.queue_ejection_infra_causes,
                )
            )
            and set(c.queue_ejection_infra_causes) <= set(QUEUE_EJECTION_INFRA_CAUSES)
            and all(
                len(row) == 3
                and isinstance(row[0], str)
                and row[1] in FLOOR_ROW_CLASSES
                and type(row[2]) is bool
                for row in c.floor_paths
            )
            and all(
                type(b) is bool
                for b in (
                    c.report_only,
                    c.require_verifier_verdict,
                    c.high_path_floor,
                    c.path_holds,
                    c.pin_hold,
                    c.vouch_provenance_hold,
                )
            )
            and c.dependabot_mode in DEPENDABOT_MODES
            and c.dependabot_majors in DEPENDABOT_MAJORS
            and count(c.max_in_flight, 1)
            and count(c.max_queue_ejections, 1)
            and count(c.risk_escalation_minutes, 0)
            and count(c.max_verify_fails, 1)
            and count(c.verify_cap_attempts, 0)
            and c.earlier_fail_supersede in EARLIER_FAIL_SUPERSEDE_MODES
            and (
                c.adoption_idle_hours is None
                or count(c.adoption_idle_hours, 1)
                and c.adoption_idle_hours <= MAX_ADOPTION_IDLE_HOURS
            )
            and isinstance(c.spec_from_body_apps, tuple)
            and all(count(i, 1) for i in c.spec_from_body_apps)
            and isinstance(c.self_merging_apps, tuple)
            and all(count(i, 1) for i in c.self_merging_apps)
        )
    except (TypeError, ValueError):
        return None
    return c if ok else None


def _cached_issue_status(value: Any) -> IssueStatusConfig | None:
    """A saved `IssueStatusConfig`, or None for none saved; raises
    `ValueError` for anything a config read could not have saved, so the
    whole config is a miss."""
    if value is None:
        return None
    if not isinstance(value, dict):
        raise ValueError("not a saved issue status")

    def pairs(rows: Any, first: type, second: Callable[[Any], bool]) -> tuple:
        if not isinstance(rows, list) or not all(
            isinstance(r, list) and len(r) == 2 and type(r[0]) is first and second(r[1])
            for r in rows
        ):
            raise ValueError("not a saved issue status")
        return tuple((a, tuple(b) if isinstance(b, list) else b) for a, b in rows)

    def text(v: Any) -> bool:
        return isinstance(v, str) and bool(v)

    def texts(v: Any) -> bool:
        return isinstance(v, list) and bool(v) and all(text(x) for x in v)

    order = value.get("order")
    holds = value.get("hold_states")
    status = IssueStatusConfig(
        value.get("field_id"),
        pairs(value.get("options"), str, text),
        pairs(value.get("labels"), str, texts),
        tuple(order) if texts(order) else (),
        value.get("error"),
        tuple(holds) if texts(holds) else (),
        value.get("ready_state"),
        None
        if value.get("bot_setters") is None
        else pairs(value.get("bot_setters"), int, text),
    )
    if (
        type(status.field_id) is not int
        or status.field_id < 1
        or status.error is not None
        or not status.order
        or not status.hold_states
        or not text(status.ready_state)
        or set(value) != {f.name for f in fields(IssueStatusConfig)}
    ):
        raise ValueError("not a saved issue status")
    return status


CONFIG_AT_SECTION = "config-at"


def config_at(repo: str, sha: str) -> PipelineConfig:
    """`read_config_at`, shared by the run's gate processes by commit: the
    files at a commit never change, so a saved read of any age serves. Only a
    read with no error and no note is saved, so a file that did not read is
    read again."""
    key = f"{repo}@{sha}"
    cached = _cached_config(run_cache.get(CONFIG_AT_SECTION, key, None))
    if cached is not None and cached.base_sha == sha:
        return cached
    config = read_config_at(repo, sha)
    if not config.error and not config.notes:
        run_cache.put(CONFIG_AT_SECTION, key, asdict(config))
    return config


def _default_branch_config(repo: str, branch: str | None = None) -> PipelineConfig:
    """The config at the default branch head, saved once per cache window
    (`run_cache.MAX_AGE`) for the run's gate processes, never saving a failed
    read; saving it saves its `merge.max-in-flight` for `_run_max_in_flight`
    too. Raises `PolicyReadError` when the head or its config cannot be read,
    `StopReadError` when the config cannot be parsed."""
    cached = _cached_config(
        run_cache.get(DEFAULT_BRANCH_CONFIG_SECTION, repo, run_cache.MAX_AGE)
    )
    if cached is not None:
        SHARED_HEAD_CONFIGS[repo] = cached.base_sha
        return cached
    _, head = _default_branch_head(repo, branch)
    config = config_at(repo, head)
    if config.error:
        raise StopReadError(
            DEFAULT_BRANCH_UNREADABLE,
            f"{CONFIG_PATH} at the default branch head {head}: {config.error}",
        )
    run_cache.put(DEFAULT_BRANCH_CONFIG_SECTION, repo, asdict(config))
    run_cache.put(MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config


def pin_holds(repo: str) -> bool:
    """`merge.pin-hold` at the default branch head, the one reader every pin
    read-back follows (`babysit_postmerge.check`, `read_demotion`, the
    promotion-evidence publisher's `pinHoldOf`): `hold_switch`, so only true
    holds on a lane pin, and an unreadable config is off."""
    try:
        return _default_branch_config(repo).pin_hold
    except (PolicyReadError, StopReadError):
        return HOLD_SWITCHES["merge.pin-hold"]


def vouch_provenance_holds(repo: str) -> bool:
    """`merge.vouch-provenance-hold` at the default branch head, read as
    `pin_holds` reads its key: only true makes a bot's or App's label, retitle
    or edit undo a person's vouch (`_label_provenance`,
    `_author_vouch_refusal`), and an unreadable config is off."""
    try:
        return _default_branch_config(repo).vouch_provenance_hold
    except (PolicyReadError, StopReadError):
        return HOLD_SWITCHES["merge.vouch-provenance-hold"]


def _vouch_bot_hold(owner: str, name: str, number: int, reason: str) -> bool:
    """Whether `reason`, a bot's or App's act on `number`, holds: only with
    `merge.vouch-provenance-hold` on; off, the skipped hold is logged."""
    if vouch_provenance_holds(f"{owner}/{name}"):
        return True
    print(
        f"::notice::#{number} {reason}: merge.vouch-provenance-hold is off, so it holds nothing",
        file=sys.stderr,
    )
    return False


def with_default_branch(
    repo: str, base: PipelineConfig, branch: str | None = None
) -> PipelineConfig:
    """The config a merge answers to: `stricter_config` of `base` and the
    config at the head of the default branch (`branch` when already read).
    Raises `PolicyReadError` when the head's cannot be read, `StopReadError`
    when it cannot be parsed or the agent identities differ."""
    main = _default_branch_config(repo, branch)
    return base if main.base_sha == base.base_sha else stricter_config(base, main)


def lane_identity(repo: str, base_sha: str) -> tuple[str | None, str]:
    """`merge.agent-identity` when the pull request's base commit and the
    default branch head both declare the same one, with where it was read.
    Never the head branch: a person merges `CONFIG_PATH`, so a value that
    widens what the worker may resolve comes only from reviewed config.
    None, with the reason, when either side is unset, they differ, or a read
    fails, so the caller keeps its refusal."""
    try:
        base = config_at(repo, base_sha)
        if base.error:
            return None, f"{CONFIG_PATH} at the base {base_sha}: {base.error}"
        main = _default_branch_config(repo)
    except PolicyReadError as exc:
        return None, str(exc)
    keys = {(c.agent_identity or "").strip().casefold() for c in (base, main)}
    if "" in keys or len(keys) != 1:
        return None, (
            f"merge.agent-identity is {base.agent_identity!r} at the base {base_sha} "
            f"and {main.agent_identity!r} at the default branch head {main.base_sha}"
        )
    return base.agent_identity, (
        f"merge.agent-identity in {CONFIG_PATH} at the base {base_sha} and the "
        f"default branch head {main.base_sha}"
    )


def rung_code(value: str | None) -> str | None:
    """`value` with a rung name (`RUNG_NAMES`) read as its code; any other
    value, a code or an unknown one, unchanged."""
    return RUNG_NAMES.get(value or "", value)


@dataclass(frozen=True)
class EffectiveRung:
    rung: str
    inputs: Mapping[str, str]
    limited_by: str | None


def effective_rung(
    *, config_rung: str | None, loop_merge: str | None, cap: str | None, demoted: bool
) -> EffectiveRung:
    """min(merge.rung, babysit_loop_merge, rung cap, demotion); an unknown input
    is off. `cap` None means no cap (a proven 404); `demoted` holds it off."""
    config_rung, cap = rung_code(config_rung), rung_code(cap)
    inputs = {
        "merge.rung": config_rung if config_rung in RUNG_RANK else "off",
        LOOP_MERGE_KEY: LOOP_MERGE_RUNG.get(loop_merge or "", "off"),
        "rungCap": "C3" if cap is None else (cap if cap in RUNG_RANK else "off"),
        "demotion": "off" if demoted else "C3",
    }
    limited_by = min(inputs, key=lambda name: RUNG_RANK[inputs[name]])
    rung = inputs[limited_by]
    report = dict(
        inputs, rungCap=cap or "none", demotion="active" if demoted else "none"
    )
    return EffectiveRung(rung, report, limited_by if rung == "off" else None)


@dataclass(frozen=True)
class KillSwitch:
    proceed: bool
    reason: str


def _variables_readable(owner: str, name: str) -> bool:
    status, _ = _get(f"repos/{owner}/{name}/actions/variables?per_page=1")
    return status == 200


def _variable(owner: str, name: str, variable: str) -> tuple[int | None, str | None]:
    status, payload = _get(f"repos/{owner}/{name}/actions/variables/{variable}")
    value = payload.get("value") if is_json_object(payload) else None
    return status, value if isinstance(value, str) else None


def read_kill_switch(repo: str) -> KillSwitch:
    """Proceed only when the variables surface reads, the organization's
    `CLAUDE_LANES_DISABLED` and the repository's `CLAUDE_LANES_REPO_DISABLED`
    are each exactly `false`, and no repository-level `CLAUDE_LANES_DISABLED`
    shadows the organization's."""
    owner, name = _split_repo(repo)
    if not _variables_readable(owner, name):
        return KillSwitch(False, "variables-unreadable")
    try:
        org = _paginated(
            f"repos/{owner}/{name}/actions/organization-variables?per_page=100",
            "organization variables",
            items_key="variables",
        )
    except PolicyReadError:
        return KillSwitch(False, "org-variables-unreadable")
    switches = [v.get("value") for v in org if v.get("name") == ORG_SWITCH]
    if switches != ["false"]:
        return KillSwitch(False, "org-switch-not-false")
    status, value = _variable(owner, name, REPO_SWITCH)
    if status != 200 or value != "false":
        return KillSwitch(False, "repo-switch-not-false")
    status, _ = _variable(owner, name, ORG_SWITCH)
    if status != 404:
        return KillSwitch(
            False, "repo-shadow-present" if status == 200 else "repo-shadow-unreadable"
        )
    return KillSwitch(True, "proceed")


LANE_KILL_SWITCH_PROCEED = "proceed"


def kill_switch(
    repo: str, *, authority: str, lane_value: str | None = None
) -> KillSwitch:
    """The kill switch for `authority`. The pr-merge lane's token cannot read
    Actions variables, so its workflow checks the switch and passes the result
    as `lane_value`: only the exact `proceed` proceeds, and a missing or empty
    value refuses. Local babysit reads the variables (`read_kill_switch`) and
    ignores `lane_value`."""
    if authority != PR_MERGE:
        return read_kill_switch(repo)
    if not lane_value:
        return KillSwitch(False, "lane-value-missing")
    if lane_value != LANE_KILL_SWITCH_PROCEED:
        return KillSwitch(False, "lane-value-not-proceed")
    return KillSwitch(True, LANE_KILL_SWITCH_PROCEED)


@dataclass(frozen=True)
class RungCap:
    value: str | None
    reason: str


def read_rung_cap(repo: str) -> RungCap:
    """The human-set `CLAUDE_LANES_MERGE_RUNG_CAP`, read only. A 404 after a
    readable variables listing is no cap (None); any other failure or value is
    off."""
    owner, name = _split_repo(repo)
    if not _variables_readable(owner, name):
        return RungCap("off", "variables-unreadable")
    status, value = _variable(owner, name, RUNG_CAP_VARIABLE)
    if status == 404:
        return RungCap(None, "no-cap")
    value = rung_code(value)
    if status == 200 and value in RUNG_RANK:
        return RungCap(value, "cap-set")
    return RungCap("off", "cap-unreadable" if status != 200 else "cap-invalid")


def rung_cap(repo: str, *, authority: str, lane_value: str | None = None) -> RungCap:
    """The rung cap for `authority`. The pr-merge lane's token cannot read
    Actions variables, so its workflow passes `vars.CLAUDE_LANES_MERGE_RUNG_CAP`
    as `lane_value`: empty (the variable unset) is no cap, a rung name is the
    cap, and a missing or any other value is off. Local babysit reads the
    variable (`read_rung_cap`) and ignores `lane_value`."""
    if authority != PR_MERGE:
        return read_rung_cap(repo)
    if lane_value is None:
        return RungCap("off", "lane-value-missing")
    if lane_value == "":
        return RungCap(None, "no-cap")
    lane_value = rung_code(lane_value)
    if lane_value in RUNG_RANK:
        return RungCap(lane_value, "cap-set")
    return RungCap("off", "cap-invalid")


Permission = Callable[[str], str | None]


def permission_reader(repo: str) -> Permission:
    """A cached reader of a login's repository permission (`admin`, `write`, ...).
    A permission read in the last `run_cache.MAX_AGE` by another gate process
    of the run is reused; a failed read is never shared. Each answer notes
    when it was read (`run_cache.note`)."""
    owner, name = _split_repo(repo)
    cache: dict[str, tuple[str | None, datetime]] = {}

    def read(login: str) -> str | None:
        if login not in cache:
            key = f"{owner}/{name}|{login.casefold()}"
            shared = run_cache.get_dated("permission", key, run_cache.MAX_AGE)
            if shared is not None and isinstance(shared[0], str):
                cache[login] = shared
            else:
                at = run_cache.now()
                status, payload = _get(
                    f"repos/{owner}/{name}/collaborators/{login}/permission"
                )
                value = (
                    payload.get("permission")
                    if status == 200 and is_json_object(payload)
                    else None
                )
                cache[login] = (value if isinstance(value, str) else None, at)
                if isinstance(value, str):
                    run_cache.put("permission", key, value, at)
        value, at = cache[login]
        run_cache.note(at)
        return value

    return read


def is_human(
    actor: Any,
    *,
    repo: str,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> bool:
    """An actor whose GraphQL `__typename` is `User`, whose login is not the
    agent identity (in either spelling), not a self-login, not `github-actions`
    and not a `[bot]` login, and who has write or admin permission. A null actor,
    or a permission that cannot be read, is non-human.

    `self_logins` must name only lane or bot self identities, never the
    operator's personal login: each one listed is treated as non-human."""
    if not is_json_object(actor) or actor.get("__typename") != "User":
        return False
    login = actor.get("login")
    if not isinstance(login, str) or not USER_LOGIN_RE.fullmatch(login):
        return False
    excluded = AUTOMATION_LOGINS | {_login_key(s) for s in self_logins}
    if agent_identity:
        excluded |= {_login_key(agent_identity)}
    if _login_key(login) in excluded:
        return False
    try:
        return (permission or permission_reader(repo))(login) in WRITE_PERMISSIONS
    except PolicyReadError:
        return False


ISSUES_BY_AUTHOR = (
    "query PolicyIssuesByAuthor($o:String!,$r:String!,$a:String!,$c:String){"
    "repository(owner:$o,name:$r){issues(first:100,after:$c,filterBy:{createdBy:$a}){"
    "pageInfo{hasNextPage endCursor} nodes{number body lastEditedAt}}}}"
)
DEMOTION_FIELDS = (
    "number state body createdAt author{__typename login} "
    "userContentEdits(first:100){totalCount nodes{editedAt deletedAt editor{__typename login} diff}} "
    "timelineItems(itemTypes:[CLOSED_EVENT],last:1){nodes{... on ClosedEvent{"
    "createdAt actor{__typename login} closer{__typename}}}}"
)
DEMOTION_RECORD = (
    "query PolicyDemotionRecord($o:String!,$r:String!,$n:Int!){"
    f"repository(owner:$o,name:$r){{issue(number:$n){{{DEMOTION_FIELDS}}}}}}}"
)
DEMOTION_BATCH = 20


def record_marker(kind: str, sha: str, signal: str) -> str:
    return f"<!-- {kind} sha={sha} signal={signal} -->"


def parse_record_marker(line: str) -> tuple[str, str, str] | None:
    """A record line's kind, SHA and signal; None for any other line."""
    match = _RECORD_LINE.fullmatch(line)
    return None if match is None else (match[1], match[2], match[3])


def red_main_record(line: str) -> str | None:
    """The SHA of a record of a red full run on main, the one kind a later
    green clears (`_recovered_at`). Canary, revert and read-back records lift
    on their own evidence (`_lift`)."""
    record = parse_record_marker(line)
    if (
        record is None
        or record[0] != DEMOTION_KIND
        or record[2] not in ("schedule", "dispatch")
    ):
        return None
    return record[1]


RECOVERABLE_HOLDS = ("open", "closed-by-non-human", "closed-by-reference")
GREEN_RUNS = (
    "repos/{}/{}/actions/workflows/pr-require-checks.yml/runs"
    "?branch=main&event={}&status=success&created={}&per_page=100&page={}"
)
GREEN_EVENTS = ("schedule", "workflow_dispatch")
GREEN_PAGES = 5
GREEN_SPAN = timedelta(days=7)
GREEN_SPANS = 53
GREEN_GRID = datetime(2026, 1, 5, 10, tzinfo=UTC)
GREEN_CELL_PAGES = 2 * GREEN_PAGES
RECOVERIES_ENV = "BABYSIT_DEMOTION_RECOVERIES"
RECOVERIES_WRITE_ENV = "BABYSIT_DEMOTION_RECOVERIES_WRITE_ENABLED"
RECOVERIES_VERSION = 1
LISTED_MARGIN = timedelta(minutes=1)
_RECOVERY_KEY = re.compile(
    r"[1-9][0-9]{0,15}\|[0-9TZ:-]{20}\|(?:OPEN|CLOSED)\|(?:[0-9TZ:-]{20})?\|[0-9a-f]{40}"
)


def liftable_record(line: str) -> tuple[str, str] | None:
    """The SHA and signal of a canary, revert or read-back record, which
    `_lift` lifts. A canary record may be a post-merge-failure one, which
    holds nothing but is closed the same way (babysit_lift.py close)."""
    record = parse_record_marker(line)
    if record is None or record[2] not in ("canary", "revert", "read-back"):
        return None
    return record[1], record[2]


LIFT_BLOCK = re.compile(r"^<!-- lift-content v1 (\{.*\}) -->$")
LIFT_HASH = re.compile(r"^[0-9a-f]{12}$")
LIFT_BLOCK_LIMIT = 40000
CANARY_RUNS = (
    "repos/{}/{}/actions/workflows/post-merge-detect-silent-revert.yml/runs"
    "?head_sha={}&event=push&status=success&per_page=100"
)
RECORD_PULL = re.compile(r"^- Pull request: (?:https://\S+/pull/|#)([1-9][0-9]*)$")
RECORD_CULPRIT = re.compile(r"`([0-9a-f]{40})`")
ACK_PATH = "scripts/silent-revert-acknowledged.txt"
ACK_ROW = re.compile(r"[ \t]*([0-9a-f]{40})(?:[ \t]|$)")
PIN_LINE = re.compile(
    r"^<!-- babysit-merge-pin sha=([0-9a-f]{40})(?: rung=(C2|C3))? -->$"
)
LIFT_PULL = (
    "number merged mergedAt baseRefName stack{baseRefName} headRefOid mergeCommit{oid} "
    "repository{nameWithOwner} comments(first:100){pageInfo{hasNextPage} "
    "nodes{author{__typename login} body createdAt lastEditedAt}}"
)


def _lift_query(with_pull: bool) -> str:
    """The pull requests that reference a record (its first 100
    cross-references) and its first 100 comments, and with `with_pull` the
    pull request `$p` too."""
    references = (
        "issue(number:$n){timelineItems(itemTypes:[CROSS_REFERENCED_EVENT],first:100){"
        "pageInfo{hasNextPage} nodes{... on CrossReferencedEvent{referencedAt "
        "actor{__typename login} source{"
        "__typename ... on PullRequest{" + LIFT_PULL + "}}}}} "
        "comments(first:100){pageInfo{hasNextPage} "
        "nodes{author{__typename login} body lastEditedAt}}}"
    )
    pull = " pullRequest(number:$p){" + LIFT_PULL + "}" if with_pull else ""
    return (
        "query PolicyRecordLift($o:String!,$r:String!,$n:Int!"
        + (",$p:Int!" if with_pull else "")
        + "){repository(owner:$o,name:$r){"
        + references
        + pull
        + "}}"
    )


@dataclass(frozen=True)
class Demotion:
    active: bool
    reason: str | None
    records: tuple[int, ...]
    newest_created: datetime | None = None
    cleared_at: datetime | None = None


def _candidate_issues(owner: str, name: str, filer: str) -> list[int]:
    """Issues `filer` opened that carry the marker now or were ever edited."""
    numbers: list[int] = []
    cursor: str | None = None
    for _ in range(ISSUES_PAGE_LIMIT):
        data = _graphql(
            ISSUES_BY_AUTHOR, f"issues by {filer}", o=owner, r=name, a=filer, c=cursor
        )
        page = json_object(json_object(data.get("repository")).get("issues"))
        nodes = page.get("nodes")
        if not is_json_array(nodes):
            raise PolicyReadError(f"issues by {filer}: no issue list")
        for node in nodes:
            node = json_object(node)
            if not isinstance(node.get("number"), int):
                raise PolicyReadError(f"issues by {filer}: an issue without a number")
            if DEMOTION_MARKER in str(node.get("body") or "") or node.get(
                "lastEditedAt"
            ):
                numbers.append(node["number"])
        info = json_object(page.get("pageInfo"))
        if not _has_next_page(info, f"issues by {filer}"):
            return numbers
        cursor = info.get("endCursor")
        if not isinstance(cursor, str) or not cursor:
            raise PolicyReadError(f"issues by {filer}: a next page with no cursor")
    raise PolicyReadError(f"issues by {filer}: more than {ISSUES_PAGE_LIMIT} pages")


def _demotion_records(owner: str, name: str, numbers: list[int]) -> dict[int, Any]:
    """`DEMOTION_RECORD`'s issue for each of `numbers` that one aliased query
    returned; an issue it left out or answered with no number is absent, and
    a failed query answers none, so the caller reads those one at a time."""
    aliases = " ".join(f"i{n}:issue(number:{n}){{...d}}" for n in numbers)
    query = (
        "query PolicyDemotionRecords($o:String!,$r:String!){"
        f"repository(owner:$o,name:$r){{{aliases}}}}} "
        f"fragment d on Issue{{{DEMOTION_FIELDS}}}"
    )
    try:
        data = _graphql(query, f"issues #{numbers[0]}+", o=owner, r=name)
    except PolicyReadError:
        return {}
    repository = json_object(data.get("repository"))
    return {
        n: issue
        for n in numbers
        if is_json_object(issue := repository.get(f"i{n}")) and issue.get("number") == n
    }


def _record_hold(issue: dict[str, Any], human: Callable[[Any], bool]) -> str | None:
    """Why a demotion record still holds the rung off, or None once a human
    closed it directly and no non-human ever edited it."""
    edits = json_object(issue.get("userContentEdits"))
    nodes = [json_object(node) for node in json_array(edits.get("nodes"))]
    if edits.get("totalCount") != len(nodes):
        return "edit-history-incomplete"
    if issue.get("state") != "CLOSED":
        return "open"
    closes = json_array(json_object(issue.get("timelineItems")).get("nodes"))
    close = json_object(closes[-1]) if closes else {}
    if not close:
        return "close-unreadable"
    if close.get("closer") is not None:
        return "closed-by-reference"
    if not human(close.get("actor")):
        return "closed-by-non-human"
    return _edits_refusal(issue, human)


def _edits_refusal(issue: dict[str, Any], human: Callable[[Any], bool]) -> str | None:
    """Why an issue's edit history (`userContentEdits`, as `DEMOTION_RECORD`
    reads it) is not all a human's, or None: it was read short, an edit was
    deleted, or a non-human made an edit other than the author's original."""
    edits = json_object(issue.get("userContentEdits"))
    nodes = [json_object(node) for node in json_array(edits.get("nodes"))]
    if edits.get("totalCount") != len(nodes):
        return "edit-history-incomplete"
    if any(edit.get("deletedAt") or edit.get("diff") is None for edit in nodes):
        return "edit-history-deleted"
    author = json_object(issue.get("author"))
    earliest = json_object(nodes[-1]) if nodes else {}
    editor = json_object(earliest.get("editor"))
    original_is_earliest = bool(
        earliest.get("editedAt") == issue.get("createdAt")
        and author.get("login")
        and editor.get("login")
        and editor.get("__typename") == author.get("__typename")
        and _login_key(editor.get("login")) == _login_key(author.get("login"))
        and all(
            _time(e.get("editedAt")) >= _time(earliest.get("editedAt")) for e in nodes
        )
    )
    judged = nodes[:-1] if original_is_earliest else nodes
    if any(not human(edit.get("editor")) for edit in judged):
        return "edited-by-non-human"
    return None


class _GreenMain:
    """`_recovered_at`'s reads, shared by the records of one `read_demotion`:
    each `GREEN_GRID` cell's listing, one read of main's tip, and each compare
    once. Nothing outlives the instance, so every `read_demotion` reads fresh."""

    def __init__(self, owner: str, name: str) -> None:
        self.owner, self.name = owner, name
        self.runs: dict[str, list[dict[str, Any]]] = {}
        self.cells: dict[tuple[str, int], tuple[datetime, list[dict[str, Any]]]] = {}
        self.tip: str | None = None
        self.compares: dict[tuple[str, str], str | None] = {}
        self.local: Any = None
        self.carried: dict[str, str] = {}
        self.proven: dict[str, str] = {}
        self.first_listed: datetime | None = None
        self.pin_hold: bool | Callable[[], bool] = partial(pin_holds, f"{owner}/{name}")

    def holds_pins(self) -> bool:
        """`merge.pin-hold` for the read-back records, read once when a
        callable stands in for it."""
        if callable(self.pin_hold):
            self.pin_hold = self.pin_hold()
        return self.pin_hold

    def _read(self, endpoint: str) -> Any:
        """One retry for no answer (a timeout included) or a 5xx, each read a
        single attempt so babysit_gh's retry does not multiply it; 403 and 429
        belong to babysit_gh's rate guard and are never retried."""
        with single_attempt():
            status, answer = _get(endpoint)
            if status is None or status >= 500:
                status, answer = _get(endpoint)
        if status != 200:
            raise PolicyReadError(f"{endpoint}: {status}")
        return answer

    def _cell(self, event: str, cell: int, low: datetime) -> list[dict[str, Any]]:
        """Every green `event` full run on main created in `GREEN_GRID` cell
        `cell` from `low` (or the cell's start, when later) to its end, both
        ends included as `created=a..b` includes them. A cell is listed again
        only when `low` is earlier than its listing started, so the runs
        before the earliest record in it are never paged. More than
        `GREEN_CELL_PAGES` pages raises, so the earliest is never a guess:
        the days after a record's span are in its cell too, and a cell that
        cannot be read whole holds the record where its span would not have.
        Main listed 582 green dispatch runs in the week from
        2026-10-19T10:00:00Z."""
        start = GREEN_GRID + cell * GREEN_SPAN
        begin = max(start, low.replace(microsecond=0))
        listed = self.cells.get((event, cell))
        if listed is None or listed[0] > begin:
            self.first_listed = self.first_listed or datetime.now(UTC) - LISTED_MARGIN
            created = quote(f"{_stamp(begin)}..{_stamp(start + GREEN_SPAN)}", safe=":")
            found: list[dict[str, Any]] = []
            for page in range(1, GREEN_CELL_PAGES + 1):
                answer = self._read(
                    GREEN_RUNS.format(self.owner, self.name, event, created, page)
                )
                runs = json_array(json_object(answer).get("workflow_runs"))
                found += map(json_object, runs)
                if len(runs) < 100:
                    break
            else:
                raise PolicyReadError(
                    f"{event} green runs: more than {GREEN_CELL_PAGES} pages"
                    f" in the week from {_stamp(start)}"
                )
            self.cells[event, cell] = (begin, found)
        return self.cells[event, cell][1]

    def _window(self, since: str, until: str) -> list[dict[str, Any]]:
        """Every green schedule and workflow_dispatch full run on main
        created from `since` to `until`, cut from the cells that cover them.
        A run on the line between two cells is listed by both and kept once.
        `GREEN_PAGES` full pages of either event in the window raises, as
        listing the window itself would. The new ways to raise are a cell
        past `GREEN_CELL_PAGES` and a listed run with no readable
        `created_at`."""
        low, high = _time(since), _time(until)
        first = (low - GREEN_GRID) // GREEN_SPAN
        last = max(first, -((GREEN_GRID - high) // GREEN_SPAN) - 1)
        found: list[dict[str, Any]] = []
        for event in GREEN_EVENTS:
            runs = [
                run
                for cell in range(first, last + 1)
                for run in self._cell(event, cell, low)
                if low <= _time(run.get("created_at")) <= high
                and (
                    cell == first
                    or _time(run.get("created_at")) > GREEN_GRID + cell * GREEN_SPAN
                )
            ]
            if len(runs) >= GREEN_PAGES * 100:
                raise PolicyReadError(
                    f"{event} green runs: more than {GREEN_PAGES} pages"
                )
            found += runs
        return found

    def listed(self, since: datetime, now: datetime) -> Iterator[dict[str, Any]]:
        """The green full runs on main created since `since`, oldest first,
        one `GREEN_SPAN` at a time up to now, kept as newer-green.bash and
        `babysit_postmerge._Context.superseded` keep them: attempt 1, this
        repository's main, and a schedule or the lane's github-actions[bot]
        dispatch (a person dispatching until a run passes is no recovery).
        More than `GREEN_SPANS` spans raises."""
        for span in range(GREEN_SPANS):
            start = since + span * GREEN_SPAN
            if start > now:
                return
            yield from self._span(start, min(start + GREEN_SPAN, now))
        raise PolicyReadError(f"green runs: more than {GREEN_SPANS} spans")

    def _span(self, start: datetime, end: datetime) -> list[dict[str, Any]]:
        """`listed`'s runs created from `start` to `end`, read once."""
        stamp, until = _stamp(start), _stamp(end)
        if stamp not in self.runs:
            repo = f"{self.owner}/{self.name}"
            self.runs[stamp] = sorted(
                (
                    run
                    for run in self._window(stamp, until)
                    if run.get("conclusion") == "success"
                    and run.get("run_attempt") == 1
                    and run.get("head_branch") == "main"
                    and json_object(run.get("head_repository")).get("full_name") == repo
                    and SHA_RE.fullmatch(str(run.get("head_sha") or ""))
                    and (
                        run.get("event") == "schedule"
                        or (
                            run.get("event") == "workflow_dispatch"
                            and json_object(run.get("actor")).get("login")
                            == DEMOTION_FILER
                            and json_object(run.get("triggering_actor")).get("login")
                            == DEMOTION_FILER
                        )
                    )
                ),
                key=lambda run: _time(run.get("created_at")),
            )
        return self.runs[stamp]

    def settled(self, start: datetime, end: datetime) -> bool:
        """Whether every full run on main created from `start` to `end` has
        completed, none since the first green listing this read used, so no
        earlier run can still turn green or did after that listing; any doubt
        is False."""
        if self.first_listed is None:
            return False
        created = quote(f"{_stamp(start)}..{_stamp(end)}", safe=":")
        try:
            answer = json_object(
                self._read(
                    f"repos/{self.owner}/{self.name}/actions/workflows/"
                    f"pr-require-checks.yml/runs?branch=main&created={created}&per_page=100"
                )
            )
        except PolicyReadError:
            return False
        runs = [json_object(run) for run in json_array(answer.get("workflow_runs"))]
        try:
            return answer.get("total_count") == len(runs) and all(
                run.get("status") == "completed"
                and _time(run.get("updated_at")) < self.first_listed
                for run in runs
            )
        except PolicyReadError:
            return False

    def ahead(self, base: str, head: str) -> bool:
        """Whether `head` has `base` in its history and is a later commit:
        from a local full-history clone when one can decide two different
        commits (`_local_ancestor`), else the compare API's `ahead`."""
        if (base, head) not in self.compares:
            local = None if base == head else self._local_ancestor(base, head)
            if local is not None:
                self.compares[base, head] = "ahead" if local else "not-ancestor"
            else:
                answer = self._read(
                    f"repos/{self.owner}/{self.name}/compare/{base}...{head}"
                )
                self.compares[base, head] = json_object(answer).get("status")
        return self.compares[base, head] == "ahead"

    def _local_ancestor(self, ancestor: str, sha: str) -> bool | None:
        """`babysit_postmerge._Context._local_contains` on main, with its
        shallow, graft, replace-ref and lazy-fetch guards, or None when no
        clone can decide."""
        if self.local is None:
            try:
                import babysit_postmerge as postmerge
            except ImportError:
                self.local = False
            else:
                self.local = postmerge._Context(
                    self.owner, self.name, "", branch="main"
                )
        return self.local._local_contains(ancestor, sha) if self.local else None

    def on_main(self, sha: str) -> bool:
        """Whether `sha` is on main's history, read by heads/main: a ref named
        main, a tag included, can sit anywhere."""
        tip = self.main_tip()
        return sha == tip or self.ahead(sha, tip)

    def main_tip(self) -> str:
        """main's tip, the step's (`passed_main_tip`) or read once by
        heads/main."""
        if self.tip is None:
            self.tip = passed_main_tip(self.owner, self.name)
        if self.tip is None:
            answer = self._read(f"repos/{self.owner}/{self.name}/git/ref/heads/main")
            tip = str(json_object(json_object(answer).get("object")).get("sha") or "")
            if not SHA_RE.fullmatch(tip):
                raise PolicyReadError("main's tip names no commit")
            self.tip = tip
        return self.tip


def _recovered_at(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    now: datetime,
) -> datetime | None:
    """When main went green again past a red-main record: the creation of
    the earliest green full run
    (`_GreenMain.listed`) created after the record, at a commit after the
    record's SHA and on main's history. None for any other record, one a
    non-human edited (the SHA comes from its body), or no such run; a failed
    read raises."""
    first = str(issue.get("body") or "").lstrip().split("\n", 1)[0].rstrip()
    sha = red_main_record(first)
    if sha is None or _edits_refusal(issue, human):
        return None
    created = _time(issue.get("createdAt"))
    key = _recovery_key(issue, created, sha)
    if key in green.carried:
        green.proven[key] = green.carried[key]
        return _time(green.carried[key])
    for run in green.listed(created, now):
        if _time(run.get("created_at")) <= created:
            continue
        head = str(run["head_sha"])
        if green.ahead(sha, head) and green.on_main(head):
            recovered = _time(run.get("created_at"))
            if key and _writes_recoveries() and green.settled(created, recovered):
                green.proven[key] = _stamp(recovered)
            return recovered
    return None


def _recovery_key(issue: dict[str, Any], created: datetime, sha: str) -> str:
    """The record's recovery key: number, creation, state, newest close (empty
    when none) and SHA, so a reopened or re-closed record misses the cache."""
    closes = json_array(json_object(issue.get("timelineItems")).get("nodes"))
    closed = json_object(closes[-1]).get("createdAt") if closes else None
    key = "|".join(
        [
            str(issue.get("number")),
            _stamp(created),
            str(issue.get("state")),
            _stamp(_time(closed)) if closed else "",
            sha,
        ]
    )
    return key if _RECOVERY_KEY.fullmatch(key) else ""


def _carried_recoveries(repo: str) -> dict[str, str]:
    """The recoveries in RECOVERIES_ENV's file for `repo`; any unusable file,
    or entry, is none."""
    path = os.environ.get(RECOVERIES_ENV)
    if not path or not Path(path).is_file():
        return {}
    try:
        data = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
        if data.get("version") != RECOVERIES_VERSION or data.get("repo") != repo:
            raise ValueError("another version or repository")
        return {
            key: stamp
            for key, stamp in json_object(data.get("recoveries")).items()
            if _RECOVERY_KEY.fullmatch(key)
            and isinstance(stamp, str)
            and _time(stamp) > _time(key.split("|")[1])
        }
    except (OSError, ValueError, PolicyReadError) as exc:
        text = re.sub(r"[\r\n%]", " ", f"{type(exc).__name__}: {exc}")
        print(f"demotion recoveries not used: {text[:300]}", file=sys.stderr)
        return {}


def _writes_recoveries() -> bool:
    """Whether RECOVERIES_WRITE_ENV is `true`, compared without case."""
    return os.environ.get(RECOVERIES_WRITE_ENV, "").strip().lower() == "true"


def _save_recoveries(repo: str, proven: Mapping[str, str]) -> None:
    """Write `proven` to RECOVERIES_ENV's file when `_writes_recoveries`.
    Best effort: a failure is logged, and the file is left as it was."""
    path = os.environ.get(RECOVERIES_ENV)
    if not path or not _writes_recoveries():
        return
    payload = {
        "version": RECOVERIES_VERSION,
        "repo": repo,
        "recoveries": dict(sorted(proven.items())),
    }
    try:
        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)
        staged = target.with_name(f"{target.name}.tmp")
        staged.write_text(json.dumps(payload, indent=1) + "\n", encoding="utf-8")
        os.replace(staged, target)
    except OSError as exc:
        print(f"demotion recoveries not written: {type(exc).__name__}", file=sys.stderr)


def _read_back_holds(
    pull: dict[str, Any], identity: str | None, pin_hold: bool = True
) -> bool:
    """Whether a merged pull request's read-back holds: the agent identity's
    newest pin comment, among its first 100 comments, is unedited, was
    posted no later than the merge, and names the head that merged. With
    `pin_hold` false (`merge.pin-hold` off) any merged pull request reads back."""
    if not pin_hold:
        return bool(pull.get("merged"))
    comments = json_object(pull.get("comments"))
    if (
        not identity
        or json_object(comments.get("pageInfo")).get("hasNextPage") is not False
    ):
        return False
    pins = [
        (c, pinned)
        for c in map(json_object, json_array(comments.get("nodes")))
        if actor_key(c.get("author")) == str(identity).strip().casefold()
        and (
            pinned := PIN_LINE.match(
                str(c.get("body") or "").split("\n", 1)[0].rstrip()
            )
        )
    ]
    if not pins or not pull.get("merged"):
        return False
    pin, pinned = pins[-1]
    sha = pinned[1]
    return (
        not pin.get("lastEditedAt")
        and _time(pin.get("createdAt")) <= _time(pull.get("mergedAt"))
        and sha == pull.get("headRefOid")
    )


def line_hash(line: bytes) -> str:
    """A deleted line's hash in a lift block: its bytes, without the newline."""
    return hashlib.sha256(line).hexdigest()[:12]


def lift_block(lines: Iterable[tuple[str, bytes]]) -> str | None:
    """The lift block for `(path, line)` deletions, or None when a path is
    empty or holds a control character, or the block passes
    `LIFT_BLOCK_LIMIT`. No line at all is the block of a merge that deleted
    nothing."""
    paths: dict[str, Counter[str]] = {}
    for path, line in lines:
        if not path or any(ord(ch) < 32 for ch in path):
            return None
        paths.setdefault(path, Counter())[line_hash(line)] += 1
    text = json.dumps(
        {"paths": {p: dict(sorted(c.items())) for p, c in sorted(paths.items())}},
        separators=(",", ":"),
        ensure_ascii=True,
    ).replace(">", "\\u003e")
    block = f"<!-- lift-content v1 {text} -->"
    return block if len(block) <= LIFT_BLOCK_LIMIT else None


def read_lift_block(text: Any) -> dict[str, dict[str, int]] | None:
    """The paths of the first well-formed lift block line in `text`, or None."""
    for line in str(text or "").split("\n"):
        match = LIFT_BLOCK.match(line.rstrip("\r"))
        if not match:
            continue
        try:
            paths = json.loads(match[1]).get("paths")
        except (ValueError, AttributeError):
            return None
        if not is_json_object(paths) or not all(
            isinstance(p, str)
            and p
            and is_json_object(c)
            and all(
                LIFT_HASH.fullmatch(h) and type(n) is int and n > 0
                for h, n in c.items()
            )
            for p, c in paths.items()
        ):
            return None
        return paths
    return None


def _line_counts(text: str | None) -> Counter[str]:
    """The hash count of each line of `text`, as git counts lines: a final
    newline ends the last line and adds no empty one. None counts nothing."""
    lines = (text or "").split("\n")
    if lines[-1] == "":
        lines.pop()
    return Counter(line_hash(line.encode("utf-8", "surrogateescape")) for line in lines)


def _content_present(
    owner: str, name: str, paths: dict[str, dict[str, int]], ref: str, base: str
) -> bool:
    """Whether every deleted line a lift block counts is back in its path's
    file at `ref`, as often as it was deleted, over and above the copies the
    file held at `base`, the record's own SHA (the state just after the
    deletion): a copy the deletion left behind, such as a moved line or a
    common one, is no restore. A file missing at `ref` is not present, one
    missing at `base` held nothing; a failed read raises."""
    for path, wanted in paths.items():
        text = _raw_at(owner, name, path, ref)
        if text is None:
            return False
        have = _line_counts(text)
        left = _line_counts(_raw_at(owner, name, path, base))
        if any(have[h] < left[h] + n for h, n in wanted.items()):
            return False
    return True


def _canary_green_at(owner: str, name: str, sha: str) -> bool:
    """Whether a canary push run on main at `sha` passed."""
    status, answer = _get(CANARY_RUNS.format(owner, name, sha))
    if status != 200:
        raise PolicyReadError(f"canary runs at {sha}: {status}")
    return any(
        run.get("conclusion") == "success"
        and run.get("event") == "push"
        and run.get("head_sha") == sha
        and run.get("head_branch") == "main"
        and str(
            json_object(run.get("head_repository")).get("full_name") or ""
        ).casefold()
        == f"{owner}/{name}".casefold()
        for run in map(
            json_object, json_array(json_object(answer).get("workflow_runs"))
        )
    )


def _acknowledged(owner: str, name: str, ref: str) -> set[str]:
    """The commits `ACK_PATH` at `ref` clears as `scripts/check-silent-revert.sh`'s
    `ack_reason` reads it: each row's first field, a full SHA. A file absent
    at `ref` clears none; a failed read raises."""
    text = _raw_at(owner, name, ACK_PATH, ref) or ""
    return {m[1] for line in text.split("\n") if (m := ACK_ROW.match(line))}


def _acknowledged_since(
    green: _GreenMain, culprits: set[str], created: datetime
) -> str | None:
    """main's tip when its `ACK_PATH` clears every culprit and main's newest
    commit before `created` cleared none, so each row reached main at or
    after the record; else None. A failed read raises."""
    owner, name, tip = green.owner, green.name, green.main_tip()
    if not culprits <= _acknowledged(owner, name, tip):
        return None
    until = _stamp(created - timedelta(seconds=1))
    commits = json_array(
        green._read(f"repos/{owner}/{name}/commits?sha={tip}&until={until}&per_page=1")
    )
    before = str(json_object(commits[0]).get("sha") or "") if commits else ""
    if not SHA_RE.fullmatch(before):
        raise PolicyReadError(f"main before {until} names no commit")
    return None if culprits & _acknowledged(owner, name, before) else tip


def _filer_bodies(comments: dict[str, Any], identity: str | None) -> list[str]:
    """The bodies of a filer's (`github-actions[bot]` or the agent identity)
    unedited comments among the record's first 100, oldest first; none when
    it has more."""
    if json_object(comments.get("pageInfo")).get("hasNextPage") is not False:
        return []
    filers = {DEMOTION_FILER, str(identity or "").strip().casefold()} - {""}
    return [
        str(comment.get("body") or "")
        for comment in map(json_object, json_array(comments.get("nodes")))
        if actor_key(comment.get("author")) in filers
        and not comment.get("lastEditedAt")
    ]


LIFT_EVIDENCE = re.compile(r"^<!-- lift-evidence sha=([0-9a-f]{40}) -->$")


def lift_evidence(sha: str) -> str:
    return f"<!-- lift-evidence sha={sha} -->"


@dataclass(frozen=True)
class Lift:
    """A record's lift: its clear time, what proved it, and for content found
    back on main the commit it was found at."""

    at: datetime
    why: str
    evidence: str | None = None


def _lift(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    identity: str | None,
) -> Lift | None:
    """How a canary, revert or read-back record lifted, or None.

    (1) The record's own condition holds again on main: a canary or revert
    record whose lift block names deleted content, once every counted line is
    in its path's file at main's tip (`_content_present`), or at the commit a
    filer's unedited `lift-evidence` comment names when that commit is on
    main at or after the record's SHA, so a later edit does not re-demote a
    record the lane closed; a canary record whose body's pull request line
    names culprit commits, once main's `ACK_PATH` clears each in a row that
    reached main at or after the record (`_acknowledged_since`); a read-back
    record, once the pull request its body names, merged at the record's SHA,
    reads back (`_read_back_holds`). The record's creation is the clear time.
    (2) A pull request that references the record merges into main after it
    was filed, in this repository, at a merge commit on main's history, the
    reference made no later than the merge by a person with write access or
    the agent identity, and
    the record's own condition holds at that merge commit: a canary record's
    content is in the tree there, or, for a canary record whose block says
    nothing was deleted, a canary push run passed there; that pull request
    reads back, for a read-back record; and nothing more for a revert record,
    whose referencing merge confirms the revert. The earliest such merge is
    the clear time.

    None for any other record, one a non-human edited (its SHA, pull request
    and block come from its body), a canary record with no lift block in its
    body or a filer's unedited comment and no acknowledged culprit, or no such
    evidence; a failed read, or more than 100 references, raises."""
    body = str(issue.get("body") or "").lstrip()
    marker = liftable_record(body.split("\n", 1)[0].rstrip())
    if marker is None or _edits_refusal(issue, human):
        return None
    sha, signal = marker
    owner, name = green.owner, green.name
    created = _time(issue.get("createdAt"))
    culprits = {
        c
        for line in body.split("\n")
        if line.startswith("- Pull request: ")
        for c in RECORD_CULPRIT.findall(line)
    }
    if signal == "canary" and culprits:
        tip = _acknowledged_since(green, culprits, created)
        if tip:
            return Lift(created, f"{ACK_PATH} acknowledges its culprit at {tip}")
    number = None
    if signal == "read-back":
        number = next(
            (
                int(m[1])
                for line in body.split("\n")
                if (m := RECORD_PULL.match(line.rstrip()))
            ),
            None,
        )
    data = json_object(
        _graphql(
            _lift_query(number is not None),
            f"issue #{issue.get('number')} references",
            o=owner,
            r=name,
            n=issue.get("number"),
            p=number,
        ).get("repository")
    )
    record = json_object(data.get("issue"))
    notes = _filer_bodies(json_object(record.get("comments")), identity)
    block = None
    if signal != "read-back":
        block = read_lift_block(body)
        if block is None and signal == "canary":
            block = next(
                (p for n in notes if (p := read_lift_block(n)) is not None), None
            )
            if block is None:
                return None
    own = json_object(data.get("pullRequest"))
    if (
        number is not None
        and own.get("number") == number
        and json_object(own.get("mergeCommit")).get("oid") == sha
        and _read_back_holds(own, identity, green.holds_pins())
    ):
        return Lift(created, f"pull request #{number} reads back")
    if block:
        pinned = next(
            (
                m[1]
                for n in notes
                if (m := LIFT_EVIDENCE.match(n.split("\n", 1)[0].rstrip()))
            ),
            None,
        )
        ref = green.main_tip()
        if (
            pinned
            and green.on_main(pinned)
            and (pinned == sha or green.ahead(sha, pinned))
        ):
            ref = pinned
        if _content_present(owner, name, block, ref, sha):
            return Lift(created, f"the deleted content is on main at {ref}", ref)
    timeline = json_object(record.get("timelineItems"))
    if json_object(timeline.get("pageInfo")).get("hasNextPage") is not False:
        raise PolicyReadError(f"issue #{issue.get('number')}: more than 100 references")
    merges = []
    for node in map(json_object, json_array(timeline.get("nodes"))):
        pull = json_object(node.get("source"))
        oid = str(json_object(pull.get("mergeCommit")).get("oid") or "")
        if (
            pull.get("__typename") != "PullRequest"
            or not pull.get("merged")
            or "main"
            not in (
                pull.get("baseRefName"),
                json_object(pull.get("stack")).get("baseRefName"),
            )
            or str(
                json_object(pull.get("repository")).get("nameWithOwner") or ""
            ).casefold()
            != f"{owner}/{name}".casefold()
            or not SHA_RE.fullmatch(oid)
            or _time(pull.get("mergedAt")) <= created
            or _time(node.get("referencedAt")) > _time(pull.get("mergedAt"))
            or not (
                human(node.get("actor"))
                or (
                    identity
                    and actor_key(node.get("actor")) == identity.strip().casefold()
                )
            )
            or (
                signal == "read-back"
                and not _read_back_holds(pull, identity, green.holds_pins())
            )
        ):
            continue
        merges.append((_time(pull.get("mergedAt")), oid, pull.get("number")))
    for merged_at, oid, pr in sorted(merges):
        if not green.on_main(oid):
            continue
        if signal == "canary" and not (
            _content_present(owner, name, block, oid, sha)
            if block
            else _canary_green_at(owner, name, oid)
        ):
            continue
        return Lift(merged_at, f"pull request #{pr} merged at {oid}")
    return None


def _lifted_at(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    identity: str | None,
) -> datetime | None:
    """`_lift`'s clear time, or None."""
    lift = _lift(issue, human, green, identity)
    return lift.at if lift else None


def read_demotion(
    repo: str,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
    now: datetime | None = None,
) -> Demotion:
    """Whether a demotion record holds the rung off.

    Records are issues the agent identity or `github-actions[bot]` opened whose
    body carries the demotion marker now or in any revision, so stripping the
    marker or the label hides none. A record holds the rung off unless its
    latest `ClosedEvent` has no `closer` and a human actor, and no non-human
    ever edited it, or, for a red-main record however it stands, main went
    green past it (`_recovered_at`), or, for a canary, revert or read-back
    record, its lift evidence holds (`_lift`), whose time clears it. The first holding
    record names the reason and ends `records`; the rest are still read, so
    the hold carries the newest clear before that record's creation (the
    post-merge floor in force when the hold began). Any read failure holds it
    off, and after a hold any failure keeps that hold with no clear. Records
    are read
    `DEMOTION_BATCH` to a query (`_demotion_records`), and one the batch did
    not return is read on its own, so the answer is the per-issue read's.
    """
    owner, name = _split_repo(repo)
    filers = [DEMOTION_FILER, *([agent_identity.strip()] if agent_identity else [])]
    human = partial(
        is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or permission_reader(repo),
    )
    records: list[int] = []
    created: list[datetime] = []
    cleared: list[datetime] = []
    held: Demotion | None = None
    held_since: datetime | None = None
    green = _GreenMain(owner, name)
    green.carried = _carried_recoveries(repo)
    clock = now or datetime.now(UTC)
    complete = False
    try:
        candidates = sorted(
            {n for f in filers for n in _candidate_issues(owner, name, f)}
        )
        batch: dict[int, Any] = {}
        for i, number in enumerate(candidates):
            if i % DEMOTION_BATCH == 0:
                batch = _demotion_records(
                    owner, name, candidates[i : i + DEMOTION_BATCH]
                )
            if number in batch:
                issue = batch[number]
            else:
                data = _graphql(
                    DEMOTION_RECORD, f"issue #{number}", o=owner, r=name, n=number
                )
                issue = json_object(json_object(data.get("repository")).get("issue"))
            if not issue:
                raise PolicyReadError(f"issue #{number} returned nothing")
            edits = json_object(issue.get("userContentEdits"))
            revisions = json_array(edits.get("nodes"))
            texts = [
                issue.get("body"),
                *(json_object(e).get("diff") for e in revisions),
            ]
            truncated = edits.get("totalCount") != len(revisions)
            if not truncated and not any(
                t is None or DEMOTION_MARKER in str(t) for t in texts
            ):
                continue
            records.append(number)
            hold = _record_hold(issue, human)
            recovered = None
            if hold in RECOVERABLE_HOLDS:
                try:
                    recovered = _recovered_at(issue, human, green, clock)
                    if recovered is None:
                        recovered = _lifted_at(issue, human, green, agent_identity)
                except PolicyReadError as exc:
                    print(
                        f"::warning::demotion #{number}: recovery read failed: {exc}",
                        file=sys.stderr,
                    )
            if hold and recovered is None:
                if held is None:
                    held = Demotion(True, f"#{number} {hold}", tuple(records))
                    held_since = _time(issue.get("createdAt"))
                continue
            created.append(_time(issue.get("createdAt")))
            if recovered is not None:
                cleared.append(recovered)
                continue
            closes = json_array(json_object(issue.get("timelineItems")).get("nodes"))
            cleared.append(_time(json_object(closes[-1]).get("createdAt")))
        complete = True
    except PolicyReadError as exc:
        return held or Demotion(True, f"demotion-unreadable: {exc}", tuple(records))
    except Exception:
        if held:
            return held
        raise
    finally:
        _save_recoveries(
            repo, green.proven if complete else {**green.carried, **green.proven}
        )
    if held:
        earlier = (t for t in cleared if held_since is not None and t < held_since)
        return replace(held, cleared_at=max(earlier, default=None))
    return Demotion(
        False,
        None,
        tuple(records),
        max(created, default=None),
        max(cleared, default=None),
    )


@dataclass(frozen=True)
class Identity:
    login: str | None
    reason: str | None


def resolve_identity(
    configured: str | None,
    acting_login: str | None,
    self_logins: Collection[str] = frozenset(),
) -> Identity:
    """The agent identity when the token acts as exactly the configured
    `merge.agent-identity`, a dedicated App's `[bot]` login that is no
    self-login; otherwise the refusal."""
    login = (configured or "").strip()
    if not login:
        return Identity(None, "agent-identity-unconfigured")
    if not IDENTITY_RE.fullmatch(login) or _login_key(login) in SHARED_BOTS:
        return Identity(None, "agent-identity-invalid")
    selves = {_login_key(s) for s in self_logins}
    if _login_key(login) in selves:
        return Identity(None, "agent-identity-self-login")
    acting = (acting_login or "").strip()
    if not acting:
        return Identity(None, "acting-login-unreadable")
    if acting.casefold() != login.casefold():
        return Identity(None, "acting-login-mismatch")
    return Identity(login, None)


def read_acting_login() -> str:
    data = _graphql("query PolicyViewer{viewer{login}}", "acting login")
    login = json_object(data.get("viewer")).get("login")
    if not isinstance(login, str) or not login:
        raise PolicyReadError("acting login: the viewer has no login")
    return login


def credential_refusal(identity: str) -> str | None:
    """Why the session's gh credentials refuse the unattended path, or None.

    `gh auth status --json hosts` must list, on every host, only the agent
    identity: any other account listed (active or not) refuses, and so does
    an entry with no login that is not the active one. The active github.com
    entry must be the identity; when gh names no login for it (an App
    installation token), `resolve_identity`'s acting-login read decides. A
    session that holds only the identity cannot act as a human anywhere, a
    thread resolution included."""
    try:
        proc = gh_capture(["auth", "status", "--json", "hosts"])
        hosts = json.loads(proc.stdout) if proc.returncode == 0 else None
    except (RuntimeError, ValueError, OSError):
        hosts = None
    hosts = json_object(json_object(hosts).get("hosts"))
    entries = [
        json_object(e) for accounts in hosts.values() for e in json_array(accounts)
    ]
    if not entries:
        return "credentials-unreadable"
    wanted = identity.strip().casefold()
    active = 0
    for entry in entries:
        login = str(entry.get("login") or "").strip().casefold()
        if login and login != wanted:
            return "other-account-listed"
        if entry.get("active") is True:
            active += entry.get("host") == "github.com"
        elif not login:
            return "unknown-account-listed"
    return None if active == 1 else "identity-not-active"


ELIGIBILITY = (
    "query PolicyEligibility($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){number body createdAt lastEditedAt isCrossRepository baseRefName "
    "author{__typename login} headRepositoryOwner{login} labels(first:100){totalCount nodes{name}} "
    "closingIssuesReferences(first:10){totalCount nodes{number lastEditedAt "
    "author{__typename login} repository{nameWithOwner} "
    "labels(first:100){totalCount nodes{name}}}}}}}"
)


@dataclass(frozen=True)
class Eligibility:
    eligible: bool
    reason: str | None
    work_class: str | None = None
    issue: int | None = None
    dependabot: dependabot.Classification | None = None
    adoption: str | None = None
    body_is_intent: bool = False


def _label_names(node: dict[str, Any]) -> list[str] | None:
    labels = json_object(node.get("labels"))
    names = [json_object(n).get("name") for n in json_array(labels.get("nodes"))]
    if labels.get("totalCount") != len(names) or not all(
        isinstance(n, str) for n in names
    ):
        return None
    return names


def _label_provenance(
    owner: str,
    name: str,
    number: int,
    label: str,
    edited_at: Any,
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why `label` on `number` is not trusted: the body must not be edited
    after its latest `labeled` event, and with `merge.vouch-provenance-hold`
    on (`_vouch_bot_hold`) that event must come from a human acting in person
    (no `performed_via_github_app`: an agent driving a human's token through
    an App is not the human)."""
    events = [
        e
        for e in _timeline(owner, name, number, timelines)
        if e.get("event") == "labeled"
        and json_object(e.get("label")).get("name") == label
    ]
    if not events:
        return "no-labeled-event"
    latest = max(events, key=lambda e: _time(e.get("created_at")))
    actor = _rest_actor(latest.get("actor"))
    labeler = (
        "labeler-not-human"
        if not human(actor)
        else "labeler-via-app"
        if latest.get("performed_via_github_app") is not None
        else None
    )
    if labeler and (
        not (actor and actor.get("login"))
        or _vouch_bot_hold(owner, name, number, labeler)
    ):
        return labeler
    if edited_at and _time(edited_at) > _time(latest.get("created_at")):
        return "body-edited-after-label"
    return None


def _timeline(
    owner: str, name: str, number: int, timelines: dict[int, list[dict[str, Any]]]
) -> list[dict[str, Any]]:
    if number not in timelines:
        timelines[number] = _paginated(
            f"repos/{owner}/{name}/issues/{number}/timeline?per_page=100",
            f"#{number} timeline",
        )
    return timelines[number]


UNTRUSTED = re.compile("untrusted", re.IGNORECASE | re.ASCII)


def _untrusted(label: Any) -> bool:
    """`label` names untrusted work: any label holding "untrusted" in any
    ASCII case, so a variant spelling of the untrusted-provenance label
    (another separator, a dash variant, no prefix) still holds. ASCII-only,
    as the merge queue's jq `ascii_downcase` matches it, so the two agree."""
    return UNTRUSTED.search(str(label or "")) is not None


def _untrusted_removed_by_non_human(
    owner: str,
    name: str,
    number: int,
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> bool:
    """The untrusted-provenance label was ever removed by a non-human, or
    through an App: an agent cannot lift the trust hold."""
    return any(
        e.get("event") == "unlabeled"
        and _untrusted(json_object(e.get("label")).get("name"))
        and (
            not human(_rest_actor(e.get("actor")))
            or e.get("performed_via_github_app") is not None
        )
        for e in _timeline(owner, name, number, timelines)
    )


def trust_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why the trust hold refuses the linked `issue` (a node read with its
    `labels`), or None: labels that cannot be read whole, a label naming
    untrusted work (`_untrusted`), or one ever removed by a non-human
    (`_untrusted_removed_by_non_human`). A failed timeline read raises
    `PolicyReadError`."""
    labels = _label_names(issue)
    if labels is None:
        return "issue-labels-unreadable"
    if any(_untrusted(label) for label in labels):
        return "untrusted-provenance"
    if _untrusted_removed_by_non_human(owner, name, issue["number"], human, timelines):
        return "untrusted-provenance-removed-by-non-human"
    return None


def issue_hold_labels(
    config: PipelineConfig, human_gated: str | None
) -> tuple[str, ...]:
    """The labels that hold a lane pull request through its linked issue:
    the config's `issue_holds` (`ISSUE_HOLDS_KEY`), else the resolved
    `human_gated` role label. Empty when neither resolves, which
    `issue_hold_refusal` refuses."""
    if config.issue_holds:
        return config.issue_holds
    return (human_gated,) if human_gated else ()


def issue_hold_refusal(
    issue: dict[str, Any],
    holds: Collection[str],
    status: Callable[[int], str | None] | None = None,
    hold_states: Collection[str] | None = None,
    mapped: Collection[str] = (),
) -> str | None:
    """Why a hold refuses the lane's linked `issue` (a node read with its
    `labels`), or None: no hold label resolved (`issue_hold_labels`), labels
    that cannot be read whole, or a label in `holds`, matched
    case-insensitively and named; then, when `status` reads the issue's Work
    status (`issue_status_reader`), a state in `hold_states` (by default the
    reader's config's, else `HOLD_STATES`), named, or a read that raises
    `PolicyReadError`. With a Work status reader, a hold label `models.issue-status`
    maps holds nothing: the field alone holds; `mapped` names those labels when
    `status` is a plain reader. A person clears a hold by removing
    the label or setting the field; an edit to the issue is the verifier's
    (`verify:spec-changed`)."""
    if hold_states is None:
        hold_states = (
            status.config.hold_states
            if isinstance(status, IssueStatusReader)
            else HOLD_STATES
        )
    if not holds:
        return "closing-issue-holds-unresolved"
    if isinstance(status, IssueStatusReader):
        mapped = [n for _, group in status.config.labels for n in group]
    folded = {n.casefold() for n in mapped}
    holds = [h for h in holds if h.casefold() not in folded]
    labels = _label_names(issue)
    if labels is None:
        return "issue-labels-unreadable"
    names = {label.casefold() for label in labels}
    held = next((h for h in holds if h.casefold() in names), None)
    if held or status is None:
        return f"closing-issue-held:{held}" if held else None
    try:
        state = status(issue["number"])
    except PolicyReadError:
        return "closing-issue-status-unreadable"
    return f"closing-issue-held:{state}" if state in hold_states else None


FIELD_VALUE_PAGE = 25
ISSUE_STATUS_QUERY = (
    "query PolicyIssueStatus($o:String!,$r:String!,$n:Int!){"
    "repository(owner:$o,name:$r){issue(number:$n){"
    f"issueFieldValues(first:{FIELD_VALUE_PAGE}){{nodes{{"
    "... on IssueFieldSingleSelectValue{"
    "name field{...field}}}} "
    "timelineItems(last:100,itemTypes:[ISSUE_FIELD_ADDED_EVENT,"
    "ISSUE_FIELD_CHANGED_EVENT,ISSUE_FIELD_REMOVED_EVENT]){nodes{__typename "
    "... on IssueFieldAddedEvent{createdAt value actor{...who} issueField{...field}} "
    "... on IssueFieldChangedEvent{createdAt newValue actor{...who} issueField{...field}} "
    "... on IssueFieldRemovedEvent{actor{...who} issueField{...field}}}}}}} "
    "fragment who on Actor{__typename login ... on User{databaseId} "
    "... on Bot{databaseId}} "
    "fragment field on IssueFields{... on IssueFieldSingleSelect{fullDatabaseId}}"
)
FIELD_EVENT_WINDOW = 100


def status_bot_setters(
    actors: Iterable[tuple[int, Any, Any]],
    explicit: tuple[tuple[int, str], ...] | None = None,
) -> tuple[tuple[int, str], ...]:
    """The Work status bot setters as (id, login). With `explicit` (the
    block's `bot-setters`), each entry that is `ACTIONS_BOT` or that `actors`
    (`trusted_listing`) lists as a bot with the same id and login; without
    it, github-actions[bot], then each `kind` bot of `actors` whose login
    starts with `melodic-`, other than `STATUS_LANES_APP`, in list order."""
    actors = tuple(actors)
    if explicit is not None:
        bots = {(i, login) for i, login, kind in actors if kind == "bot"}
        return tuple(e for e in explicit if e == ACTIONS_BOT or e in bots)
    return (ACTIONS_BOT,) + tuple(
        (i, login)
        for i, login, kind in actors
        if kind == "bot"
        and isinstance(login, str)
        and login.startswith("melodic-")
        and login != STATUS_LANES_APP
    )


def issue_status(
    repo: str, ref: str, number: int, config: IssueStatusConfig
) -> str | None:
    """The state the newest counted Work status event on issue `number` left
    (`config`), or None when that event removed the value or no event counts.
    An event counts when a listed human or the lanes App on the trusted list
    at `ref` wrote it, or a `status_bot_setters` account (`config.bot_setters`
    or that list's) wrote any state but `config.ready_state`. Unlike
    issue-status.mjs issueStatus, which reads the newest event's setter, an
    uncounted later change or removal leaves a counted state standing.
    Raises `PolicyReadError` on a malformed `config`, a failed or malformed
    read, an unreadable trusted list, a counted state no option maps, a full
    page of field values, or a full event window with a value and no counted
    event."""
    if config.error:
        raise PolicyReadError(config.error)
    owner, name = _split_repo(repo)
    data = _graphql(
        ISSUE_STATUS_QUERY, f"#{number} Work status", o=owner, r=name, n=number
    )
    issue = json_object(data.get("repository")).get("issue")
    if not is_json_object(issue):
        raise PolicyReadError(f"#{number} Work status: the answer names no issue")
    values = json_object(issue.get("issueFieldValues")).get("nodes")
    events = json_object(issue.get("timelineItems")).get("nodes")
    if not is_json_array(values) or not is_json_array(events):
        raise PolicyReadError(f"#{number} Work status: the answer holds no list")
    if len(values) >= FIELD_VALUE_PAGE:
        raise PolicyReadError(
            f"#{number} Work status: {len(values)} field values fill the page"
        )
    field_id = str(config.field_id)

    def ours(node: Any, key: str) -> bool:
        return json_object(json_object(node).get(key)).get("fullDatabaseId") == field_id

    value = next((json_object(v).get("name") for v in values if ours(v, "field")), None)
    ours_newest_first = [
        json_object(e) for e in reversed(events) if ours(e, "issueField")
    ]
    actors = trusted_listing(repo, ref) if ours_newest_first else ()
    people = {
        i
        for i, login, kind in actors
        if kind == "human" or (LANES_APP_LOGIN and login == LANES_APP_LOGIN)
    }
    bots = {i for i, _ in status_bot_setters(actors, config.bot_setters)}
    for event in ours_newest_first:
        setter = json_object(event.get("actor")).get("databaseId")
        kind = event.get("__typename")
        state = (
            None
            if kind == "IssueFieldRemovedEvent"
            else event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")
        )
        if type(setter) is not int or not (
            setter in people or setter in bots and state != config.ready_state
        ):
            continue
        if state is not None and state not in config.order:
            raise PolicyReadError(
                f"#{number} Work status holds {state!r}, which {ISSUE_STATUS_KEY} does not map"
            )
        return state
    if value is not None and len(events) >= FIELD_EVENT_WINDOW:
        raise PolicyReadError(
            f"#{number} Work status: no counted setter in its newest {FIELD_EVENT_WINDOW} field events"
        )
    return None


def status_label_names(
    state: str | None, names: list[str], config: IssueStatusConfig | None
) -> list[str]:
    """`names` (an issue's labels) as its Work status `state` decides them
    (read-status.mjs statusLabels). With no config, `names` unchanged. With
    one: every label the config maps, hold labels and the ready state's
    included, is dropped, and a state adds its first label."""
    if config is None:
        return names
    mapped = {n.casefold() for _, group in config.labels for n in group}
    kept = [n for n in names if n.casefold() not in mapped]
    label = next(iter(dict(config.labels).get(state, ())), None) if state else None
    return kept if label is None else [*kept, label]


FIELD_API_VERSION = "2026-03-10"


def issue_status_write(repo: str, issue: int, field_id: int, state: str) -> list[str]:
    """The gh arguments that set issue `issue`'s Work status field
    `field_id` to `state` with one POST (write-status.mjs writeState), never
    PUT, which replaces every field value on the issue."""
    return [
        "api",
        "-X",
        "POST",
        f"repos/{repo}/issues/{issue}/issue-field-values",
        "-H",
        f"X-GitHub-Api-Version: {FIELD_API_VERSION}",
        "-F",
        f"issue_field_values[][field_id]={field_id}",
        "-f",
        f"issue_field_values[][value]={state}",
    ]


def issue_status_clear(repo: str, issue: int, field_id: int) -> list[str]:
    """The gh arguments that clear issue `issue`'s Work status field
    `field_id` (write-status.mjs restart), so the next set sends the
    field_added that starts a run."""
    return [
        "api",
        "-X",
        "DELETE",
        f"repos/{repo}/issues/{issue}/issue-field-values/{field_id}",
        "-H",
        f"X-GitHub-Api-Version: {FIELD_API_VERSION}",
    ]


def issue_status_set_since(
    repo: str,
    number: int,
    config: IssueStatusConfig,
    login: str,
    state: str,
    since: datetime,
) -> bool:
    """Whether `login` set issue `number`'s Work status field to `state` at
    or after `since` (one-second resolution), read from the Work status
    query's field events. Raises `PolicyReadError` on a failed or malformed
    read, or a full event window with no such set, which may have pushed it
    out."""
    owner, name = _split_repo(repo)
    data = _graphql(
        ISSUE_STATUS_QUERY, f"#{number} Work status", o=owner, r=name, n=number
    )
    events = json_object(
        json_object(json_object(data.get("repository")).get("issue")).get(
            "timelineItems"
        )
    ).get("nodes")
    if not is_json_array(events):
        raise PolicyReadError(f"#{number} Work status: the answer holds no list")
    for event in map(json_object, events):
        kind = event.get("__typename")
        if (
            kind in ("IssueFieldAddedEvent", "IssueFieldChangedEvent")
            and json_object(event.get("issueField")).get("fullDatabaseId")
            == str(config.field_id)
            and event.get("newValue" if kind == "IssueFieldChangedEvent" else "value")
            == state
            and _login_key(json_object(event.get("actor")).get("login"))
            == _login_key(login)
            and _time(event.get("createdAt")) >= since
        ):
            return True
    if len(events) >= FIELD_EVENT_WINDOW:
        raise PolicyReadError(
            f"#{number} Work status: no {state} set in its newest {FIELD_EVENT_WINDOW} field events"
        )
    return False


@dataclass(frozen=True)
class IssueStatusReader:
    """`issue_status` on `repo` under `config`, called with an issue number:
    the trusted list read at the default branch head (`branch` when already
    read). `issue_hold_refusal` reads the hold states from `config`."""

    repo: str
    config: IssueStatusConfig
    branch: str | None = None

    def __call__(self, number: int) -> str | None:
        head = _default_branch_config(self.repo, self.branch).base_sha
        return issue_status(self.repo, head, number, self.config)


def issue_status_reader(
    repo: str, status: IssueStatusConfig | None, branch: str | None = None
) -> IssueStatusReader | None:
    """`issue_status` for `issue_hold_refusal` under `status` (a config's
    `issue_status`), the trusted list read at the default branch head
    (`branch` when already read); None when `status` is None, which reads no
    field."""
    return None if status is None else IssueStatusReader(repo, status, branch)


def _claimed_before(
    owner: str, name: str, issue: int, identity: str, created: datetime
) -> bool:
    """A work-item lease comment held by the identity on `issue`, posted by the
    identity's App before `created` (server time; commit dates are
    client-set). The holder is text anyone can write, so the poster decides."""
    comments = _paginated(
        f"repos/{owner}/{name}/issues/{issue}/comments?per_page=100",
        f"#{issue} comments",
    )
    for comment in comments:
        poster = json_object(comment.get("user"))
        if poster.get("type") != "Bot" or _login_key(poster.get("login")) != _login_key(
            identity
        ):
            continue
        body = str(comment.get("body") or "").strip()
        if not (body.startswith(LEASE_MARKER) and body.endswith("-->")):
            continue
        try:
            lease = json.loads(body[len(LEASE_MARKER) : -3])
        except ValueError:
            continue
        holder = json_object(lease).get("holder")
        if (
            _login_key(holder) == _login_key(identity)
            and _time(comment.get("created_at")) < created
        ):
            return True
    return False


def _lane_authored(pr: dict[str, Any], agent_identity: str | None) -> bool:
    author = json_object(pr.get("author"))
    return bool(
        agent_identity
        and author.get("__typename") == "Bot"
        and _login_key(author.get("login")) == _login_key(agent_identity)
    )


def baseline_only(
    pr: Mapping[str, Any],
    agent_identity: str | None,
    baseline_file: str | None,
    paths: Sequence[str] | None,
) -> bool:
    """Whether the REST pull request `pr` is `agent_identity`'s Bot and
    `paths`, every changed path with renamed-from paths, read whole, is
    exactly `baseline_file` (`merge.baseline-file`; merge-holds.mjs
    baselineOnly, which test_merge_holds_sync.py keeps equal). An unset file
    takes no pull request."""
    user = json_object(pr.get("user"))
    return bool(
        agent_identity
        and baseline_file
        and user.get("type") == "Bot"
        and _login_key(user.get("login")) == _login_key(agent_identity)
        and paths is not None
        and list(paths) == [baseline_file]
    )


def synced_copy(pr: Mapping[str, Any], apps: Sequence[int], branch: str | None) -> bool:
    """Whether the REST pull request `pr` is `merge.synced-copy`'s: a Bot the
    `apps` list names, from its `branch` in this repository, which the
    managed-files guard holds to the standards sync manifest (merge-holds.mjs
    syncedCopy, which test_merge_holds_sync.py keeps equal)."""
    user = json_object(pr.get("user"))
    head = json_object(pr.get("head"))
    head_repo = json_object(head.get("repo")).get("full_name")
    base_repo = json_object(json_object(pr.get("base")).get("repo")).get("full_name")
    return bool(
        user.get("type") == "Bot"
        and user.get("id") in apps
        and branch
        and head.get("ref") == branch
        and isinstance(head_repo, str)
        and head_repo == base_repo
    )


def _opt_in_refusal(
    owner: str,
    name: str,
    number: int,
    pr: dict[str, Any],
    agent_identity: str | None,
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why a pull request the identity did not author lacks a standing opt-in:
    the label is absent, or (`_label_provenance`) its latest application is
    not a human's in person or has a body edit after it. None for a
    lane-authored one."""
    if _lane_authored(pr, agent_identity):
        return None
    labels = _label_names(pr)
    if labels is None:
        return "labels-unreadable"
    if OPT_IN_LABEL not in labels:
        return "not-lane-authored-or-opted-in"
    untrusted = _label_provenance(
        owner, name, number, OPT_IN_LABEL, pr.get("lastEditedAt"), human, timelines
    )
    return f"opt-in-label:{untrusted}" if untrusted else None


ADMISSION_ROLE = "autonomous-eligible"
DEFAULT_ADMISSION_LABEL = "agent-ready"


def admission_label(owner: str, name: str, ref: str) -> str:
    """The tracker binding's admission role label at `ref` (`agent-ready`
    unless it maps `autonomous-eligible`; `babysit_tracker_binding`). Raises
    `PolicyReadError` when the binding cannot be read or parsed."""
    at = quote(ref, safe="")
    try:
        return tracker_binding.role_label(
            lambda path: _file_at(owner, name, path, at),
            yaml_records,
            ADMISSION_ROLE,
            DEFAULT_ADMISSION_LABEL,
        )
    except tracker_binding.BindingError as exc:
        raise PolicyReadError(f"{exc} (at {ref})") from exc


def _vouch_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    labels: list[str],
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
    label: Callable[[], str],
) -> str | None:
    """Why no human vouched for the linked issue, or None (the non-human
    clauses hold only with `merge.vouch-provenance-hold` on): a human with write
    access wrote it, no non-human edited its body since (`_edits_refusal`
    over the `DEMOTION_RECORD` read) and none retitled it (`renamed`
    timeline events by a non-human or through an App), or a human applied
    the admission label in person with no body edit or title change after it
    (`_label_provenance`, `renamed` timeline events). Either suffices; when
    neither does, the author path's reason wins for a human-authored issue
    with no admission label."""
    authored: str | None = None
    if human(issue.get("author")):
        authored = _author_vouch_refusal(owner, name, issue, human, timelines)
        if not authored:
            return None
    wanted = label().casefold()
    applied = next((n for n in labels if n.casefold() == wanted), None)
    if applied is None:
        return authored or "issue-not-vouched:no-human-author-or-admission-label"
    vouched = _label_vouch_refusal(owner, name, issue, applied, human, timelines)
    return (authored or vouched) if vouched else None


def _author_vouch_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why a write-access human's issue no longer carries their vouch, or
    None: a non-human, or anyone through an App, retitled it or edited its
    body. Only another write-access person, our bot or our App can retitle or
    edit it, so this holds only with `merge.vouch-provenance-hold` on
    (`_vouch_bot_hold`)."""
    number = issue["number"]
    renames = [
        _rest_actor(e.get("actor"))
        for e in _timeline(owner, name, number, timelines)
        if e.get("event") == "renamed"
        and (
            not human(_rest_actor(e.get("actor")))
            or e.get("performed_via_github_app") is not None
        )
    ]
    refusal = "issue-not-vouched:title-edited-by-non-human"
    if renames and (
        not all(actor and actor.get("login") for actor in renames)
        or _vouch_bot_hold(owner, name, number, refusal)
    ):
        return refusal
    if not issue.get("lastEditedAt"):
        return None
    data = _graphql(DEMOTION_RECORD, f"issue #{number}", o=owner, r=name, n=number)
    record = json_object(json_object(data.get("repository")).get("issue"))
    if not record:
        raise PolicyReadError(f"issue #{number}: the edit history is unreadable")
    edited = _edits_refusal(record, human)
    if not edited:
        return None
    refusal = "issue-not-vouched:" + (
        "body-edited-by-non-human" if edited == "edited-by-non-human" else edited
    )
    editors = (
        json_object(json_object(edit).get("editor"))
        for edit in json_array(json_object(record.get("userContentEdits")).get("nodes"))
    )
    if (
        edited == "edited-by-non-human"
        and all(editor.get("login") for editor in editors)
        and not _vouch_bot_hold(owner, name, number, refusal)
    ):
        return None
    return refusal


def _label_vouch_refusal(
    owner: str,
    name: str,
    issue: dict[str, Any],
    applied: str,
    human: Callable[[Any], bool],
    timelines: dict[int, list[dict[str, Any]]],
) -> str | None:
    """Why the admission label `applied` does not vouch for `issue`, or None."""
    untrusted = _label_provenance(
        owner,
        name,
        issue["number"],
        applied,
        issue.get("lastEditedAt"),
        human,
        timelines,
    )
    if untrusted:
        return f"issue-not-vouched:{untrusted}"
    events = _timeline(owner, name, issue["number"], timelines)
    labeled = max(
        (
            _time(e.get("created_at"))
            for e in events
            if e.get("event") == "labeled"
            and json_object(e.get("label")).get("name") == applied
        ),
        default=None,
    )
    if labeled is None:
        return "issue-not-vouched:no-labeled-event"
    if any(
        e.get("event") == "renamed" and _time(e.get("created_at")) > labeled
        for e in events
    ):
        return "issue-not-vouched:title-edited-after-label"
    return None


def recheck_opt_in(
    repo: str,
    number: int,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
) -> str | None:
    """The opt-in read again, presence and provenance, right before the
    enqueue: a removal (or a removal and a non-human re-add) after the
    eligibility read refuses. None when it stands or is not needed."""
    owner, name = _split_repo(repo)
    human = partial(
        is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or permission_reader(repo),
    )
    try:
        data = _graphql(ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
        pr = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not pr:
            return "pull-request-unreadable"
        return _opt_in_refusal(owner, name, number, pr, agent_identity, human, {})
    except PolicyReadError as exc:
        return f"unreadable: {exc}"


def eligibility(
    repo: str,
    number: int,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
    admission: Callable[[], str] | None = None,
) -> Eligibility:
    """Whether a pull request may be considered for an unattended merge at all.

    In order: not a fork; not a dependency manager's; authored by the agent
    identity, or carrying `merge: agent-allowed` from a human; exactly one
    linked issue, in this repository (`_linked_issue`: its closing issue, else
    its one `Refs:` issue); that issue's labels readable, with no
    untrusted-provenance label and none ever removed by a non-human or
    through an App (the trust hold; no work class is read); an issue a human
    vouched for (`_vouch_refusal`: a write-access human wrote it, or one
    applied the admission label in person with no body edit after); and, for
    a lane-authored PR, the identity's claim on that issue predating the PR.
    `admission` overrides the admission label read (`admission_label` at the
    pull request's base branch).
    """
    owner, name = _split_repo(repo)
    human = partial(
        is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or permission_reader(repo),
    )
    try:
        data = _graphql(ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
        pr = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not pr:
            return Eligibility(False, "pull-request-unreadable")
        foreign = _foreign_refusal(pr, owner)
        if foreign:
            return Eligibility(False, foreign)
        timelines: dict[int, list[dict[str, Any]]] = {}
        lane_authored = _lane_authored(pr, agent_identity)
        opt_in = _opt_in_refusal(
            owner, name, number, pr, agent_identity, human, timelines
        )
        if opt_in:
            return Eligibility(False, opt_in)
        issue, linked = _linked_issue(pr, repo)
        if linked:
            return Eligibility(False, linked)
        issue_number = issue["number"]
        untrusted = trust_refusal(owner, name, issue, human, timelines)
        if untrusted:
            return Eligibility(False, untrusted)
        vouch = _vouch_refusal(
            owner,
            name,
            issue,
            _label_names(issue) or [],
            human,
            timelines,
            admission
            or (lambda: admission_label(owner, name, str(pr.get("baseRefName")))),
        )
        if vouch:
            return Eligibility(False, vouch)
        if lane_authored and not _claimed_before(
            owner, name, issue_number, str(agent_identity), _time(pr.get("createdAt"))
        ):
            return Eligibility(False, "claim-missing")
    except PolicyReadError as exc:
        return Eligibility(False, f"unreadable: {exc}")
    return Eligibility(True, None, issue=issue_number)


def no_issue_here(refusal: str | None) -> bool:
    """A `_linked_issue` refusal that means no single issue in this
    repository: no link, another repository's, or `Refs:` lines that name none
    or several (`refs_issue`)."""
    return refusal in (
        "linked-issues:0",
        "linked-issue-other-repository",
        REFS_NOT_PLAIN,
        REFS_NOT_AN_ISSUE,
    ) or str(refusal).startswith(REFS_SEVERAL)


REFS_LINE = re.compile(r"[Rr][Ee][Ff][Ss]:")
REFS_PLAIN = re.compile(r"Refs:[ \t]*#([1-9][0-9]{0,8})[ \t]*")
FENCE = re.compile(r" {0,3}(`{3,}|~{3,})")
LINE_BREAK = re.compile(r"\r\n|\r|\n")
REFS_NOT_PLAIN = "refs-line-not-plain"
REFS_SEVERAL = "refs-issues:"
REFS_NOT_AN_ISSUE = "refs-not-an-issue"


def refs_issue(body: Any) -> tuple[int | None, str | None]:
    """(the issue number, None) when the visible `Refs:` lines of a pull
    request body name one issue, each as a plain `Refs: #<n>`, else (None,
    the refusal). A line counts only from its first column, outside an HTML
    comment and a fenced code block, which a reader does not see as a link.
    No such line is `linked-issues:0`; a `Refs:` line in any other form
    (another repository's issue, a URL, two issues on one line, any other
    case) is `refs-line-not-plain`; two or more numbers are
    `refs-issues:<count>`."""
    numbers: set[int] = set()
    fence = ""
    for line in LINE_BREAK.split(HTML_COMMENT.sub("", str(body or ""))):
        marker = FENCE.match(line)
        if fence:
            if (
                marker
                and marker[1][0] == fence[0]
                and len(marker[1]) >= len(fence)
                and not line[marker.end() :].strip(" \t")
            ):
                fence = ""
            continue
        if marker:
            fence = marker[1]
            continue
        if not REFS_LINE.match(line):
            continue
        plain = REFS_PLAIN.fullmatch(line)
        if not plain:
            return None, REFS_NOT_PLAIN
        numbers.add(int(plain[1]))
    if not numbers:
        return None, "linked-issues:0"
    if len(numbers) > 1:
        return None, f"{REFS_SEVERAL}{len(numbers)}"
    return numbers.pop(), None


REFS_ISSUE = (
    "query PolicyRefsIssue($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "issueOrPullRequest(number:$n){__typename ... on Issue{number lastEditedAt "
    "author{__typename login} repository{nameWithOwner} "
    "labels(first:100){totalCount nodes{name}}}}}}"
)


def _linked_issue(pr: dict[str, Any], repo: str) -> tuple[dict[str, Any], str | None]:
    """The pull request's issue: its one closing issue (`_closing_issue`),
    or, when it has no closing issue at all, the one issue its `Refs:` lines
    name (`refs_issue`), read with the closing issue's fields so every check
    reads it the same way. A closing issue always wins. GitHub never closes a
    `Refs:` issue on merge, and nothing here does."""
    issue, refusal = _closing_issue(pr, repo)
    if refusal != "linked-issues:0":
        return issue, refusal
    number, refusal = refs_issue(pr.get("body"))
    if number is None:
        return {}, refusal
    owner, name = _split_repo(repo)
    data = _graphql(
        REFS_ISSUE, f"#{number}", "issueOrPullRequest", o=owner, r=name, n=number
    )
    repository = data.get("repository")
    if not is_json_object(repository):
        raise PolicyReadError(f"#{number}: the Refs issue answer has no repository")
    node = repository.get("issueOrPullRequest")
    if not is_json_object(node):
        raise PolicyReadError(f"#{number}: the Refs issue answer is empty")
    if node.get("__typename") != "Issue":
        return {}, REFS_NOT_AN_ISSUE
    return _closing_issue(
        {"closingIssuesReferences": {"totalCount": 1, "nodes": [node]}}, repo
    )


def _closing_issue(pr: dict[str, Any], repo: str) -> tuple[dict[str, Any], str | None]:
    """(the issue, None) for a pull request with exactly one closing issue in
    this repository, else ({}, the refusal)."""
    linked = json_object(pr.get("closingIssuesReferences"))
    issues = [json_object(n) for n in json_array(linked.get("nodes"))]
    if linked.get("totalCount") != 1 or len(issues) != 1:
        return {}, f"linked-issues:{linked.get('totalCount')}"
    issue = issues[0]
    repository = json_object(issue.get("repository")).get("nameWithOwner")
    if str(repository).casefold() != repo.casefold() or not isinstance(
        issue.get("number"), int
    ):
        return {}, "linked-issue-other-repository"
    return issue, None


COST_DECISION_LINK = re.compile(
    r"https://github\.com/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)/(?:issues|pull)/"
    r"([0-9]+)#issuecomment-([0-9]+)"
)
DECISION_LINE = re.compile(r"^\*\*Decision recorded\.\*\*[ \t]+Cost:")
DECISION_ROW = merge_settings.decision_row_pattern(
    merge_settings.load().owner_decisions_record
)
DECISION_QUOTE = re.compile(
    r"(?<![A-Za-z0-9_])verbatim:[ \t]*\"[^\"\n]*[^\" \t\r\n][^\"\n]*\""
)


def decision_gaps(body: Any) -> list[str]:
    """What cost decision comment `body` lacks, outside HTML comments: `row`
    (when DECISION_ROW is configured) and `quote`, in that order; empty when
    every required element is present."""
    text = HTML_COMMENT.sub("", str(body or ""))
    checks: list[tuple[str, re.Pattern[str]]] = []
    if DECISION_ROW is not None:
        checks.append(("row", DECISION_ROW))
    checks.append(("quote", DECISION_QUOTE))
    return [gap for gap, pattern in checks if not pattern.search(text)]


HTML_COMMENT = re.compile(r"<!--.*?(?:-->|\Z)", re.DOTALL)
COMMENT_EDITED = "query PolicyCommentEdited($id:ID!){node(id:$id){... on IssueComment{lastEditedAt}}}"


def names_pull(text: Any, number: Any) -> bool:
    """Whether `text` names pull request `number` as `#<number>`: not part of
    a longer number, and not after a letter, digit, `_`, `#`, `&`, `/`, `.`
    or `-`, so neither `owner/repo#<number>` (another repository's) nor an
    `&#<number>` entity counts. ASCII classes only, as merge-holds.mjs
    `namesPull` and ci-status read it."""
    if not isinstance(number, int) or isinstance(number, bool):
        return False
    return (
        re.search(rf"(?:^|[^A-Za-z0-9_#&/.-])#{number}(?:[^0-9]|$)", str(text or ""))
        is not None
    )


def _after(value: Any, opened: datetime | None) -> bool:
    made = parse_timestamp(value)
    return made is not None and opened is not None and made > opened


REVIEW_LANES = (
    (
        "pr-review-hosted.yml",
        (
            "PR Review / review-status",
            "pr-review / review-status",
            "PR Review / claude-review-status",
            "pr-review / claude-review-status",
            "PR Review / Status",
            "pr-review / Status",
            "PR Review / Claude",
            "pr-review / Claude",
            "PR Review / Publish Review",
            "pr-review / Publish Review",
        ),
    ),
    (
        "pr-review-security-hosted.yml",
        (
            "PR Review Security / review-status",
            "pr-review-security / review-status",
            "PR Review Security / security-review",
            "pr-review-security / security-review",
            "PR Review Security / Status",
            "pr-review-security / Status",
            "PR Review Security / Claude",
            "pr-review-security / Claude",
            "PR Review Security / Publish Review",
            "pr-review-security / Publish Review",
        ),
    ),
)
HOLD_NOTICE = re.compile(
    r"claude-lane-hold lane=[a-z-]+ sha=([0-9a-f]{40}) criteria=([a-z,-]+) label="
)
BASE_BRANCH = re.compile(r"(?!-)(?!.*\.\.)[A-Za-z0-9._/-]{1,255}")
ACTIONS_TOKEN_ENV = "BABYSIT_VERIFY_GH_TOKEN"
_NEVER = datetime.min.replace(tzinfo=UTC)


def lane_change(compare: Any) -> str | None:
    """Why a compare answer (base...head) shows a head whose lane runs cannot
    be trusted, else None: it changes a review-lane workflow, which a
    pull_request run takes from the head and so could write the notice, or it
    lists 300 files or more (the compare API's cap), or no file list
    (merge-holds.mjs `laneChange`)."""
    files = json_object(compare).get("files")
    if not is_json_array(files):
        return "no file list"
    if len(files) >= 300:
        return "too many files"
    lanes = {f".github/workflows/{file}" for file, _ in REVIEW_LANES}
    if any(json_object(f).get("filename") in lanes for f in files):
        return "a review-lane workflow"
    return None


# https://docs.github.com/en/rest/repos/contents#get-repository-content
_DIRECTORY_CAP = 1000


def _workflow_shas(owner: str, name: str, ref: str, env: Any) -> dict[str, str] | None:
    status, entries = _get(
        f"repos/{owner}/{name}/contents/.github/workflows?ref={ref}", env
    )
    if status != 200 or not is_json_array(entries) or len(entries) >= _DIRECTORY_CAP:
        return None
    return {
        str(json_object(e).get("name")): str(json_object(e).get("sha")) for e in entries
    }


def _lane_change_in(
    owner: str, name: str, compare: Any, head: str, env: Any
) -> str | None:
    """`lane_change` for a compare of any size (merge-holds.mjs `laneChangeIn`)."""
    why = lane_change(compare)
    if why != "too many files":
        return why
    base = str(
        json_object(json_object(compare).get("merge_base_commit")).get("sha") or ""
    )
    if not SHA_RE.fullmatch(base) or not SHA_RE.fullmatch(head):
        return why
    ends = [_workflow_shas(owner, name, ref, env) for ref in (base, head)]
    if ends[0] is None or ends[1] is None:
        return why
    if any(ends[0].get(file) != ends[1].get(file) for file, _ in REVIEW_LANES):
        return "a review-lane workflow"
    return None


def cost_notices(annotations: Any, head: str, at: Any) -> list[tuple[str, Any]]:
    """The cost hold notices among one status job's `annotations`, as (sha,
    at) with `at` the job's completion: only those naming `head`, the head its
    run ran on, so a notice can speak for no other commit (merge-holds.mjs
    `costNotices`)."""
    found: list[tuple[str, Any]] = []
    for row in json_array(annotations):
        row = json_object(row)
        notice = (
            HOLD_NOTICE.match(str(row.get("message") or ""))
            if row.get("annotation_level") == "notice"
            else None
        )
        if notice and notice[1] == head and "cost" in notice[2].split(","):
            found.append((notice[1], at))
    return found


def decided_head(notices: Collection[tuple[str, Any]], at: Any) -> str | None:
    """The sha of the newest of `notices` before `at`, else None; None too
    when two heads share that time (merge-holds.mjs `decidedHead`)."""
    when = parse_timestamp(at)
    if when is None:
        return None
    before = [
        (made, sha)
        for sha, made in ((sha, parse_timestamp(t)) for sha, t in notices)
        if made is not None and made < when
    ]
    if not before:
        return None
    newest = max(made for made, _ in before)
    heads = {sha for made, sha in before if made == newest}
    return heads.pop() if len(heads) == 1 else None


def unran_head(activity: Any, ran: Any, decided: str, at: Any) -> str | None:
    """Why the head branch's push history shows a lane run missing before a
    decision made at `at`, else None (merge-holds.mjs `unranHead`, and
    ci-status's cost-hold step). `activity` is the repository activity API for
    the branch read to its end (`branch_activity`), newest first, which
    deleting a run leaves; `ran` lists, per REVIEW_LANES entry, the heads of
    its runs started before `at`. Every head the branch moved to after its
    last push of `decided` before `at` needs a run of every lane: with one
    deleted, an older notice would become the decided head (#10437). No push
    of `decided` before `at` keeps the hold too."""
    if not is_json_array(activity):
        return "the branch's push history is unreadable"
    if (
        not is_json_array(ran)
        or len(ran) != len(REVIEW_LANES)
        or not all(is_json_array(heads) for heads in ran)
    ):
        return "the lane runs do not cover every review lane"
    moves: list[tuple[str, datetime]] = []
    for move in activity:
        after = str(json_object(move).get("after") or "")
        if SHA_RE.fullmatch(after) and after != "0" * 40:
            made = parse_timestamp(json_object(move).get("timestamp"))
            if made is None:
                return "the branch's push history is unreadable"
            moves.append((after, made))
    cutoff = parse_timestamp(at)
    before = [
        (after, made) for after, made in moves if cutoff is not None and made < cutoff
    ]
    pushed = [made for after, made in before if after == decided]
    if not pushed:
        return f"the branch shows no push of {decided} before the decision"
    last = max(pushed)
    for after, made in before:
        if (
            after != decided
            and made >= last
            and not all(after in heads for heads in ran)
        ):
            return (
                f"{after} was pushed after the decided head with no run of every"
                " review lane before the decision"
            )
    return None


def _noticed_head(owner: str, name: str, branch: Any, base: str, at: Any) -> str | None:
    """The head a decision made at `at` decided, from the review lanes'
    check-run annotations, never a comment (any GITHUB_TOKEN workflow posts as
    github-actions[bot]): every pull_request run of a REVIEW_LANES workflow on
    the head `branch` of `owner`/`name` started before `at` (a run from
    another repository's same-named branch speaks for another pull request),
    each run's head vetted against `base`, the base branch's tip commit
    (`lane_change`), its status job's cost notices (`cost_notices`)
    from jobs done before `at`, then `decided_head`, kept only while the
    branch's push history shows no lane run missing since the decided head
    (`unran_head`). A run on a head that fails the vet decides nothing, and a
    read that fails raises."""
    cutoff = parse_timestamp(at)
    if (
        cutoff is None
        or not isinstance(branch, str)
        or not BASE_BRANCH.fullmatch(branch)
    ):
        return None
    token = os.environ.get(ACTIONS_TOKEN_ENV)
    env = {"GH_TOKEN": token} if token else None
    notices: list[tuple[str, Any]] = []
    vetted: set[str] = set()
    ran: list[list[str]] = []
    for file, checks in REVIEW_LANES:
        heads: list[str] = []
        ran.append(heads)
        runs = _paginated(
            f"repos/{owner}/{name}/actions/workflows/{file}/runs"
            f"?event=pull_request&branch={quote(branch, safe='')}&per_page=100",
            f"{file} runs",
            items_key="workflow_runs",
            env=env,
        )
        for run in runs:
            started = parse_timestamp(run.get("created_at"))
            head_repo = json_object(run.get("head_repository")).get("full_name")
            if head_repo != f"{owner}/{name}" or started is None or started >= cutoff:
                continue
            head = str(run.get("head_sha") or "")
            if not SHA_RE.fullmatch(head):
                return None
            heads.append(head)
            if head not in vetted:
                status, compare = _get(
                    f"repos/{owner}/{name}/compare/{base}...{head}", env
                )
                if status != 200:
                    raise PolicyReadError(f"the changes of {head} are unreadable")
                if _lane_change_in(owner, name, compare, head, env) is not None:
                    return None
                vetted.add(head)
            jobs = _paginated(
                f"repos/{owner}/{name}/actions/runs/{run.get('id')}/jobs?filter=all&per_page=100",
                f"run {run.get('id')} jobs",
                items_key="jobs",
                env=env,
            )
            for job in jobs:
                done = parse_timestamp(job.get("completed_at"))
                if job.get("name") not in checks or done is None or done >= cutoff:
                    continue
                notices += cost_notices(
                    _paginated(
                        f"repos/{owner}/{name}/check-runs/{job.get('id')}/annotations?per_page=100",
                        f"job {job.get('id')} annotations",
                        env=env,
                    ),
                    head,
                    job.get("completed_at"),
                )
    decided = decided_head(notices, at)
    if decided is None:
        return None
    ref = quote(f"refs/heads/{branch}", safe="")
    status, pages = _get_pages(
        f"repos/{owner}/{name}/activity?ref={ref}&direction=desc&per_page=100", env
    )
    if status != 200:
        raise PolicyReadError("the head branch's push history is unreadable")
    activity = branch_activity(pages)
    return decided if unran_head(activity, ran, decided, at) is None else None


ACTIVITY_PAGES = 20


def branch_activity(pages: Any) -> list[Any] | None:
    """The head branch's activity from `_get_pages`' one entry per page, newest
    first, read to its end (merge-holds.mjs `branchActivity`): the API keeps a
    branch name's history across deletions, so a name recreated for each sync
    fills any one page. Only a short page ends the history, so a full last
    page raises, as does more than ACTIVITY_PAGES pages; `_get_pages` raises
    both before reading on. No page, or a page that is no list, gives
    None (`unran_head`'s unreadable)."""
    if (
        not is_json_array(pages)
        or not pages
        or not all(is_json_array(page) for page in pages)
    ):
        return None
    if len(pages) > ACTIVITY_PAGES:
        raise PolicyReadError(
            f"the branch's push history runs past {ACTIVITY_PAGES} pages"
        )
    if len(pages[-1]) >= 100:
        raise PolicyReadError(
            "the branch's push history has a full page with no next link"
        )
    return [move for page in pages for move in page]


def same_net_change(decided: Any, current: Any, diffs: Any = None) -> bool:
    """Whether two compare answers (base...head) show the same net change of
    the pull request: the same filenames, each with the same status,
    previous_filename and patch. A list of 300 files or more (the compare
    API's cap), a file with no patch, a filename listed twice, or an answer
    with no file list is not the same (merge-holds.mjs `sameNetChange`). The
    compare API reports no file mode, so a change that only flips a file's
    mode reads as the same: a known residual a merge can carry. `diffs`, the
    two compares' diff texts read when either listing caps (`needs_diff`),
    decide in their place, file modes included, at any file count."""

    def net(files: Any, capped: bool) -> dict[str, tuple[Any, ...]] | None:
        if not is_json_array(files) or (capped and len(files) >= COMPARE_FILES):
            return None
        by_name: dict[str, tuple[Any, ...]] = {}
        for f in files:
            f = json_object(f)
            name, patch = f.get("filename"), f.get("patch")
            if (
                not isinstance(name, str)
                or not isinstance(patch, str)
                or name in by_name
            ):
                return None
            by_name[name] = (
                f.get("status"),
                f.get("previous_filename"),
                patch,
                f.get("modes"),
            )
        return by_name

    if is_json_array(diffs) and len(diffs) == 2:
        parsed = [diff_files(text) for text in diffs]
        if not diff_covers(decided, parsed[0]) or not diff_covers(current, parsed[1]):
            return False
        then, now = (net(files, False) for files in parsed)
    else:
        then = net(json_object(decided).get("files"), True)
        now = net(json_object(current).get("files"), True)
    return then is not None and now is not None and then == now


def diff_covers(compare: Any, files: Any) -> bool:
    """Whether diff files `files` name at least as many files as the compare
    answer lists, and every listed file with its previous_filename
    (merge-holds.mjs `diffCovers`)."""
    listed = json_object(compare).get("files")
    if (
        not is_json_array(files)
        or not is_json_array(listed)
        or len(files) < len(listed)
    ):
        return False
    by_name = {f.get("filename"): f for f in files}
    return all(
        (name := json_object(f).get("filename")) in by_name
        and json_object(f).get("previous_filename")
        == by_name[name].get("previous_filename")
        for f in listed
    )


# https://docs.github.com/en/rest/commits/commits#compare-two-commits
COMPARE_FILES = 300


def needs_diff(compare: Any) -> bool:
    """Whether a compare answer's file list stops short of what
    `same_net_change` needs: at the 300-file cap, or with a file the listing
    gives no patch (merge-holds.mjs `needsDiff`)."""
    files = json_object(compare).get("files")
    return is_json_array(files) and (
        len(files) >= COMPARE_FILES
        or any(not isinstance(json_object(f).get("patch"), str) for f in files)
    )


_DIFF_HEADER = re.compile(
    r"(old mode|new mode|new file mode|deleted file mode|rename from|rename to"
    r"|copy from|copy to|similarity index|dissimilarity index|index|---|\+\+\+"
    r"|Binary files|GIT binary patch)(?: (.*))?"
)


def diff_files(text: Any) -> list[dict[str, Any]] | None:
    """The files of a unified diff as the compare API's
    application/vnd.github.diff media type answers it, in the shape of the
    compare's file list: {filename, status, previous_filename, patch, modes}
    per `diff --git` section, `patch` its hunks (empty for a rename or mode
    change alone, absent for a binary file, whose change the text does not
    show) and `modes` its mode lines, which the listing does not report. None for
    anything else: text before the first section, a header line it does not
    know, a quoted path (git quotes unusual names), or a section it cannot
    name (merge-holds.mjs `diffFiles`)."""
    if not isinstance(text, str):
        return None
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    sections: list[list[str]] = []
    for line in lines:
        if line.startswith("diff --git "):
            sections.append([line[len("diff --git ") :]])
        elif sections:
            sections[-1].append(line)
        else:
            return None
    files: list[dict[str, Any]] = []
    for names, *rest in sections:
        file: dict[str, Any] = {"status": "modified", "modes": []}
        sides: dict[str, str] = {}
        binary = False
        at = 0
        while at < len(rest) and not rest[at].startswith("@@"):
            line = rest[at]
            at += 1
            found = _DIFF_HEADER.fullmatch(line)
            if found is None:
                return None
            key, value = found[1], found[2]
            if key.endswith("mode"):
                file["modes"].append(line)
            if key == "new file mode":
                file["status"] = "added"
            if key == "deleted file mode":
                file["status"] = "removed"
            if key.startswith(("rename ", "copy ")):
                if not value or value.startswith('"'):
                    return None
                file["status"] = "renamed" if key.startswith("rename") else "copied"
                sides["from" if key.endswith("from") else "to"] = value
            if key in ("---", "+++"):
                path = value.removesuffix("\t") if value and " " in value else value
                prefix = "a/" if key == "---" else "b/"
                if path != "/dev/null" and not (path or "").startswith(prefix):
                    return None
                if path and path != "/dev/null":
                    sides["old" if key == "---" else "new"] = path[2:]
            if key in ("Binary files", "GIT binary patch"):
                binary = True
                break
        half = (len(names) - 5) // 2
        same = names[2 : 2 + half]
        symmetric = (
            same if names == f"a/{same} b/{same}" and not same.startswith('"') else None
        )
        filename = next(
            (
                n
                for n in (
                    sides.get("to"),
                    sides.get("new"),
                    sides.get("old"),
                    symmetric,
                )
                if n is not None
            ),
            None,
        )
        if filename is None:
            return None
        file["filename"] = filename
        if "from" in sides:
            file["previous_filename"] = sides["from"]
        hunks = [] if binary else rest[at:]
        if not binary:
            file["patch"] = "\n".join(hunks)
        if not hunks and file["status"] == "modified" and file["modes"]:
            file["status"] = "changed"
        files.append(file)
    return files


def _listed_commits(compare: Any) -> list[Any] | None:
    """A compare answer's commits, or None when the list is not read whole
    (shorter than total_commits, the compare API's 250) (merge-holds.mjs
    `listedCommits`)."""
    compare = json_object(compare)
    commits, total = compare.get("commits"), compare.get("total_commits")
    if not is_json_array(commits) or type(total) is not int or total != len(commits):
        return None
    return commits


def _new_commits(then: Any, now: Any) -> list[Any] | None:
    """The commits a compare answer `now` (base...H') lists beyond `then`
    (base...H), or None when either list is not read whole (merge-holds.mjs
    `newCommits`)."""
    before, after = _listed_commits(then), _listed_commits(now)
    if before is None or after is None:
        return None
    old = {json_object(c).get("sha") for c in before}
    return [c for c in after if json_object(c).get("sha") not in old]


def _parent_shas(commit: Any) -> list[Any] | None:
    parents = json_object(commit).get("parents")
    if not is_json_array(parents):
        return None
    return [json_object(p).get("sha") for p in parents]


def merged_parents(then: Any, now: Any) -> list[str]:
    """The parents other than the first of each commit `now` lists beyond
    `then`, the ones a base merge must take from the base; a parent that is
    not a 40-hex sha is left out (merge-holds.mjs `mergedParents`)."""
    found: list[str] = []
    for commit in _new_commits(then, now) or ():
        for sha in (_parent_shas(commit) or [])[1:]:
            if isinstance(sha, str) and SHA_RE.fullmatch(sha) and sha not in found:
                found.append(sha)
    return found


def base_merges_only(
    then: Any, now: Any, start: str, in_base: Collection[str] = frozenset()
) -> bool:
    """Whether every commit a compare answer `now` (base...H') lists beyond
    `then` (base...H) is a merge whose every parent but the first is in
    `in_base` (the parents the base holds, read by `base_parents`), with
    `start` (H) among `now`'s commits, so H' descends from H by merges of the
    base alone. A non-merge commit, a merge of another branch, a force push
    that drops H, or a list not read whole carries nothing
    (merge-holds.mjs `baseMergesOnly`)."""
    added = _new_commits(then, now)
    if added is None:
        return False
    if not any(json_object(c).get("sha") == start for c in json_object(now)["commits"]):
        return False
    for commit in added:
        parents = _parent_shas(commit)
        if parents is None or len(parents) < 2:
            return False
        if not all(sha in in_base for sha in parents[1:]):
            return False
    return True


def base_merge_carry(
    then: Any,
    now: Any,
    start: str,
    in_base: Collection[str] = frozenset(),
    diffs: Any = None,
    changed: Any = None,
) -> bool:
    """The one base-merge carry (merge-holds.mjs `baseMergeCarry`): whether
    what was decided at head `start` covers the head `now` was read at, from
    the compares base...start (`then`) and base...head (`now`) against the
    base's tip commit and the merged parents the base holds (`in_base`, from
    `base_parents`): every commit since is a merge of the base
    (`base_merges_only`) and the net change is the same over every file
    (`same_net_change`, with `diffs` when a listing caps), so a merge that
    writes any change of its own carries nothing."""
    head = diff_files(diffs[1]) if is_json_array(diffs) and len(diffs) == 2 else None
    whole = diffs is None or (
        head is not None and type(changed) is int and len(head) == changed
    )
    return (
        whole
        and base_merges_only(then, now, start, in_base)
        and same_net_change(then, now, diffs)
    )


def exact_base_carry(
    merges: Any, based: Any, trees: Any = None, diffs: Any = None
) -> bool:
    """Whether the merges brought exactly the base's changes (the owner's
    decision of 2026-10-28, part b; merge-holds.mjs `exactBaseCarry`):
    `merges` is the compare H...H', what the merges brought into the approved
    head, and `based` the compare M...M' between the merge bases of H and of
    H' with the base's tip. H' must be ahead of H and M' of (or at) M, each
    commit list read whole, and the two file lists the same file for file
    (`same_net_change`, on the two ranges' `diffs` when a listing caps, the
    files of the merges' diff then checked for modes). A file the merges
    changed beyond the base, or a base change they dropped, carries nothing.
    This assumes GitHub omits no file from a compare's list of fewer than 300
    files; nothing here reads a second listing to check that. The compare API
    reports no file mode, so `trees` ([H' tree, M' tree], recursive git/trees
    answers) decide it (`_same_modes`)."""

    def forward(compare: Any, statuses: tuple[str, ...]) -> bool:
        compare = json_object(compare)
        behind = compare.get("behind_by")
        return (
            compare.get("status") in statuses
            and type(behind) is int
            and behind == 0
            and _listed_commits(compare) is not None
        )

    return (
        forward(merges, ("ahead",))
        and forward(based, ("ahead", "identical"))
        and same_net_change(merges, based, diffs)
        and _same_modes(
            merges if diffs is None else {"files": diff_files(diffs[0])}, trees
        )
    )


def _same_modes(merges: Any, trees: Any) -> bool:
    """Whether each file the compare `merges` lists has one mode at both
    trees of `trees` (two recursive git/trees answers, read whole: `truncated`
    false): present in both at one mode, or, for a removed file and a renamed
    file's old path, in neither (merge-holds.mjs `sameModes`)."""

    def modes(tree: Any) -> dict[str, str] | None:
        tree = json_object(tree)
        entries = tree.get("tree")
        if tree.get("truncated") is not False or not is_json_array(entries):
            return None
        found: dict[str, str] = {}
        for entry in entries:
            entry = json_object(entry)
            path, mode = entry.get("path"), entry.get("mode")
            if (
                isinstance(path, str)
                and isinstance(mode, str)
                and entry.get("type") != "tree"
            ):
                found[path] = mode
        return found

    files = json_object(merges).get("files")
    if not is_json_array(trees) or len(trees) != 2 or not is_json_array(files):
        return False
    head, base = modes(trees[0]), modes(trees[1])
    if head is None or base is None:
        return False
    for f in files:
        f = json_object(f)
        name, status, previous = (
            f.get("filename"),
            f.get("status"),
            f.get("previous_filename"),
        )
        gone = ([name] if status == "removed" else []) + (
            [previous] if isinstance(previous, str) else []
        )
        kept = [] if status == "removed" else [name]
        if any(p in head or p in base for p in gone):
            return False
        if any(p not in head or head[p] != base.get(p) for p in kept):
            return False
    return True


# BEGIN carry-refuses CARRY_REFUSES: https://github.com/melodic-software/claude-code-plugins/blob/main/lib/carry-refuses.json
CARRY_REFUSES: tuple[str, ...] = (
    ".github/workflows/**",
    ".github/actions/**",
    ".github/scripts/**",
    ".github/standards/**",
    "docs/conventions/pr-pipeline/**",
    "scripts/**",
    "lib/**",
    "plugins/source-control/skills/babysit-prs/scripts/**",
    "plugins/performance/scripts/**",
    "plugins/harness-ops/skills/inventory/scripts/**",
    "plugins/ai-briefing/skills/generate/scripts/**",
    "plugins/harness-config/skills/audit-permission-state/scripts/**",
    "plugins/knowledge/skills/course-digest/scripts/**",
    "plugins/knowledge/skills/video-digest/scripts/**",
    "plugins/skill-quality/scripts/**",
    "plugins/source-control/scripts/**",
    "plugins/testing/skills/check-visual-parity/scripts/**",
    "plugins/testing/skills/run-e2e/scripts/**",
    "plugins/testing/scripts/**",
    ".github/recurring-schedule.json",
    "docs/upstream/**",
    "plugins/evals/skills/validate/scripts/**",
    "plugins/evals/skills/plugin-eval/scripts/**",
    "plugins/testing/evals/browser-probe/**",
    "plugins/work-items/scripts/**",
    "plugins/work-items/tools/work-item-tracker/**",
    "plugins/harness-ops/skills/changelog/scripts/**",
    "plugins/instruction-placement/scripts/**",
    "plugins/app-control/scripts/**",
    "plugins/formal-verification/scripts/**",
    "plugins/formal-verification/lib/**",
    "plugins/formal-verification/defaults.json",
    "plugins/formal-verification/schemas/**",
    "plugins/code-metrics/scripts/**",
    "plugins/code-metrics/skills/audit/scripts/**",
    "plugins/work-items/skills/triage/scripts/**",
    "plugins/work-items/skills/triage/schemas/**",
    "plugins/guardrails/git-hooks/reference-verify.sh",
    "plugins/bash-format/git-hooks/lint-full.sh",
    "plugins/code-tidying/git-hooks/comment-lint-ci.sh",
)
# END carry-refuses CARRY_REFUSES: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py


def ungated_since(
    merges: Any,
    hold_paths: Sequence[str] | None,
    *,
    floor: Floor,
    diff: Any = None,
) -> bool:
    """Whether the compare start...H' `merges` touches no hold path and no
    file a hold path loads, old paths of renames included (merge-holds.mjs
    `ungatedSince`): `hold_paths`, the effective `floor` and CARRY_REFUSES.
    H' ahead with nothing behind, its commit list read whole, each file
    named; a listing at the compare API's 300 files is judged on the files of
    its `diff`, which must name every file the listing does."""
    compare = json_object(merges)
    listed = compare.get("files")
    if (
        hold_paths is None
        or compare.get("status") != "ahead"
        or compare.get("behind_by") != 0
        or _listed_commits(compare) is None
        or not is_json_array(listed)
    ):
        return False
    files = diff_files(diff) if len(listed) >= COMPARE_FILES else listed
    if files is not listed and not diff_covers(compare, files):
        return False
    paths: list[str] = []
    for f in files:
        name = json_object(f).get("filename")
        if not isinstance(name, str):
            return False
        paths.append(name)
        previous = json_object(f).get("previous_filename")
        if isinstance(previous, str):
            paths.append(previous)
    globs = (*floor.all, *hold_paths, *CARRY_REFUSES)
    return not any(glob_match(g, p) for g in globs for p in paths)


def approval_carry(
    then: Any,
    now: Any,
    start: str,
    in_base: Collection[str],
    merges: Any,
    based: Any,
    dismissal: str | None = None,
    trees: Any = None,
    hold_paths: Sequence[str] | None = None,
    *,
    floor: Floor,
    diffs: Any = None,
    merge_diffs: Any = None,
) -> bool:
    """Whether an approval of `start` carries to the head `now` was read at
    (merge-holds.mjs `approvalCarry`), by either of two paths: every commit
    since is a merge of the base (`base_merges_only`), and the net change is
    the same (`same_net_change`, with `diffs` when a listing caps) or the
    merges brought exactly the base's changes (`exact_base_carry` over
    `merges`, `based` and `trees`, None when not read); or, the owner's
    decision Q10 of 2026-10-28, `merges` (the compare start...H') touches no
    hold path (`ungated_since`; None `hold_paths` skips this path). An
    approval GitHub dismissed as stale (`auto_dismissed`) passes its
    `dismissal` commit, which must be one of the commits pushed since
    `start`."""

    def pushed(commits: Any) -> bool:
        return dismissal is None or any(
            json_object(c).get("sha") == dismissal for c in commits or ()
        )

    merged = (
        base_merges_only(then, now, start, in_base)
        and pushed(_new_commits(then, now))
        and (
            same_net_change(then, now, diffs)
            or exact_base_carry(merges, based, trees, merge_diffs)
        )
    )
    return merged or (
        hold_paths is not None
        and ungated_since(
            merges,
            hold_paths,
            floor=floor,
            diff=merge_diffs[0] if merge_diffs else None,
        )
        and pushed(_listed_commits(json_object(merges)))
    )


def _review_key(value: Any) -> str | None:
    """A review id as text, from a string or a safe integer (as JSON may
    give either), else None (merge-holds.mjs `reviewKey`)."""
    if isinstance(value, str):
        return value
    if isinstance(value, float) and value.is_integer():
        value = int(value)
    if isinstance(value, int) and not isinstance(value, bool) and abs(value) < 2**53:
        return str(value)
    return None


def auto_dismissed(events: Any) -> dict[str, str]:
    """The reviews GitHub dismissed as stale, from the pull request's issue
    timeline `events`, as review id (a string) to dismissal commit
    (merge-holds.mjs `autoDismissed`): a review_dismissed event of an
    approval with a null message, by a Bot (the account whose push dismissed
    it), naming a commit SHA. A dismissal whose actor is a User revokes: a
    person's own dismissal, or the stale dismissal a person's push caused.
    That a Bot's deliberate dismissal always carries a message is UNVERIFIED,
    so the null message is a second filter, not the one that tells GitHub's
    dismissal from an App's. A review with any other dismissal event is left
    out."""
    found: dict[str, str] = {}
    revoked: set[str] = set()
    for event in events if is_json_array(events) else ():
        event = json_object(event)
        if event.get("event") != "review_dismissed":
            continue
        d = json_object(event.get("dismissed_review"))
        key = _review_key(d.get("review_id"))
        if key is None:
            continue
        commit = d.get("dismissal_commit_id")
        stale = (
            d.get("state") == "approved"
            and "dismissal_message" in d
            and d["dismissal_message"] is None
            and json_object(event.get("actor")).get("type") == "Bot"
            and isinstance(commit, str)
            and SHA_RE.fullmatch(commit) is not None
        )
        if stale and key not in found:
            found[key] = commit
        else:
            revoked.add(key)
    for key in revoked:
        found.pop(key, None)
    return found


def base_parents(
    compare: Callable[[str], Any], tip: str, then: Any, now: Any
) -> set[str]:
    """The merged parents (`merged_parents`) the base holds, through
    `compare` (a GET of compare/<range> that raises PolicyReadError when
    unreadable) against `tip`, the base branch's tip commit (`base_tip`):
    those whose compare is `ahead` or `identical` (merge-holds.mjs
    `baseParents`)."""
    return {
        sha
        for sha in merged_parents(then, now)
        if json_object(compare(f"{sha}...{tip}")).get("status")
        in ("ahead", "identical")
    }


def listed_tip(owner: str, name: str, base: str) -> str | None:
    """`base`'s tip from one unauthenticated `git ls-remote` of github.com,
    which spends no REST quota, by pr-require-checks.yml's ls-remote rule:
    the SHA only when the listing succeeded, names refs/heads/<base> once as
    40 hex and holds no tag named `base`. None otherwise, and when GH_HOST
    names another host."""
    if os.environ.get("GH_HOST", "github.com").casefold() != "github.com":
        return None
    if not is_owner_repo_pair(owner, name):
        return None
    head, tag = f"refs/heads/{base}", f"refs/tags/{base}"
    try:
        proc = run_command(
            ["git", "-c", "credential.helper=", "ls-remote"]
            + [f"https://github.com/{owner}/{name}", head, tag],
            allowed_executables=("git",),
            timeout_seconds=gh_timeout_seconds(),
            check=False,
            cwd=tempfile.gettempdir(),
            env_overrides={"GIT_TERMINAL_PROMPT": "0"},
        )
    except (RuntimeError, ValueError, OSError):
        return None
    if proc.returncode != 0:
        return None
    rows = [line.split("\t") for line in proc.stdout.splitlines()]
    if any(row[-1] in (tag, f"{tag}^{{}}") for row in rows):
        return None
    shas = [row[0] for row in rows if len(row) == 2 and row[1] == head]
    return shas[0] if len(shas) == 1 and SHA_RE.fullmatch(shas[0]) else None


def base_tip(owner: str, name: str, base: str) -> str:
    """The tip commit of the base branch `base`, read once by its full ref so
    no tag or other ref of the same name stands in for it; PolicyReadError
    when it does not read as a commit SHA (merge-holds.mjs `baseTip`)."""
    sha = listed_tip(owner, name, base)
    if sha is None:
        status, answer = _get(f"repos/{owner}/{name}/git/ref/heads/{base}")
        sha = json_object(json_object(answer).get("object")).get("sha")
        if status != 200 or not isinstance(sha, str) or not SHA_RE.fullmatch(sha):
            raise PolicyReadError(f"the base branch {base} did not resolve")
    if _BASE_TIPS is not None:
        _BASE_TIPS[f"{owner}/{name}@{base}"] = sha
    return sha


MAIN_TIP_ENV = "MAIN_TIP_SHA"


def passed_main_tip(owner: str, name: str) -> str | None:
    """main's tip as a pr-merge.yml step resolved it with `git ls-remote`
    (`MAIN_TIP_ENV`), for that run's own repository only, else None."""
    sha = os.environ.get(MAIN_TIP_ENV, "")
    own = (
        os.environ.get("GITHUB_REPOSITORY", "").casefold()
        == f"{owner}/{name}".casefold()
    )
    return sha if own and SHA_RE.fullmatch(sha) else None


def carry_base_tip(owner: str, name: str, base: str) -> str:
    """`base_tip` for an approval or decision carry, whose older tip only
    refuses more: main's is the step's (`passed_main_tip`) when it has one.
    Inside `base_tips_remembered` a tip already read answers first, and the
    passed tip is remembered, so one judgment sees one tip."""
    key = f"{owner}/{name}@{base}"
    known = (_BASE_TIPS or {}).get(key)
    if known:
        return known
    passed = base == "main" and passed_main_tip(owner, name)
    if not passed:
        return base_tip(owner, name, base)
    if _BASE_TIPS is not None:
        _BASE_TIPS[key] = passed
    return passed


_BASE_TIPS: dict[str, str] | None = None


@contextlib.contextmanager
def base_tips_remembered() -> Iterator[None]:
    """Within the block, `remembered_base_tip` answers a tip `base_tip`
    already read: one judgment's reads of a branch see one tip."""
    global _BASE_TIPS
    outer, _BASE_TIPS = _BASE_TIPS, {}
    try:
        yield
    finally:
        _BASE_TIPS = outer


def remembered_base_tip(owner: str, name: str, base: str) -> str:
    """`base`'s tip as read inside `base_tips_remembered`, else `base_tip`."""
    known = (_BASE_TIPS or {}).get(f"{owner}/{name}@{base}")
    return known or base_tip(owner, name, base)


def _compare(owner: str, name: str, spec: str) -> Any:
    """The compare of `spec` (`<base>...<head>`); PolicyReadError when it does
    not read."""
    status, answer = _get(f"repos/{owner}/{name}/compare/{spec}")
    if status != 200:
        raise PolicyReadError(f"compare {spec} is unreadable")
    return answer


def _whole_commits(owner: str, name: str, spec: str, compare: Any) -> Any:
    """The unpaged `compare` of `spec`, or, when its commit list stops short of
    total_commits (it lists at most 250), the compare with every commit read in
    pages of 100, ending at a short page; PolicyReadError when a page does not
    read (merge-holds.mjs `wholeCommits`)."""
    answer = json_object(compare)
    listed, total = answer.get("commits"), answer.get("total_commits")
    if not is_json_array(listed) or type(total) is not int or len(listed) >= total:
        return compare
    whole = json_object(_compare(owner, name, f"{spec}?per_page=100&page=1"))
    commits = list(json_array(whole.get("commits")))
    page = 2
    while len(commits) < total and len(commits) == (page - 1) * 100:
        more = json_object(_compare(owner, name, f"{spec}?per_page=100&page={page}"))
        commits.extend(json_array(more.get("commits")))
        page += 1
    return whole | {"commits": commits}


def _cap_diffs(
    owner: str, name: str, specs: Sequence[str], compares: Sequence[Any]
) -> list[str] | None:
    """The diff texts of the two compares `specs` (`<base>...<head>`) whose
    answers are `compares`, through the application/vnd.github.diff media
    type, which holds every file's patch at any file count
    (docs.github.com/en/rest/commits/commits#compare-two-commits), when
    either listing caps (`needs_diff`), else None; PolicyReadError when one
    does not read (merge-holds.mjs `capDiffs`)."""
    if not any(needs_diff(c) for c in compares):
        return None
    texts: list[str] = []
    for spec in specs:
        endpoint = f"repos/{owner}/{name}/compare/{spec}"
        try:
            proc = gh_capture(
                ["api", endpoint, "-H", "Accept: application/vnd.github.diff"],
                binary=True,
            )
            if proc.returncode != 0:
                raise PolicyReadError(f"the diff of {spec} is unreadable")
            texts.append(proc.stdout.decode("utf-8"))
        except (RuntimeError, ValueError, OSError) as exc:
            raise PolicyReadError(f"the diff of {spec}: {exc}") from exc
    return texts


def lifts_of(
    reviews: Sequence[Any],
    humans: Collection[int],
    dismissed: Mapping[str, str] | None = None,
) -> list[tuple[str, str, str | None]]:
    """Each trusted person's standing approval, as (login, sha, dismissal):
    their newest REST review that approves, requests changes or was
    dismissed, when it approves a commit, with dismissal None; or when it is
    an approval GitHub dismissed as stale (`dismissed`, `auto_dismissed`'s
    map), with its dismissal commit, which lifts only through the carry
    (merge-holds.mjs `liftsOf`). Any other dismissed approval does not
    count."""
    dismissed = dismissed or {}
    newest: dict[int, tuple[datetime, dict[str, Any]]] = {}
    for row in reviews:
        row = json_object(row)
        user = json_object(row.get("user"))
        uid, state = user.get("id"), row.get("state")
        if user.get("type") != "User" or type(uid) is not int or uid not in humans:
            continue
        if state not in ("APPROVED", "CHANGES_REQUESTED", "DISMISSED"):
            continue
        at = row.get("submitted_at")
        made = parse_timestamp(row.get("created_at") if at is None else at)
        if made is not None and (uid not in newest or made >= newest[uid][0]):
            newest[uid] = (made, row)
    lifts: list[tuple[str, str, str | None]] = []
    for _, row in newest.values():
        sha = row.get("commit_id")
        review = row.get("id")
        key = _review_key(review)
        restored = (
            dismissed.get(key) if row.get("state") == "DISMISSED" and key else None
        )
        if not isinstance(sha, str) or not SHA_RE.fullmatch(sha):
            continue
        if row.get("state") == "APPROVED" or restored is not None:
            login = str(json_object(row.get("user")).get("login") or "")
            lifts.append((login, sha, restored))
    return lifts


def carried_lifters(
    repo: str,
    pr: Mapping[str, Any],
    reviews: Sequence[Any],
    humans: Collection[int],
    hold_paths: Sequence[str] | None = None,
    *,
    floor: Floor,
) -> list[str]:
    """The trusted people whose approval (`lifts_of` over the REST `reviews`)
    is of the pull request's head or carries to it over merges of its base
    branch (`approval_carry` against the base's tip, `base_tip`, with
    `base_parents`), sorted (merge-holds.mjs `liftersOf`). An approval GitHub
    dismissed as stale (`auto_dismissed`, from the issue timeline, read only
    when a trusted person's review was dismissed; a timeline that does not
    read restores none) counts only through the carry, which runs only into
    the repository's default branch. When the net change differs, the
    compares H...H' and between the two merge bases, and the trees of H' and
    M', decide (`exact_base_carry`). A fork head, at the call or on the
    re-read, or a read that fails lifts nothing."""
    head = json_object(pr.get("head"))
    if json_object(head.get("repo")).get("full_name") != repo:
        return []
    sha = str(head.get("sha") or "")
    base = json_object(pr.get("base")).get("ref")
    if not isinstance(base, str) or not BASE_BRANCH.fullmatch(base):
        return []
    owner, name = _split_repo(repo)
    compares: dict[str, Any] = {}

    def compare(spec: str) -> Any:
        if spec not in compares:
            compares[spec] = _compare(owner, name, spec)
        return compares[spec]

    def whole(spec: str) -> Any:
        return _whole_commits(owner, name, spec, compare(spec))

    def tree(commit: str) -> Any:
        status, answer = _get(f"repos/{owner}/{name}/git/trees/{commit}?recursive=1")
        if status != 200:
            raise PolicyReadError(f"the tree of {commit} is unreadable")
        return answer

    dismissed: dict[str, str] = {}
    if any(
        (user := json_object(json_object(r).get("user"))).get("type") == "User"
        and user.get("id") in humans
        and json_object(r).get("state") == "DISMISSED"
        for r in reviews
    ):
        try:
            dismissed = auto_dismissed(
                _paginated(
                    f"repos/{owner}/{name}/issues/{pr.get('number')}/timeline?per_page=100",
                    f"#{pr.get('number')} timeline",
                )
            )
        except PolicyReadError:
            dismissed = {}
    lifts = lifts_of(reviews, humans, dismissed)
    lifters: set[str] = set()
    try:
        status, now_pr = _get(f"repos/{owner}/{name}/pulls/{pr.get('number')}")
        now_head = json_object(json_object(now_pr).get("head"))
        if (
            status != 200
            or now_head.get("sha") != sha
            or json_object(now_head.get("repo")).get("full_name") != repo
        ):
            return []
        changed = json_object(now_pr).get("changed_files")
        carrying = any(s != sha for _, s, _ in lifts) and _default_branch(repo) == base
        tip = carry_base_tip(owner, name, base) if carrying else ""
        for login, lifted, dismissal in lifts:
            if lifted == sha:
                if dismissal is None:
                    lifters.add(login)
                continue
            if not carrying:
                continue
            then, now = whole(f"{tip}...{lifted}"), whole(f"{tip}...{sha}")
            diffs = _cap_diffs(
                owner, name, [f"{tip}...{lifted}", f"{tip}...{sha}"], [then, now]
            )
            files = json_object(now).get("files")
            listed = diff_files(diffs[1]) if diffs else files
            if (
                not is_json_array(files)
                or not is_json_array(listed)
                or type(changed) is not int
                or len(listed) != changed
            ):
                continue
            in_base = base_parents(compare, tip, then, now)
            merges = based = trees = merge_diffs = None
            start, end = (
                json_object(json_object(c).get("merge_base_commit")).get("sha")
                for c in (then, now)
            )
            if (
                base_merges_only(then, now, lifted, in_base)
                and not same_net_change(then, now, diffs)
                and all(
                    isinstance(x, str) and SHA_RE.fullmatch(x) for x in (start, end)
                )
            ):
                ranges = [f"{lifted}...{sha}", f"{start}...{end}"]
                merges, based = whole(ranges[0]), whole(ranges[1])
                merge_diffs = _cap_diffs(owner, name, ranges, [merges, based])
                trees = [tree(sha), tree(end)]
            if approval_carry(
                then,
                now,
                lifted,
                in_base,
                merges,
                based,
                dismissal,
                trees,
                floor=floor,
                diffs=diffs,
                merge_diffs=merge_diffs,
            ):
                lifters.add(login)
                continue
            if hold_paths is not None and merges is None:
                try:
                    merges = whole(f"{lifted}...{sha}")
                except PolicyReadError:
                    merges = None
            if hold_paths is not None and merge_diffs is None and merges is not None:
                try:
                    merge_diffs = _cap_diffs(
                        owner, name, [f"{lifted}...{sha}"], [merges]
                    )
                except PolicyReadError:
                    merge_diffs = None
            if hold_paths is not None and approval_carry(
                then,
                now,
                lifted,
                in_base,
                merges,
                based,
                dismissal,
                trees,
                hold_paths,
                floor=floor,
                diffs=diffs,
                merge_diffs=merge_diffs,
            ):
                lifters.add(login)
    except PolicyReadError:
        return []
    return sorted(lifters)


def _carries(repo: str, pr: Mapping[str, Any], comment: Mapping[str, Any]) -> bool:
    """Whether the decision `comment` covers the pull request at its head
    (owner decisions Q17 c and Q18 d on #9436): its decided head
    (`_noticed_head`, from the head branch's review-lane runs) is the head,
    with no compare read, or every change since is a merge of the base
    branch, so the net change against it is the same at both
    (`base_merge_carry`). The base is resolved once to its tip commit
    (`base_tip`), which the lane-change vet and every compare name. No decided
    head, an unusable base name or a read that fails carries nothing."""
    sha = str(json_object(pr.get("head")).get("sha") or "")
    branch = json_object(pr.get("head")).get("ref")
    base = json_object(pr.get("base")).get("ref")
    if not isinstance(base, str) or not BASE_BRANCH.fullmatch(base):
        return False
    owner, name = _split_repo(repo)
    try:
        tip = carry_base_tip(owner, name, base)
        decided = _noticed_head(owner, name, branch, tip, comment.get("created_at"))
    except PolicyReadError:
        return False
    if decided is None:
        return False
    if decided == sha:
        return True
    compare = partial(_compare, owner, name)

    def whole(spec: str) -> Any:
        return _whole_commits(owner, name, spec, compare(spec))

    try:
        then, now = whole(f"{tip}...{decided}"), whole(f"{tip}...{sha}")
        diffs = _cap_diffs(
            owner, name, [f"{tip}...{decided}", f"{tip}...{sha}"], [then, now]
        )
        in_base = base_parents(compare, tip, then, now)
    except PolicyReadError:
        return False
    return base_merge_carry(then, now, decided, in_base, diffs, pr.get("changed_files"))


def cost_decision(
    repo: str,
    pr: Mapping[str, Any],
    issue: int | None,
    *,
    permission: Permission,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
) -> str | None:
    """The comment link in the body that is an owner decision covering this
    pull request at its head, else None: a comment on the pull request itself
    or on `issue` (its linked issue, `_linked_issue`) in `repo`, by a User
    with admin permission who is not the agent identity, not posted through
    an App, never edited, and whose first line starts `**Decision recorded.**
    Cost:`. One on the pull request counts as it is; one on the issue counts
    only when its text names this pull request (`names_pull`) and it was
    created after the pull request was, so a decision recorded on the issue
    for another change does not cover a pull request that links the issue
    later (an author can forge commit dates, not these). Of those, the
    decision is the newest on the pull request, else the newest on the issue,
    as the review lanes' hold step picks it. That decision must also carry a
    row link and a verbatim owner quote (`decision_gaps`), else it clears
    nothing, which makes a cleared hold auditable, not provable. It covers the head it decided and
    a later head only when every change since is a base merge (`_carries`,
    owner decisions Q17 c and Q18 d on #9436). A link inside an HTML comment,
    and a comment by a `self_logins` account, count for nothing. A read that
    fails clears nothing."""
    owner, name = _split_repo(repo)
    covered = {pr.get("number"), issue} - {None}
    opened = parse_timestamp(pr.get("created_at"))
    excluded = {_login_key(agent_identity)} | {_login_key(x) for x in self_logins}
    body = HTML_COMMENT.sub("", str(pr.get("body") or ""))
    decisions: list[tuple[bool, str, dict[str, Any]]] = []
    for link in COST_DECISION_LINK.finditer(body):
        if f"{link[1]}/{link[2]}".casefold() != repo.casefold():
            continue
        if int(link[3]) not in covered:
            continue
        status, comment = _get(f"repos/{owner}/{name}/issues/comments/{link[4]}")
        if status != 200 or not is_json_object(comment):
            continue
        user = json_object(comment.get("user"))
        login = user.get("login")
        if (
            not str(comment.get("issue_url") or "").endswith(f"/issues/{link[3]}")
            or user.get("type") != "User"
            or comment.get("performed_via_github_app") is not None
            or not isinstance(login, str)
            or _login_key(login) in excluded
            or not DECISION_LINE.match(str(comment.get("body") or "").lstrip())
            or (
                int(link[3]) != pr.get("number")
                and not (
                    _after(comment.get("created_at"), opened)
                    and names_pull(comment.get("body"), pr.get("number"))
                )
            )
        ):
            continue
        try:
            if permission(login) != "admin":
                continue
            node = _graphql(
                COMMENT_EDITED, "cost decision", id=str(comment.get("node_id"))
            ).get("node")
        except PolicyReadError:
            continue
        if (
            is_json_object(node)
            and "lastEditedAt" in node
            and node["lastEditedAt"] is None
        ):
            decisions.append((int(link[3]) == pr.get("number"), link[0], comment))
    for own in (True, False):
        mine = [d for d in decisions if d[0] is own]
        if mine:
            _, link, comment = max(
                mine,
                key=lambda d: parse_timestamp(d[2].get("created_at")) or _NEVER,
            )
            if decision_gaps(comment.get("body")):
                return None
            return link if _carries(repo, pr, comment) else None
    return None


def _is_fork(pr: Mapping[str, Any], owner: str) -> bool:
    """Whether the GraphQL pull request's head is outside `owner`'s
    repository, or does not read as inside it."""
    head_owner = json_object(pr.get("headRepositoryOwner")).get("login")
    return (
        pr.get("isCrossRepository") is not False
        or str(head_owner).casefold() != owner.casefold()
    )


def _foreign_refusal(pr: dict[str, Any], owner: str) -> str | None:
    """`fork` for a head outside this repository, `dependency-manager` for a
    dependency manager's pull request, else None."""
    if _is_fork(pr, owner):
        return "fork"
    if is_dependency_author(str(json_object(pr.get("author")).get("login") or "")):
        return "dependency-manager"
    return None


LANE_CLASS = "C2"


def _base_refusal(
    owner: str, name: str, node: Mapping[str, Any], *, shared: bool = False
) -> str | None:
    """`base-not-default:<ref>` when the pull request's base is not the
    default branch, read fresh unless `shared` (`_default_branch`). A failed
    read raises, which refuses."""
    branch = _default_branch(f"{owner}/{name}", shared=shared)
    base = node.get("baseRefName")
    return None if base == branch else f"base-not-default:{base}"


def _denied_path_refusal(
    owner: str, name: str, number: int, changed: Any, denied: Collection[str]
) -> str | None:
    """Why the diff may not merge in the lane: a file listing short of the
    pull request's changed-file count, or a path (either side of a rename)
    matching a denied glob. No denied paths configured denies none (owner
    decision Q624)."""
    if not denied:
        return None
    listing = _paginated(
        f"repos/{owner}/{name}/pulls/{number}/files?per_page=100", f"#{number} files"
    )
    if not isinstance(changed, int) or changed != len(listing):
        return "changed-files-incomplete"
    paths = sorted(
        {
            path
            for entry in listing
            for path in (entry.get("filename"), entry.get("previous_filename"))
            if isinstance(path, str) and path
        }
    )
    hits = [p for p in paths if any(glob_match(glob, p) for glob in denied)]
    return f"denied-path:{','.join(hits)}" if hits else None


def path_lifters(
    reviews: Sequence[Mapping[str, Any]], humans: Collection[int], head: str
) -> list[str]:
    """The logins of the trusted people (`humans` ids) whose newest deciding
    review (approved, changes requested or dismissed) of `head` among the REST
    `reviews` approves it, sorted: merge-holds.mjs `pathLifters` over
    `fromRest`, which test_merge_holds_sync.py holds equal."""
    newest: dict[int, tuple[str, Mapping[str, Any]]] = {}
    for row in reviews:
        user = json_object(row.get("user"))
        uid = user.get("id")
        if user.get("type") != "User" or type(uid) is not int or uid not in humans:
            continue
        if row.get("commit_id") != head:
            continue
        if row.get("state") not in ("APPROVED", "CHANGES_REQUESTED", "DISMISSED"):
            continue
        at = row.get("submitted_at")
        at = str((row.get("created_at") if at is None else at) or "")
        if uid not in newest or at >= newest[uid][0]:
            newest[uid] = (at, row)
    return sorted(
        str(json_object(row.get("user")).get("login") or "")
        for _, row in newest.values()
        if row.get("state") == "APPROVED"
    )


AUTHOR_NOT_OWNER = "author-not-owner"
_TRUSTED_IDS: dict[tuple[str, ...], tuple[tuple[int, ...], tuple[int, ...]]] = {}


def trusted_actors(
    repo: str, ref: str, exclude: Collection[str] = ()
) -> tuple[tuple[int, ...], tuple[int, ...]]:
    """Every account id on the trusted list `trusted_listing` reads for `ref`,
    people and Apps alike (whose pull requests the lane adopts), but those whose login
    (`_login_key`) is in `exclude`, and the ids of kind `human` (the people;
    a GitHub User may be a model's account). A list that cannot be read or
    does not match its schema is empty, which adopts nothing."""
    key = (repo, ref, *sorted(exclude))
    if key not in _TRUSTED_IDS:
        try:
            actors = trusted_listing(repo, ref)
        except PolicyReadError:
            actors = ()
        humans = tuple(i for i, _, kind in actors if kind == "human")
        kept = tuple(i for i, login, _ in actors if _login_key(login) not in exclude)
        _TRUSTED_IDS[key] = (kept, humans)
    return _TRUSTED_IDS[key]


_READS_STANDARDS: dict[tuple[str, str, str, str], str | None] = {}
_STANDARDS_SHA: dict[str, str] = {}
_STANDARDS_TEXT: dict[tuple[str, str], str | None] = {}


def opts_in_to_standards(text: str | None) -> str | None:
    """The `standards_repository` a team YAML names when it sets
    `trusted_actors_source: standards`, else None: where the trusted list is
    read. Raises `PolicyReadError` when the shared reader rejects it, the
    source is not one of `STANDARDS_SOURCES`, or an opted-in YAML names no
    owner/repo pair, so nothing is read from either source."""
    source, repo = _standards_keys(text)
    return _standards_repo(repo) if source == "standards" else None


def names_standards(text: str | None) -> str | None:
    """The `standards_repository` a team YAML names, whatever its
    `trusted_actors_source`, else None: where the Dependabot policy is read.
    Raises `PolicyReadError` as `opts_in_to_standards` does, and when the
    repository it names is not an owner/repo pair."""
    source, repo = _standards_keys(text)
    return _standards_repo(repo) if repo or source == "standards" else None


def _standards_keys(text: str | None) -> tuple[str | None, str]:
    """A team YAML's `trusted_actors_source` and `standards_repository`
    (None and "" when absent). Raises `PolicyReadError` when the shared
    reader rejects it, either is not a scalar, or the source is not one of
    `STANDARDS_SOURCES`."""
    if text is None:
        return None, ""
    keys = (STANDARDS_SOURCE_KEY, STANDARDS_REPO_KEY)
    values = _concern_values(text, [(k, False) for k in keys])
    if values is None:
        raise PolicyReadError(
            f"{repo_config.YAML_CONFIG_PATH}: the shared YAML reader rejects it"
        )
    for key in keys:
        if not values[key] and (
            repo_config._yaml_writes(text, key)
            or (key in text and _records_below(text, key))
        ):
            raise PolicyReadError(
                f"{repo_config.YAML_CONFIG_PATH}: {key} is not a scalar value"
            )
    found = values[STANDARDS_SOURCE_KEY]
    if found and found[0] not in STANDARDS_SOURCES:
        raise PolicyReadError(
            f"{repo_config.YAML_CONFIG_PATH}: {STANDARDS_SOURCE_KEY} "
            f"{found[0]!r} is not one of {STANDARDS_SOURCES}"
        )
    return (found[0] if found else None), (values[STANDARDS_REPO_KEY] or [""])[0]


def _standards_repo(repo: str) -> str:
    """`repo` when it is an owner/repo pair; raises `PolicyReadError`."""
    try:
        _split_repo(repo)
    except PolicyReadError as exc:
        raise PolicyReadError(
            f"{repo_config.YAML_CONFIG_PATH}: {STANDARDS_REPO_KEY}: {exc}"
        ) from exc
    return repo


def team_yaml_at(owner: str, name: str, ref: str) -> str | None:
    """The team YAML at `ref`, from a checkout holding `ref` or the contents
    API; None on a 404, since a YAML hidden from the token hides the copy it
    would leave in place too."""
    text = checkout_file_at(repo_config.YAML_CONFIG_PATH, ref)
    if text is not None:
        return text
    return _file_at(owner, name, repo_config.YAML_CONFIG_PATH, ref, probe=False)


def reads_standards(
    owner: str,
    name: str,
    ref: str,
    choose: Callable[[str | None], str | None] = opts_in_to_standards,
) -> str | None:
    """The standards repository `choose` (`opts_in_to_standards` or
    `names_standards`) finds in the repository's team YAML at `ref`, read
    once a process per ref and chooser."""
    key = (owner, name, ref, choose.__name__)
    if key not in _READS_STANDARDS:
        _READS_STANDARDS[key] = choose(team_yaml_at(owner, name, ref))
    return _READS_STANDARDS[key]


def standards_sha(repo: str) -> str:
    """The standards repository `repo`'s main branch tip (`base_tip`, by its
    full ref) at its first read in this process, so every file a process
    reads from it comes from one commit."""
    if repo not in _STANDARDS_SHA:
        try:
            _STANDARDS_SHA[repo] = base_tip(*_split_repo(repo), "main")
        except PolicyReadError as exc:
            raise PolicyReadError(f"{repo}: {exc}") from exc
    return _STANDARDS_SHA[repo]


def standards_file(repo: str, path: str) -> str | None:
    """`path` in the standards repository `repo` at `standards_sha`, or None
    when absent; each path read once a process, from the job's standards
    checkout (`STANDARDS_CHECKOUT_ENV`) when its HEAD is that commit, else
    through the contents API."""
    key = (repo, path)
    if key not in _STANDARDS_TEXT:
        owner, name = _split_repo(repo)
        sha = standards_sha(repo)
        text = checkout_file_at(path, sha, STANDARDS_CHECKOUT_ENV)
        _STANDARDS_TEXT[key] = (
            text if text is not None else _file_at(owner, name, path, sha)
        )
    return _STANDARDS_TEXT[key]


def standards_list_changed_at(repo: str) -> str | None:
    """The committer time of the newest commit touching the trusted list in
    the standards repository `repo` at `standards_sha`, or None when none
    does (resolve-pr.mjs `listChangedAt`). Raises `PolicyReadError` on a
    failed or malformed read."""
    owner, name = _split_repo(repo)
    sha = standards_sha(repo)
    status, payload = _get(
        f"repos/{owner}/{name}/commits?path={STANDARDS_TRUSTED_ACTORS}&sha={sha}&per_page=1"
    )
    if status != 200 or not isinstance(payload, list):
        raise PolicyReadError(
            f"the {repo} commits touching the trusted list could not be read"
        )
    if not payload:
        return None
    at = json_object(
        json_object(json_object(payload[0]).get("commit")).get("committer")
    ).get("date")
    if not isinstance(at, str) or not at:
        raise PolicyReadError(
            f"the newest {repo} commit touching the trusted list has no time"
        )
    return at


def synced_file(
    owner: str,
    name: str,
    copy: str,
    component: str,
    ref: str,
    choose: Callable[[str | None], str | None] = opts_in_to_standards,
) -> str | None:
    """A standards-synced file: `component` in the standards repository
    `choose` finds at `ref` (`reads_standards`), else its copy at `ref`."""
    standards = reads_standards(owner, name, ref, choose)
    if standards:
        return standards_file(standards, component)
    return _file_at(owner, name, copy, ref)


def trusted_listing(repo: str, ref: str) -> tuple[tuple[int, Any, Any], ...]:
    """Each actor on the trusted list (`synced_file`) at `ref` as (id, login,
    kind). Raises `PolicyReadError` when the list is absent, unreadable or
    does not match its schema (version 1, every id a positive whole number)."""
    owner, name = _split_repo(repo)
    try:
        text = synced_file(
            owner, name, TRUSTED_ACTORS_PATH, STANDARDS_TRUSTED_ACTORS, ref
        )
        listing = json_object(json.loads(text or "{}"))
    except ValueError as exc:
        raise PolicyReadError(f"{TRUSTED_ACTORS_PATH} at {ref}: {exc}") from exc
    actors = [json_object(a) for a in json_array(listing.get("actors"))]
    if listing.get("version") != 1 or not all(
        type(a.get("id")) is int and a["id"] > 0 for a in actors
    ):
        raise PolicyReadError(f"{TRUSTED_ACTORS_PATH} at {ref} is absent or invalid")
    return tuple((a["id"], a.get("login"), a.get("kind")) for a in actors)


ACTIVITY_EVENTS = frozenset(
    {
        "commented",
        "reviewed",
        "line-commented",
        "labeled",
        "unlabeled",
        "renamed",
        "review_requested",
        "ready_for_review",
        "reopened",
        "head_ref_force_pushed",
    }
)


def _untrusted_hold(event: Mapping[str, Any], act: Mapping[str, Any]) -> bool:
    """An act by an account off the trusted-actor list that still holds the
    pull request: a changes-requested review. Only an OWNER, MEMBER or
    COLLABORATOR (`author_association`) holds: on a public repository anyone
    else's review would keep any pull request from going idle."""
    return (
        str(act.get("author_association") or "").upper() in BLOCKER_ASSOCIATIONS
        and event.get("event") == "reviewed"
        and str(act.get("state") or "").lower() == "changes_requested"
    )


def trusted_activity(
    pr: Mapping[str, Any],
    timeline: Sequence[Any],
    actor_ids: Collection[int],
) -> str:
    """When a person's pull request last moved by an account whose activity
    counts toward its idle test (#9136): its opening (`created_at`, its
    author's) and each `ACTIVITY_EVENTS` timeline event whose actor id
    (`actor`, else `user`; an inline thread's each comment by its own `user`)
    is in `actor_ids`, at its newest `created_at`, `updated_at` or
    `submitted_at`. Commits and pushes are read apart (`_head_committed`,
    `_head_last_seen`); a body edit, which names no editor here, is not read.
    Any other account's activity moves nothing, so it cannot keep the pull
    request from going idle, but for a repository member's or collaborator's
    hold (`_untrusted_hold`, owner decision Q30): its changes-requested review
    counts like a trusted account's. The lane's
    own pin and reasons comments do not count when `actor_ids` leaves the
    lane's identity out, as `trusted_actors(exclude=...)` does. An event whose
    actor id, or a counted one's time, cannot be read raises
    `PolicyReadError`, which is not idle."""
    stamps = [_time(pr.get("created_at"))]
    for raw in timeline:
        event = json_object(raw)
        if event.get("event") not in ACTIVITY_EVENTS:
            continue
        acts = (
            [(json_object(c).get("user"), json_object(c)) for c in event["comments"]]
            if is_json_array(event.get("comments"))
            else [(event.get("actor") or event.get("user"), event)]
        )
        for who, act in acts:
            uid = json_object(who).get("id")
            if type(uid) is not int:
                raise PolicyReadError(f"{event.get('event')} event actor unreadable")
            if uid not in actor_ids and not _untrusted_hold(event, act):
                continue
            times = [
                act.get(k)
                for k in ("created_at", "updated_at", "submitted_at")
                if act.get(k) is not None
            ]
            if not times:
                raise PolicyReadError(f"{event.get('event')} event time unreadable")
            stamps.extend(_time(t) for t in times)
    return max(stamps).isoformat()


def adoption_refusal(
    pr: Mapping[str, Any],
    head_committed: Callable[[], Any],
    *,
    activity: Callable[[], Any],
    idle_hours: int | None,
    owner_ids: Collection[int],
    human_gated: str | None,
    now: datetime,
    queued_at_head: Callable[[], bool] = lambda: False,
    toggled_at_head: Callable[[], bool] = lambda: False,
    hold_labels: Sequence[str] | None = MERGE_HOLD_LABELS,
) -> str | None:
    """Why the pr-merge lane does not adopt this REST pull request, or None
    when it does (owner decisions Q22 and 2026-10-22): not a draft; opened by
    a User or Bot whose id is in `owner_ids` (`trusted_actor_ids`; never
    matched by login); for a User, its newest activity, `activity()`
    (`trusted_activity` and the head's arrival, `_head_last_seen`; never the
    raw `updated_at`, which any commenter moves: #9136), and its head
    commit's committer date, `head_committed()`,
    read last, both at least `idle_hours` old, an unreadable one not idle;
    and no hold: one of `hold_labels` (`merge_hold_labels`; None when the
    tracker binding did not read) or the resolved `human_gated` role label. Fresh activity is excused
    while `queued_at_head()` (`lane_queued_at_head`) or `toggled_at_head()`
    (`lane_toggled_at_head`), read only then and in that order: the lane's
    own enqueue, with nobody else speaking after its pin, and its whole-review
    record, draft toggle and the review that toggle starts."""
    user = json_object(pr.get("user"))
    uid = user.get("id")
    kind = user.get("type")
    if kind not in ("User", "Bot") or type(uid) is not int or uid not in owner_ids:
        return AUTHOR_NOT_OWNER
    if pr.get("draft") is not False:
        return "draft"
    if idle_hours is None:
        return "idle-hours-invalid"
    if not human_gated:
        return "human-gated-label-unresolved"
    if hold_labels is None:
        return "merge-hold-labels-unresolved"
    labels = {
        str(json_object(label).get("name") or "").casefold()
        for label in json_array(pr.get("labels"))
    }
    held = next(
        (h for h in (*hold_labels, human_gated) if h.casefold() in labels), None
    )
    if held:
        return f"hold-label:{held}"

    def idle(read: Callable[[], Any]) -> bool:
        try:
            return now - _time(read()) >= timedelta(hours=idle_hours)
        except PolicyReadError:
            return False

    if kind == "Bot":
        return None
    if not idle(activity) and not queued_at_head() and not toggled_at_head():
        return "updated-fresh"
    if not idle(head_committed):
        return "head-fresh"
    return None


def _head_committed(owner: str, name: str, pr: Mapping[str, Any]) -> Any:
    """The committer date of the pull request's head commit."""
    sha = str(json_object(pr.get("head")).get("sha") or "")
    status, payload = _get(f"repos/{owner}/{name}/commits/{sha}")
    commit = json_object(payload) if status == 200 else {}
    if not SHA_RE.fullmatch(sha) or commit.get("sha") != sha:
        raise PolicyReadError(f"head commit {sha!r} unreadable (status {status})")
    return json_object(json_object(commit.get("commit")).get("committer")).get("date")


def lane_queued_at_head(
    repo: str, number: int, branch: str, identity: str, head: str
) -> bool:
    """Whether the pull request sits in the merge queue on `branch` as the
    agent identity's own entry, enqueued at `head`, and nobody else has
    spoken since: the identity enqueued it, its newest unedited pin comment,
    posted just before the enqueue, names `head`, and no other author
    commented or reviewed after that pin (`read_pin(alone=True)`), so a
    human asking to wait still refuses. An unreadable queue, pin, comment or
    review is not queued."""
    from babysit_postmerge import (  # noqa: PLC0415
        PostMergeReadError,
        identity_queue,
        read_pin,
    )

    try:
        return bool(
            SHA_RE.fullmatch(head)
            and number in identity_queue(repo, branch, identity)[0]
            and read_pin(repo, number, identity, alone=True) == head
        )
    except PostMergeReadError:
        return False


def lane_toggled_at_head(
    repo: str, number: int, identity: str, head: str, node_id: str
) -> bool:
    """Whether the agent identity's newest reasons comment (its first or
    second line `whole_review.RISK_MARKER`) records a whole-review request at
    `head` (`whole_review.RECORD_RE`), the identity's newest conversion to
    draft of pull request `node_id` belongs to that record
    (`whole_review.toggled`), and no person has spoken since that record
    (`_quiet_since`): the record, the draft toggle and the bots' whole review
    it starts refresh `updated_at`, while a person asking to wait still
    refuses. Anyone with write access can edit the record's time; the
    conversion's server time bounds it. The comments are read first; the
    conversion and the rest of the discussion only when they hold such a
    record. Anything unreadable is not toggled."""
    owner, name = _split_repo(repo)
    try:
        comments = _paginated(
            f"repos/{owner}/{name}/issues/{number}/comments?per_page=100",
            f"#{number} comments",
        )
        mine = [
            item
            for item in comments
            if actor_key(_rest_actor(item.get("user"))) == identity.casefold()
            and whole_review.RISK_MARKER
            in [line.rstrip() for line in str(item.get("body") or "").split("\n")[:2]]
        ]
        newest = max(mine, key=lambda c: str(c.get("created_at")), default=None)
        body = (newest or {}).get("body")
        stamps = [at for sha, at in whole_review.records(body) if sha == head]
        if not SHA_RE.fullmatch(head) or not stamps:
            return False
        stamps = whole_review.toggled(node_id, identity, stamps)
        return bool(stamps and _quiet_since(owner, name, number, identity, min(stamps)))
    except (PolicyReadError, ValueError):
        return False


REQUEUE_ADOPTION = "requeue-after-ejection"
FRESH_REFUSALS = ("updated-fresh", "head-fresh")


def ejected_enqueue(repo: str, number: int) -> Any:
    """`babysit_merge.read_merge_queue`'s `ejectedEnqueue` for the pull
    request, or None when the queue cannot be read."""
    from babysit_merge import read_merge_queue  # noqa: PLC0415 - import cycle

    queue = read_merge_queue(repo, number)
    return None if queue.get("readError") else queue.get("ejectedEnqueue")


def requeued_by_person(
    ejected: Any,
    *,
    human_ids: Collection[int],
    head_last_seen: Callable[[], Any],
    queued_at_head: Callable[[], bool],
    quiet_since: Callable[[datetime], bool],
) -> bool:
    """Whether a person's merge-queue enqueue of this head stands in for the
    idle wait (owner decision Q-REQ (a)): `ejected` (`ejected_enqueue`) is the
    enqueue whose entry the queue removed for failed checks with no head
    change since; its actor and its enqueuer are both a kind human id on the
    trusted list (`human_ids`; never a login or a GitHub type, since GitHub
    types an App's enqueuer a User); no other enqueue followed but the lane's
    own entry at this head (`queued_at_head`); GitHub had seen this head on
    the branch by the enqueue and not since (`head_last_seen`,
    `_head_last_seen`), so it is the head the person queued; and no person has
    spoken since the enqueue (`quiet_since`, `_quiet_since`), so a request to
    wait, made before or after the run failed, keeps the idle rule. Anything
    unreadable is False."""
    item = json_object(ejected)
    enqueue = json_object(item.get("enqueue"))
    ids = [
        json_object(enqueue.get(who)).get("databaseId") for who in ("actor", "enqueuer")
    ]
    if not all(type(i) is int and i in human_ids for i in ids):
        return False
    requeued = item.get("requeued")
    if requeued is not False and not (requeued is True and queued_at_head()):
        return False
    try:
        _time(item.get("removedAt"))
        enqueued = _time(enqueue.get("createdAt"))
        return _time(head_last_seen()) <= enqueued and quiet_since(enqueued)
    except PolicyReadError:
        return False


def _head_last_seen(owner: str, name: str, pr: Mapping[str, Any]) -> str:
    """When GitHub last saw the pull request's head commit arrive on its head
    branch: the newest `created_at` of GitHub Actions' check suites for that
    commit whose `head_branch` is the pull request's. GitHub sets it when a
    push arrives, unlike a commit's dates, which the pusher sets, and a head
    pushed again (reset away and pushed back) gets a newer suite. A
    `pull_request` run that a label or title edit starts adds a suite too, so
    any account's label change can delay adoption, never grant it. No such
    suite, a listing past one page, or an unreadable one raises."""
    head = json_object(pr.get("head"))
    sha, ref = str(head.get("sha") or ""), head.get("ref")
    if not SHA_RE.fullmatch(sha) or not isinstance(ref, str) or not ref:
        raise PolicyReadError(f"head {sha!r} on {ref!r} unreadable")
    status, payload = _get(
        f"repos/{owner}/{name}/commits/{sha}/check-suites"
        f"?app_id={ACTIONS_APP_ID}&per_page=100"
    )
    listing = json_object(payload)
    suites = json_array(listing.get("check_suites"))
    if status != 200 or listing.get("total_count") != len(suites):
        raise PolicyReadError(f"head {sha} check suites unreadable (status {status})")
    seen = [
        json_object(s).get("created_at")
        for s in suites
        if json_object(s).get("head_branch") == ref
    ]
    if not seen:
        raise PolicyReadError(f"head {sha} has no check suite on {ref}")
    return max(seen, key=_time)


def _discussion(owner: str, name: str, number: int) -> list[dict[str, Any]]:
    """Every comment, review and inline review comment on the pull request,
    over REST."""
    return [
        item
        for kind in ("issues/{n}/comments", "pulls/{n}/reviews", "pulls/{n}/comments")
        for item in _paginated(
            f"repos/{owner}/{name}/{kind.format(n=number)}?per_page=100",
            f"#{number} {kind.split('/')[-1]}",
        )
    ]


def _people_discussion(
    owner: str, name: str, number: int, identity: str
) -> Iterator[dict[str, Any]]:
    """Each `_discussion` item a person wrote: not the agent identity, an
    automation account or a bot."""
    skip = {_login_key(identity), *AUTOMATION_LOGINS}
    for item in _discussion(owner, name, number):
        author = _rest_actor(item.get("user"))
        login = str((author or {}).get("login") or "")
        if actor_kind({"author": author}) == "human" and _login_key(login) not in skip:
            yield item


def _quiet_since(
    owner: str, name: str, number: int, identity: str, since: datetime
) -> bool:
    """Whether no person has commented, reviewed or commented inline on the
    pull request at or after `since`, by when it was created, edited or
    submitted. The agent identity, automation accounts and bots do not count;
    a person's item with no readable time does. An unreadable discussion
    raises."""
    for item in _people_discussion(owner, name, number, identity):
        stamps = [item.get(k) for k in ("created_at", "updated_at", "submitted_at")]
        stamps = [s for s in stamps if s]
        if not stamps or any(_time(s) >= since for s in stamps):
            return False
    return True


def lane_eligibility(
    repo: str,
    number: int,
    *,
    pr: Mapping[str, Any],
    denied_paths: Collection[str],
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
    adoption_idle_hours: int | None = None,
    adoption_owner_ids: Collection[int] = (),
    spec_from_body_ids: Collection[int] = (),
    human_gated: str | None = None,
    now: datetime | None = None,
    queued_at_head: Callable[[], bool] = lambda: False,
    adoption_human_ids: Collection[int] = (),
    hold_labels: Sequence[str] | None = MERGE_HOLD_LABELS,
    ejected_enqueue: Callable[[], Any] = lambda: None,
    toggled_at_head: Callable[[], bool] = lambda: False,
    issue_holds: Collection[str] = (),
    issue_status: Callable[[int], str | None] | None = None,
) -> Eligibility:
    """Whether the pr-merge lane may consider a pull request: not a fork or a
    dependency manager's, opened by the agent identity or adopted
    (`adoption_refusal`, with `adoption_idle_hours`, `adoption_owner_ids`,
    the resolved `human_gated` label, `hold_labels`, `queued_at_head` and
    `toggled_at_head`; None or empty
    adopts nothing; a refusal only for not being idle is excused by
    `requeued_by_person` over `ejected_enqueue()` and `adoption_human_ids`),
    exactly one linked
    issue in this repository (`_linked_issue`; the verifier verdict binds to
    it), and a diff
    touching no `merge.diff-check.denied-paths`. Such a pull request is
    class `LANE_CLASS`; no `work-class:` label is read, but the linked issue
    must clear the trust hold (`trust_refusal`, as `eligibility` reads it,
    a human judged with `agent_identity`, `self_logins` and `permission`)
    and carry none of `issue_holds` nor a held `issue_status`
    (`issue_hold_refusal`; empty `issue_holds` refuses).
    `pr` is the REST record, whose `changed_files` the file listing must
    reach. A hold on the pull request (the hold label) is the gate's, and
    adoption's too."""
    owner, name = _split_repo(repo)
    issue_number = None
    adoption = None
    body_is_intent = False
    try:
        data = _graphql(ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
        node = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not node:
            return Eligibility(False, "pull-request-unreadable")
        foreign = _foreign_refusal(node, owner)
        if foreign:
            return Eligibility(False, foreign)
        if not _lane_authored(node, agent_identity):
            committed = lambda: _head_committed(owner, name, pr)  # noqa: E731
            not_adopted = adoption_refusal(
                pr,
                committed,
                activity=lambda: max(
                    trusted_activity(
                        pr, _timeline(owner, name, number, {}), adoption_owner_ids
                    ),
                    _head_last_seen(owner, name, pr),
                    key=_time,
                ),
                idle_hours=adoption_idle_hours,
                owner_ids=adoption_owner_ids,
                human_gated=human_gated,
                now=now or datetime.now(UTC),
                queued_at_head=queued_at_head,
                toggled_at_head=toggled_at_head,
                hold_labels=hold_labels,
            )
            if not_adopted == AUTHOR_NOT_OWNER:
                return Eligibility(False, "not-lane-authored")
            if not_adopted in FRESH_REFUSALS and requeued_by_person(
                ejected_enqueue(),
                human_ids=adoption_human_ids,
                head_last_seen=lambda: _head_last_seen(owner, name, pr),
                queued_at_head=queued_at_head,
                quiet_since=lambda since: _quiet_since(
                    owner, name, number, str(agent_identity or ""), since
                ),
            ):
                adoption = REQUEUE_ADOPTION
            elif not_adopted:
                return Eligibility(False, f"not-adopted:{not_adopted}")
            else:
                adoption = f"idle-owner:{adoption_idle_hours}h"
        issue, refusal = _linked_issue(node, repo)
        if refusal is None:
            issue_number = issue["number"]
            human = partial(
                is_human,
                repo=repo,
                agent_identity=agent_identity,
                self_logins=self_logins,
                permission=permission or permission_reader(repo),
            )
            refusal = trust_refusal(owner, name, issue, human, {})
            refusal = refusal or issue_hold_refusal(issue, issue_holds, issue_status)
        body_is_intent = json_object(pr.get("user")).get("id") in spec_from_body_ids
        if refusal is None or adoption and body_is_intent and no_issue_here(refusal):
            refusal = _base_refusal(owner, name, node, shared=True)
        if refusal is None:
            refusal = _denied_path_refusal(
                owner, name, number, pr.get("changed_files"), denied_paths
            )
    except PolicyReadError as exc:
        return Eligibility(False, f"unreadable: {exc}")
    return Eligibility(
        refusal is None,
        refusal,
        LANE_CLASS,
        issue_number,
        adoption=adoption,
        body_is_intent=bool(adoption) and body_is_intent,
    )


# A commit's file list stops at this many entries, so a full one may hide more: https://docs.github.com/en/rest/commits/commits#get-a-commit
COMMIT_FILES_LIMIT = 300
GATE_CHECK = "CI Status"
GATE_ALIAS = "ci-status"
GATE_NAMES = frozenset({GATE_CHECK, GATE_ALIAS})
ACTIONS_APP_ID = 15368


def gate_entries(entries: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """The gate's own jobs or check runs in a listing: CI Status's, else
    `ci-status`'s. Never the alias's beside CI Status's: its steps and output
    are not the gate's, and a re-run of it alone replays its old `needs`."""
    gate = [e for e in entries if e.get("name") == GATE_CHECK]
    return gate or [e for e in entries if e.get("name") == GATE_ALIAS]


def is_dependabot_pull_request(pr: Mapping[str, Any]) -> bool:
    """A REST pull request opened by Dependabot's App."""
    user = json_object(pr.get("user"))
    return user.get("type") == "Bot" and dependabot.is_dependabot(user.get("login"))


DEPENDABOT_CONFIG = ".github/dependabot.yml"


def _dependabot_pushes(
    owner: str,
    name: str,
    number: int,
    pr: Mapping[str, Any],
    commits: list[dict[str, Any]],
    lane_identity: str | None,
) -> str | None:
    """Who pushed each update of the head branch (`push_refusal`): what binds
    the pull request to Dependabot beyond its commits' author text. Raises
    `PolicyReadError` when the history cannot be read."""
    head = json_object(pr.get("head"))
    ref = quote(f"refs/heads/{head.get('ref')}", safe="")
    activities = _paginated(
        f"repos/{owner}/{name}/activity?ref={ref}&per_page=100", f"#{number} pushes"
    )
    return dependabot.push_refusal(
        activities, str(head.get("sha") or ""), commits, lane_identity
    )


def _dependabot_config(
    owner: str, name: str, base_sha: str, main_sha: str
) -> list[tuple[str, str]] | None:
    """The (ecosystem, directory) pairs `.github/dependabot.yml` names at both
    the base and the default branch head (`main_sha`), in the base's order:
    coverage only admits, so a pair one side lacks is not covered and neither
    side can widen it. None when either side holds no entry. Raises
    `PolicyReadError` on a read failure."""
    base = dependabot.parse_config(
        _file_at(owner, name, DEPENDABOT_CONFIG, base_sha) or ""
    )
    if base is None or main_sha == base_sha:
        return base
    main = dependabot.parse_config(
        _file_at(owner, name, DEPENDABOT_CONFIG, main_sha) or ""
    )
    return None if main is None else [p for p in base if p in main]


def _dependabot_content(
    owner: str,
    name: str,
    number: int,
    pr: Mapping[str, Any],
    commits: list[dict[str, Any]],
    files: Callable[[str], list[str] | None],
    main_sha: str,
    lane_identity: str | None = None,
) -> tuple[str | None, str | None, list[str] | None]:
    """(content reason, refusal, changed paths). The content reason,
    `dependabot-content:<x>`, names a diff that is not only covered manifests,
    lock files and `uses:` repins (`content_refusal`, per the pairs
    `.github/dependabot.yml` names at both the base and the default branch
    head, `_dependabot_config`); it sends the pull request to tier
    `review`. A commit that is not Dependabot's (a lanes App fix) must pass
    the fix rule or, as the lanes App (`lane_identity`), be the CDN pins sync
    (`_fix_commit_refusal`), and its paths then count as checked;
    else `dependabot-fix-content:<why>` is the refusal, as is a commit whose file list cannot be read whole. The changed
    paths (either side of a rename) are None when the files listing was not
    read whole. Raises `PolicyReadError` on a read failure."""
    base_sha = str(json_object(pr.get("base")).get("sha") or "")
    head_ref = json_object(pr.get("head")).get("ref")
    config = _dependabot_config(owner, name, base_sha, main_sha)
    extra: set[str] = set()
    read: list[frozenset[str] | None] = []

    def cdn() -> frozenset[str] | None:
        if not read:
            read.append(_cdn_paths(owner, name, base_sha))
        return read[0]

    for item in commits:
        if dependabot.is_dependabot_commit(item):
            continue
        sha = str(item.get("sha") or "")
        touched = files(sha)
        if touched is None:
            return None, f"unreadable: commit files {sha[:12]}", None
        refusal = _fix_commit_refusal(
            owner, name, sha, config, lane_identity, cdn, head_ref
        )
        if refusal:
            return None, f"dependabot-fix-content:{refusal}", None
        extra.update(touched)
    if config is None:
        return "dependabot-config-unreadable", None, None
    listing = _paginated(
        f"repos/{owner}/{name}/pulls/{number}/files?per_page=100", f"#{number} files"
    )
    changed = pr.get("changed_files")
    if not isinstance(changed, int) or changed != len(listing):
        return "dependabot-content:files-incomplete", None, None
    paths = [
        str(p)
        for entry in map(json_object, listing)
        for p in (entry.get("filename"), entry.get("previous_filename"))
        if p
    ]
    return dependabot.content_refusal(listing, config, extra), None, paths


FIX_TREE = """
query FixTree($o: String!, $r: String!, $e: String!) {
  repository(owner: $o, name: $r) {
    object(expression: $e) { ... on Tree { entries { name type mode } } }
  }
}
"""


def _raw_at(owner: str, name: str, path: str, sha: str) -> str | None:
    """The file's text at `sha` through the raw media type, which serves
    files over 1 MB (docs.github.com/en/rest/repos/contents#get-repository-content,
    as of 2026-10-21; recheck when that section changes its size limits);
    None when absent. Raises `PolicyReadError` on any other failure."""
    endpoint = f"repos/{owner}/{name}/contents/{quote(path)}?ref={sha}"
    try:
        proc = gh_capture(
            ["api", endpoint, "-H", "Accept: application/vnd.github.raw+json"]
        )
    except (RuntimeError, ValueError, OSError) as exc:
        raise PolicyReadError(f"{path} at {sha}: {exc}") from exc
    if proc.returncode != 0:
        if gh_http_status(proc.stderr or "") == 404:
            return None
        raise PolicyReadError(f"{path} at {sha} could not be read")
    return proc.stdout


def _fix_commit_refusal(
    owner: str,
    name: str,
    sha: str,
    config: list[tuple[str, str]] | None,
    lane_identity: str | None = None,
    cdn: Callable[[], frozenset[str] | None] | None = None,
    head_ref: str | None = None,
) -> str | None:
    """Why a lanes App commit is not a fix the lane may merge with
    (`babysit_dependabot.fix_refusal` against its one parent) nor the CDN
    pins sync (`babysit_dependabot.cdn_sync_refusal` against the base
    registry `cdn()` reads, on the pull request's `head_ref`), or None. The commit's files, modes and both
    sides' text are read here; a read that fails is a refusal."""
    status, payload = _get(f"repos/{owner}/{name}/commits/{sha}")
    detail = json_object(payload)
    listing = detail.get("files")
    parents = json_array(detail.get("parents"))
    if (
        status != 200
        or not is_json_array(listing)
        or not listing
        or len(listing) >= COMMIT_FILES_LIMIT
    ):
        return f"commit-files-unreadable:{sha[:12]}"
    parent = str(json_object(parents[0]).get("sha") or "") if parents else ""
    if len(parents) != 1 or not SHA_RE.fullmatch(parent):
        return f"commit-parents:{sha[:12]}"
    trees: dict[tuple[str, str], list[Any]] = {}

    def entry_at(ref: str, path: str) -> Any:
        folder = posixpath.dirname(path)
        if (ref, folder) not in trees:
            data = _graphql(
                FIX_TREE, f"{ref[:12]} tree", o=owner, r=name, e=f"{ref}:{folder}"
            )
            tree = json_object(json_object(data.get("repository")).get("object"))
            trees[ref, folder] = json_array(tree.get("entries"))
        base = posixpath.basename(path)
        return next(
            (e for e in trees[ref, folder] if json_object(e).get("name") == base),
            None,
        )

    def text(side: str, path: str) -> str | None:
        return _raw_at(owner, name, path, parent if side == "before" else sha)

    try:
        fix = dependabot.fix_refusal(
            listing, config, lambda path: entry_at(sha, path), text
        )
    except PolicyReadError as exc:
        fix = f"fix-unreadable:{str(exc)[:120]}"
    if fix is None or cdn is None:
        return fix
    try:
        sync = dependabot.cdn_sync_refusal(
            detail,
            lane_identity,
            cdn,
            lambda side, path: entry_at(parent if side == "before" else sha, path),
            head_ref,
        )
    except PolicyReadError as exc:
        sync = f"cdn-sync-unreadable:{str(exc)[:120]}"
    return f"{fix};{sync}" if sync else None


def _cdn_paths(owner: str, name: str, base_sha: str) -> frozenset[str] | None:
    """The base pins.json's paths (`babysit_dependabot.cdn_sync_paths`), or
    None when it is absent, invalid or does not read."""
    try:
        text = _file_at(owner, name, dependabot.CDN_RECORD, base_sha)
    except PolicyReadError:
        return None
    return dependabot.cdn_sync_paths(text)


def _dependabot_policy(owner: str, name: str, sha: str) -> Any:
    """The Dependabot policy in the standards repository the team YAML at
    `sha` names (`names_standards`), as parsed JSON, or None when the YAML
    names none, or the policy is absent or not JSON (`review_only` then
    reports it unreadable); the repository's own copy is never read. Raises
    `PolicyReadError` on a read failure."""
    standards = reads_standards(owner, name, sha, names_standards)
    text = standards_file(standards, dependabot.STANDARDS_POLICY) if standards else None
    try:
        return json.loads(text) if text is not None else None
    except ValueError:
        return None


def _dependabot_policies(
    owner: str, name: str, pr: Mapping[str, Any], main_sha: str
) -> tuple[Any, ...]:
    """The policy at the base and the one at the default branch head
    (`main_sha`), base first, each commit read once. Raises
    `PolicyReadError` on a read failure."""
    base_sha = str(json_object(pr.get("base")).get("sha") or "")
    return tuple(
        _dependabot_policy(owner, name, sha)
        for sha in dict.fromkeys((base_sha, main_sha))
    )


def _review_only(
    repo: str,
    pr: Mapping[str, Any],
    updates: Sequence[dependabot.Update],
    paths: list[str] | None,
    policies: Sequence[Any],
) -> tuple[str, ...]:
    """`review_only`'s reasons under each of `policies`
    (`_dependabot_policies`), in order, each once: an entry either side lists
    sends the pull request to review, and either side unreadable reports
    it."""
    head_ref = str(json_object(pr.get("head")).get("ref") or "")
    return tuple(
        dict.fromkeys(
            reason
            for policy in policies
            for reason in dependabot.review_only(policy, repo, head_ref, updates, paths)
        )
    )


def _dependabot_main_sha(repo: str, branch: str | None) -> str:
    """The default branch head whose Dependabot inputs bind beside the base's:
    the one `_default_branch_config` reads, saved once per cache window and
    never a failed read. Raises `PolicyReadError` when it cannot be read."""
    return _default_branch_config(repo, branch).base_sha


def _registry_json(url: str, accept: str) -> Any:
    """A package registry's JSON at `url` for the provenance gate; raises on
    any HTTP failure, a timeout or a body that is not JSON."""
    request = urllib.request.Request(
        url, headers={"Accept": accept, "User-Agent": "babysit-prs"}
    )
    with urllib.request.urlopen(  # noqa: S310 - fixed https registry URLs
        request, timeout=dependabot.PROVENANCE_TIMEOUT
    ) as response:
        return json.loads(response.read())


def _commit_files(owner: str, name: str) -> Callable[[str], list[str] | None]:
    cache: dict[str, list[str] | None] = {}

    def files(sha: str) -> list[str] | None:
        if sha not in cache:
            cache[sha] = read(sha)
        return cache[sha]

    def read(sha: str) -> list[str] | None:
        if not SHA_RE.fullmatch(sha):
            return None
        status, payload = _get(f"repos/{owner}/{name}/commits/{sha}")
        listing = json_object(payload).get("files")
        if (
            status != 200
            or not is_json_array(listing)
            or len(listing) >= COMMIT_FILES_LIMIT
        ):
            return None
        return [str(json_object(f).get("filename") or "") for f in listing]

    return files


def _ci_status(owner: str, name: str, head: str) -> str:
    """`success`, `pending`, or the conclusion of a finished gate run on
    `head` that did not succeed; `unreadable` when the runs cannot be read.
    The gate's runs are CI Status's, else `ci-status`'s on a head tested
    before the rename.
    `filter=latest` keeps the latest run of each check suite, so a re-triggered
    workflow leaves an older run beside a newer one: the runs that started last
    decide, and any failure among them decides, as it does among all runs when
    one has no readable start time. Only GitHub Actions' runs are read."""

    def read(check: str) -> tuple[int, list[dict[str, Any]]]:
        status, payload = _get(
            f"repos/{owner}/{name}/commits/{head}/check-runs"
            f"?check_name={quote(check)}&app_id={ACTIONS_APP_ID}&filter=latest&per_page=100"
        )
        return status, [
            json_object(r) for r in json_array(json_object(payload).get("check_runs"))
        ]

    status, runs = read(GATE_CHECK)
    if status == 200 and not runs:
        status, runs = read(GATE_ALIAS)
    if status != 200 or not SHA_RE.fullmatch(head):
        return "unreadable"
    try:
        started = [_time(r.get("started_at")) for r in runs]
    except PolicyReadError:
        started = []
    if started:
        runs = [r for r, s in zip(runs, started, strict=True) if s == max(started)]
    if not runs or any(r.get("status") != "completed" for r in runs):
        return "pending"
    failed = [
        str(r.get("conclusion")) for r in runs if r.get("conclusion") != "success"
    ]
    return failed[0] if failed else "success"


def dependabot_eligibility(
    repo: str,
    number: int,
    *,
    pr: Mapping[str, Any],
    agent_identity: str | None,
    hold_majors: bool = True,
    main_sha: str | None = None,
    branch: str | None = None,
) -> Eligibility:
    """Whether the pr-merge lane may merge a Dependabot pull request: not a
    fork, opened by Dependabot's App; tier `auto` (`babysit_dependabot.classify`),
    or tier `review` with the lanes App's `verdict=merge` round marker at the
    current head (`merge_verdict`) and, under `hold_majors`
    (`merge.dependabot.majors: hold`), no major or unreadable update, where a diff beyond the manifests, lock
    files and `uses:` repins Dependabot manages, or a lanes App commit, also
    makes the tier `review`;
    every commit Dependabot's (plus, after a review, the lanes App's
    `[dependabot skip]` fixes) and every push Dependabot's (or that commit's
    pusher's), never demoted, always refused; a green `ci-status` on
    the head; and no human blocking comment. A running `ci-status` waits. The
    rung and its cap still bind it. No closing issue and no denied-path rule: `ci-status` is the gate. The
    hold labels are the gate's, as for every pull
    request. `.github/dependabot.yml` and the Dependabot policy bind at the
    base and at the default branch head `main_sha` (`_dependabot_main_sha`
    of `branch` when None), each by the rule that only tightens."""
    owner, name = _split_repo(repo)
    head = str(json_object(pr.get("head")).get("sha") or "")
    try:
        main_sha = main_sha or _dependabot_main_sha(repo, branch)
        data = _graphql(ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
        node = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not node:
            return Eligibility(False, "pull-request-unreadable")
        if _is_fork(node, owner):
            return Eligibility(False, "fork")
        author = json_object(node.get("author"))
        if author.get("__typename") != "Bot" or not dependabot.is_dependabot(
            author.get("login")
        ):
            return Eligibility(False, "not-dependabot-authored")
        commits = pull_request_commits_once(
            f"{owner}/{name}",
            number,
            json_object(pr.get("head")).get("sha"),
            lambda: _paginated(
                f"repos/{owner}/{name}/pulls/{number}/commits?per_page=100",
                f"#{number} commits",
            ),
        )
        total = pr.get("commits")
        if (
            not isinstance(total, int)
            or isinstance(total, bool)
            or total != len(commits)
        ):
            return Eligibility(False, f"commits-listed:{len(commits)}-of:{total}")
        ci = _ci_status(owner, name, head)
        if ci == "unreadable":
            return Eligibility(False, "ci-status:unreadable")
        tier = dependabot.classify(
            str(pr.get("title") or ""),
            str(pr.get("body") or ""),
            str(json_object(pr.get("head")).get("ref") or ""),
            ci,
            commits,
        )
        files = _commit_files(owner, name)
        refusal = dependabot.commits_refusal(commits, agent_identity)
        if refusal:
            return Eligibility(False, refusal, "C2", dependabot=tier)
        content, refusal, paths = _dependabot_content(
            owner, name, number, pr, commits, files, main_sha, agent_identity
        )
        if refusal:
            return Eligibility(False, refusal, "C2", dependabot=tier)
        policies = _dependabot_policies(owner, name, pr, main_sha)
        tier = dependabot.classify(
            str(pr.get("title") or ""),
            str(pr.get("body") or ""),
            str(json_object(pr.get("head")).get("ref") or ""),
            ci,
            commits,
            own=tuple(dependabot.own_globs(p) for p in policies),
        )
        listed = _review_only(repo, pr, tier.updates, paths, policies)
        lane_fix = dependabot.commits_refusal(commits)
        added = tuple(r for r in (lane_fix, content, *listed) if r)
        if not added and tier.tier == dependabot.AUTO:
            added = dependabot.provenance_reasons(
                tier.updates, tier.ecosystem, _registry_json
            )
        if added:
            tier = replace(
                tier, tier=dependabot.REVIEW, reasons=(*tier.reasons, *added)
            )
        lane_commits = None
        disagree = "sources-disagree" in tier.reasons
        majors = [
            u.name
            if u.major
            else f"{u.name}(unreadable)"
            if u.major is None
            else f"{u.name}(disagree)"
            for u in tier.updates
            if u.major is not False or disagree
        ] or ([] if tier.updates else ["updates(unreadable)"])
        if hold_majors and majors:
            return Eligibility(
                False,
                f"{MAJOR_HELD}:{','.join(majors)}",
                "C2",
                dependabot=tier,
            )
        if tier.tier != dependabot.AUTO:
            comments = _paginated(
                f"repos/{owner}/{name}/issues/{number}/comments?per_page=100",
                f"#{number} comments",
            )
            run, why = dependabot.merge_verdict(comments, str(agent_identity), head)
            if run is None:
                return Eligibility(
                    False, f"dependabot-review:{tier.reason};{why}", dependabot=tier
                )
            tier = replace(tier, approved=run)
            lane_commits = agent_identity
        refusal = dependabot.commits_refusal(
            commits, lane_commits
        ) or _dependabot_pushes(owner, name, number, pr, commits, lane_commits)
        if refusal:
            return Eligibility(False, refusal, "C2", dependabot=tier)
        if ci != "success":
            return Eligibility(False, f"ci-status:{ci}", "C2", dependabot=tier)
        blockers = _human_blockers(owner, name, number, str(agent_identity or ""))
        if blockers:
            return Eligibility(
                False,
                f"human-blocking-comment:{','.join(blockers)}",
                "C2",
                dependabot=tier,
            )
    except PolicyReadError as exc:
        return Eligibility(False, f"unreadable: {exc}")
    return Eligibility(True, None, "C2", dependabot=tier)


def recheck_lane_issue(
    repo: str,
    number: int,
    *,
    issue: int | None,
    holds: Collection[str] = (),
    status: Callable[[int], str | None] | None = None,
) -> str | None:
    """The linked issue read again right before the enqueue: it must still
    be the one, in this repository, that the eligibility read found (`issue`),
    since the verifier verdict binds to it, still carry none of `holds` nor a
    held `status` (`issue_hold_refusal`; empty `holds` refuses), and the base
    must still be the default branch (`_base_refusal`, read fresh)."""
    owner, name = _split_repo(repo)
    try:
        data = _graphql(ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
        node = json_object(json_object(data.get("repository")).get("pullRequest"))
        if not node:
            return "pull-request-unreadable"
        found, refusal = _linked_issue(node, repo)
        if issue is None and no_issue_here(refusal):
            return _base_refusal(owner, name, node)
        if refusal:
            return refusal
        if found["number"] != issue:
            return f"closing-issue-changed:{issue}>{found['number']}"
        return issue_hold_refusal(found, holds, status) or _base_refusal(
            owner, name, node
        )
    except PolicyReadError as exc:
        return f"unreadable: {exc}"


MERGE_QUEUE = (
    "query PolicyMergeQueue($o:String!,$r:String!,$b:String!){repository(owner:$o,name:$r){"
    "mergeQueue(branch:$b){entries(first:100){totalCount nodes{"
    "enqueuer{__typename login} pullRequest{number}}}}}}"
)
RECENT_MERGES_QUERY = (
    "query PolicyRecentMerges($o:String!,$r:String!,$b:String!,$c:String){"
    "repository(owner:$o,name:$r){pullRequests(baseRefName:$b,states:MERGED,"
    f"first:{MERGED_PAGE_SIZE},after:$c,orderBy:{{field:UPDATED_AT,direction:DESC}}){{"
    "pageInfo{hasNextPage endCursor} nodes{number url mergedAt updatedAt headRefOid "
    "mergedBy{__typename login} mergeCommit{oid} "
    "timelineItems(itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT],last:1){nodes{"
    "... on AddedToMergeQueueEvent{actor{__typename login} enqueuer{__typename login}}}}}}}}"
)


def _merged_since(
    owner: str, name: str, branch: str, since: datetime
) -> list[dict[str, Any]] | None:
    """Pull requests merged into `branch` at or after `since`, as the post-merge
    check counts them. Read newest update first until one was last updated
    before `since` (a merge updates the PR, so every PR merged since then comes
    first) or the history ends; a PR merged earlier and updated since is
    skipped. A PR updated mid-read jumps to page 1 and can slip past a walk of
    more than one page, so page 1 is then read again and a merge there the
    walk missed is added: pages follow the update time, so a PR the walk
    skipped can only have moved to the front. None when the page limit is
    reached first."""
    found: list[dict[str, Any]] = []
    cursor: str | None = None
    for pages in range(1, MERGED_PAGE_LIMIT + 1):
        nodes, info = _merged_page(owner, name, branch, cursor)
        done = False
        for pr in nodes:
            if _time(pr.get("updatedAt")) < since:
                done = True
                break
            if _time(pr.get("mergedAt")) >= since:
                found.append(pr)
        if done or not _has_next_page(info, "merged pull requests"):
            break
        cursor = info.get("endCursor")
        if not isinstance(cursor, str) or not cursor:
            raise PolicyReadError("merged pull requests: a next page with no cursor")
    else:
        return None
    if pages > 1:
        numbers = {pr.get("number") for pr in found}
        for pr in _merged_page(owner, name, branch, None)[0]:
            if _time(pr.get("updatedAt")) < since:
                break
            if _time(pr.get("mergedAt")) >= since and pr.get("number") not in numbers:
                found.append(pr)
    return found


def _merged_page(
    owner: str, name: str, branch: str, cursor: str | None
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    data = _graphql(
        RECENT_MERGES_QUERY, "merged pull requests", o=owner, r=name, b=branch, c=cursor
    )
    page = json_object(json_object(data.get("repository")).get("pullRequests"))
    info = page.get("pageInfo")
    if not is_json_array(page.get("nodes")) or not is_json_object(info):
        raise PolicyReadError("merged pull requests: no page")
    return [json_object(pr) for pr in page["nodes"]], info


@dataclass(frozen=True)
class AutoMerge:
    """A merged pull request a human did not land: its merge-queue enqueue was
    not a human's, or it bypassed the queue and its `mergedBy` is not human."""

    number: int
    merge_commit: str | None
    head_ref_oid: str | None
    merged_at: str | None
    url: str | None = None
    by_identity: bool = False
    queued: bool = True


def actor_key(actor: Any) -> str:
    """A GraphQL actor in REST spelling, compared exactly: a `Bot` login gains
    the `[bot]` suffix GraphQL omits, and any other type keeps its login, so a
    User who owns the bare slug `app` is never the App `app[bot]`."""
    item = json_object(actor)
    login = str(item.get("login") or "").strip().casefold()
    if login and item.get("__typename") == "Bot" and not login.endswith("[bot]"):
        login += "[bot]"
    return login


def derive_auto_merge(
    pr: Mapping[str, Any],
    human: Callable[[Any], bool],
    identity: str,
    *,
    lane_merges_only: bool = False,
) -> AutoMerge | str | None:
    """The one derivation `in_flight` and the post-merge check share.

    A merge whose latest `AddedToMergeQueueEvent` has a null or non-human
    `actor` or `enqueuer` is an AutoMerge. A merge with no queue event bypassed
    the queue: it is the warning `unqueued-merge:#N` when its `mergedBy` is
    human, and an AutoMerge (`queued` False) when that is null or non-human.
    A human enqueue is None. With `lane_merges_only` (the pr-merge lane), an
    AutoMerge the identity did not land is None too: another App's own
    enqueue, such as a release PR, is not the lane's to judge."""
    number = pr.get("number")
    events = json_array(json_object(pr.get("timelineItems")).get("nodes"))
    if events:
        event = json_object(events[-1])
        actors = (event.get("actor"), event.get("enqueuer"))
        if all(human(a) for a in actors):
            return None
    else:
        actors = (pr.get("mergedBy"),)
        if human(actors[0]):
            return f"unqueued-merge:#{number}"
    if not isinstance(number, int) or isinstance(number, bool):
        raise PolicyReadError(f"merged pull request: no number {number!r}")
    by_identity = identity.strip().casefold() in {actor_key(a) for a in actors}
    if lane_merges_only and not by_identity:
        return None
    return AutoMerge(
        number=number,
        merge_commit=json_object(pr.get("mergeCommit")).get("oid"),
        head_ref_oid=pr.get("headRefOid"),
        merged_at=pr.get("mergedAt"),
        url=pr.get("url"),
        by_identity=by_identity,
        queued=bool(events),
    )


@dataclass(frozen=True)
class InFlight:
    """`queued` holds every merge-queue entry's pull request number, or None
    when the queue was not read whole; `unverified` counts the unverified
    auto-merges read, all of them when clear; `count` the merges in flight
    when clear (`max_in_flight` or more when not)."""

    clear: bool
    reason: str | None
    queued: frozenset[int] | None = field(default=None, compare=False)
    unverified: int = field(default=0, compare=False)
    count: int = field(default=0, compare=False)


def in_flight(
    repo: str,
    *,
    agent_identity: str | None,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
    verified: Callable[[AutoMerge], bool] | None = None,
    branch: str = "main",
    merged_since: datetime | None = None,
    lane_merges_only: bool = False,
    max_in_flight: int = 1,
) -> InFlight:
    """Clear only while the merges in flight number fewer than
    `max_in_flight`: the agent identity's merge-queue entries plus every
    auto-merge (`derive_auto_merge`: a non-human enqueue, or a queue-bypassing
    merge by a non-human; with `lane_merges_only`, only the identity's)
    merged into `branch` since `merged_since` and not verified. The reason
    names the entry or merge that reached the count. Any queue entry with an
    unknown enqueuer is not clear. With no floor it is not clear and reads
    nothing; a history the read cannot reach the floor or end of is not
    clear. `verified` judges one auto-merge; without it none is."""
    owner, name = _split_repo(repo)
    if not agent_identity:
        return InFlight(False, "agent-identity-unconfigured")
    if merged_since is None:
        return InFlight(False, "merged-since-unset")
    if merged_since.utcoffset() is None:
        return InFlight(False, "merged-since-not-timezone-aware")
    human = partial(
        is_human,
        repo=repo,
        agent_identity=agent_identity,
        self_logins=self_logins,
        permission=permission or permission_reader(repo),
    )
    queued: frozenset[int] | None = None
    count = unverified = 0
    try:
        data = _graphql(MERGE_QUEUE, "merge queue", o=owner, r=name, b=branch)
        queue = json_object(json_object(data.get("repository")).get("mergeQueue"))
        entries = json_object(queue.get("entries"))
        nodes = [json_object(n) for n in json_array(entries.get("nodes"))]
        if not queue or entries.get("totalCount") != len(nodes):
            return InFlight(False, "merge-queue-unreadable")
        numbers = [json_object(n.get("pullRequest")).get("number") for n in nodes]
        if all(type(n) is int for n in numbers):
            queued = frozenset(numbers)
        for entry, number in zip(nodes, numbers, strict=True):
            enqueuer = json_object(entry.get("enqueuer"))
            if not enqueuer:
                return InFlight(False, f"entry-enqueuer-unknown:#{number}", queued)
            if _login_key(enqueuer.get("login")) == _login_key(agent_identity):
                count += 1
                if count >= max_in_flight:
                    reason = f"identity-entry-queued:#{number}"
                    return InFlight(False, reason, queued)
        merges = _merged_since(owner, name, branch, merged_since)
        if merges is None:
            return InFlight(False, "merged-history-truncated", queued)
        for pr in merges:
            merge = derive_auto_merge(
                pr, human, agent_identity, lane_merges_only=lane_merges_only
            )
            if not isinstance(merge, AutoMerge):
                continue
            if verified is None or not verified(merge):
                count += 1
                unverified += 1
                if count >= max_in_flight:
                    reason = f"unverified-auto-merge:#{merge.number}"
                    return InFlight(False, reason, queued, unverified)
    except PolicyReadError as exc:
        return InFlight(False, f"unreadable: {exc}", queued, unverified)
    return InFlight(True, None, queued, unverified, count)


ENTRY_HOLD_QUERY = (
    "query PolicyEntryHold($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){"
    "pullRequest(number:$n){number labels(first:100){totalCount nodes{name}} "
    "timelineItems(itemTypes:[ADDED_TO_MERGE_QUEUE_EVENT],last:1){nodes{"
    "... on AddedToMergeQueueEvent{createdAt}}}}}}"
)


def _member_discussion(
    owner: str, name: str, number: int, identity: str
) -> Iterator[dict[str, Any]]:
    """Each human's comment, review or inline comment on the pull request. Only
    an owner, member or collaborator counts: on a public repository anyone can
    comment, and a stranger's text must not dequeue the identity's entry."""
    for item in _people_discussion(owner, name, number, identity):
        if str(item.get("author_association") or "").upper() in BLOCKER_ASSOCIATIONS:
            yield item


def _discussion_login(item: dict[str, Any]) -> str:
    return str((_rest_actor(item.get("user")) or {}).get("login") or "unknown")


def _human_blockers(owner: str, name: str, number: int, identity: str) -> list[str]:
    """Logins of members whose item on the pull request reads as blocking, by
    the autopilot tier's predicates."""
    return sorted(
        {
            _discussion_login(item)
            for item in _member_discussion(owner, name, number, identity)
            if has_blocking_text(body := str(item.get("body") or ""))
            or has_blocking_severity(body)
        }
    )


def _opt_in_hold(
    owner: str,
    name: str,
    pr: dict[str, Any],
    enqueued_at: Any,
    human: Callable[[Any], bool],
) -> str | None:
    """Why the opt-in label no longer stands as it did at enqueue: it was on
    the pull request then and is gone now, or it changed since and its latest
    application is not a human's in person (`_label_provenance`, with
    `merge.vouch-provenance-hold` on), so a non-human cannot restore an
    opt-in a human revoked."""
    labels = _label_names(pr)
    if labels is None:
        raise PolicyReadError(f"#{pr.get('number')}: labels unreadable")
    number = int(pr.get("number") or 0)
    at = _time(enqueued_at)
    timelines: dict[int, list[dict[str, Any]]] = {}
    events = sorted(
        (
            e
            for e in _timeline(owner, name, number, timelines)
            if e.get("event") in ("labeled", "unlabeled")
            and json_object(e.get("label")).get("name") == OPT_IN_LABEL
        ),
        key=lambda e: _time(e.get("created_at")),
    )
    present = False
    for event in events:
        if _time(event.get("created_at")) > at:
            break
        present = event.get("event") == "labeled"
    if OPT_IN_LABEL not in labels:
        return "opt-in-label-removed" if present else None
    if events and events[-1].get("event") == "unlabeled":
        return "opt-in-label-removed"
    if not any(_time(e.get("created_at")) > at for e in events):
        return None
    untrusted = _label_provenance(
        owner, name, number, OPT_IN_LABEL, None, human, timelines
    )
    return f"opt-in-label:{untrusted}" if untrusted else None


def entry_hold(
    repo: str,
    number: int,
    identity: str,
    *,
    self_logins: Collection[str] = frozenset(),
    permission: Permission | None = None,
    queued: bool = True,
    authority: str | None = None,
) -> str | None:
    """Why a queued entry of the agent identity must leave the queue (D3): a
    merge-hold label (`hold_labels`) or the human-gated label, a human
    blocking comment, or the opt-in
    label removed since the enqueue or put back by a non-human. An unreadable
    entry is a hold. Not `queued` (a pull request never enqueued, as the
    gate's capped close reads it), no queue event is needed and the opt-in
    label is not compared; a failed read still holds. The pr-merge lane's
    `authority` reads no comment: its arm path holds on labels alone, and a
    wider read would dequeue what the next run arms again."""
    from babysit_merge import (  # noqa: PLC0415
        hold_labels,
        human_gated_label,
        merge_hold_label,
    )
    from babysit_postmerge import PostMergeReadError  # noqa: PLC0415

    owner, name = _split_repo(repo)
    human = partial(
        is_human,
        repo=repo,
        agent_identity=identity,
        self_logins=self_logins,
        permission=permission or permission_reader(repo),
    )
    try:
        data = _graphql(ENTRY_HOLD_QUERY, f"#{number}", o=owner, r=name, n=number)
        pr = json_object(json_object(data.get("repository")).get("pullRequest"))
        labels = _label_names(pr)
        events = json_array(json_object(pr.get("timelineItems")).get("nodes"))
        if labels is None or (queued and not events):
            return "unreadable"
        if held_by := merge_hold_label(
            labels, human_gated=human_gated_label(repo), holds=hold_labels(repo)
        ):
            return held_by
        if authority != PR_MERGE and (
            blockers := _human_blockers(owner, name, number, identity)
        ):
            return f"human-blocking-comment:{','.join(blockers)}"
        if not queued:
            return None
        return _opt_in_hold(
            owner, name, pr, json_object(events[-1]).get("createdAt"), human
        )
    except (PolicyReadError, PostMergeReadError) as exc:
        return f"unreadable: {exc}"


DEFAULT_BRANCH_SECTION = "default-branch"
SHARED_DEFAULT_BRANCHES: set[str] = set()


DEFAULT_BRANCH_ENV = "BABYSIT_DEFAULT_BRANCH"


def _default_branch(repo: str, *, shared: bool = False) -> str:
    """The default branch's name. `shared` takes one another gate process of
    the run read within `run_cache.MAX_AGE`; every read is saved for them, a
    failed one never. `DEFAULT_BRANCH_ENV` answers for the run's own
    repository without a read and is not saved."""
    cached = (
        run_cache.get(DEFAULT_BRANCH_SECTION, repo, run_cache.MAX_AGE)
        if shared
        else None
    )
    if isinstance(cached, str) and cached:
        SHARED_DEFAULT_BRANCHES.add(repo)
        return cached
    event = os.environ.get(DEFAULT_BRANCH_ENV, "")
    if (
        os.environ.get("GITHUB_REPOSITORY", "").casefold() == repo.casefold()
        and re.fullmatch(r"[A-Za-z0-9._/-]+", event)
        and not event.startswith("-")
        and ".." not in event
    ):
        return event
    owner, name = _split_repo(repo)
    status, payload = _get(f"repos/{owner}/{name}")
    branch = (
        payload.get("default_branch")
        if status == 200 and is_json_object(payload)
        else None
    )
    if not isinstance(branch, str) or not branch:
        raise PolicyReadError(f"{repo}: the default branch could not be read")
    run_cache.put(DEFAULT_BRANCH_SECTION, repo, branch)
    return branch


def _default_branch_head(repo: str, branch: str | None = None) -> tuple[str, str]:
    """The default branch's name (`branch` when already read) and its head
    SHA, read by its full ref (`base_tip`)."""
    owner, name = _split_repo(repo)
    branch = branch or _default_branch(repo)
    try:
        return branch, base_tip(owner, name, branch)
    except PolicyReadError:
        raise PolicyReadError(
            f"{repo}: the head of {branch} could not be read"
        ) from None


MAX_IN_FLIGHT_SECTION = "max-in-flight"


def _run_max_in_flight(
    repo: str,
    branch: str,
    head: str | None,
    base: PipelineConfig,
    *,
    shared: bool = True,
) -> tuple[int, str]:
    """`merge.max-in-flight` and where it was read. It caps the one merge
    queue, so every candidate reads it at the head of `branch` (the default
    branch; `head` when already read), not at its own base. `shared` reads
    and saves it once per cache window (`run_cache.MAX_AGE`) for the run's
    gate processes, never saving a failed read; a failed read falls back to
    `base`'s value."""
    cached = (
        run_cache.get(MAX_IN_FLIGHT_SECTION, repo, run_cache.MAX_AGE)
        if shared
        else None
    )
    if type(cached) is int and cached >= 1:
        return cached, "default-branch"
    owner, name = _split_repo(repo)
    try:
        if head is None:
            head = base_tip(owner, name, branch)
        config = (
            base
            if head == base.base_sha
            else read_config_at(
                repo,
                head,
                lambda path, sha: (
                    _file_at(owner, name, path, sha) if path == CONFIG_PATH else None
                ),
            )
        )
    except PolicyReadError:
        return base.max_in_flight, "base"
    if config.error:
        return base.max_in_flight, "base"
    if shared:
        run_cache.put(MAX_IN_FLIGHT_SECTION, repo, config.max_in_flight)
    return config.max_in_flight, "default-branch"


def pull_request(repo: str, number: int) -> dict[str, Any]:
    """The pull request's REST record, with a base and head SHA that are full
    commit ids."""
    owner, name = _split_repo(repo)
    status, payload = _get(f"repos/{owner}/{name}/pulls/{number}")
    pr = json_object(payload) if status == 200 else {}
    if not _pull_request_shaped(pr):
        raise PolicyReadError(f"#{number} could not be read (status {status})")
    record_pull_request_total(repo, number, pr["head"]["sha"], pr.get("commits"))
    return pr


def _pull_request_shaped(pr: dict[str, Any]) -> bool:
    """Whether `pr` has a base and head SHA that are full commit ids and refs."""
    base, head = json_object(pr.get("base")), json_object(pr.get("head"))
    return bool(
        SHA_RE.fullmatch(str(base.get("sha")))
        and SHA_RE.fullmatch(str(head.get("sha")))
        and isinstance(base.get("ref"), str)
        and isinstance(head.get("ref"), str)
    )


def cached_pull_request(
    path: str | None, repo: str, number: int, head: str
) -> dict[str, Any] | None:
    """`pull_request`'s record from the file at `path`, which the caller read
    in this run, when it is `repo`'s #`number` at `head`; None for anything
    else (no path, an unreadable or other record), so the caller reads live."""
    if not path:
        return None
    try:
        pr = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not is_json_object(pr) or not _pull_request_shaped(pr):
        return None
    full = json_object(json_object(pr["base"]).get("repo")).get("full_name")
    if (
        type(pr.get("number")) is not int
        or pr["number"] != number
        or pr["head"]["sha"] != head
        or not isinstance(full, str)
        or full.casefold() != repo.casefold()
    ):
        return None
    record_pull_request_total(repo, number, head, pr.get("commits"))
    return pr


CONFIG_HISTORY_LIMIT = 100
CONFIG_HISTORY_PAGES = 50


def _history_checkouts() -> list[Path]:
    """Where a local clone may hold the pipeline file's history: this
    script's own checkout (the pr-merge lane runs it from a checkout of main)
    and the working directory's (a local babysit run from a clone)."""
    return [Path(__file__).resolve().parent, Path.cwd()]


HISTORY_GIT_ENV = {"GIT_GRAFT_FILE": os.devnull, "GIT_NO_LAZY_FETCH": "1"}


def _git(root: Path, *args: str) -> str | None:
    """The stdout of `git` run in `root`, or None when it fails."""
    try:
        proc = run_command(
            ["git", "--no-replace-objects", "-C", str(root), *args],
            allowed_executables=("git",),
            check=False,
            env_overrides=HISTORY_GIT_ENV,
        )
    except (RuntimeError, ValueError, OSError):
        return None
    return proc.stdout if proc.returncode == 0 else None


def _git_file_at(root: Path, path: str, sha: str) -> str | None:
    """The file's text at `sha` in the clone at `root`, its bytes decoded as
    `_file_at` decodes them with no newline translation, or None when absent
    from a readable tree."""
    entry = _git(root, "ls-tree", "-z", sha, "--", path)
    if entry is None:
        raise PolicyReadError(f"the tree at {sha} could not be read")
    if not entry:
        return None
    mode, kind = entry.split(" ", 2)[:2]
    if mode == "120000":
        raise _SymlinkAt(f"{path} at {sha} is a symlink")
    if kind != "blob":
        raise PolicyReadError(f"{path} at {sha} is not a file")
    try:
        proc = run_command(
            ["git", "--no-replace-objects", "-C", str(root)]
            + ["cat-file", "blob", f"{sha}:{path}"],
            allowed_executables=("git",),
            check=False,
            env_overrides=HISTORY_GIT_ENV,
            binary=True,
        )
        if proc.returncode != 0:
            raise ValueError(f"git cat-file exited {proc.returncode}")
        return proc.stdout.decode("utf-8")
    except (RuntimeError, ValueError, OSError) as exc:
        raise PolicyReadError(f"{path} at {sha} is unreadable") from exc


def _full_history_root(checkout: Path) -> Path | None:
    """The top of the clone holding `checkout` when it has its whole history
    (not shallow or partial), else None."""
    top = _git(checkout, "rev-parse", "--show-toplevel")
    if not top or not top.strip():
        return None
    root = Path(top.strip())
    if _git(root, "rev-parse", "--is-shallow-repository") != "false\n":
        return None
    promisor = r"^(extensions\.partialclone|remote\..*\.promisor)$"
    if _git(root, "config", "--get-regexp", promisor) is not None:
        return None
    return root


CONFIG_CHECKOUT_ENV = "BABYSIT_CONFIG_CHECKOUT"
STANDARDS_CHECKOUT_ENV = "STANDARDS_DIR"


def _config_checkout(sha: str, env: str = CONFIG_CHECKOUT_ENV) -> Path | None:
    """The top of the first `CONFIG_CHECKOUT_ENV` checkout (`os.pathsep`-
    separated, shallow or sparse: ci-status's base-config and .base) whose
    HEAD is `sha`, else None. A file it cannot answer (a symlink, a blob a
    sparse partial checkout lacks, which is never fetched) is read through the
    API."""
    for raw in os.environ.get(env, "").split(os.pathsep):
        raw = raw.strip()
        if not raw or not Path(raw).is_dir():
            continue
        root = Path(raw).resolve()
        top = _git(root, "rev-parse", "--show-toplevel")
        head = _git(root, "rev-parse", "--verify", "HEAD^{commit}")
        if top and Path(top.strip()).resolve() == root and head and head.strip() == sha:
            return root
    return None


def checkout_file_at(path: str, sha: str, env: str = CONFIG_CHECKOUT_ENV) -> str | None:
    """The file's text at `sha` from an `env` checkout whose HEAD is `sha`
    (`_config_checkout`), or None when no checkout holds it, so the caller
    reads it through the API."""
    root = _config_checkout(sha, env) if SHA_RE.fullmatch(sha or "") else None
    if root is None:
        return None
    try:
        return _git_file_at(root, path, sha)
    except PolicyReadError:
        return None


def checkout_lacks(path: str, sha: str) -> bool:
    """Whether a `CONFIG_CHECKOUT_ENV` checkout whose HEAD is `sha` shows
    `path` absent from that commit's tree, which a shallow sparse partial
    clone still holds whole; False when no checkout can tell."""
    root = _config_checkout(sha) if SHA_RE.fullmatch(sha or "") else None
    return root is not None and _git(root, "ls-tree", "-z", sha, "--", path) == ""


def _clones_holding(sha: str) -> Iterator[Path]:
    """The top of each clone in `_history_checkouts` that holds `sha` with its
    whole history (`_full_history_root`). A commit id names its whole
    ancestry and tree, so any clone holding it answers for the repository."""
    for checkout in _history_checkouts():
        root = _full_history_root(checkout)
        if root is None or _git(root, "cat-file", "-e", f"{sha}^{{commit}}") is None:
            continue
        yield root


def _local_history(base_sha: str) -> tuple[Path, list[tuple[str, str]]] | None:
    """The pipeline file's commits from `base_sha`, newest first, as (SHA,
    committer date), from the first clone holding `base_sha`
    (`_clones_holding`); None when none does."""
    for root in _clones_holding(base_sha):
        log = _git(
            root,
            "-c",
            "log.follow=false",
            "log",
            "--no-show-signature",
            "--format=%H %cI",
            base_sha,
            "--",
            CONFIG_PATH,
        )
        if log is not None:
            pairs = [line.partition(" ") for line in log.splitlines()]
            return root, [(sha, date) for sha, _, date in pairs]
    return None


def _api_history(repo: str, base_sha: str) -> Iterator[tuple[str, str]]:
    """The pipeline file's commits from `base_sha`, newest first, as (SHA,
    committer date), from the commits API a page at a time, so a caller that
    stops early reads no further page. A short page ends the history. Raises
    `PolicyReadError` on a page that cannot be read, and on a full
    `CONFIG_HISTORY_PAGES`-th page, whose history goes on unread."""
    owner, name = _split_repo(repo)
    for page in range(1, CONFIG_HISTORY_PAGES + 1):
        status, payload = _get(
            f"repos/{owner}/{name}/commits?sha={base_sha}"
            f"&path={quote(CONFIG_PATH, safe='')}"
            f"&per_page={CONFIG_HISTORY_LIMIT}&page={page}"
        )
        if status != 200 or not is_json_array(payload):
            raise PolicyReadError(f"{CONFIG_PATH} history could not be read")
        for commit in map(json_object, payload):
            committer = json_object(json_object(commit.get("commit")).get("committer"))
            yield str(commit.get("sha")), str(committer.get("date"))
        if len(payload) < CONFIG_HISTORY_LIMIT:
            return
    raise PolicyReadError(
        f"more than {CONFIG_HISTORY_PAGES * CONFIG_HISTORY_LIMIT} enabled "
        f"{CONFIG_PATH} commits"
    )


def enabled_since(repo: str, base_sha: str, authority: str | None = None) -> datetime:
    """When the unattended path's current enabled run began: the committer
    date of the oldest commit in the unbroken run of pipeline-file commits,
    newest first from `base_sha`, whose config enables `authority`
    (`enabled_authority`; None means the one the config at `base_sha`
    enables). A later edit that keeps it enabled does not move the floor, so
    no merge since enabling escapes the check. Commits reach the default
    branch through the merge queue, whose squash commits GitHub dates.

    The history and each config come from a local clone holding `base_sha`
    (`_local_history`), else from the commits and contents APIs
    (`_api_history`). Raises `PolicyReadError` when no start can be read."""
    commits: Iterable[tuple[str, str]]
    local = _local_history(base_sha)
    if local is not None:
        root, commits = local

        def read(sha: str) -> PipelineConfig:
            return read_config_at(
                repo, sha, lambda path, ref: _git_file_at(root, path, ref)
            )

    else:
        commits = _api_history(repo, base_sha)

        def read(sha: str) -> PipelineConfig:
            return read_config_at(repo, sha)

    seen = False
    start: str | None = None
    for sha, date in commits:
        seen = True
        config = read(sha)
        enabled = None if config.error else enabled_authority(config)
        authority = authority or enabled
        if enabled is None or enabled != authority:
            break
        start = date
    if not seen:
        raise PolicyReadError(f"{CONFIG_PATH} history could not be read")
    if start is None:
        raise PolicyReadError(f"{CONFIG_PATH} at {base_sha} does not enable the path")
    return _time(start.replace("Z", "+00:00")).astimezone(UTC)


def merged_since_floor(
    repo: str, base_sha: str, demotion: Demotion, authority: str | None = None
) -> datetime:
    """The post-merge floor: the later of the enabling commit of `authority`
    (`enabled_since`) and the newest clear of a demotion record (a human
    close, or main's recovery from a red-main record; while a record holds,
    the newest before it), so a clear restarts the window, a new record does
    not reopen it, and a deleted or transferred record moves nothing. Raises
    `PolicyReadError` when the enabling commit cannot be read."""
    floor = enabled_since(repo, base_sha, authority)
    if demotion.cleared_at is not None:
        floor = max(floor, demotion.cleared_at)
    return floor


def pulumi_dirs_at(repo: str, pr: Mapping[str, Any]) -> tuple[str, ...] | None:
    """`diff_risk.RiskInput.pulumi_dirs`: each directory holding a
    Pulumi project file (`Pulumi.yaml`, `Pulumi.yml` or `Pulumi.json`) at
    the base ("" for the root); None when the base tree cannot be listed
    whole."""
    owner, name = _split_repo(repo)
    base = str(json_object(pr.get("base")).get("sha"))
    try:
        if not SHA_RE.fullmatch(base):
            raise PolicyReadError("the pull request record names no base SHA")
        modes = _tree_modes(owner, name, base)
    except (PolicyReadError, ValueError) as exc:
        print(
            f"Pulumi projects at the base: {type(exc).__name__}: {exc}", file=sys.stderr
        )
        return None
    if modes is None:
        return None
    return tuple(
        sorted(
            folder
            for folder, _, file in (path.rpartition("/") for path in modes)
            if file.casefold() in ("pulumi.yaml", "pulumi.yml", "pulumi.json")
        )
    )


def _tree_entries(
    owner: str, name: str, sha: str
) -> dict[str, tuple[str, str | None]] | None:
    """Each path's git mode and object id at `sha`, or None when the listing
    is truncated: from a local clone holding `sha` (`_clones_holding`), else
    the trees API."""
    for root in _clones_holding(sha):
        listing = _git(root, "ls-tree", "-r", "-t", "-z", "--full-tree", sha)
        if listing is not None:
            # Each entry is `<mode> <type> <id>\t<path>`: https://git-scm.com/docs/git-ls-tree#_output_format
            return {
                path: (meta.partition(" ")[0], meta.rpartition(" ")[2])
                for meta, _, path in (
                    entry.partition("\t") for entry in listing.split("\0") if entry
                )
            }
    status, payload = _get(f"repos/{owner}/{name}/git/trees/{sha}?recursive=1")
    if status != 200 or not is_json_object(payload):
        raise PolicyReadError(f"the tree at {sha} could not be read (status {status})")
    if payload.get("truncated") is not False:
        return None
    entries = {}
    for entry in map(json_object, json_array(payload.get("tree"))):
        blob = entry.get("sha")
        entries[str(entry.get("path"))] = (
            str(entry.get("mode")),
            blob if isinstance(blob, str) else None,
        )
    return entries


def _tree_modes(owner: str, name: str, sha: str) -> dict[str, str] | None:
    """Each path's git mode at `sha` (`_tree_entries`)."""
    entries = _tree_entries(owner, name, sha)
    return None if entries is None else {p: e[0] for p, e in entries.items()}


def _changed_files(
    owner: str, name: str, pr: dict[str, Any], base_sha: str
) -> tuple[tuple[ChangedFile, ...], bool]:
    """The pull request's files with git modes and blob ids from
    `_tree_entries` (the files API carries neither): the head side at its
    head, the previous side at `base_sha`. Complete only when every listing
    reads to its end."""
    number, head = pr.get("number"), pr.get("headRefOid")
    if not SHA_RE.fullmatch(str(head)):
        raise PolicyReadError(f"#{number}: no head commit")
    listing = _paginated(
        f"repos/{owner}/{name}/pulls/{number}/files?per_page=100", f"#{number} files"
    )
    head_tree = _tree_entries(owner, name, str(head))
    base_tree = _tree_entries(owner, name, base_sha)
    complete = (
        head_tree is not None
        and base_tree is not None
        and pr.get("changedFiles") == len(listing)
    )
    files = []
    for entry in listing:
        path, previous = entry.get("filename"), entry.get("previous_filename")
        status = entry.get("status")
        side = (base_tree if status == "removed" else head_tree) or {}
        mode, blob = side.get(path, (None, None))
        previous_mode, previous_blob = (
            (None, None)
            if status in ("added", "removed")
            else (base_tree or {}).get(previous or path, (None, None))
        )
        files.append(
            ChangedFile(
                path=path,
                previous_path=previous,
                status=status,
                additions=entry.get("additions"),
                deletions=entry.get("deletions"),
                has_patch="patch" in entry,
                patch=entry.get("patch"),
                mode=mode,
                previous_mode=previous_mode,
                blob=blob,
                previous_blob=previous_blob,
                diff_read="patch" not in entry
                and isinstance(path, str)
                and not path.casefold().endswith(MEDIA_SUFFIXES)
                and _diff_read(base_sha, str(head), path),
            )
        )
    return tuple(files), complete


EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"


def _diff_read(base_sha: str, head: str, path: str) -> bool:
    """Whether a local clone holding both commits counts `path`'s changed
    lines as text in `git diff <base_sha>...<head>`, the diff both review
    lanes read with `--text`, so a review read a change the files API sent
    no patch for. Git's binary call (`-` counts), no changed line, or a diff
    no clone can read is False, which holds the file for a person. The
    attributes come from the empty tree, not the checkout, and no user
    attributes file is read, so a checked-out `.gitattributes` cannot make a
    binary file count as text."""
    if not (SHA_RE.fullmatch(base_sha) and SHA_RE.fullmatch(head)):
        return False
    for root in _clones_holding(head):
        numstat = _git(
            root,
            f"--attr-source={EMPTY_TREE}",
            "-c",
            f"core.attributesFile={os.devnull}",
            "diff",
            "--numstat",
            "--no-renames",
            "--no-ext-diff",
            "--no-textconv",
            f"{base_sha}...{head}",
            "--",
            f":(literal){path}",
        )
        if numstat is None:
            continue
        rows = [line.split("\t", 2) for line in numstat.splitlines() if line]
        return bool(rows) and all(
            len(row) == 3
            and row[0].isdigit()
            and row[1].isdigit()
            and int(row[0]) + int(row[1]) > 0
            for row in rows
        )
    return False


# The most files GitHub's pull request files listing returns
# (https://docs.github.com/en/rest/pulls/pulls#list-pull-requests-files).
FILES_API_CAP = 3000


def files_capped(pr: Mapping[str, Any]) -> bool:
    """Whether the REST pull request record changes more files than the
    listing returns (`FILES_API_CAP`), so no read ever lists them all."""
    count = pr.get("changed_files")
    return (
        isinstance(count, int) and not isinstance(count, bool) and count > FILES_API_CAP
    )


def changed_files(
    repo: str, pr: Mapping[str, Any]
) -> tuple[tuple[ChangedFile, ...], bool]:
    """`_changed_files` for a REST pull request record, the previous side read
    at its base SHA."""
    owner, name = _split_repo(repo)
    shaped = {
        "number": pr.get("number"),
        "headRefOid": json_object(pr.get("head")).get("sha"),
        "changedFiles": pr.get("changed_files"),
    }
    return _changed_files(
        owner, name, shaped, str(json_object(pr.get("base")).get("sha"))
    )


WEB_FLOW_ID = 19864447


def _own_commit(commit: Mapping[str, Any], user: Mapping[str, Any]) -> bool:
    """Whether a pull request commit is its author's own: GitHub verified
    its signature, its author account is the pull request's author, and,
    for a person, so is its committer. The author account alone comes from
    the git author email, which anyone can set. An App commits through the
    API, which GitHub's web-flow (`WEB_FLOW_ID`) commits, so its committer
    may be web-flow or itself: the weaker case."""
    author = json_object(commit.get("author")).get("id")
    committer = json_object(commit.get("committer")).get("id")
    verified = json_object(
        json_object(json_object(commit.get("commit")).get("verification"))
    ).get("verified")
    allowed = (author, WEB_FLOW_ID) if user.get("type") == "Bot" else (author,)
    return verified is True and author == user.get("id") and committer in allowed


def foreign_paths(
    repo: str, pr: Mapping[str, Any], changed: Collection[str]
) -> frozenset[str] | None:
    """The `changed` paths (the pull request's, both sides of a rename) that
    a commit not its author's own (`_own_commit`) touched: what an adopted
    pull request's floor scores (owner decision 2026-10-22: a trusted
    author's own lines, a person's or an App's, need no person; a lane's fix
    still does, and the lanes App's own pull requests, never adopted, are
    scored whole). A merge commit counts too, intersected with `changed`, so
    main's incoming files outside the pull request's diff score nothing
    while a conflict resolved inside it scores. None, which scores every
    path, when a listing may be cut off or cannot be read."""
    owner, name = _split_repo(repo)
    user = json_object(pr.get("user"))
    try:
        commits = _paginated(
            f"repos/{owner}/{name}/pulls/{pr.get('number')}/commits?per_page=100",
            f"#{pr.get('number')} commits",
        )
        if type(user.get("id")) is not int or len(commits) >= 250:
            return None
        paths: set[str] = set()
        for commit in commits:
            if _own_commit(commit, user):
                continue
            status, payload = _get(f"repos/{owner}/{name}/commits/{commit.get('sha')}")
            files = json_array(json_object(payload).get("files"))
            if status != 200 or len(files) >= 300:
                return None
            for entry in map(json_object, files):
                paths.update(
                    p
                    for p in (entry.get("filename"), entry.get("previous_filename"))
                    if isinstance(p, str) and p
                )
    except PolicyReadError:
        return None
    return frozenset(paths.intersection(changed))


MODEL_APP_OWN = ("plugins/*/scripts/**",)


def own_paths(
    repo: str,
    pr: Mapping[str, Any],
    changed: Collection[str],
    only: tuple[str, ...] | None = None,
    *,
    floor: Floor,
) -> frozenset[str]:
    """The `changed` paths only the author's own commits touched
    (`foreign_paths`), less every `floor` path, a security-cleared one included,
    so an adopted pull request's own lines hold there too,
    and inside `only` when given: what the denied paths and manifest review leave out of an
    adopted pull request. Empty when the commits cannot be read."""
    others = foreign_paths(repo, pr, changed)
    if others is None:
        return frozenset()
    return frozenset(
        p
        for p in changed
        if p not in others
        and not any(glob_match(g, p) for g in floor.all)
        and (only is None or any(glob_match(g, p) for g in only))
    )


def author_reviewed_paths(
    repo: str,
    pr: Mapping[str, Any],
    changed: Collection[str],
    humans: Collection[int],
    verified: bool,
    floor: Floor,
) -> frozenset[str]:
    """The `changed` `gate` floor paths (`Floor.author_review`) only the
    author's own commits touched (`foreign_paths`), when a person on the
    trusted-actor list (`humans`, `trusted_actors`' people) opened the pull
    request and pr-verify passed its head (`verified`): what
    `RiskInput.author_reviewed` clears on a clean security review (owner
    direction 2026-10-27). The lanes App, any other bot, a person off the
    list, a lane's fix commit on a gate path and commits that do not read
    get none, so a lane changing its own powers still waits for a person."""
    user = json_object(pr.get("user"))
    uid = user.get("id")
    if (
        not verified
        or user.get("type") != "User"
        or type(uid) is not int
        or uid not in humans
    ):
        return frozenset()
    gate = [p for p in changed if any(glob_match(g, p) for g in floor.author_review)]
    others = foreign_paths(repo, pr, changed) if gate else frozenset()
    if others is None:
        return frozenset()
    return frozenset(p for p in gate if p not in others)


_TEXT_AT: dict[tuple[str, str, str, str], str | None] = {}


def _text_at(owner: str, name: str, path: str, sha: str) -> str | None:
    key = (owner, name, path, sha)
    if key not in _TEXT_AT:
        _TEXT_AT[key] = _file_at(owner, name, quote(path, safe="/"), sha)
    return _TEXT_AT[key]


def with_contents(
    repo: str, pr: Mapping[str, Any], files: tuple[ChangedFile, ...]
) -> tuple[ChangedFile, ...]:
    """Each changed manifest, workflow or trusted-actor list (not removed)
    with its base text at the base SHA, from its previous path on a rename or
    copy, and its head text at the head SHA, or the reason either could not be
    read."""
    owner, name = _split_repo(repo)
    base = json_object(pr.get("base")).get("sha")
    head = json_object(pr.get("head")).get("sha")
    read = []
    for changed in files:
        if changed.status == "removed" or not (
            is_manifest_path(changed.path)
            or is_workflow_path(changed.path)
            or is_trusted_actors_path(changed.path)
        ):
            read.append(changed)
            continue
        try:
            if not (
                isinstance(base, str)
                and SHA_RE.fullmatch(base)
                and isinstance(head, str)
                and SHA_RE.fullmatch(head)
            ):
                raise PolicyReadError(
                    "the pull request record names no base or head SHA"
                )
            before = (
                None
                if changed.status == "added"
                else _text_at(owner, name, changed.previous_path or changed.path, base)
            )
            after = _text_at(owner, name, changed.path, head)
            read.append(replace(changed, contents=(before, after)))
        except Exception as exc:  # noqa: BLE001 - any failure reads as unreadable (HIGH)
            reason = f"{type(exc).__name__}: {exc}"
            print(f"contents of {changed.path!r}: {reason!r}", file=sys.stderr)
            read.append(replace(changed, contents_error=reason))
    return tuple(read)


PROMOTION_OPTIONS = (
    "promotion_evidence_binding",
    "promotion_evidence_root",
    "promotion_evidence_source",
    "promotion_evidence_checker",
)
PROMOTION_SETTINGS_ONLY_OPTIONS = (
    "promotion_evidence_credential_roots",
    "promotion_evidence_max_age_hours",
)
PROMOTION_RESOLVER = (
    Path(__file__).resolve().parents[2]
    / "babysit-loop"
    / "scripts"
    / "resolve-promotion-evidence.mjs"
)
PROMOTABLE_CELLS = ("C2-auto-merge", "C3-auto-merge", "C3-ai-review-blocking")
RUNG_CELLS = {
    "C2": ("C2-auto-merge",),
    "C3": PROMOTABLE_CELLS,
}


def _lane_writable(path: Path) -> bool:
    """The lane user can write the path, or replace it through any directory
    above it (written, or owned and so re-permissioned), as given or after
    symlinks resolve. Raises `OSError` when the path does not exist."""
    getuid = getattr(os, "getuid", None)
    for candidate in {path.absolute(), path.resolve(strict=True)}:
        for node in (candidate, *candidate.parents):
            if os.access(node, os.W_OK):
                return True
            if getuid is not None and node.stat().st_uid == getuid():
                return True
    return False


def _options_refusal(
    options: dict[str, Any], writable: Callable[[Path], bool]
) -> str | None:
    """Why the option values the resolver reports, or the settings files they
    came from, are not trusted: one is unreported, or the lane user can write
    it or replace it through a directory above it. A lane that can rewrite the
    evidence, the checker or the setting naming them decides `promoted`. A
    reported settings-only option checks its settings file alone."""
    for option in PROMOTION_OPTIONS:
        entry = json_object(options.get(option))
        value, source = entry.get("value"), entry.get("file")
        if not isinstance(value, str) or not isinstance(source, str):
            return f"option-unreported:{option}"
        for label, path in (("evidence", value), ("settings", source)):
            try:
                if writable(Path(path)):
                    return f"{label}-lane-writable:{option}"
            except OSError:
                return f"{label}-unreadable:{option}"
    for option in PROMOTION_SETTINGS_ONLY_OPTIONS:
        if option not in options:
            continue
        source = json_object(options.get(option)).get("file")
        if not isinstance(source, str):
            return f"option-unreported:{option}"
        try:
            if writable(Path(source)):
                return f"settings-lane-writable:{option}"
        except OSError:
            return f"settings-unreadable:{option}"
    return None


def _window_start(at: datetime) -> str:
    """`at` in the checker's strict form, whole seconds in UTC, rounded up so
    the restart never lands before the demotion it stands for."""
    at = at.astimezone(UTC)
    if at.microsecond:
        at = at.replace(microsecond=0) + timedelta(seconds=1)
    return _stamp(at)


@dataclass(frozen=True)
class Promotion:
    """Each promotable cell's effective state, or the fail-closed reason."""

    cells: Mapping[str, str] | None
    reason: str | None

    def promoted(self, rung: str | None) -> bool:
        needed = RUNG_CELLS.get(rung_code(rung) or "")
        return bool(
            self.cells
            and needed
            and all(self.cells.get(cell) == "promoted" for cell in needed)
        )


def worktree_roots(checkout: Path) -> list[str] | None:
    """Every worktree of the checkout's repository, or None when git cannot
    list them."""
    try:
        proc = run_command(
            ["git", "-C", str(checkout), "worktree", "list", "--porcelain"],
            allowed_executables=("git",),
            check=False,
        )
    except (RuntimeError, ValueError, OSError):
        return None
    if proc.returncode != 0:
        return None
    return [
        line.removeprefix("worktree ")
        for line in proc.stdout.splitlines()
        if line.startswith("worktree ")
    ]


def read_promotion(
    *,
    checkout: Path,
    window_start: datetime | None,
    worktrees: Callable[[Path], list[str] | None] = worktree_roots,
    writable: Callable[[Path], bool] = _lane_writable,
) -> Promotion:
    """Run the babysit-loop promotion resolver, which reads the four option
    values from the operator's managed and user settings itself.

    Every worktree of the checkout is a `--worktree-root`, so a surface in a
    sibling worktree refuses. With a demotion record, `--window-start` is its
    creation: the checker reads the source's events plus one `gate-failure`
    per promotable cell then, so a cell stays unpromoted until the evidence
    holds a `re-earned` event for it counted from that creation or later. A
    value the resolver reports, or the
    settings file it came from, that the lane user can write refuses.
    Anything doubtful is unpromoted."""
    roots = worktrees(checkout)
    if roots is None:
        return Promotion(None, "worktrees-unreadable")
    argv = ["node", str(PROMOTION_RESOLVER), "--checkout", str(checkout)]
    for root in roots:
        argv += ["--worktree-root", root]
    if window_start is not None:
        argv += ["--window-start", _window_start(window_start)]
    try:
        proc = run_command(argv, allowed_executables=("node",), check=False)
        result = json_object(json.loads(proc.stdout))
    except (RuntimeError, ValueError, OSError) as exc:
        return Promotion(None, f"resolver-failed: {exc}")
    if proc.returncode != 0 or result.get("failClosedReason") is not None:
        return Promotion(None, str(result.get("failClosedReason") or "resolver-failed"))
    refusal = _options_refusal(json_object(result.get("options")), writable)
    if refusal:
        return Promotion(None, refusal)
    cells = {
        cell: str(json_object(state).get("effective"))
        for cell, state in json_object(result.get("cells")).items()
    }
    return Promotion(cells, None)


@dataclass(frozen=True)
class PostMergeGate:
    """The post-merge check's answer, as `assess()` consumes it: a refusal
    (a failure or an unreadable verdict) or None, the verdict's report, and
    the `verified` callable `in_flight` judges each auto-merge with, and the
    floor the check read from when it names one (the lane's anchored floor,
    `babysit_postmerge.lane_floor`)."""

    refusal: str | None
    report: Mapping[str, Any]
    verified: Callable[[AutoMerge], bool] | None
    floor: datetime | None = None

    def floor_from(self, floor: datetime) -> datetime:
        """The floor `in_flight` and a shared answer use with this gate: the
        later of the policy `floor` and the check's own, never lower."""
        return max(floor, self.floor) if self.floor else floor


SHARED_MAX_AGE = timedelta(minutes=30)
SHARED_UNVERIFIED_MAX_AGE = run_cache.MAX_AGE
SHARED_BINDING_REFUSALS = frozenset(
    {
        "identity-differs",
        "self-logins-differ",
        "lane-differs",
        "floor-differs",
        "config-unreadable",
    }
)
SINCE_CLOCK_MARGIN = timedelta(seconds=60)


@dataclass(frozen=True)
class SharedPostMerge:
    """The repo-wide part of `assess` (demotion, floor, post-merge answer),
    computed once per pr-merge run at the default branch head by
    `babysit_postmerge.py` and handed to each candidate, bound to what it was
    computed from (`shared_refusal`)."""

    main_sha: str
    config_sha: str
    identity: str
    self_logins: frozenset[str]
    lane_merges_only: bool
    computed_at: datetime
    demotion: Demotion
    floor: datetime
    gate: PostMergeGate
    policy_floor: datetime | None = None


def newest_config_commit(repo: str, sha: str) -> str:
    """The newest commit at or before `sha` that changed the pipeline file,
    where `enabled_since` starts its walk: two SHAs on the (linear, merge
    queue) default branch that share it share the floor. Read from the same
    source: a local clone (`_local_history`), else the commits API. Raises
    `PolicyReadError`."""
    local = _local_history(sha)
    if local is not None:
        newest = local[1][0][0] if local[1] else ""
    else:
        owner, name = _split_repo(repo)
        status, commits = _get(
            f"repos/{owner}/{name}/commits?sha={sha}"
            f"&path={quote(CONFIG_PATH, safe='')}&per_page=1"
        )
        newest = (
            str(json_object(commits[0]).get("sha"))
            if status == 200 and is_json_array(commits) and commits
            else ""
        )
    if not SHA_RE.fullmatch(newest):
        raise PolicyReadError(f"{CONFIG_PATH} history at {sha} could not be read")
    return newest


def _demotion_changed(
    owner: str, name: str, shared: SharedPostMerge, identity: str
) -> bool:
    """Whether anything `read_demotion` reads may differ from the shared
    answer, in one REST call: an issue updated since the answer was computed
    (which precedes its demotion read), less `SINCE_CLOCK_MARGIN`, that is a
    known record, or that a record filer opened and `read_demotion` could
    count as one: its body carries the marker now, or it may have been edited
    since it was opened (`updated_at` differs from `created_at`, or either is
    unreadable), so an earlier revision could. Creating, editing, closing or
    reopening an issue updates it. REST timestamps are whole seconds, so a
    marker stripped within the second its issue was opened escapes until the
    next fresh `read_demotion`; no code here edits a record's body. A full
    page or an unreadable one counts as changed."""
    since = _stamp(shared.computed_at - SINCE_CLOCK_MARGIN)
    status, issues = _get(
        f"repos/{owner}/{name}/issues?state=all&since={since}&per_page=100"
    )
    if status != 200 or not is_json_array(issues) or len(issues) >= 100:
        return True
    filers = {_login_key(DEMOTION_FILER), _login_key(identity)}
    for issue in map(json_object, issues):
        if "pull_request" in issue:
            continue
        if issue.get("number") in shared.demotion.records:
            return True
        if _login_key(json_object(issue.get("user")).get("login")) not in filers:
            continue
        if DEMOTION_MARKER in str(issue.get("body") or ""):
            return True
        try:
            if _time(issue.get("updated_at")) != _time(issue.get("created_at")):
                return True
        except PolicyReadError:
            return True
    return False


def _shared_age_refusal(shared: SharedPostMerge, age: timedelta) -> str | None:
    """`stale` past `SHARED_MAX_AGE` (or from the future), `excuse-expired`
    once a quarantine that excused a failing suite has expired
    (`excusesExpireAt`, or one that cannot be read), after which the same
    red run demotes, `unverified-stale` past `SHARED_UNVERIFIED_MAX_AGE`
    while it passes with a merge unverified, else None."""
    if not timedelta(0) <= age <= SHARED_MAX_AGE:
        return "stale"
    excuse = shared.gate.report.get("excusesExpireAt")
    try:
        if excuse is not None and shared.computed_at + age >= _time(excuse):
            return "excuse-expired"
    except PolicyReadError:
        return "excuse-expired"
    if (
        age > SHARED_UNVERIFIED_MAX_AGE
        and shared.gate.refusal is None
        and any(
            json_object(m).get("verified") is not True
            for m in json_array(shared.gate.report.get("autoMerges"))
        )
    ):
        return "unverified-stale"
    return None


def shared_refusal(
    repo: str,
    shared: SharedPostMerge,
    *,
    branch: str,
    base_sha: str,
    identity: str,
    self_logins: Collection[str],
    lane: bool,
    authority: str | None = None,
    now: datetime | None = None,
) -> str | None:
    """Why `shared` may not stand in for this pull request's own reads, or
    None: it must name the same identity, self logins and lane, give this
    base the floor its own read would (`merged_since_floor` with the shared
    demotion), be no older than `SHARED_MAX_AGE` (`SHARED_UNVERIFIED_MAX_AGE`
    while it passes with a merge unverified, a refusal its callers may
    overrule on run evidence: `_moved`) nor past a quarantine excuse's
    end (`_shared_age_refusal`), have no demotion record filed
    or changed since (`_demotion_changed`), and judge every merge the
    post-merge check would judge now. The demotion comes last, so
    `demotion-changed` means nothing else refused (`lane_room` keeps such an
    answer only when a fresh demotion read equals the shared one in every
    field: the records, the newest record's creation and the newest clear
    move the floor and the evidence window too). The binding comes before the
    age, so a candidate bound elsewhere reports `SHARED_BINDING_REFUSALS` and
    does not replace the run's answer. The floor is compared under the
    shared answer's demotion, which may be out of date; that changes only the
    reason and the write-back, since any refusal reads afresh.

    The check judges `branch` from the floor, never the base, so the answer
    holds for any base with that floor. A newer default-branch head changes
    the answer only through a merge the check counts (`derive_auto_merge`);
    one that is not in the answer makes this pull request read its own.
    Later runs on already-counted merges are not re-read: an unverified one
    still refuses through `in_flight`, and a verified one counts no run
    created after it verified."""
    age = (now or datetime.now(UTC)) - shared.computed_at
    owner, name = _split_repo(repo)
    binding = (
        (_login_key(shared.identity) != _login_key(identity), "identity-differs"),
        (
            {_login_key(s) for s in shared.self_logins}
            != {_login_key(s) for s in self_logins},
            "self-logins-differ",
        ),
        (shared.lane_merges_only != lane, "lane-differs"),
    )
    refusal = next((text for refused, text in binding if refused), None)
    if refusal:
        return refusal
    try:
        if newest_config_commit(repo, base_sha) != shared.config_sha and (
            shared.policy_floor or shared.floor
        ) != merged_since_floor(repo, base_sha, shared.demotion, authority):
            return "floor-differs"
    except PolicyReadError:
        return "config-unreadable"
    refusal = _shared_age_refusal(shared, age)
    if refusal:
        return refusal
    try:
        head: str | None = base_tip(owner, name, branch)
    except PolicyReadError:
        head = None
    if head != shared.main_sha:
        counted = {
            json_object(m).get("number")
            for m in json_array(shared.gate.report.get("autoMerges"))
        }
        try:
            merges = _merged_since(owner, name, branch, shared.floor)
            if merges is None:
                return "merged-history-truncated"
            for pr in merges:
                merge = derive_auto_merge(
                    pr,
                    lambda actor: False,
                    identity,
                    lane_merges_only=shared.lane_merges_only,
                )
                if isinstance(merge, AutoMerge) and merge.number not in counted:
                    return f"new-merge:#{merge.number}"
        except PolicyReadError:
            return "merged-unreadable"
    if (
        not shared.demotion.active or shared.demotion.cleared_at is not None
    ) and _demotion_changed(owner, name, shared, identity):
        return "demotion-changed"
    return None


def not_open_refusal(state: object) -> str:
    """The gate's blocker for a pull request whose GraphQL state is not OPEN."""
    return f"state={state} (not OPEN)"


def assess(
    repo: str,
    number: int,
    *,
    acting_login: str | None = None,
    self_logins: Collection[str] = frozenset(),
    post_merge: Callable[[datetime, str], PostMergeGate] | None = None,
    promotion: Callable[[datetime | None], Promotion] | None = None,
    authority: str = LOCAL_BABYSIT,
    lane_kill_switch: str | None = None,
    lane_rung_cap: str | None = None,
    shared: SharedPostMerge | None = None,
    share: Callable[[SharedPostMerge], object] | None = None,
    human_gated: str | None = None,
    stop_when_closed: bool = False,
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None = None,
    hold_labels: Sequence[str] | None = MERGE_HOLD_LABELS,
) -> UnattendedPolicy:
    """The policy readers for one pull request, in the wiring order.

    `authority` is the caller's: the local babysit lane, or the pr-merge CI
    lane, which reads `lane_eligibility` in place of `eligibility` (and
    `dependabot_eligibility` for a Dependabot pull request, whose report-only
    is `merge.dependabot.mode` short of `enforce`), no
    promotion evidence (D16: report-only, then the owner's live flip), the
    kill switch from `lane_kill_switch` (`kill_switch`), the rung cap from
    `lane_rung_cap` (`rung_cap`), and only its own
    merges in flight. The
    config at the base must enable that authority (`enabled_authority`).

    Config at the pull request's base SHA (the default branch head's alone,
    reported as `baseConfigFallback`, when the base's cannot be parsed), then
    authority, identity, the
    credential chokepoint, the kill switch, a base that is the default
    branch, the config tightened by the default branch head's
    (`with_default_branch`; `merge.max-in-flight` the head's alone,
    `_run_max_in_flight`) and its authority, and the post-merge check: any
    refusal there stops the reads and leaves the path not `enabled`, so no
    later read can lead to a write. Then the rung (demotion and cap): an
    effective rung of off refuses there (`rung-off:<input>`), as `lane_room`
    does, with no in-flight, promotion or eligibility read (so no review
    evidence is scored), except for a Dependabot pull request in the lane,
    whose class the gate still reads for its dependency hold. Otherwise the
    in-flight rule, the promotion evidence for the rung (`RUNG_CELLS`; no
    work class is read) and the pull request's eligibility: each refuses a
    merge, and all are reported, but
    an in-flight refusal of a pull request not in the merge queue stops the
    reads there.

    `post_merge(floor, identity)` runs the post-merge check from the floor
    (`merged_since_floor`) and must be given: without it the path refuses.
    `shared`, the run's one answer for every candidate, replaces the
    demotion, floor and post-merge reads when `shared_refusal` passes it, or
    when it refuses it only as `unverified-stale` and `_moved` with
    `runs_unchanged(shared, branch)` (no verifying run of its unverified
    merges reached a conclusion since) shows nothing it was read from moved
    (`postMergeShared: kept:unverified-stale`); a kept answer is not handed
    to `share`. `share(answer)` receives those reads, when made and readable, bound as a
    `SharedPostMerge` for the next candidate, unless `shared` was refused as
    bound to another candidate (`SHARED_BINDING_REFUSALS`); it must not raise.
    `human_gated`, the tracker's resolved human-gated role label, holds an
    adopted pull request in the lane (`adoption_refusal`); None adopts none.
    `hold_labels` (`merge_hold_labels`) hold it too; None adopts none.
    `promotion(window_start)` reads the promotion evidence with the newest
    demotion record's creation as the window restart; without it nothing is
    promoted. With `stop_when_closed`, a pull request the REST record reads
    as merged refuses (`not_open_refusal`) once the identity and the readers
    the queue sweep needs are read, before the demotion and post-merge
    reads: the gate holds it on the same blocker.
    `self_logins` names only lane or bot self identities (see `is_human`). Raises `PolicyReadError` when the pull request or either
    pipeline config cannot be read, because the agent identity is then
    unknown. A default branch head config that cannot be parsed, or names
    another identity, is a stop (`StopReadError`).
    """
    pr = pull_request(repo, number)
    base_ref = str(json_object(pr.get("base")).get("ref"))
    base_sha = str(json_object(pr.get("base")).get("sha"))
    config = read_config_at(repo, base_sha)
    fallback = None
    if config.error == "config-parse-error":
        config = _default_branch_config(repo)
        fallback = (
            f"{CONFIG_PATH} at {base_sha}: config-parse-error; "
            f"read at the default branch head {config.base_sha}"
        )
    if config.error:
        raise PolicyReadError(f"{CONFIG_PATH} at {base_sha}: {config.error}")
    history_sha = config.base_sha
    identity = config.agent_identity
    lane = authority == PR_MERGE
    dependabot_pr = lane and is_dependabot_pull_request(pr)
    report_only = (
        config.dependabot_mode != "enforce" if dependabot_pr else config.report_only
    )
    details: dict[str, Any] = {"baseSha": base_sha, "reportOnly": report_only}
    if fallback:
        details["baseConfigFallback"] = fallback
    inputs: dict[str, Any] = {
        "pr": pr,
        "config": config,
        "branch": base_ref,
        "authority": authority,
    }
    stopped = UnattendedPolicy(
        AUTHORITY_UNCONFIGURED, identity, details, enabled=False, inputs=inputs
    )
    if enabled_authority(config) != authority:
        return stopped
    held = run_cache.credentials()
    if acting_login is None:
        acting_login = run_cache.get("acting-login", held, None)
        if not isinstance(acting_login, str):
            try:
                acting_login = read_acting_login()
                run_cache.put("acting-login", held, acting_login)
            except PolicyReadError:
                acting_login = None
    resolved = resolve_identity(identity, acting_login, self_logins)
    details["identity"] = resolved.login
    if resolved.reason or resolved.login is None:
        return replace(stopped, reason=resolved.reason)
    passed = f"{held}|{resolved.login.casefold()}"
    credentials = (
        None
        if run_cache.get("identity-only", passed, None) is True
        else credential_refusal(resolved.login)
    )
    if credentials is None:
        run_cache.put("identity-only", passed, True)
    details["credentials"] = credentials or "identity-only"
    if credentials:
        return replace(stopped, reason=f"credentials:{credentials}")
    inputs["identity"] = resolved.login
    inputs["lane_kill_switch"] = lane_kill_switch
    kill = kill_switch(repo, authority=authority, lane_value=lane_kill_switch)
    details["killSwitch"] = {"proceed": kill.proceed, "reason": kill.reason}
    if not kill.proceed:
        return replace(stopped, reason=f"kill-switch:{kill.reason}")
    try:
        default = _default_branch(repo, shared=True)
    except PolicyReadError:
        return replace(stopped, reason=DEFAULT_BRANCH_UNREADABLE)
    if base_ref != default:
        inputs["own_refusal"] = f"base-not-default:{base_ref}"
        return replace(stopped, reason=inputs["own_refusal"])
    try:
        config = inputs["config"] = with_default_branch(repo, config, default)
    except StopReadError as exc:
        details["defaultBranchConfig"] = str(exc)
        return replace(stopped, reason=exc.reason)
    report_only = (
        config.dependabot_mode != "enforce" if dependabot_pr else config.report_only
    )
    details["reportOnly"] = report_only
    if config.notes:
        details["configNotes"] = list(config.notes)
    if enabled_authority(config) != authority:
        return replace(stopped, reason=AUTHORITY_DIFFERS)

    permission = permission_reader(repo)
    readers = {
        "agent_identity": identity,
        "self_logins": self_logins,
        "permission": permission,
    }
    inputs.update(permission=permission, self_logins=self_logins)
    if stop_when_closed and pr.get("state") == "closed" and pr.get("merged") is True:
        return replace(stopped, reason=not_open_refusal("MERGED"))
    reuse = None
    if shared is not None:
        unusable = shared_refusal(
            repo,
            shared,
            branch=default,
            base_sha=history_sha,
            identity=resolved.login,
            self_logins=self_logins,
            lane=lane,
            authority=authority,
        )
        if _kept_unverified(
            repo, default, resolved.login, shared, unusable, runs_unchanged
        ):
            unusable = None
            details["postMergeShared"] = "kept:unverified-stale"
        else:
            details["postMergeShared"] = f"unused:{unusable}" if unusable else "used"
        reuse = None if unusable else shared
        if unusable in SHARED_BINDING_REFUSALS:
            share = None
    computed_at = datetime.now(UTC)
    owner, name = _split_repo(repo)
    head = None
    if share is not None and reuse is None:
        try:
            head = base_tip(owner, name, default)
        except PolicyReadError:
            pass
    demotion = reuse.demotion if reuse else read_demotion(repo, **readers)
    details["demotion"] = {
        "active": demotion.active,
        "reason": demotion.reason,
        "records": list(demotion.records),
    }
    policy_floor: datetime | None = None
    if reuse:
        floor, gate = reuse.floor, reuse.gate
    else:
        try:
            policy_floor = merged_since_floor(repo, history_sha, demotion, authority)
        except PolicyReadError as exc:
            return replace(stopped, reason=f"post-merge:floor-unreadable: {exc}")
        gate = (
            post_merge(policy_floor, resolved.login)
            if post_merge is not None
            else PostMergeGate("unchecked", {}, None)
        )
        floor = gate.floor_from(policy_floor)
    details["mergedSince"] = floor.isoformat()
    details["postMerge"] = dict(gate.report)
    if (
        share is not None
        and isinstance(head, str)
        and SHA_RE.fullmatch(head)
        and gate.report.get("readable") is True
    ):
        try:
            config_sha = newest_config_commit(repo, history_sha)
        except PolicyReadError:
            config_sha = None
        if config_sha:
            share(
                SharedPostMerge(
                    main_sha=head,
                    config_sha=config_sha,
                    identity=resolved.login,
                    self_logins=frozenset(self_logins),
                    lane_merges_only=lane,
                    computed_at=computed_at,
                    demotion=demotion,
                    floor=floor,
                    gate=gate,
                    policy_floor=policy_floor,
                )
            )
    if gate.refusal:
        return replace(stopped, reason=f"post-merge:{gate.refusal}")

    cap = rung_cap(repo, authority=authority, lane_value=lane_rung_cap)
    rung = effective_rung(
        config_rung=config.rung,
        loop_merge=config.loop_merge,
        cap=cap.value,
        demoted=demotion.active,
    )
    details.update(
        rung=rung.rung,
        rungInputs=dict(rung.inputs),
        rungCap={"value": cap.value, "reason": cap.reason},
    )
    if rung.rung == "off" and not dependabot_pr:
        inputs["rung"] = rung.rung
        return UnattendedPolicy(
            f"rung-off:{rung.limited_by}",
            identity,
            details,
            enabled=True,
            promoted=lane,
            inputs=inputs,
        )
    flight_cap, cap_source = _run_max_in_flight(
        repo, default, head if isinstance(head, str) else None, config
    )
    flight = in_flight(
        repo,
        **readers,
        verified=gate.verified,
        branch=base_ref,
        merged_since=floor,
        lane_merges_only=lane,
        max_in_flight=flight_cap,
    )
    details.update(
        inFlight={
            "clear": flight.clear,
            "reason": flight.reason,
            "cap": flight_cap,
            "capSource": cap_source,
        },
    )
    inputs.update(rung=rung.rung, flight=flight, flight_cap=flight_cap)
    if (
        rung.rung != "off"
        and not flight.clear
        and not dependabot_pr
        and flight.queued is not None
        and number not in flight.queued
    ):
        return UnattendedPolicy(
            f"in-flight:{flight.reason}",
            identity,
            details,
            enabled=True,
            promoted=True if lane else None,
            inputs=inputs,
        )
    if dependabot_pr:
        promo = Promotion(None, "not-read-in-pr-merge-lane")
        eligible = (
            dependabot_eligibility(
                repo,
                number,
                pr=pr,
                agent_identity=identity,
                hold_majors=config.dependabot_majors == "hold",
                branch=default,
            )
            if config.dependabot_mode != "off"
            else Eligibility(False, "dependabot-merge-off")
        )
        promoted = True
        details["dependabot"] = {
            "mode": config.dependabot_mode,
            "majors": config.dependabot_majors,
            **(eligible.dependabot.report() if eligible.dependabot else {}),
        }
    elif lane:
        promo = Promotion(None, "not-read-in-pr-merge-lane")
        trusted: tuple[tuple[int, ...], tuple[int, ...]] = ((), ())
        if config.adoption_idle_hours is not None:
            try:
                head = _default_branch_config(repo, default).base_sha
                skip = {_login_key(inputs["identity"]), "dependabot"}
                trusted = trusted_actors(repo, head, exclude=skip)
            except (PolicyReadError, StopReadError):
                pass
        inputs["trusted_humans"] = trusted[1]
        inputs["issue_holds"] = issue_hold_labels(config, human_gated)
        inputs["issue_status"] = issue_status_reader(repo, config.issue_status, default)
        pr_head = str(json_object(pr.get("head")).get("sha") or "")
        eligible = lane_eligibility(
            repo,
            number,
            pr=pr,
            denied_paths=config.denied_paths,
            adoption_idle_hours=config.adoption_idle_hours,
            adoption_owner_ids=trusted[0],
            spec_from_body_ids=(*trusted[1], *config.spec_from_body_apps),
            human_gated=human_gated,
            hold_labels=hold_labels,
            queued_at_head=lambda: lane_queued_at_head(
                repo, number, base_ref, inputs["identity"], pr_head
            ),
            adoption_human_ids=trusted[1],
            ejected_enqueue=lambda: ejected_enqueue(repo, number),
            toggled_at_head=lambda: lane_toggled_at_head(
                repo,
                number,
                inputs["identity"],
                pr_head,
                str(pr.get("node_id") or ""),
            ),
            issue_holds=inputs["issue_holds"],
            issue_status=inputs["issue_status"],
            **readers,
        )
        promoted = True
    else:
        promo = (
            promotion(demotion.newest_created)
            if promotion is not None
            else Promotion(None, "promotion-unread")
        )
        eligible = eligibility(repo, number, **readers)
        promoted = promo.promoted(rung.rung)
    details.update(
        promotion={
            "cells": dict(promo.cells) if promo.cells is not None else None,
            "reason": promo.reason,
        },
        eligibility={
            "eligible": eligible.eligible,
            "reason": eligible.reason,
            "workClass": eligible.work_class,
            "adoption": eligible.adoption,
        },
    )
    inputs["eligibility"] = eligible
    own = (
        (
            lane
            and not dependabot_pr
            and config.rung != "off"
            and not config.require_verifier_verdict,
            "verifier-verdict-not-required",
        ),
        (not eligible.eligible, f"ineligible:{eligible.reason}"),
        (not promoted, f"promotion-unqualified:{rung.rung}"),
    )
    inputs["own_refusal"] = next((text for refused, text in own if refused), None)
    refusals = (
        (rung.rung == "off", f"rung-off:{rung.limited_by}"),
        (not flight.clear, f"in-flight:{flight.reason}"),
        (
            promo.cells is None and not lane,
            f"promotion-unqualified:{promo.reason}",
        ),
        *own,
    )
    reason = next((text for refused, text in refusals if refused), None)
    return UnattendedPolicy(
        reason, identity, details, enabled=True, promoted=promoted, inputs=inputs
    )


@dataclass(frozen=True)
class LaneRoom:
    """`lane_room`'s answer. `refusal`: the gate holds the lane off, so
    nothing is armed and armed lane pull requests are disarmed. `unreadable`:
    a read failed, which the caller holds on as on a refusal. Otherwise
    `count` merges are in flight of `cap`, `queued` holds the merge queue's
    pull request numbers, and `rung` is the effective rung the gate scores
    each candidate at ("off" unless the lane has room). `post_merge` is how
    the run's post-merge answer settled (`settle_shared`'s `outcome`), None
    when a read failed before it was settled."""

    refusal: str | None = None
    unreadable: str | None = None
    count: int = 0
    cap: int = 1
    queued: frozenset[int] = frozenset()
    rung: str = "off"
    post_merge: Mapping[str, str | None] | None = None

    def report(self) -> dict[str, Any]:
        return {
            "refusal": self.refusal,
            "unreadable": self.unreadable,
            "count": self.count,
            "cap": self.cap,
            "queued": sorted(self.queued),
            "rung": self.rung,
            "postMerge": None if self.post_merge is None else dict(self.post_merge),
        }


def _moved(
    repo: str,
    default: str,
    identity: str,
    shared: SharedPostMerge,
    runs_unchanged: Callable[[SharedPostMerge, str], bool],
    *,
    reread_demotion: bool = False,
) -> str | None:
    """What `shared` was read from that has moved since, or None when the
    post-merge check would answer it again, in order: the default branch head
    is its `main_sha` (else `head-moved`), the head's config commit is its
    `config_sha` (with the demotion unchanged, the same floor; else
    `config-moved`), no demotion record was filed or changed since
    (`_demotion_changed`, else `demotion-changed`), and `runs_unchanged`:
    none of its unverified merges' verifying runs reached a conclusion since
    that the check did not already read (else `runs-moved`). With `reread_demotion`, a tripped demotion probe
    counts only when `read_demotion`, read after the runs, differs from the
    shared demotion in any field, as `settle_shared` keeps a
    `demotion-changed` answer. Raises `PolicyReadError`."""
    owner, name = _split_repo(repo)
    _, head = _default_branch_head(repo, default)
    if head != shared.main_sha:
        return "head-moved"
    if newest_config_commit(repo, head) != shared.config_sha:
        return "config-moved"
    probed = _demotion_changed(owner, name, shared, identity)
    if probed and not reread_demotion:
        return "demotion-changed"
    if not runs_unchanged(shared, default):
        return "runs-moved"
    if probed and shared.demotion != _read_demotion_as(
        repo, identity, shared.self_logins
    ):
        return "demotion-changed"
    return None


def _read_demotion_as(
    repo: str, identity: str, self_logins: Collection[str]
) -> Demotion:
    """`read_demotion` for `identity` with `self_logins` and a fresh
    `permission_reader`."""
    return read_demotion(
        repo,
        agent_identity=identity,
        self_logins=self_logins,
        permission=permission_reader(repo),
    )


def _kept_unverified(
    repo: str,
    default: str,
    identity: str,
    shared: SharedPostMerge,
    unusable: str | None,
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None,
) -> bool:
    """Whether an answer refused only as `unverified-stale` is kept up to
    `SHARED_MAX_AGE`: nothing it was read from moved and no verifying run of
    its unverified merges reached a conclusion since (`_moved`). No
    `runs_unchanged` or any failed read is not kept."""
    if unusable != "unverified-stale" or runs_unchanged is None:
        return False
    try:
        return _moved(repo, default, identity, shared, runs_unchanged) is None
    except (RuntimeError, ValueError, OSError):
        return False


def _recompute_shared(
    repo: str,
    default: str,
    identity: str,
    self_logins: frozenset[str],
    post_merge: Callable[[datetime, str], PostMergeGate],
    now: datetime | None,
) -> SharedPostMerge | None:
    """The run's shared answer read afresh at the default branch head, as
    `assess` reads it for a pr-merge candidate: the head, its config commit,
    the demotion, the floor, then the post-merge check, bound at a
    `computed_at` taken before them. None when the check is not readable.
    Raises `PolicyReadError`."""
    computed_at = now or datetime.now(UTC)
    _, head = _default_branch_head(repo, default)
    config_sha = newest_config_commit(repo, head)
    demotion = _read_demotion_as(repo, identity, self_logins)
    policy_floor = merged_since_floor(repo, head, demotion, PR_MERGE)
    gate = post_merge(policy_floor, identity)
    if gate.report.get("readable") is not True:
        return None
    return SharedPostMerge(
        main_sha=head,
        config_sha=config_sha,
        identity=identity,
        self_logins=self_logins,
        lane_merges_only=True,
        computed_at=computed_at,
        demotion=demotion,
        floor=gate.floor_from(policy_floor),
        gate=gate,
        policy_floor=policy_floor,
    )


CHECK_CODE_PATHS = (
    "plugins/source-control/skills/babysit-prs/scripts",
    "docs/conventions/pr-pipeline.yaml",
    "plugins/source-control/lib/yaml-subset.awk",
    "plugins/source-control/lib/parse-concern-value.sh",
)
CHECK_CODE_EXCLUDES = ("plugins/source-control/skills/babysit-prs/scripts/tests",)
CHECK_CODE_YAML = (CONFIG_PATH,)
CHECK_CODE_ROOT = Path(__file__).resolve().parents[5]
# A block scalar indicator (`key: |`, `- >-`), under which a `#` line is
# content, not a comment: https://yaml.org/spec/1.2.2/#3233-comments
_BLOCK_SCALAR = re.compile(r"(^|[\s:-])[|>][-+0-9]*\s*(#.*)?$")
_FOREIGN = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f  ]")
_STARTS_NODE = re.compile(r"[ \t]*([-?[{]|[^#]*?:([ \t]|$))")


def _opens_quote(line: str) -> bool:
    """Whether `line` ends inside a quoted scalar it opened. A quote opens
    only where a token starts (after a blank, `[`, `{`, `,`, `:` or `-`), so
    an apostrophe inside a plain value is not one."""
    quote, prev, i = "", " ", 0
    while i < len(line):
        c = line[i]
        if quote == '"' and c == "\\":
            i += 1
        elif quote and c == quote:
            if quote == "'" and line[i + 1 : i + 2] == "'":
                i += 1
            else:
                quote = ""
        elif not quote and c in "\"'" and prev in " \t[{,:-":
            quote = c
        elif not quote and c == "#" and prev in " \t":
            break
        prev = c
        i += 1
    return bool(quote)


def _yaml_meaning(text: str) -> str:
    """`text` less its blank lines, its whole-line comments and each line's
    trailing whitespace, which no YAML parser reads; `text` itself when a
    line opens a block scalar or leaves a quote open (a quoted value going on
    to the next line) or continues a plain scalar from the line before,
    where a blank or `#` line is content. Indentation and an
    inline comment stay: one is structure, and a `#` in a quoted value is
    not a comment. Lines, blanks and comments follow the config parser's
    rules: lines split on `\\n` only, one trailing `\\r` dropped, and only a
    space or tab is a blank; `text` itself when a line holds any other
    control or line-separator character."""
    lines = [line.removesuffix("\r") for line in text.split("\n")]
    if any(_FOREIGN.search(line) for line in lines):
        return text
    lines = [line.rstrip(" \t") for line in lines]
    kept = [line for line in lines if line and not line.lstrip(" \t").startswith("#")]
    if any(
        _BLOCK_SCALAR.search(line) or _opens_quote(line) or not _STARTS_NODE.match(line)
        for line in kept
    ):
        return text
    return "\n".join(kept)


def _git_show(root: Path, sha: str, path: str) -> str:
    """`path` at commit `sha` in `root`, its line endings as stored (text
    mode would turn every `\\r` into `\\n`). Raises
    `subprocess.SubprocessError` when it cannot be read."""
    return subprocess.run(
        ["git", "-C", str(root), "show", f"{sha}:{path}"],
        capture_output=True,
        timeout=60,
        check=True,
    ).stdout.decode("utf-8")


def check_code_unchanged(code_sha: str, *, root: Path = CHECK_CODE_ROOT) -> bool:
    """Whether the check's code (`CHECK_CODE_PATHS` less
    `CHECK_CODE_EXCLUDES`) at `root`'s HEAD is the code at `code_sha`, the
    commit a kept post-merge report's check ran, with `CHECK_CODE_YAML`
    compared by `_yaml_meaning`. A sha that is not 40 hex digits, a commit
    missing from the clone, a path missing at HEAD (a diff of a path at
    neither commit is empty) or any git failure is not unchanged."""
    if not SHA_RE.fullmatch(code_sha):
        return False
    try:
        for path in CHECK_CODE_PATHS:
            if subprocess.run(
                ["git", "-C", str(root), "cat-file", "-e", f"HEAD:{path}"],
                capture_output=True,
                timeout=60,
                check=False,
            ).returncode:
                return False
        done = subprocess.run(
            ["git", "-C", str(root), "diff", "--quiet", code_sha, "HEAD", "--"]
            + list(CHECK_CODE_PATHS)
            + [f":(exclude){path}" for path in CHECK_CODE_EXCLUDES + CHECK_CODE_YAML],
            capture_output=True,
            timeout=60,
            check=False,
        )
        if done.returncode:
            return False
        return all(
            _yaml_meaning(_git_show(root, code_sha, path))
            == _yaml_meaning(_git_show(root, "HEAD", path))
            for path in CHECK_CODE_YAML
        )
    except (OSError, subprocess.SubprocessError, UnicodeDecodeError):
        return False


def settle_shared(
    repo: str,
    shared: SharedPostMerge,
    *,
    default: str,
    base_sha: str,
    identity: str,
    code_unchanged: bool,
    now: datetime | None = None,
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None = None,
    keep: bool = True,
    post_merge: Callable[[datetime, str], PostMergeGate] | None = None,
    outcome: dict[str, str | None] | None = None,
) -> tuple[SharedPostMerge | None, str | None]:
    """The answer to use for the run's post-merge check in place of
    `shared`, or None and why not (`post-merge answer <refusal>`): the gate's
    own reuse rule (`shared_refusal`) as a candidate at the default branch
    head `base_sha` with the gate's self logins (none). With `keep`, two
    refusals keep `shared`: `unverified-stale` when nothing it was read from
    moved (`_moved`, with `runs_unchanged` and `reread_demotion`), and
    `demotion-changed` when `read_demotion` reads the shared demotion again. Any other refusal
    is read again with `post_merge` (`_recompute_shared`), or with none
    refuses. Without `code_unchanged` (`check_code_unchanged`), `shared` came
    from other check code: `code-changed`, never reused or kept. One rule for
    the lane room and the merge job's reuse of dispatch-post-merge-runs's report.

    `outcome`, when given, is filled with how it settled: `answer` is
    `reused`, `kept`, `recomputed` or `refused`, `reason` the
    `shared_refusal` (or `code-changed`) behind any but `reused`, and `moved`
    what `_moved` found for an `unverified-stale` answer not kept (or
    `unreadable`)."""
    note = outcome if outcome is not None else {}
    note.update(answer="refused", reason=None, moved=None)
    unusable = (
        shared_refusal(
            repo,
            shared,
            branch=default,
            base_sha=base_sha,
            identity=identity,
            self_logins=frozenset(),
            lane=True,
            authority=PR_MERGE,
            now=now,
        )
        if code_unchanged
        else "code-changed"
    )
    if not unusable:
        note["answer"] = "reused"
        return shared, None
    note["reason"] = unusable
    current = False
    try:
        if keep and unusable == "demotion-changed":
            current = shared.demotion == _read_demotion_as(repo, identity, frozenset())
        elif keep and unusable == "unverified-stale" and runs_unchanged is not None:
            note["moved"] = _moved(
                repo, default, identity, shared, runs_unchanged, reread_demotion=True
            )
            current = note["moved"] is None
    except (RuntimeError, ValueError, OSError):
        note["moved"] = "unreadable" if unusable == "unverified-stale" else None
    if current:
        note["answer"] = "kept"
        return shared, None
    if post_merge is None:
        return None, f"post-merge answer {unusable}"
    try:
        fresh = _recompute_shared(repo, default, identity, frozenset(), post_merge, now)
    except (RuntimeError, ValueError, OSError) as exc:
        return None, f"post-merge answer {unusable}: {exc}"
    if fresh is None:
        return None, f"post-merge answer {unusable}: unreadable"
    note["answer"] = "recomputed"
    return fresh, None


def lane_room(
    repo: str,
    shared: SharedPostMerge | None,
    *,
    lane_rung_cap: str | None,
    code_unchanged: bool,
    now: datetime | None = None,
    post_merge: Callable[[datetime, str], PostMergeGate] | None = None,
    runs_unchanged: Callable[[SharedPostMerge, str], bool] | None = None,
) -> LaneRoom:
    """Whether the pr-merge lane may merge one more of its own pull requests
    now, for native auto-merge, which skips `assess`: the run-level refusals
    `assess` applies to every lane candidate, read once at the default branch
    head, in its order. `shared` is this run's `babysit_postmerge.py` answer
    (`babysit_postmerge.read_shared`), as the gate's `--postmerge-result`,
    settled by `settle_shared`, with `code_unchanged` whether its check ran
    this checkout's code (`check_code_unchanged`). `post_merge` is `assess`'s: an answer the gate would not reuse, for any
    `shared_refusal`, is read again as the gate reads it
    (`_recompute_shared`, with the room's self logins, none), and a readable
    one stands in for `shared`. Two refusals are first kept: one refused only
    as `unverified-stale` when nothing it was read from has moved
    (`_moved`, with `runs_unchanged(shared, branch)` for its
    unverified merges' runs and the demotion read again when its probe
    trips), and one refused only as `demotion-changed`
    when `read_demotion` alone reads the shared demotion again.

    - A config naming another authority stops (`enabled_authority`).
    - A post-merge refusal stops (`post-merge:<refusal>`).
    - The effective rung off stops (`rung-off:<input>`): `merge.rung`,
      `babysit_loop_merge`, the rung cap (`lane_rung_cap`, as `rung_cap`
      reads it) and an active demotion, an unreadable record included.
    - The merges in flight (`in_flight`, `merge.max-in-flight` at the head)
      are counted, not refused: the caller arms below the cap.

    Any read failure, a missing `shared` and an in-flight count that could
    not be read included, is `unreadable`. So is a `shared` the gate would
    not reuse (any `shared_refusal`) when there is no `post_merge` to read it
    again, or that read fails or is not readable."""
    if shared is None:
        return LaneRoom(unreadable="post-merge answer missing or unreadable")
    try:
        default = _default_branch(repo, shared=True)
        config = _default_branch_config(repo, default)
    except PolicyReadError as exc:
        return LaneRoom(unreadable=f"config: {exc}")
    if enabled_authority(config) != PR_MERGE:
        return LaneRoom(refusal=AUTHORITY_UNCONFIGURED)
    identity = config.agent_identity
    if not identity:
        return LaneRoom(unreadable="no agent identity")
    note: dict[str, str | None] = {}
    settled, unusable = settle_shared(
        repo,
        shared,
        default=default,
        base_sha=config.base_sha,
        identity=identity,
        code_unchanged=code_unchanged,
        now=now,
        runs_unchanged=runs_unchanged,
        keep=post_merge is not None,
        post_merge=post_merge,
        outcome=note,
    )
    room = partial(LaneRoom, post_merge=note)
    if settled is None:
        return room(unreadable=unusable)
    shared = settled
    if shared.gate.refusal:
        return room(refusal=f"post-merge:{shared.gate.refusal}")
    cap = rung_cap(repo, authority=PR_MERGE, lane_value=lane_rung_cap)
    rung = effective_rung(
        config_rung=config.rung,
        loop_merge=config.loop_merge,
        cap=cap.value,
        demoted=shared.demotion.active,
    )
    if rung.rung == "off":
        return room(refusal=f"rung-off:{rung.limited_by}")
    flight_cap, _ = _run_max_in_flight(repo, default, config.base_sha, config)
    flight = in_flight(
        repo,
        agent_identity=identity,
        self_logins=shared.self_logins,
        verified=shared.gate.verified,
        branch=default,
        merged_since=shared.floor,
        lane_merges_only=True,
        max_in_flight=flight_cap,
    )
    counted = str(flight.reason).startswith(FLIGHT_COUNTED)
    if flight.queued is None or not (flight.clear or counted):
        return room(unreadable=f"in-flight:{flight.reason}", cap=flight_cap)
    return room(
        count=flight.count if flight.clear else flight_cap,
        cap=flight_cap,
        queued=flight.queued,
        rung=rung.rung,
    )


FLIGHT_COUNTED = ("identity-entry-queued:", "unverified-auto-merge:")
