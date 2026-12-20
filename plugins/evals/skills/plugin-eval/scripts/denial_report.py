"""Redaction and summary/verdict formatting helpers for permission denial checks.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import importlib.util
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Mapping, Sequence

from denial_sandbox import BASH_TOOL, GLOB_PATTERN, Denial, own_input
from validity_case import graded_call_made, plural

CASE_NAME = "name"
DENIED_SHOWN = 10
TARGET_CHARS = 120
REDACT_PY = str(Path(__file__).resolve().parents[3] / "scripts" / "redact.py")
UNPRINTABLE = re.compile(r"[\s\x00-\x1f\x7f-\x9f]+")


def _empty_denials() -> list[Denial]:
    return []


@dataclass
class RunBuckets:
    memory: list[Denial] = field(default_factory=_empty_denials)
    explored: list[Denial] = field(default_factory=_empty_denials)
    plugin_data: list[Denial] = field(default_factory=_empty_denials)
    tool_results: list[Denial] = field(default_factory=_empty_denials)
    transcript: list[Denial] = field(default_factory=_empty_denials)
    searched: list[Denial] = field(default_factory=_empty_denials)
    lacked: list[Denial] = field(default_factory=_empty_denials)
    rooted_search: list[Denial] = field(default_factory=_empty_denials)
    recovered: list[Denial] = field(default_factory=_empty_denials)
    read_recovered: list[Denial] = field(default_factory=_empty_denials)
    forbidden: list[Denial] = field(default_factory=_empty_denials)
    remaining: list[Denial] = field(default_factory=_empty_denials)


@dataclass
class DenialCounts:
    blocked: int
    hosts: list[str]
    unplugged: int
    set_aside: int
    remembered: int
    looked: int
    read_back: int
    read_own: int
    self_search: int
    missing_search: int
    root_search: list[tuple[Any, Denial]]
    rerun: int
    reread: int
    graded_fail: int
    counted: list[tuple[str, Denial]]
    own_copy: list[tuple[str, Denial]]


def load_redactor(path: str = REDACT_PY) -> Any:
    try:
        spec = importlib.util.spec_from_file_location("plugin_eval_redact", path)
        if spec is None or spec.loader is None:
            return None
        module = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = module
        spec.loader.exec_module(module)
        redactor = module.load_redactor()
        fail_closed = redactor.fail_closed
    except (
        OSError,
        ImportError,
        SyntaxError,
        AttributeError,
        ValueError,
        TypeError,
        KeyError,
        RuntimeError,
    ):
        return None
    finally:
        sys.modules.pop("plugin_eval_redact", None)
    return None if fail_closed else redactor


def shown_text(text: str, redactor: Any) -> str:
    if redactor is None:
        return ""
    cleaned = UNPRINTABLE.sub(" ", redactor.redact(text)).strip().replace("`", "'")
    return (
        cleaned[: TARGET_CHARS - 3] + "..." if len(cleaned) > TARGET_CHARS else cleaned
    )


def named_calls(found: Sequence[tuple[str, Denial]], redactor: Any) -> str:
    counts: dict[str, int] = {}
    for arm, d in found:
        name, target = d[4]
        if name == "network-outbound":
            name, target = BASH_TOOL, "network-outbound " + ", ".join(target)
        else:
            target = json.loads(target)
            if not isinstance(target, str):
                target = json.dumps(target, sort_keys=True)
        text = shown_text(target, redactor)
        call = "%s-arm %s" % (arm, name or "tool")
        if text:
            call += " `%s`" % text
        counts[call] = counts.get(call, 0) + 1
    shown = [c if n == 1 else "%s x%d" % (c, n) for c, n in counts.items()]
    if len(shown) > DENIED_SHOWN:
        shown = shown[:DENIED_SHOWN] + ["+%d more" % (len(shown) - DENIED_SHOWN)]
    return ", ".join(shown)


def root_searches(calls: Sequence[tuple[Any, Denial]], redactor: Any) -> str:
    shown: list[str] = []
    for run, d in calls:
        tool_input = own_input(run, d)
        root, pattern = (
            shown_text(tool_input[k], redactor) for k in ("path", GLOB_PATTERN)
        )
        shown.append(
            "%s root `%s` pattern `%s`" % (d[2], root, pattern) if root else str(d[2])
        )
    return ", ".join(shown)


def probe_split(
    case: dict[str, Any],
    runs: Sequence[Any],
    found: Mapping[Any, list[Denial]],
    root: str | None,
) -> str:
    arm = [r for r in runs if r.case is case and r.arm == "with" and r in found]
    denied = [r for r in arm if found[r]]
    clean = [r for r in arm if not found[r]]
    return "  probe case %s: fired in %d of %d denied with-arm runs, %d of %d clean" % (
        case.get(CASE_NAME),
        sum(graded_call_made(r, root) for r in denied),
        len(denied),
        sum(graded_call_made(r, root) for r in clean),
        len(clean),
    )


def collect_counts(
    denied: list[Any],
    warned: list[Any],
    buckets: dict[Any, RunBuckets],
    extras: tuple[
        dict[Any, list[Denial]], dict[Any, list[Denial]], dict[Any, list[Denial]]
    ],
) -> DenialCounts:
    network, offline, unread = extras
    warned_set = set(warned)
    return DenialCounts(
        blocked=sum(len(network[r]) for r in denied),
        hosts=sorted({h for r in denied for d in network[r] for h in d[4][1]}),
        unplugged=sum(len(offline[r]) for r in denied),
        set_aside=sum(len(buckets[r].plugin_data) for r in denied),
        remembered=sum(len(buckets[r].memory) for r in denied),
        looked=sum(len(buckets[r].explored) for r in denied),
        read_back=sum(len(buckets[r].tool_results) for r in denied),
        read_own=sum(len(buckets[r].transcript) for r in denied),
        self_search=sum(len(buckets[r].searched) for r in denied),
        missing_search=sum(len(buckets[r].lacked) for r in denied),
        root_search=[(r, d) for r in denied for d in buckets[r].rooted_search],
        rerun=sum(len(buckets[r].recovered) for r in denied),
        reread=sum(len(buckets[r].read_recovered) for r in denied),
        graded_fail=sum(len(buckets[r].forbidden) for r in denied),
        counted=[(r.arm, d) for r in denied if r in warned_set for d in unread[r]],
        own_copy=[(r.arm, d) for r in denied for d in buckets[r].searched],
    )


def format_summary_clauses(base: str, counts: DenialCounts) -> str:
    clauses = [base]
    if counts.blocked:
        clauses.append(
            "%s, outbound to %s"
            % (
                plural(counts.blocked, "sandbox network denial"),
                ", ".join(counts.hosts),
            )
        )
    before_search = (
        (
            counts.unplugged,
            "%s in an invocation-probe, control or no-network case, not counted",
            "sandbox network denial",
        ),
        (
            counts.set_aside,
            "%s under the run's own plugin-data directory, not counted",
            "denial",
        ),
        (
            counts.remembered,
            "%s under a finished without-arm run's own project memory directory, not counted",
            "denial",
        ),
        (
            counts.looked,
            "%s of a finished without-arm run's own config directory, not counted",
            "denied read",
        ),
        (
            counts.read_back,
            "%s of the session's own tool results, not counted",
            "denied read",
        ),
        (
            counts.read_own,
            "%s of the session's own transcript, not counted",
            "denied read",
        ),
    )
    after_search = (
        (
            counts.rerun,
            "%s whose plugin part a later call ran alone and was allowed, not counted",
            "denied compound Bash call",
        ),
        (
            counts.reread,
            "%s under the plugin directory a later Read of the same path succeeded for, not counted",
            "denied Bash read",
        ),
        (
            counts.graded_fail,
            "%s a failed max-0 tool_used grader of its case forbids, scored as that grader's failure, not counted",
            "denied call",
        ),
    )
    for count, template, noun in before_search:
        if count:
            clauses.append(template % plural(count, noun))
    if counts.self_search:
        noun = (
            "denied read or search"
            if counts.self_search == 1
            else "denied reads or searches"
        )
        clauses.append(
            "%d %s of the run's own plugin copy in a finished run, not counted"
            % (counts.self_search, noun)
        )
    if counts.missing_search:
        noun = "denied search" if counts.missing_search == 1 else "denied searches"
        clauses.append(
            "%d %s for the plugin a finished without-arm run lacks, not counted"
            % (counts.missing_search, noun)
        )
    if counts.root_search:
        n_root = len(counts.root_search)
        noun = "denied search" if n_root == 1 else "denied searches"
        clauses.append(
            "%d %s of a finished without-arm run's own eval root, not counted"
            % (n_root, noun)
        )
    for count, template, noun in after_search:
        if count:
            clauses.append(template % plural(count, noun))
    if counts.counted:
        clauses.append(
            "%s no grader of its case reads, counted in the score"
            " (--count-unread-denials): %s"
            % (
                plural(len(counts.counted), "denied call"),
                named_calls(counts.counted, load_redactor()),
            )
        )
    return "; ".join(clauses)


def format_warning_clause(
    counts: DenialCounts, own_copy_search_warns: bool, warned_cases: list[Any]
) -> str:
    return (
        "; warnings (an invocation probe denied only calls other than Skill, after"
        " its graded Skill call, or holding as every denial-free run of its"
        " should-not-fire case held; or a run scoring the same as its case's"
        " denial-free runs in the same arm with no with-arm denial inside the"
        " plugin; or a run denied only named calls other than Skill that every"
        " run of its case was denied in both arms, none inside the plugin; and"
        " any named call other than Skill aimed only under the run's own"
        " plugin-data directory, or a Read, Grep, Glob or read-only Bash pipeline"
        " aimed only at the session's own tool-results directory%s,%s%s%s%s%s%s%s%s%s which"
        " never counts toward a"
        " FAIL; a run's score was taken under such a denial, so compare it only"
        " with runs denied the same way): %s"
        % (
            " or at the session's own transcript" if counts.read_own else "",
            " or a finished without-arm run's named call other than Skill aimed only"
            " under its own project memory directory,"
            if counts.remembered
            else "",
            " or a finished without-arm run's Read, Glob or read-only Bash command"
            " aimed only at its own config directory,"
            if counts.looked
            else "",
            " or, under --own-copy-search-warns, a Read, Grep or Glob aimed only"
            " at the plugin copy a finished run loaded that no tool_used grader of"
            " its case names,"
            if own_copy_search_warns
            else "",
            " or a finished without-arm run's search naming only the plugin it lacks,"
            if counts.missing_search
            else "",
            " or a finished without-arm run's Grep or Glob whose path is its own"
            " eval root,"
            if counts.root_search
            else "",
            " or a with-arm denied compound Bash call whose plugin part a later"
            " call in its run ran alone and was allowed,"
            if counts.rerun
            else "",
            " or a with-arm denied Bash read under the plugin directory whose path"
            " a later Read in its run succeeded on,"
            if counts.reread
            else "",
            " or a denied call a failed max-0 tool_used grader of its case forbids,"
            if counts.graded_fail
            else "",
            " or a with-arm sandbox network denial in an invocation-probe, control"
            " or no-network case,"
            if counts.unplugged
            else "",
            ", ".join(warned_cases),
        )
    )


def format_excused(counts: DenialCounts) -> str:
    return (
        "; own eval root searches excused: %s"
        % root_searches(counts.root_search, load_redactor())
        if counts.root_search
        else ""
    ) + (
        "; own plugin copy searches warned: %s"
        % named_calls(counts.own_copy, load_redactor())
        if counts.own_copy
        else ""
    )
