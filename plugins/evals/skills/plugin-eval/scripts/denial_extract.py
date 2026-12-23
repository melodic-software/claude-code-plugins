"""Trace denial extraction and cross-run / probe denial matchers.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import json
import re
from collections.abc import Mapping, Sequence
from collections.abc import Set as AbstractSet
from typing import Any

from bash_paths import bash_paths, bash_sequence_reads, glob_root, rooted
from denial_sandbox import (
    BASH_COMMAND,
    BASH_TOOL,
    BLOCK_TYPE,
    DENIAL_ID,
    DENIAL_INPUT,
    GLOB_PATTERN,
    GLOB_TOOL,
    MESSAGE,
    RESULT_USE_ID,
    SKILL_TOOL,
    TARGET_KEYS,
    TOOL_RESULT,
    TOOL_RESULTS_READERS,
    TOOL_USE,
    TRACE_DENIALS,
    USE_ID,
    USE_INPUT,
    USE_NAME,
    Denial,
)
from validity_case import (
    CASE_GRADER_DEFS,
    CONFIG_TOOL,
    CONTENT,
    FIRE_GRADER_TYPE,
    GRADER_CONFIG,
    GRADER_TYPE,
    LINE_TYPE,
    TRACE_RESULT,
    as_dict,
    as_list,
    graded_call_made,
    grader_input_match,
    inside,
    is_denial,
    is_number,
    is_probe,
    result_text,
    skill_graders,
    trace_lines,
)

ARMS = ("with", "without")
RUN_SCORE = "score"
DENIAL_TOOL = "tool_name"
SANDBOX_VIOLATIONS = re.compile(r"<sandbox_violations>(.*?)</sandbox_violations>", re.S)
NETWORK_DENIAL = re.compile(r"^deny network-outbound (\S+)", re.M)


def denials(run: Any) -> list[Denial]:
    calls: dict[Any, tuple[Any, dict[str, Any]]] = {}
    found: dict[Any, tuple[Any, dict[str, Any]] | None] = {}
    for line in trace_lines(run):
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) == TOOL_USE:
                calls[block.get(USE_ID)] = (
                    block.get(USE_NAME),
                    as_dict(block.get(USE_INPUT)),
                )
            elif block.get(BLOCK_TYPE) == TOOL_RESULT and is_denial(block):
                found.setdefault(block.get(RESULT_USE_ID), None)
        if line.get(LINE_TYPE) == TRACE_RESULT:
            for denial in as_list(line.get(TRACE_DENIALS)):
                found[denial.get(DENIAL_ID)] = (
                    denial.get(DENIAL_TOOL),
                    as_dict(denial.get(DENIAL_INPUT)),
                )
    out: list[Denial] = []
    for use_id, call in found.items():
        name, tool_input = call or calls.get(use_id, (None, {}))
        path = next((tool_input[k] for k in TARGET_KEYS if k in tool_input), None)
        target: Any = path if path is not None else next(iter(tool_input.values()), "")
        pattern = tool_input.get(GLOB_PATTERN)
        if name == GLOB_TOOL and isinstance(path, str) and isinstance(pattern, str):
            target = f"{path} {pattern}"
        if name == BASH_TOOL:
            paths = bash_paths(tool_input.get(BASH_COMMAND))
            reads: tuple[str | None, ...] | None = bash_sequence_reads(
                tool_input.get(BASH_COMMAND)
            )
        elif path is None and name == GLOB_TOOL:
            paths = (glob_root(tool_input.get(GLOB_PATTERN)),)
            reads = paths if name in TOOL_RESULTS_READERS else None
        else:
            paths = (path if isinstance(path, str) else None,)
            reads = paths if name in TOOL_RESULTS_READERS else None
        out.append(
            (
                "{}: {} {} ({})".format(
                    run.where, name or "tool", target, run.trace_path
                ),
                paths,
                name,
                use_id,
                (name, json.dumps(target)),
                reads,
            )
        )
    return out


def network_denials(
    run: Any, skip: AbstractSet[Any] | Sequence[Any] = ()
) -> list[Denial]:
    """With-arm Bash tool_results reporting sandbox outbound network denials."""
    if run.arm != "with":
        return []
    bash: set[Any] = set()
    out: list[Denial] = []
    for line in trace_lines(run):
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            use_id = block.get(RESULT_USE_ID)
            if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_NAME) == BASH_TOOL:
                bash.add(block.get(USE_ID))
            elif (
                block.get(BLOCK_TYPE) == TOOL_RESULT
                and use_id in bash
                and use_id not in skip
            ):
                hosts = tuple(
                    dict.fromkeys(
                        host
                        for report in SANDBOX_VIOLATIONS.findall(
                            result_text(block.get(CONTENT))
                        )
                        for host in NETWORK_DENIAL.findall(report)
                    )
                )
                if hosts:
                    out.append(
                        (
                            "{}: Bash network-outbound {} ({})".format(
                                run.where, ", ".join(hosts), run.trace_path
                            ),
                            (None,),
                            BASH_TOOL,
                            use_id,
                            ("network-outbound", hosts),
                            None,
                        )
                    )
    return out


def graded_call_at(run: Any, root: str | None) -> tuple[dict[Any, int], int | None]:
    patterns = [
        grader_input_match(run.case, g, root)
        for g in as_list(run.case.get(CASE_GRADER_DEFS))
        if g.get(GRADER_TYPE) == FIRE_GRADER_TYPE
        and as_dict(g.get(GRADER_CONFIG)).get(CONFIG_TOOL) == SKILL_TOOL
    ]
    at: dict[Any, int] = {}
    first: int | None = None
    for line in trace_lines(run):
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) != TOOL_USE:
                continue
            at[block.get(USE_ID)] = len(at)
            text = json.dumps(as_dict(block.get(USE_INPUT)))
            if first is None and block.get(USE_NAME) == SKILL_TOOL:
                try:
                    if any(p is None or re.search(p, text) for p in patterns):
                        first = at[block.get(USE_ID)]
                except re.error:
                    pass
    return at, first


def same_as_clean(
    run: Any,
    found: Mapping[Any, list[Denial]],
    runs: Sequence[Any],
    roots: Sequence[str],
) -> bool:
    if run.arm == "with" and any(
        inside(path, roots) for _, paths, _, _, _, _ in found[run] for path in paths
    ):
        return False
    siblings = [
        r for r in runs if r.case is run.case and r.arm == run.arm and r is not run
    ]
    if any(r not in found for r in siblings):
        return False
    score = run.row.get(RUN_SCORE)
    clean = [r.row.get(RUN_SCORE) for r in siblings if not found[r]]
    return (
        is_number(score)
        and bool(clean)
        and all(is_number(s) and abs(s - score) < 1e-9 for s in clean)
    )


def in_every_run(
    run: Any,
    found: Mapping[Any, list[Denial]],
    runs: Sequence[Any],
    roots: Sequence[str],
) -> bool:
    case_runs = [r for r in runs if r.case is run.case]
    both_arms = {r.arm for r in case_runs} == set(ARMS)
    if not both_arms or any(r not in found for r in case_runs):
        return False
    if any(
        name in (None, SKILL_TOOL) or any(rooted(p) and inside(p, roots) for p in paths)
        for _, paths, name, _, _, _ in found[run]
    ):
        return False
    held = [{key for _, _, _, _, key, _ in found[r]} for r in case_runs]
    return all(all(key in keys for keys in held) for _, _, _, _, key, _ in found[run])


def probe_denial(
    run: Any,
    found: Mapping[Any, list[Denial]],
    runs: Sequence[Any],
    root: str | None,
) -> bool:
    if not is_probe(run.case, root) or not all(
        name is not None and name != SKILL_TOOL for _, _, name, _, _, _ in found[run]
    ):
        return False
    if graded_call_made(run, root):
        at, first = graded_call_at(run, root)
        return first is not None and all(
            at.get(use_id, -1) > first for _, _, _, use_id, _, _ in found[run]
        )
    if skill_graders(run.case, root)[0]:
        return False
    clean = [
        r
        for r in runs
        if r.case is run.case and r.arm == run.arm and r in found and not found[r]
    ]
    return bool(clean) and not any(graded_call_made(r, root) for r in clean)
