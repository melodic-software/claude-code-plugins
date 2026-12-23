"""Own-sandbox, own-copy, and own-root permission denial classifiers.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import json
import posixpath
import re
import shlex
from collections.abc import Sequence
from pathlib import Path
from typing import Any, Tuple, Union  # noqa: UP035  # Python 3.8 runtime type aliases

from bash_paths import bash_paths
from bash_reads import (
    SHELL_SPLIT,
    UNRESOLVED,
    bash_sequence_reads,
    rooted,
    segment_read_paths,
)
from shell_words import BARE_WORD, REDIRECT, SUBSTITUTION, shell_words
from validity_case import (
    CASE_GRADER_DEFS,
    CONFIG_TOOL,
    CONTENT,
    FIRE_GRADER_TYPE,
    GRADER_CONFIG,
    GRADER_TYPE,
    LINE_TYPE,
    SKILL_TOOL,
    TRACE_RESULT,
    TRACE_RESULT_ERROR,
    as_dict,
    as_list,
    init_line,
    is_denial,
    normcase,
    relative_parts,
    resolve_safe,
    trace_errored,
    trace_lines,
    under,
)

DenialKey = Tuple[Any, Any]  # noqa: UP006  # Python 3.8 runtime type alias
Denial = Tuple[  # noqa: UP006  # Python 3.8 runtime type alias
    str,
    Tuple[Union[str, None], ...],  # noqa: UP006, UP007  # Python 3.8 runtime type alias
    Union[str, None],  # noqa: UP007  # Python 3.8 runtime type alias
    Any,
    DenialKey,
    Union[Tuple[Union[str, None], ...], None],  # noqa: UP006, UP007  # Python 3.8 runtime type alias
]

SANDBOX_PLUGIN_DATA = ("config", "plugins", "data")
SANDBOX_PROJECTS = ("config", "projects")
TOOL_RESULTS_DIR = "tool-results"
TRACE_SESSION = "session_id"
TRANSCRIPT_SUFFIX = ".jsonl"
SUBAGENTS_DIR = "subagents"
TOOL_RESULTS_READERS = ("Read", "Grep", "Glob")
SANDBOX_CONFIG = ("config",)
TRACE_CWD = "cwd"
READ_TOOL = "Read"
BASH_TOOL, BASH_COMMAND = "Bash", "command"
GLOB_TOOL, GLOB_PATTERN = "Glob", "pattern"
TARGET_KEYS = ("file_path", "path")
ECHO = "echo"

RUN_ERROR = "error"
RUN_ABORTED = "aborted"
TRACE_DENIALS = "permission_denials"
DENIAL_ID, DENIAL_INPUT = "tool_use_id", "tool_input"
MESSAGE, BLOCK_TYPE = "message", "type"
TOOL_USE, USE_ID, USE_NAME, USE_INPUT = "tool_use", "id", "name", "input"
TOOL_RESULT, RESULT_USE_ID = "tool_result", "tool_use_id"
TRACE_PLUGINS, LOADED_PATH = "plugins", "path"


def sandbox_dir(run: Any) -> str | None:
    """The run's sandbox (<sandbox> for <sandbox>/out/trace.jsonl), else None."""
    if not run.trace_path:
        return None
    out = resolve_safe(run.trace_path).parent
    return str(out.parent) if out.name == "out" else None


def _sandbox_path(run: Any, parts: Sequence[str]) -> str | None:
    sandbox = sandbox_dir(run)
    return str(Path(sandbox).joinpath(*parts)) if sandbox else None


def own_data_dir(run: Any) -> str | None:
    """The run's own plugin-data directory (<sandbox>/config/plugins/data)."""
    return _sandbox_path(run, SANDBOX_PLUGIN_DATA)


def _climbs(pattern: str) -> bool:
    return ".." in re.split(r"[\\/]", pattern)


def _message_blocks(run: Any) -> list[dict[str, Any]]:
    return [
        block
        for line in trace_lines(run)
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT))
    ]


def _denial_entries(run: Any) -> list[dict[str, Any]]:
    return [
        entry
        for line in trace_lines(run)
        if line.get(LINE_TYPE) == TRACE_RESULT
        for entry in as_list(line.get(TRACE_DENIALS))
    ]


def in_tool_results(path: str | None, projects: str) -> bool:
    parts = relative_parts(path, projects)
    return parts is not None and len(parts) >= 3 and parts[2] == TOOL_RESULTS_DIR


def in_memory(path: str | None, projects: str) -> bool:
    parts = relative_parts(path, projects)
    return parts is not None and len(parts) >= 2 and parts[1] == "memory"


def in_own_transcript(path: str | None, projects: str, session: str) -> bool:
    parts = relative_parts(path, projects)
    if parts is None:
        return False
    return (len(parts) == 2 and parts[1] == session + TRANSCRIPT_SUFFIX) or (
        len(parts) >= 3 and parts[1] == session and parts[2] == SUBAGENTS_DIR
    )


def own_copies(run: Any, roots: Sequence[str]) -> list[str]:
    wanted = {str(resolve_safe(root)) for root in roots}
    return [
        p[LOADED_PATH]
        for p in as_list(init_line(run).get(TRACE_PLUGINS))
        if isinstance(p.get(LOADED_PATH), str)
        and rooted(p[LOADED_PATH])
        and str(resolve_safe(p[LOADED_PATH])) in wanted
    ]


def finished(run: Any) -> bool:
    return (
        run.row.get(RUN_ERROR) is None
        and not run.row.get(RUN_ABORTED)
        and not trace_errored(run)
        and any(
            line.get(LINE_TYPE) == TRACE_RESULT
            and line.get(TRACE_RESULT_ERROR) is False
            for line in trace_lines(run)
        )
    )


def graded_tools(case: dict[str, Any]) -> set[Any]:
    return {
        as_dict(g.get(GRADER_CONFIG)).get(CONFIG_TOOL)
        for g in as_list(case.get(CASE_GRADER_DEFS))
        if g.get(GRADER_TYPE) == FIRE_GRADER_TYPE
    }


def own_input(run: Any, denial: Denial) -> dict[str, Any]:
    use_id = denial[3]
    for entry in _denial_entries(run):
        if entry.get(DENIAL_ID) == use_id:
            return as_dict(entry.get(DENIAL_INPUT))
    for block in reversed(_message_blocks(run)):
        if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_ID) == use_id:
            return as_dict(block.get(USE_INPUT))
    return {}


def recorded_inputs(run: Any, denial: Denial) -> list[dict[str, Any]]:
    """Every copy of the denied call's input the trace holds: its tool_use
    block's and its permission_denials entry's."""
    use_id = denial[3]
    return [
        as_dict(entry.get(DENIAL_INPUT))
        for entry in _denial_entries(run)
        if entry.get(DENIAL_ID) == use_id
    ] + [
        as_dict(block.get(USE_INPUT))
        for block in _message_blocks(run)
        if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_ID) == use_id
    ]


def _denied_use_ids(run: Any) -> set[Any]:
    refused = {
        block.get(RESULT_USE_ID)
        for block in _message_blocks(run)
        if block.get(BLOCK_TYPE) == TOOL_RESULT and is_denial(block)
    }
    return refused | {entry.get(DENIAL_ID) for entry in _denial_entries(run)}


def allowed_bash_paths(run: Any, denied_id: Any) -> set[str]:
    denied = _denied_use_ids(run) | {denied_id}
    paths: set[str] = set()
    for block in _message_blocks(run):
        if (
            block.get(BLOCK_TYPE) == TOOL_USE
            and block.get(USE_NAME) == BASH_TOOL
            and block.get(USE_ID) not in denied
        ):
            command = as_dict(block.get(USE_INPUT)).get(BASH_COMMAND)
            paths |= {p for p in bash_paths(command) if p}
    return paths


def _compound_group_parts(
    groups: dict[int | None, list[tuple[str, bool]]], substitutes: bool
) -> dict[int | None, tuple[list[str], list[str]]] | None:
    parts: dict[int | None, tuple[list[str], list[str]]] = {}
    for key, items in groups.items():
        texts = [text for text, _ in items]
        verb = texts[0] if key is not None and items[0][1] else None
        if (
            verb == ECHO
            and not substitutes
            and not any(c in t for t in texts for c in "<>")
        ):
            continue
        every: list[str] = []
        kept: list[str] = []
        target = False
        for text, lead in items:
            if not REDIRECT.fullmatch(text) and any(
                UNRESOLVED.search(v) for v in SHELL_SPLIT.split(text) if v
            ):
                return None
            every.append(text)
            if lead or target or not BARE_WORD.match(text):
                kept.append(text)
            target = REDIRECT.fullmatch(text) is not None
        parts[key] = (every, kept)
    return parts


def own_data_compound(run: Any, denial: Denial, data: str | None) -> bool:
    if not data or denial[2] != BASH_TOOL:
        return False
    try:
        command = json.loads(denial[4][1])
    except (TypeError, ValueError):
        return False
    words = shell_words(command) if isinstance(command, str) else None
    if not words:
        return False
    groups: dict[int | None, list[tuple[str, bool]]] = {}
    for text, lead, simple in words:
        groups.setdefault(simple, []).append((text, lead))
    if len(groups) < 2:
        return False
    parts = _compound_group_parts(groups, SUBSTITUTION.search(command) is not None)
    if parts is None:
        return False
    paths = {key: bash_paths(shlex.join(every)) for key, (every, _) in parts.items()}
    own = {
        key
        for key, p in paths.items()
        if None not in p and all(under(x, data) for x in p)
    }
    if not own:
        return False
    for key, (every, kept) in parts.items():
        if (
            key not in own
            and None in bash_paths(shlex.join(kept))
            and not (key is None and segment_read_paths(every) == [])
        ):
            return False
    others = {x for p in paths.values() for x in p if x and not under(x, data)}
    return others <= allowed_bash_paths(run, denial[3])


def own_data_denial(run: Any, denial: Denial) -> bool:
    """True when denial is a non-Skill call aimed only under own plugin-data."""
    _, paths, name, _, _, _ = denial
    data = own_data_dir(run)
    return (
        bool(data)
        and name not in (None, SKILL_TOOL)
        and bool(paths)
        and all(under(p, data) for p in paths)
    ) or own_data_compound(run, denial, data)


def own_memory_denial(run: Any, denial: Denial) -> bool:
    """True when a finished without-arm denial targets own project memory."""
    _, paths, name, _, _, _ = denial
    projects = _sandbox_path(run, SANDBOX_PROJECTS)
    if run.arm != "without" or not projects or name in (None, SKILL_TOOL) or not paths:
        return False
    return all(in_memory(p, projects) for p in paths) and finished(run)


def own_config_read_denial(run: Any, denial: Denial) -> bool:
    """True when a finished without-arm denial reads/globs own <sandbox>/config."""
    _, paths, name, _, _, _ = denial
    config = _sandbox_path(run, SANDBOX_CONFIG)
    if run.arm != "without" or not config or not finished(run):
        return False
    tool_input = own_input(run, denial)
    if name in (READ_TOOL, GLOB_TOOL):
        pattern = tool_input.get(GLOB_PATTERN)
        if name == GLOB_TOOL and (
            not isinstance(pattern, str)
            or _climbs(pattern)
            or (rooted(pattern) and tool_input.get(TARGET_KEYS[1]) is not None)
        ):
            return False
        return bool(paths) and all(
            isinstance(p, str) and rooted(p) and resolve_safe(p) == resolve_safe(config)
            for p in paths
        )
    if name != BASH_TOOL:
        return False
    raw_cwd = init_line(run).get(TRACE_CWD)
    cwd = posixpath.normpath(raw_cwd) if isinstance(raw_cwd, str) else None
    reads = bash_sequence_reads(tool_input.get(BASH_COMMAND), cwd=cwd, wide=True)
    return bool(reads) and all(under(p, config) for p in reads)


def own_results_denial(run: Any, denial: Denial) -> bool:
    """True when denial is a read aimed only under own tool-results directory."""
    reads = denial[5]
    projects = _sandbox_path(run, SANDBOX_PROJECTS)
    if not projects or not reads:
        return False
    return all(in_tool_results(p, projects) for p in reads)


def own_transcript_denial(run: Any, denial: Denial) -> bool:
    """True when denial is a read aimed only at the session's own transcript."""
    reads = denial[5]
    projects = _sandbox_path(run, SANDBOX_PROJECTS)
    session = init_line(run).get(TRACE_SESSION)
    if not projects or not reads or not isinstance(session, str) or not session:
        return False
    return all(in_own_transcript(p, projects, session) for p in reads)


def own_copy_denial(run: Any, denial: Denial, roots: Sequence[str]) -> bool:
    _, paths, name, _, _, _ = denial
    if name not in TOOL_RESULTS_READERS or not paths or name in graded_tools(run.case):
        return False
    pattern = own_input(run, denial).get(GLOB_PATTERN)
    if (
        name == GLOB_TOOL
        and isinstance(pattern, str)
        and (rooted(pattern) or _climbs(pattern))
    ):
        return False
    copies = own_copies(run, roots)
    return (
        bool(copies)
        and finished(run)
        and all(any(under(p, c) for c in copies) for p in paths)
    )


def own_root_search(run: Any, denial: Denial) -> bool:
    name, eval_root = denial[2], sandbox_dir(run)
    if run.arm != "without" or name not in ("Grep", GLOB_TOOL) or not eval_root:
        return False
    tool_input = own_input(run, denial)
    path, pattern = tool_input.get("path"), tool_input.get(GLOB_PATTERN)
    if (
        not isinstance(path, str)
        or not rooted(path)
        or "\0" in path
        or not isinstance(pattern, str)
    ):
        return False
    if name == GLOB_TOOL and (rooted(pattern) or _climbs(pattern)):
        return False
    same = normcase(str(resolve_safe(path))) == normcase(eval_root)
    return same and finished(run)
