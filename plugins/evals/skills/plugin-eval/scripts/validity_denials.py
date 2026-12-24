"""Permission denial classification facade and check_denials orchestration.

Python 3.10+, standard library only.
"""

from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any, NamedTuple

from denial_extract import (
    denials,
    graded_call_at,
    in_every_run,
    network_denials,
    probe_denial,
    same_as_clean,
)
from denial_matchers import (
    absent_plugin_search,
    forbidden_denial,
    grader_reads,
    grader_settings,
    input_matches,
    misses_input,
    names_absent,
    order_tools,
    plugin_part,
    read_recovered_denial,
    reads_call,
    recovered_denial,
)
from denial_report import (
    CASE_NAME,
    RunBuckets,
    collect_counts,
    format_excused,
    format_summary_clauses,
    format_warning_clause,
    load_redactor,
    named_calls,
    probe_split,
    root_searches,
    shown_text,
)
from denial_sandbox import (
    Denial,
    allowed_bash_paths,
    finished,
    graded_tools,
    in_memory,
    in_own_transcript,
    in_tool_results,
    own_config_read_denial,
    own_copies,
    own_copy_denial,
    own_data_compound,
    own_data_denial,
    own_data_dir,
    own_input,
    own_memory_denial,
    own_results_denial,
    own_root_search,
    own_transcript_denial,
    sandbox_dir,
)
from validity_case import is_control, is_no_network, is_probe, plural

PASS, WARN, FAIL, UNCHECKED = "PASS", "WARN", "FAIL", "UNCHECKED"

__all__ = [
    "Denial",
    "DenialOptions",
    "absent_plugin_search",
    "allowed_bash_paths",
    "check_denials",
    "denials",
    "finished",
    "forbidden_denial",
    "graded_call_at",
    "graded_tools",
    "grader_reads",
    "grader_settings",
    "in_every_run",
    "in_memory",
    "in_own_transcript",
    "in_tool_results",
    "input_matches",
    "load_redactor",
    "misses_input",
    "named_calls",
    "names_absent",
    "network_denials",
    "order_tools",
    "own_config_read_denial",
    "own_copies",
    "own_copy_denial",
    "own_data_compound",
    "own_data_denial",
    "own_data_dir",
    "own_input",
    "own_memory_denial",
    "own_results_denial",
    "own_root_search",
    "own_transcript_denial",
    "plugin_part",
    "probe_denial",
    "probe_split",
    "read_recovered_denial",
    "reads_call",
    "recovered_denial",
    "root_searches",
    "same_as_clean",
    "sandbox_dir",
    "shown_text",
]


class DenialOptions(NamedTuple):
    plugin_names: Sequence[object] = ()
    flags: frozenset[str] = frozenset()
    scope: list[str] | None = None


@dataclass
class _ClassifyConfig:
    roots: Sequence[str]
    root: str | None
    absent: set[str]
    own_copy_search_warns: bool
    count_unread: bool


def _classify_single(
    run: Any, denial: Denial, denied_ids: set[Any], cfg: _ClassifyConfig
) -> str:
    if own_memory_denial(run, denial):
        return "memory"
    if own_config_read_denial(run, denial):
        return "explored"
    if own_data_denial(run, denial):
        return "plugin_data"
    if own_results_denial(run, denial):
        return "tool_results"
    if own_transcript_denial(run, denial):
        return "transcript"
    if cfg.own_copy_search_warns and own_copy_denial(run, denial, cfg.roots):
        return "searched"
    if absent_plugin_search(run, denial, cfg.absent):
        return "lacked"
    if own_root_search(run, denial):
        return "rooted_search"
    if recovered_denial(run, denial, cfg.roots, denied_ids):
        return "recovered"
    if read_recovered_denial(run, denial, cfg.roots, denied_ids):
        return "read_recovered"
    if forbidden_denial(run, denial, cfg.roots, cfg.root):
        return "forbidden"
    return "remaining"


def _classify_run(
    run: Any, run_denials: list[Denial], cfg: _ClassifyConfig
) -> RunBuckets:
    buckets = RunBuckets()
    denied_ids = {entry[3] for entry in run_denials}
    for denial in run_denials:
        getattr(buckets, _classify_single(run, denial, denied_ids, cfg)).append(denial)
    return buckets


def _probe_cases_for(denied: Sequence[Any], root: str | None) -> list[dict[str, Any]]:
    cases: list[dict[str, Any]] = []
    for run in denied:
        if is_probe(run.case, root) and run.case not in cases:
            cases.append(run.case)
    return cases


def check_denials(
    runs: Sequence[Any],
    roots: Sequence[str],
    root: str | None,
    options: DenialOptions | None = None,
) -> tuple[str, str, list[str], str | None]:
    opts = options or DenialOptions()
    cfg = _ClassifyConfig(
        roots=roots,
        root=root,
        absent={n.lower() for n in opts.plugin_names if isinstance(n, str) and n},
        own_copy_search_warns="own-copy-search-warns" in opts.flags,
        count_unread="count-unread-denials" in opts.flags,
    )
    traced = [r for r in runs if r.trace is not None]
    every = {r: denials(r) for r in traced}
    buckets = {r: _classify_run(r, every[r], cfg) for r in traced}
    network = {r: network_denials(r, {d[3] for d in every[r]}) for r in traced}
    offline = {
        r: network[r]
        if network[r]
        and (
            is_probe(r.case, root)
            or is_control(r.case, root)
            or is_no_network(r.case, root)
        )
        else []
        for r in traced
    }
    online = {r: [] if offline[r] else network[r] for r in traced}
    found = {r: buckets[r].remaining + online[r] for r in traced}
    denied = [r for r in traced if every[r] or network[r]]
    unread = {
        r: found[r]
        if cfg.count_unread
        and found[r]
        and not online[r]
        and not any(grader_reads(r, d, root) for d in every[r])
        else []
        for r in traced
    }
    warned = [
        r
        for r in denied
        if not online[r]
        and (
            not found[r]
            or bool(unread[r])
            or probe_denial(r, found, runs, root)
            or same_as_clean(r, found, runs, roots)
            or in_every_run(r, found, runs, roots)
        )
    ]
    failed = [r for r in denied if r not in warned]
    details = [line for r in denied for line, _, _, _, _, _ in every[r] + network[r]]
    base_summary = "{} in {}".format(
        plural(len(details), "denial"),
        plural(len(denied), "run"),
    )
    counts = collect_counts(denied, warned, buckets, (network, offline, unread))
    summary = format_summary_clauses(base_summary, counts)
    warned_cases = sorted({r.case.get(CASE_NAME) for r in warned}, key=str)
    split = {r: found[r] + offline[r] for r in traced}
    details += [
        probe_split(c, runs, split, root) for c in _probe_cases_for(denied, root)
    ]
    if warned:
        summary += format_warning_clause(
            counts, cfg.own_copy_search_warns, warned_cases
        )
    excused = format_excused(counts)
    if failed:
        reason = "{} in the traces: {}".format(
            plural(sum(len(found[r]) for r in failed), "permission denial"),
            named_calls(
                [(r.arm, d) for r in failed for d in found[r]], load_redactor()
            ),
        )
        if warned:
            reason += " (warnings only, not counted: case {})".format(
                ", ".join(warned_cases)
            )
        if opts.scope is not None and len(traced) == len(runs):
            opts.scope.extend(sorted({str(r.case.get(CASE_NAME)) for r in failed}))
        return FAIL, summary, details, reason + excused
    if warned and len(traced) == len(runs):
        counted_note = (
            f"; counted, no grader reads them: {named_calls(counts.counted, load_redactor())}"
            if counts.counted
            else ""
        )
        return (
            WARN,
            summary,
            details,
            "permission denials in case {}{}{}".format(
                ", ".join(warned_cases), counted_note, excused
            ),
        )
    if len(traced) < len(runs):
        missing = len(runs) - len(traced)
        return (
            UNCHECKED,
            "{}; {} not read".format(
                summary if warned else f"no denial in the {len(traced)} traces read",
                plural(missing, "trace"),
            ),
            details,
            "permission denials unchecked in {} with no readable trace{}".format(
                plural(missing, "run"), excused
            ),
        )
    return (
        PASS,
        "no denied tool call in {}".format(plural(len(traced), "trace")),
        [],
        None,
    )
