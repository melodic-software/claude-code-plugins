"""Bash resolution and shared YAML concern parsing for merge policy."""

from __future__ import annotations

import ntpath
import os
import posixpath
import re
import sys
import tempfile
from collections.abc import Callable, Mapping
from pathlib import Path
from typing import Any

import babysit_merge_policy_gh as _gh
import babysit_merge_policy_models as _models
import babysit_merge_policy_types as _types
from babysit_merge_policy_models import IssueStatusConfig
from babysit_util import CommandOptions
from diff_risk import FloorRows, floor_rows

_SHELL_NAMES = frozenset({"bash.exe", "sh.exe", "bash", "sh"})


def _is_wsl_relay(path: str) -> bool:
    folded = path.replace("/", "\\").lower()
    return (
        folded.endswith(("\\system32\\bash.exe", "\\sysnative\\bash.exe"))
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
        candidates = [
            *_path_candidates(env, windows),
            "/bin/bash",
            "/usr/bin/bash",
        ]
    return next((c for c in candidates if _accept_bash(c, windows, exists)), None)


def _shared_bash(tool: str) -> str:
    """This host's `resolve_bash`; raises `PolicyReadError` naming the shared
    YAML `tool` when there is none."""
    platform = "win32" if os.name == "nt" else sys.platform
    bash = resolve_bash(os.environ, platform, lambda p: Path(p).is_file())
    if bash is None:
        raise _types.PolicyReadError(
            f"no usable bash found to run the shared YAML {tool}"
        )
    return bash


_CONCERN_ANSWERS: dict[Any, dict[str, list[str]] | None] = {}


def _concern_values(
    text: str,
    keys: list[tuple[str, bool]],
    run: Callable[..., Any] | None = None,
    *,
    keep_slash: bool = False,
) -> dict[str, list[str]] | None:
    """Each key's values from a YAML document through the shared reader,
    run through `run` (default `run_command`). `keep_slash` keeps the one
    trailing slash the reader drops.

    None when the reader rejects the document (`--strict` exit 3). Any other
    failure raises. With the default runner an answer is read once per
    process (`_CONCERN_ANSWERS`, keyed by document, keys, reader script,
    runner and environment, of which it is a pure function), since
    `read_config_at` reads the same few texts at hundreds of commits per gate
    run; a rejection or failure is read again, so a one-off reader failure
    never sticks.
    """
    if run is not None:
        return _read_concern_values(text, keys, run, keep_slash)
    key = (
        text,
        tuple(keys),
        keep_slash,
        str(_types.PARSER),
        _gh.run_command,
        tuple(sorted(os.environ.items())),
    )
    found = _CONCERN_ANSWERS.get(key)
    if found is None:
        found = _read_concern_values(text, keys, _gh.run_command, keep_slash)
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
    text: str,
    keys: list[tuple[str, bool]],
    run: Callable[..., Any],
    keep_slash: bool = False,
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
        awk = str(_types.PARSER.with_name("yaml-subset.awk"))
        try:
            proc = run(
                [bash, "-c", _PARSE_AS_READER, awk, str(document)],
                CommandOptions(allowed_executables=(bash,), check=False, binary=True),
            )
        except (RuntimeError, ValueError, OSError) as exc:
            raise _types.PolicyReadError(
                f"the shared YAML reader failed: {exc}"
            ) from exc
    if proc.returncode == 3:
        return None
    if proc.returncode != 0:
        raise _types.PolicyReadError(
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
        if not keep_slash:
            raw = [value.removesuffix(b"/") for value in raw]
        kept = [value for value in raw if value]
        try:
            lines = _reader_lines(kept)
        except ValueError as exc:
            raise _types.PolicyReadError(
                f"the shared YAML reader failed: {exc}"
            ) from exc
        found = [line for line in lines if line]
        if any(_types._SEPARATOR.search(line) for line in found):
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
        _FLOOR_ROWS[text] = floor_rows(_records_below(text, _types.FLOOR_PATHS_KEY))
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
            rows = _records_below(text, _models.ISSUE_STATUS_KEY)
            _ISSUE_STATUS[text] = _issue_status_rows(rows) if rows else None
        except _types.PolicyReadError as exc:
            _ISSUE_STATUS[text] = _models.IssueStatusConfig(0, (), (), (), str(exc))
    return _ISSUE_STATUS[text]


def _status_items(rows: Mapping[str, str], prefix: str) -> dict[str, str]:
    return {k[len(prefix) :]: v for k, v in rows.items() if k.startswith(prefix)}


def _status_listed(
    rows: Mapping[str, str], prefix: str, parts: tuple[str, ...] = ("",)
) -> list[dict[str, str]]:
    found = _status_items(rows, prefix)
    count = len(found) // len(parts)
    keys = [f"{i}{f and '.'}{f}" for i in range(count) for f in parts]
    if sorted(found) != sorted(keys) or not all(found.values()):
        raise ValueError(f"{prefix.rstrip('.')} is not a list of {parts}")
    return [{f: found[f"{i}{f and '.'}{f}"] for f in parts} for i in range(count)]


def _is_positive_id(value: str) -> bool:
    return re.fullmatch(r"[1-9][0-9]*", value) is not None


def _parse_status_options(
    rows: Mapping[str, str],
) -> tuple[tuple[tuple[str, str], ...], list[str]]:
    options = tuple(_status_items(rows, "options.").items())
    states = [state for _, state in options]
    if not options or not all(_is_positive_id(o) and s for o, s in options):
        raise ValueError("options must map option ids to states")
    if len(set(states)) != len(states):
        raise ValueError("options map two option ids to one state")
    return options, states


def _parse_status_labels_and_order(
    rows: Mapping[str, str], states: list[str]
) -> tuple[tuple[tuple[str, tuple[str, ...]], ...], tuple[str, ...]]:
    label_rows = _status_items(rows, "labels.")
    if label_rows or "labels" in rows:
        if {k.rsplit(".", 1)[0] for k in label_rows} - set(states):
            raise ValueError("labels names a state no option maps")
        labels = tuple(
            (state, tuple(row[""] for row in _status_listed(rows, f"labels.{state}.")))
            for state in states
        )
        if not all(names for _, names in labels):
            raise ValueError("labels gives a mapped state no label")
    else:
        labels = tuple((state, (state,)) for state in states)
    order = tuple(row[""] for row in _status_listed(rows, "order."))
    if sorted(order) != sorted(states):
        raise ValueError("order must list every mapped state once")
    return labels, order


def _parse_status_holds_and_ready(
    rows: Mapping[str, str], states: list[str]
) -> tuple[tuple[str, ...], str]:
    if "hold-states" in rows:
        raise ValueError("hold-states is not a list of states")
    holds = tuple(row[""] for row in _status_listed(rows, "hold-states."))
    if set(holds) - set(states):
        raise ValueError("hold-states names a state no option maps")
    if any(k.startswith("ready-state.") for k in rows):
        raise ValueError("ready-state is not a state")
    ready = rows.get("ready-state") or ""
    if ready and ready not in states:
        raise ValueError("ready-state names a state no option maps")
    return holds or _models.HOLD_STATES, ready or _models.READY_STATE


def _issue_status_rows(rows: Mapping[str, str]) -> IssueStatusConfig:
    """`_issue_status_config` of the block's records, keyed below
    `ISSUE_STATUS_KEY`."""
    try:
        field_id = rows.get("field-id") or ""
        if not _is_positive_id(field_id):
            raise ValueError(f"field-id {field_id!r} is not an id")
        options, states = _parse_status_options(rows)
        has_setters = any(
            k == "bot-setters" or k.startswith("bot-setters.") for k in rows
        )
        setters = (
            _status_listed(rows, "bot-setters.", ("id", "login"))
            if has_setters
            else None
        )
        if setters is not None and not all(_is_positive_id(s["id"]) for s in setters):
            raise ValueError("a bot-setters id is not an id")
        labels, order = _parse_status_labels_and_order(rows, states)
        holds, ready = _parse_status_holds_and_ready(rows, states)
    except ValueError as exc:
        return _models.IssueStatusConfig(
            0, (), (), (), f"{_models.ISSUE_STATUS_KEY}: {exc}"
        )
    return _models.IssueStatusConfig(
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
            proc = _gh.run_command(
                [
                    bash,
                    "-c",
                    'LC_ALL=C exec awk -f "$0" "$1"',
                    str(_types.PARSER.with_name("yaml-subset.awk")),
                    str(document),
                ],
                CommandOptions(allowed_executables=(bash,), check=False),
            )
        except (RuntimeError, ValueError, OSError) as exc:
            raise _types.PolicyReadError(
                f"the shared YAML parser failed: {exc}"
            ) from exc
    if proc.returncode != 0:
        raise _types.PolicyReadError(f"the shared YAML parser exited {proc.returncode}")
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


__all__ = (
    "_CONCERN_ANSWERS",
    "_FLOOR_ROWS",
    "_ISSUE_STATUS",
    "_PARSE_AS_READER",
    "_SHELL_NAMES",
    "_accept_bash",
    "_concern_values",
    "_is_wsl_relay",
    "_issue_status_config",
    "_issue_status_rows",
    "_merge_names",
    "_path_candidates",
    "_read_concern_values",
    "_reader_lines",
    "_records_below",
    "_shared_bash",
    "floor_paths_in",
    "resolve_bash",
    "yaml_records",
)
