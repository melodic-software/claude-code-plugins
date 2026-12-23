"""Grader, absent-plugin search, and recovery permission denial matchers.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import json
import re
from collections.abc import Sequence
from collections.abc import Set as AbstractSet
from pathlib import Path
from typing import Any, cast

from bash_paths import (
    TRAILING_PIPED,
    command_segments,
    find_terms,
    grep_terms,
    search_words,
    writes_file,
)
from bash_reads import CD, SHELL_SPLIT, bash_sequence_read_parts, rooted
from denial_sandbox import (
    BASH_COMMAND,
    BASH_TOOL,
    BLOCK_TYPE,
    GLOB_PATTERN,
    GLOB_TOOL,
    MESSAGE,
    READ_TOOL,
    RESULT_USE_ID,
    SKILL_TOOL,
    TARGET_KEYS,
    TOOL_RESULT,
    TOOL_USE,
    USE_ID,
    USE_INPUT,
    USE_NAME,
    Denial,
    finished,
    own_input,
    recorded_inputs,
)
from shell_words import SegmentWord
from validity_case import (
    CASE_DIR,
    CASE_GRADER_DEFS,
    CONFIG_INPUT_MATCH,
    CONFIG_MAX,
    CONFIG_TOOL,
    CONTENT,
    FIRE_GRADER_TYPE,
    GRADER_CONFIG,
    GRADER_NAME,
    GRADER_PASSED,
    GRADER_TYPE,
    RESULT_ERROR,
    RUN_GRADERS,
    as_dict,
    as_list,
    grader_input_match,
    inside,
    is_denial,
    read_text,
    resolve_safe,
    trace_lines,
    under,
)

TRAILING = ("ls", "echo", "cat")
SEARCH_TERM_ENDS = "*.^$/"
READ_ONLY_TOOLS = ("Read", "Grep", "Glob", "WebFetch", "WebSearch", "LS")
UNREAD_AIM = "last_message"
JS_ESCAPE = r"\\(?:[bBdDfnrsStvwW]|x[0-9a-fA-F]{2}|u[0-9a-fA-F]{4}|[^A-Za-z0-9])"
JS_ALIKE = re.compile(
    rf"(?:{JS_ESCAPE}"
    rf"|\[(?!\^?\])(?:{JS_ESCAPE}|[^\\\]])+\]"
    r"|\((?:\?(?:[:=!]|<[=!])|(?!\?))"
    r"|[*+?}](?!\+)"
    r"|\{(?!,)"
    r"|[^\\\[({*+?}])*"
)
"""The regex syntax Python and JavaScript read alike on one line of ASCII text.
Left out: backreferences and octal escapes, named and inline-flag groups, \\A and
\\Z, possessive quantifiers, {,n}, [], [^] and a class opening with ]."""
JS_SAFE_INT = 2**53
CUT_TEXT = re.compile(r"\.\.\.\Z|truncated", re.IGNORECASE)


def input_matches(pattern: str | None, encoded: str) -> bool:
    """True when a tool_used grader's input_match matches encoded JSON input."""
    if pattern is None:
        return True
    try:
        return re.search(pattern, encoded) is not None
    except re.error:
        return False


def forbidden_denial(
    run: Any, denial: Denial, roots: Sequence[str], root: str | None
) -> bool:
    _, paths, name, _, _, _ = denial
    if name in (None, SKILL_TOOL):
        return False
    if run.arm == "with" and any(inside(p, roots) for p in paths):
        return False
    results = {g.get(GRADER_NAME): g for g in as_list(run.row.get(RUN_GRADERS))}
    encoded = json.dumps(
        own_input(run, denial), separators=(",", ":"), ensure_ascii=False
    )
    for grader in as_list(run.case.get(CASE_GRADER_DEFS)):
        config = as_dict(grader.get(GRADER_CONFIG))
        if (
            grader.get(GRADER_TYPE) == FIRE_GRADER_TYPE
            and config.get(CONFIG_TOOL) == name
            and config.get(CONFIG_MAX) == 0
            and input_matches(grader_input_match(run.case, grader, root), encoded)
            and as_dict(results.get(grader.get(GRADER_NAME))).get(GRADER_PASSED)
            is False
        ):
            return True
    return False


def grader_settings(
    case: dict[str, Any], grader: dict[str, Any], root: str | None
) -> dict[str, Any] | None:
    """Return grader config dict or parsed frontmatter from graders/<name>.md, the
    latter without input_match, since its YAML quoting is not decoded."""
    config = as_dict(grader.get(GRADER_CONFIG))
    if config:
        return config
    case_dir, name = case.get(CASE_DIR), grader.get(GRADER_NAME)
    if not root or not isinstance(case_dir, str) or not isinstance(name, str):
        return None
    lines = (
        read_text(Path(root, case_dir, "graders", name + ".md")) or ""
    ).splitlines()
    ends = [i for i, line in enumerate(lines) if line.rstrip() == "---"]
    if len(ends) < 2 or ends[0] != 0:
        return None
    fields: dict[str, Any] = {}
    for line in lines[1 : ends[1]]:
        pair = re.match(r"(\w+):\s*(.*?)\s*$", line)
        if pair:
            value = pair.group(2)
            nested = not value or value[0] in "{[|>"
            fields[pair.group(1)] = None if nested else value.strip("'\"")
    fields.pop(CONFIG_INPUT_MATCH, None)
    return fields or None


def order_tools(config: dict[str, Any]) -> list[Any]:
    entries: list[object] = []
    for key in ("before", "after"):
        value: object = config.get(key)
        if isinstance(value, list):
            entries.extend(cast("list[object]", value))
        else:
            entries.append(value)
    return [
        cast("dict[str, Any]", e).get(CONFIG_TOOL) if isinstance(e, dict) else e
        for e in entries
    ]


def _encodes_alike(value: object) -> bool:
    """True when json.dumps and JSON.stringify write `value` alike, in ASCII, and
    none of its text looks cut."""
    if isinstance(value, str):
        return value.isascii() and CUT_TEXT.search(value) is None
    if isinstance(value, dict):
        return all(
            isinstance(k, str) and not k.isdigit() and _encodes_alike(k)
            for k in cast("dict[object, object]", value)
        ) and all(
            _encodes_alike(v) for v in cast("dict[object, object]", value).values()
        )
    if isinstance(value, list):
        return all(_encodes_alike(v) for v in cast("list[object]", value))
    if isinstance(value, int):
        return abs(value) < JS_SAFE_INT
    return value is None


def _strings(value: object) -> list[str]:
    if isinstance(value, str):
        return [value]
    if isinstance(value, dict):
        value = list(cast("dict[object, object]", value).values())
    if isinstance(value, list):
        return [s for v in cast("list[object]", value) for s in _strings(v)]
    return []


def _plain(text: str) -> str:
    """`text` as the shell reads its words: one line, no quotes or backslashes."""
    text = re.sub(r"\\\r?\n", " ", text)
    return re.sub(r"[\"'\\]", "", re.sub(r"[\r\n]+", " ; ", text)).replace("\t", " ")


def _readings(tool_input: dict[str, Any]) -> list[str]:
    """The compact JSON the CLI matches, then each string as written and plain.
    The JSON writes a newline as \\n, which hides a second line's `git` from
    \\bgit, so a guard the CLI's text slips past still reads the call here."""
    encoded = json.dumps(tool_input, separators=(",", ":"), ensure_ascii=False)
    strings = _strings(tool_input)
    plain = [_plain(s) for s in strings]
    quoted = [
        json.dumps({k: _plain(v)}, separators=(",", ":"), ensure_ascii=False)
        for k, v in tool_input.items()
        if isinstance(v, str)
    ]
    return [encoded, *strings, *plain, *quoted]


def misses_input(pattern: object, inputs: Sequence[dict[str, Any]]) -> bool:
    """True only when a tool_used input_match provably matches no copy of a call's
    input. The CLI tests a flagless JavaScript regex against the compact JSON, so
    a pattern or input the two languages may read differently proves nothing."""
    if (
        not isinstance(pattern, str)
        or not pattern.isascii()
        or JS_ALIKE.fullmatch(pattern) is None
        or not inputs
        or not all(i and i == inputs[0] and _encodes_alike(i) for i in inputs)
    ):
        return False
    try:
        found = re.compile(pattern, re.ASCII)
    except (re.error, OverflowError, RecursionError):
        return False
    return not any(found.search(text) for i in inputs for text in _readings(i))


def _lacks_command(name: str, inputs: Sequence[dict[str, Any]]) -> bool:
    commands = [i.get(BASH_COMMAND) for i in inputs]
    return name == BASH_TOOL and not all(
        isinstance(c, str) and c.strip() for c in commands
    )


def reads_call(
    kind: object,
    config: dict[str, Any],
    name: str | None,
    inputs: Sequence[dict[str, Any]] = (),
) -> bool:
    """True unless this one grader provably reads no call of tool `name` whose
    recorded input copies are `inputs`."""
    if kind == FIRE_GRADER_TYPE:
        tool = config.get(CONFIG_TOOL)
        if name is None or not isinstance(tool, str):
            return True
        return tool == name and (
            _lacks_command(name, inputs)
            or not misses_input(config.get(CONFIG_INPUT_MATCH), inputs)
        )
    if kind == "tool_order":
        tools = order_tools(config)
        return (
            name is None
            or name in tools
            or not tools
            or not all(isinstance(t, str) for t in tools)
        )
    if kind in ("regex", "llm"):
        aim = config.get("target" if kind == "regex" else "focus", UNREAD_AIM)
        return aim != UNREAD_AIM
    if kind == "file_exists":
        return name not in READ_ONLY_TOOLS
    return True


def grader_reads(run: Any, denial: Denial, root: str | None) -> bool:
    """True unless no grader of the run's case can read the denied call."""
    inputs = recorded_inputs(run, denial)
    for grader in as_list(run.case.get(CASE_GRADER_DEFS)):
        config = grader_settings(run.case, grader, root)
        if config is None or reads_call(
            grader.get(GRADER_TYPE), config, denial[2], inputs
        ):
            return True
    return False


def names_absent(term: object, absent: AbstractSet[str]) -> bool:
    return isinstance(term, str) and term.strip(SEARCH_TERM_ENDS).lower() in absent


def absent_plugin_search(run: Any, denial: Denial, absent: AbstractSet[str]) -> bool:
    name = denial[2]
    if run.arm != "without" or not absent or not finished(run):
        return False
    tool_input = own_input(run, denial)
    if name == BASH_TOOL:
        words = search_words(tool_input.get(BASH_COMMAND))
        if not words:
            return False
        terms = find_terms(words) if words[0] == "find" else grep_terms(words)
        return bool(terms) and all(names_absent(t, absent) for t in terms)
    if name == "Grep":
        return names_absent(tool_input.get("pattern"), absent)
    if name == GLOB_TOOL:
        pattern = tool_input.get(GLOB_PATTERN)
        if not isinstance(pattern, str):
            return False
        parts = [p for p in pattern.split("/") if p not in ("", "*", "**")]
        return bool(parts) and all(names_absent(p, absent) for p in parts)
    return False


def plugin_part(
    command: object, roots: Sequence[str]
) -> tuple[SegmentWord, ...] | None:
    segments = command_segments(command)
    if not segments or len(segments) < 2:
        return None
    kept: list[tuple[tuple[SegmentWord, ...], bool]] = []
    for words, assigns, expands in segments:
        heads = [words[0]] + [
            words[i] for i in range(1, len(words)) if words[i - 1] is None
        ]
        if (assigns or (words[0] == CD and None not in words)) and not writes_file(
            words
        ):
            continue
        if (
            kept
            and heads[0] in TRAILING
            and all(h in TRAILING_PIPED for h in heads[1:])
            and not writes_file(words)
        ):
            continue
        kept.append((words, expands))
    if (
        len(kept) != 1
        or kept[0][1]
        or not any(
            rooted(piece) and under(piece, root)
            for word in kept[0][0]
            if isinstance(word, str)
            for piece in SHELL_SPLIT.split(word)
            for root in roots
        )
    ):
        return None
    return kept[0][0]


def recovered_denial(
    run: Any, denial: Denial, roots: Sequence[str], denied_ids: AbstractSet[Any]
) -> bool:
    use_id, name = denial[3], denial[2]
    if run.arm != "with" or name != BASH_TOOL:
        return False
    part = plugin_part(own_input(run, denial).get(BASH_COMMAND), roots)
    if part is None:
        return False
    seen = False
    for line in trace_lines(run):
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) != TOOL_USE:
                continue
            if block.get(USE_ID) == use_id:
                seen = True
                continue
            if (
                seen
                and block.get(USE_NAME) == BASH_TOOL
                and block.get(USE_ID) not in denied_ids
            ):
                alone = command_segments(
                    as_dict(block.get(USE_INPUT)).get(BASH_COMMAND)
                )
                if alone and len(alone) == 1 and alone[0][0] == part:
                    return True
    return False


def _later_succeeded_reads(
    run: Any, use_id: Any, denied_ids: AbstractSet[Any]
) -> set[Path]:
    seen = False
    later_reads: dict[str, Path] = {}
    succeeded: set[Path] = set()
    for line in trace_lines(run):
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            btype = block.get(BLOCK_TYPE)
            if btype == TOOL_USE:
                bid = block.get(USE_ID)
                if bid == use_id:
                    seen = True
                elif (
                    seen
                    and block.get(USE_NAME) == READ_TOOL
                    and isinstance(bid, str)
                    and bid not in denied_ids
                ):
                    tool_input = as_dict(block.get(USE_INPUT))
                    raw = next(
                        (
                            tool_input[k]
                            for k in TARGET_KEYS
                            if isinstance(tool_input.get(k), str)
                        ),
                        None,
                    )
                    if raw is not None and rooted(raw) and "\0" not in raw:
                        later_reads[bid] = resolve_safe(raw)
            elif btype == TOOL_RESULT:
                rid = block.get(RESULT_USE_ID)
                if (
                    isinstance(rid, str)
                    and rid in later_reads
                    and block.get(RESULT_ERROR) is not True
                    and not is_denial(block)
                ):
                    succeeded.add(later_reads[rid])
    return succeeded


def read_recovered_denial(
    run: Any, denial: Denial, roots: Sequence[str], denied_ids: AbstractSet[Any]
) -> bool:
    """True when every file of a denied read-only Bash command under the plugin
    was succeeded by a later Read in the same trace."""
    use_id, name = denial[3], denial[2]
    if run.arm != "with" or name != BASH_TOOL or not roots:
        return False
    parsed = bash_sequence_read_parts(own_input(run, denial).get(BASH_COMMAND))
    if parsed is None:
        return False
    all_paths, file_paths = parsed
    if not file_paths or not all(
        any(under(p, root) for root in roots) for p in all_paths
    ):
        return False
    wanted = {resolve_safe(p) for p in file_paths}
    return wanted.issubset(_later_succeeded_reads(run, use_id, denied_ids))
