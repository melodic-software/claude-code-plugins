from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

from handoff_chain import (
    ARCHIVE_DIR,
    HOP_FILE_SHAPES,
    SHAPES,
    follow,
    hop_file_path,
    standing_rel,
)
from save_point_chain import _chain_position
from save_point_doc import _parse_prior_rows, _section_lines, _stem, _trim_blank
from save_point_entries import (
    _carries,
    _converted_commands,
    _folds,
    _id_specs,
    _next_id,
)
from save_point_schema import (
    ASK_POINTER,
    CHECKS,
    DECISION_TAG_SHAPE,
    DIRECTION_HOPS_KEPT,
    FIRST_HOP_PRIOR,
    FOLD_PREFIX,
    ID_SPECS,
    OPENING_ASK_CAP,
    PRIOR_HEADER,
    PRIOR_ROWS_KEPT,
    PRIOR_SEPARATOR,
    PURPOSE_SKILLS,
    RECURRING_SHAPE,
    REMINDER_SHAPE,
    REMINDERS,
    RETIRED_RULES,
    REWRITE_MARK,
    REWRITTEN,
    RULES,
    S3,
    _brief_lines,
    _fill,
)
from save_point_skeleton_common import (
    ResumePromptSpec,
    SkeletonSpec,
    _gone_row,
    _launch_frontmatter,
    _pred_row,
    _resume_prompt,
    _this_session_lines,
)
from save_point_standing import _dereferenced_goal
from save_point_validate_carry import _retire_pointers


@dataclass(frozen=True)
class Shape3BuildState:
    root: str
    hop: int
    start: int
    hop_rel: str
    carried: bool
    converted: list[str]
    floors: dict[str, int]


def _shape3_frontmatter(spec: SkeletonSpec, state: Shape3BuildState) -> list[str]:
    fm = [
        "---",
        "type: handoff",
        f"handoff_shape: {spec.shape}",
        f"checks: {CHECKS}",
        f"date: {spec.date}",
        f"topic: {spec.slug}",
        f"session_id: {spec.session_id}",
        f"transcript: {spec.transcript}",
        _launch_frontmatter(spec.launch),
    ]
    if spec.pred is not None:
        fm.append(f"previous_handoff: {spec.pred.basename}")
    elif spec.gone is not None:
        fm += [
            f"previous_handoff: {spec.gone[0]}",
            f"previous_status: {spec.gone[1]}",
        ]
    fm += [
        f"chain_root: {state.root}",
        f"hop: {state.hop}",
        f"archive: {ARCHIVE_DIR}/{_stem(state.root)}/",
        f"archive_from: {state.start}",
        *([f"standing_rules: {standing_rel(state.root)}"] if spec.standing else []),
        *(f"{key}: {value}" for key, value in state.floors.items()),
        f"repo: {spec.origin}",
        "---",
    ]
    return fm


def _shape3_goal(spec: SkeletonSpec, state: Shape3BuildState) -> list[str]:
    amended = _fill(
        "amended",
        "'None.' until the owner amends the goal; otherwise the dated verbatim amendment",
    )
    goal_new = _fill(
        "goal-new",
        f"optional: a new dated verbatim owner amendment, or the owner's intent and vision lines when this section lacks them, appended below; the lines above are copied off disk and never rewritten here: an amendment that no longer binds leaves only through the slots' 'retire' list as {{'ref': 'amendment#<i>', 'reason': ...}} (i counts amendment units from the top), which lists it in {state.hop_rel} under '## {S3.retired_entry_sections['Original goal']}'; a unit with any clause still binding stays whole, or that clause is first written as an [R<n>] rule and the unit retired 'codified in [R<n>]'; delete this line when nothing changes",
    )
    if spec.pred is None or spec.pred.section("Original goal") is None:
        goal = [
            "**Goal (verbatim):**",
            _fill(
                "goal",
                "the user's goal statement quoted as they wrote it, with the date they stated it"
                if spec.pred is None
                else "RECONSTRUCTED from the transcript; settle with the user (the shape-1 predecessor recorded no Original goal)",
            ),
            "",
            "**Intent (verbatim):** "
            + _fill(
                "intent",
                "why the work exists, in the owner's words; 'None stated.' when they gave none",
            ),
            "",
            "**Vision (verbatim):** "
            + _fill(
                "vision",
                "where the work heads, in the owner's words; 'None stated.' when they gave none",
            ),
            "",
            "**Amended:** " + amended,
            "",
        ]
        if spec.pred is None:
            return [
                *goal,
                "Opening ask:",
                _fill(
                    "opening-ask",
                    f"the user's opening message this session, verbatim and redacted, at most {OPENING_ASK_CAP} lines, no bullets; the transcript is the full source",
                ),
            ]
        return [
            *goal,
            f"{ASK_POINTER}{state.root} § Original goal (shape-1 root, no verbatim ask recorded)",
        ]
    if state.carried:
        return [*_section_lines(spec.pred, "Original goal"), "", goal_new]
    return [*_dereferenced_goal(spec.pred, state.root), "", goal_new]


def _shape3_trail(spec: SkeletonSpec, state: Shape3BuildState) -> list[str]:
    trail_line = f"one line per change of direction, '- [h<k>] <change> (<cause>)', the cause owner-directed (quoting the owner) or agent-initiated; flag a remaining action that serves no recorded goal or detour as '- [h{state.hop}] DRIFT: <action>'"
    trail_retire = f"; a carried line that no longer bears on the work leaves only through the slots' 'retire' list as {{'ref': '[h<k>]#<i>', 'reason': ...}} (i counts the lines tagged [h<k>]), which lists it in {state.hop_rel} under '## {S3.retired_entry_sections['Direction changes']}'"
    if state.carried:
        if spec.pred is None:
            raise ValueError("carried shape-3 trail requires a predecessor")
        pointer, kept, folded = None, [], False
        held = follow(
            spec.pred.section("Direction changes") or [],
            "Direction changes",
            spec.pred.path.parent,
        )
        for line in _trim_blank(held or []):
            if line.startswith(FOLD_PREFIX):
                pointer = line
            elif _folds(line, state.hop):
                folded = True
            else:
                kept.append(line)
        if folded:
            pointer = f"{FOLD_PREFIX}lines {DIRECTION_HOPS_KEPT} or more hops old are verbatim under '## Direction changes' in the archive file of the hop that folded them, the newest {state.hop_rel}"
        return [
            *([pointer] if pointer else []),
            *_trim_blank(kept),
            "",
            _fill(
                "trail-new",
                f"optional: this hop's lines below the carried ones, {trail_line}{trail_retire}; `new` folds a line out once it is {DIRECTION_HOPS_KEPT} hops old, and the '{FOLD_PREFIX.strip()}' line pointing at the folded lines stays; delete this line when the direction did not change",
            ),
        ]
    if spec.pred is None:
        return [
            _fill(
                "trail",
                f"'- [h1] start: <where the work starts> (<cause>)', then {trail_line}",
            )
        ]
    return [
        _fill(
            "trail",
            f"the chain's direction so far, read from the predecessor and {state.hop_rel}: {trail_line}",
        )
    ]


def _shape3_id_body(
    spec: SkeletonSpec,
    state: Shape3BuildState,
    title: str,
    name: str,
    instruction: str,
) -> list[str]:
    id_spec = next((s for s in ID_SPECS if s != RULES and title in s.sections), None)
    if id_spec == REMINDERS and state.converted:
        carried_lines = state.converted
    elif id_spec is None or not _carries(spec.pred, id_spec):
        return [_fill(name, instruction)]
    else:
        if spec.pred is None:
            raise ValueError("carried shape-3 section requires a predecessor")
        carried_lines = _section_lines(spec.pred, title)
    ref = f"[{id_spec.prefix}<n>]"
    entry_shape = {
        "Q": f"'- {ref} <question>' with its options, a recommendation and what it unblocks",
        "D": f"'- {ref} <decision> (<reason>)', a decision the remaining actions depend on; {DECISION_TAG_SHAPE}",
        "M": f"{REMINDER_SHAPE}",
    }[id_spec.prefix]
    return [
        *carried_lines,
        "",
        _fill(
            f"{name}-new",
            f"optional: new entries below the carried ones, one per line, {entry_shape}, new ids from {id_spec.prefix}{state.floors[id_spec.floor_key]}; a carried entry is copied off disk and keeps its text, or is rewritten in place under its id ending with '{REWRITE_MARK} h{state.hop}: <why>', its prior text staying in {state.hop_rel}; one that no longer bears on the work leaves only through the slots' 'retire' list as {{'ref': '{ref}', 'reason': ...}}, which lists it in {state.hop_rel} under '## {id_spec.retired_heading}'; write 'None.' plus a reason here when that list empties the section; delete this line when nothing changes",
        ),
    ]


def _shape3_rules_and_prefs(
    spec: SkeletonSpec, state: Shape3BuildState
) -> tuple[list[str], list[str]]:
    next_id = state.floors[RULES.floor_key]
    rule_line = f"one per line, '- [R<n>] <the rule's current text, verbatim>', new ids from R{next_id}; a rule binding beyond this chain's goal goes under Standing preferences"
    if state.carried:
        if spec.pred is None:
            raise ValueError("carried shape-3 rules require a predecessor")
        rules = [
            *_section_lines(spec.pred, "Current rules"),
            "",
            _fill(
                "rules-new",
                f"optional: new rules, {rule_line}; a changed rule is rewritten in place under its id, its prior text staying in {state.hop_rel}; one that no longer binds leaves only through the slots' 'retire' list as {{'ref': '[R<n>]', 'reason': ...}}, which lists it in {state.hop_rel} under '## {RETIRED_RULES}'; no rule leaves to meet the size cap; delete this line when nothing changes",
            ),
        ]
    else:
        source = (
            ""
            if spec.pred is None
            else f" (the predecessor's constraints are in {state.hop_rel} § Constraints that must hold)"
        )
        rules = [
            _fill(
                "rules",
                f"every goal-scoped rule in force{source}, {rule_line}; 'None.' plus a reason when none applies",
            )
        ]
    pref_line = f"one per line, '- [R<n>] <the preference, verbatim> (pending promotion: <instruction file>)', ids shared with Current rules; a preference its instruction file already holds leaves only through the slots' 'retire' list as {{'ref': '[R<n>]', 'reason': 'promoted to <instruction file>'}}, which lists it in {state.hop_rel} under '## {RETIRED_RULES}'"
    if state.carried:
        if spec.pred is None:
            raise ValueError("carried shape-3 preferences require a predecessor")
        prefs = [
            *_section_lines(spec.pred, "Standing preferences"),
            "",
            _fill(
                "preferences-new",
                f"optional: new standing preferences, {pref_line}; delete this line when nothing changes",
            ),
        ]
    else:
        prefs = [
            _fill(
                "preferences",
                f"each standing preference not yet in its instruction file, {pref_line}; 'None.' plus a reason when none is pending",
            )
        ]
    return rules, prefs


def _shape3_prior_sessions(spec: SkeletonSpec) -> list[str]:
    if spec.gone is not None:
        return [PRIOR_HEADER, PRIOR_SEPARATOR, _gone_row(*spec.gone)]
    if spec.pred is None:
        return [FIRST_HOP_PRIOR]
    rows = [
        *_parse_prior_rows(spec.pred.section("Prior sessions")),
        _pred_row(spec.pred, spec.pred_transcript),
    ]
    return [PRIOR_HEADER, PRIOR_SEPARATOR, *rows[-PRIOR_ROWS_KEPT:]]


def _shape3_written_sections(
    spec: SkeletonSpec, state: Shape3BuildState
) -> tuple[tuple[str, str, str], ...]:
    hop_rel = state.hop_rel
    floors = state.floors
    return (
        (
            "Completion criteria",
            "criteria",
            "each criterion as an observable goal-state with a met/unmet mark and the command or diff that settles it",
        ),
        (
            "Remaining actions, in order",
            "remaining",
            "every action still to take, numbered and sequenced; an action waiting on someone is marked waiting",
        ),
        (
            "Open questions",
            "open-questions",
            f"one per line, '- [Q<n>] <question>' with its options, a recommendation and what it unblocks, new ids from Q{floors['next_question_id']}; a carried question keeps its id; one that is answered or no longer bears on the work leaves only through the slots' 'retire' list as {{'ref': '[Q<n>]', 'reason': ...}}, which lists it in {hop_rel} under '## {S3.id_spec('Q').retired_heading}'; 'None.' plus a reason when there are none",
        ),
        (
            "Observations",
            "observations",
            f"session-wide observations, summarized, one line each, each claim about code or state dated and a code claim citing its commit (save-point.md, 'Write history, not the present'); detail stays in {hop_rel} or the transcript; no live GitHub state, list its re-read command under Review before you continue",
        ),
        (
            "Pending commands",
            "commands",
            "every command waiting on the user, verbatim; 'None.' plus a reason when none waits",
        ),
        (
            "Reminders",
            "reminders",
            f"one per line, {REMINDER_SHAPE}, new ids from M{floors.get(REMINDERS.floor_key, 1)}; every item that affects a later session: a user-run command gated on a condition, a timed reminder, a point to raise at chain close; one that is done leaves only through the slots' 'retire' list as {{'ref': '[M<n>]', 'reason': ...}}, which lists it in {hop_rel} under '## {REMINDERS.retired_heading}'; 'None.' plus a reason when nothing waits",
        ),
        (
            "Environment to re-establish",
            "environment",
            f"branch and worktree, services, env vars, background tasks and the live task list with literal recreate calls, or a line that there is nothing to recreate; in a session with neither TaskList nor TodoWrite, a line that this session has no task tools, pointing at its workflow-checklist.md or plan when there is one; {RECURRING_SHAPE}",
        ),
        (
            "Decisions in force",
            "decisions",
            f"one per line, '- [D<n>] <decision> (<reason>)', the decisions the remaining actions depend on, a claim about code or state in one dated (save-point.md, 'Write history, not the present'), new ids from D{floors['next_decision_id']}; {DECISION_TAG_SHAPE}; a carried decision keeps its id; one that no longer bears on the work leaves only through the slots' 'retire' list as {{'ref': '[D<n>]', 'reason': ...}}, which lists it in {hop_rel} under '## {S3.id_spec('D').retired_heading}'; settled history stays in the archive",
        ),
        (
            "Suggested skills",
            REWRITTEN["Suggested skills"][0],
            REWRITTEN["Suggested skills"][1] + (PURPOSE_SKILLS if spec.purpose else ""),
        ),
    )


def build_skeleton_3(spec: SkeletonSpec) -> str:
    root, hop, start = _chain_position(spec.pred, spec.target.name)
    hop_rel = hop_file_path(Path(), root, hop, spec.session_id).as_posix()
    carried = spec.pred is not None and spec.pred.shape in HOP_FILE_SHAPES
    converted = (
        _converted_commands(spec.pred, hop, spec.date)
        if REMINDERS in _id_specs(spec.shape)
        else []
    )
    floors = {
        id_spec.floor_key: (
            len(converted) + 1
            if spec.pred is not None
            and spec.pred.shape in HOP_FILE_SHAPES
            and id_spec not in _id_specs(spec.pred.shape)
            else _next_id(spec.pred, id_spec)
        )
        for id_spec in _id_specs(spec.shape)
    }
    state = Shape3BuildState(
        root=root,
        hop=hop,
        start=start,
        hop_rel=hop_rel,
        carried=carried,
        converted=converted,
        floors=floors,
    )
    fm = _shape3_frontmatter(spec, state)
    bodies: dict[str, list[str]] = {}

    def section(title: str, lines: list[str]) -> None:
        bodies[title] = ["", f"## {title}", "", *_trim_blank(lines)]

    section("Original goal", _shape3_goal(spec, state))
    section(
        "Review before you continue",
        [
            *(_retire_pointers(spec.pred) if carried and spec.pred is not None else []),
            _fill(
                "review",
                f"what to read before the next action, tailored to it: each archive section by file and heading (this hop's moved sections are in {hop_rel}), each instruction file a preference points at, and each command that re-reads live state; 'None.' plus a reason when this file suffices",
            ),
        ],
    )
    section("Direction changes", _shape3_trail(spec, state))
    section(
        "Resumption brief",
        _brief_lines(
            spec.purpose,
            "six lines max: when written and against which branch or commit, where the work stands, the single next action and the section that governs it; close with the obligation to read Current rules first",
        ),
    )
    rules, prefs = _shape3_rules_and_prefs(spec, state)
    section("Current rules", rules)
    for title, name, instruction in _shape3_written_sections(spec, state):
        lead = [spec.account] if spec.account and name == "environment" else []
        section(title, [*lead, *_shape3_id_body(spec, state, title, name, instruction)])
    section("This session", _this_session_lines())
    section("Prior sessions", _shape3_prior_sessions(spec))
    section("Standing preferences", prefs)
    section(
        "Resume prompt",
        _resume_prompt(
            ResumePromptSpec(
                target=spec.target,
                session_id=spec.session_id,
                origin=spec.origin,
                origin_path=spec.origin_path,
                settings_file=spec.settings_file,
                launch=spec.launch,
                standing=(
                    spec.target.parent / standing_rel(root) if spec.standing else None
                ),
            )
        ),
    )
    body = [line for title in SHAPES[spec.shape].names for line in bodies[title]]
    return "\n".join(fm + body) + "\n"
