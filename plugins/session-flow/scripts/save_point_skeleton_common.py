from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path

import claude_cli
from handoff_chain import HOP_FILE_SHAPES
from handoff_fit import REOPEN_PREFIX
from save_point_chain import legacy_chain
from save_point_doc import (
    Doc,
    _ends_opening_ask,
    _parse_prior_rows,
    _posix,
    _trim_blank,
    parse_entries,
)
from save_point_schema import (
    ARCHIVE_TYPE,
    CARRY_SETTLE,
    CARRY_SETTLE_RE,
    CHECKS,
    COPY_LINE,
    CUMULATIVE,
    CUMULATIVE_SLOT,
    DIRECTIVE_TAIL,
    FIRST_HOP_PRIOR,
    LAUNCH_CHECKOUT,
    LAUNCH_COMMAND,
    NEXT_CLOSED,
    NEXT_MAX,
    OPENING_ASK_CAP,
    PRIOR_HEADER,
    PRIOR_SEPARATOR,
    PURPOSE_SKILLS,
    RAIL,
    RESCAN_PREFIX,
    REWRITTEN,
    SECTIONS_14,
    STANDING_THEN,
    TAG_RE,
    UNVERIFIED_PRED_RE,
    _brief_lines,
    _fill,
)


@dataclass(frozen=True)
class SkeletonSpec:
    slug: str
    session_id: str
    date: str
    transcript: str
    target: Path
    pred: Doc | None
    origin: str
    origin_path: str
    pred_transcript: str
    purpose: str | None = None
    settings_file: str | None = None
    launch: tuple[str, ...] = ()
    gone: tuple[str, str] | None = None
    pred_failed: bool = False
    shape: int = 3
    standing: bool = False
    account: str | None = None


@dataclass(frozen=True)
class ResumePromptSpec:
    target: Path
    session_id: str
    origin: str
    origin_path: str
    settings_file: str | None = None
    launch: tuple[str, ...] = ()
    standing: Path | None = None


def _slot(value: str) -> str:
    return f'"{value}"' if re.search(r"\s", value) else value


def _account_line(status_file: str | None) -> str:
    if status_file is None:
        text, reason = claude_cli.auth_status_text()
    else:
        try:
            text, reason = Path(status_file).read_text(encoding="utf-8"), ""
        except (OSError, UnicodeDecodeError) as exc:
            text, reason = None, f"--auth-status unreadable: {type(exc).__name__}"
    return claude_cli.account_line(*claude_cli.org_id_from_status(text, reason))


def _goal_slot_instruction(order: str, edge: str) -> str:
    return (
        "optional: when a goal applies and save-point.md's order rule puts the goal region "
        f"{order} the resume region, the whole goal region as lines: the fixed goal instruction "
        "line, a blank line, the top rail, the condition text, the resume region's Read @ line, "
        f"the bottom rail; {edge}; otherwise delete this line"
    )


def _settle_validate(pred: Doc) -> str:
    return f"(settle: save_point.py validate {pred.basename})"


def _shift_index(body: list[str], index: int) -> int:
    leading = 0
    while leading < len(body) and not body[leading].strip():
        leading += 1
    return index - leading


def _tag_carried(
    body: list[str], default_hop: int, unverified: bool, settle: str
) -> list[str]:
    lines = _trim_blank(body)
    marked = False
    for entry in parse_entries(body):
        if entry.exempt:
            continue
        idx = _shift_index(body, entry.first_index)
        line = lines[idx]
        if line.strip().startswith("Superseded:"):
            continue
        marker = entry.marker
        rest = line[len(marker) :]
        if m := TAG_RE.match(rest):
            tag, rest = m.group(0).rstrip(), rest[m.end() :]
        else:
            tag = f"[h{default_hop}]"
        if unverified and not UNVERIFIED_PRED_RE.match(rest):
            rest = "UNVERIFIED (predecessor failed validation): " + rest
        marked = marked or bool(UNVERIFIED_PRED_RE.match(rest))
        lines[idx] = f"{marker}{tag} {rest}"
    if marked and not any(CARRY_SETTLE_RE.match(line.strip()) for line in lines):
        lines = [CARRY_SETTLE.format(settle=settle), "", *lines]
    return lines


def _splice_new_slot(carried: list[str], slot: str) -> list[str]:
    marker = next(
        (
            i
            for i, line in enumerate(carried)
            if line.strip().startswith("Superseded:")
            and not line.startswith((" ", "\t"))
        ),
        None,
    )
    if marker is None:
        return [*carried, "", slot]
    above = _trim_blank(carried[:marker])
    return [*above, "", slot, "", *carried[marker:]]


def _first_line(body: list[str] | None) -> str:
    for line in body or []:
        if line.strip():
            return line.strip().replace("|", "/")
    return "no Resumption brief section"


def _pred_row(pred: Doc, pred_transcript: str) -> str:
    if pred.shape in (None, 1):
        did_left = f"UNVERIFIED (shape-1 predecessor; brief: {_first_line(pred.section('Resumption brief'))}) (settle: read {pred.basename} § Resumption brief)"
    else:
        this = [line for line in (pred.section("This session") or []) if line.strip()]
        did_left = (
            this[0].strip()
            if this
            else f"UNVERIFIED (predecessor had no This session line) (settle: read {pred.basename})"
        )
    return (
        f"| {pred.frontmatter.get('date', 'unknown')} | {pred.frontmatter.get('session_id', 'unknown')} "
        f"| {pred_transcript} | {did_left} | {pred.basename} |"
    )


def _gone_row(name: str, status: str) -> str:
    return (
        f"| unknown | unknown | unresolved (predecessor {status}) "
        f"| UNVERIFIED (predecessor {status} when this file was written) "
        f"(settle: /session-flow:find-handoff {name}) | {name} |"
    )


def _this_session_lines() -> list[str]:
    return [
        "did: "
        + _fill("did", "what landed this session, past tense, no '|'")
        + " · left: "
        + _fill("left", "what is still open, past tense, no 'next', no '|'"),
        RESCAN_PREFIX
        + _fill(
            "rescan",
            "one line: the constraints re-scan read the lossless on-disk transcript, or 'visible conversation only; a compaction occurred this session, so pre-compaction turns were NOT re-scanned for buried constraints'",
        ),
    ]


def _launch_frontmatter(launch: tuple[str, ...]) -> str:
    json_without_inline_comments = json.dumps(launch).replace(" #", r" \u0023")
    return f"launch: {json_without_inline_comments}"


def _resume_prompt(spec: ResumePromptSpec) -> list[str]:
    read_path = _posix(spec.target)
    if spec.standing is not None:
        read_path = f"{_posix(spec.standing)}{STANDING_THEN}{read_path}"
    settings = f' --settings "{spec.settings_file}"' if spec.settings_file else ""
    instructions = (
        [LAUNCH_CHECKOUT + spec.launch[0], LAUNCH_COMMAND + spec.launch[1]]
        if spec.launch
        else []
    )
    return [
        *instructions,
        _fill(
            "goal-first",
            _goal_slot_instruction(
                "before",
                "end the value with a newline so a blank line follows the region",
            ),
        ),
        COPY_LINE,
        "",
        RAIL,
        f"Read @{read_path}, {DIRECTIVE_TAIL}",
        f"Prior session: {spec.session_id}.",
        f"Handoff origin: {_slot(spec.origin)} {_slot(spec.origin_path)}",
        "Next:",
        _fill(
            "next",
            f"1 to {NEXT_MAX} plain headline lines replacing this line, one per line, no bullets, no blank lines; the last may be 'Then: /<one skill>' at a stage boundary; for a closing handoff write '{NEXT_CLOSED}' on the line above and delete this one",
        ),
        RAIL,
        _fill(
            "goal-after",
            _goal_slot_instruction(
                "after",
                "start the value with a newline so a blank line precedes the region",
            ),
        ),
        "",
        f"{REOPEN_PREFIX}`claude --resume {spec.session_id}{settings}`.",
        _fill(
            "below-rail",
            "optional: the /goal and plugin-reload notes save-point.md prescribes below the bottom rail; recurring /loop, cron and monitor items go under Environment to re-establish, never here; delete this line when none applies",
        ),
    ]


def hop_file_text(
    *, chain_root: str, hop: int, session_id: str, pred: Doc | None
) -> str:
    lines = [
        "---",
        f"type: {ARCHIVE_TYPE}",
        f"chain_root: {chain_root}",
        f"hop: {hop}",
        f"session_id: {session_id}",
    ]
    if pred is not None:
        lines.append(f"moved_from: {pred.basename}")
    lines.append("---")
    if pred is None:
        return "\n".join([*lines, "", "None (first hop): nothing moved."]) + "\n"
    skip = {"Resume prompt"} | (
        {"Original goal"} if pred.shape in HOP_FILE_SHAPES else set()
    )
    for title, start, end in pred.sections:
        if title not in skip:
            lines += ["", f"## {title}", "", *_trim_blank(pred.lines[start + 1 : end])]
    return "\n".join(lines) + "\n"


def _build_shape2_goal(pred: Doc | None, chain: list[str]) -> list[str]:
    pred_goal = pred.section("Original goal") if pred is not None else None
    amended = "**Amended:** " + _fill(
        "amended",
        "'None.' until the goal changes; otherwise a new dated verbatim quote with the prior goal kept above it",
    )
    if pred_goal is None:
        if pred is None:
            goal = [
                "**Goal (verbatim):**",
                _fill(
                    "goal",
                    "the user's goal statement quoted as they wrote it, with the date they stated it; RECONSTRUCTED (and settled with the user) when it was never put in one sentence",
                ),
                "",
                amended,
                "",
                "Opening ask:",
                _fill(
                    "opening-ask",
                    f"the user's opening message this session, verbatim and redacted, at most {OPENING_ASK_CAP} lines, no bullets; the transcript is the full source",
                ),
            ]
        else:
            goal = [
                _fill(
                    "goal",
                    "RECONSTRUCTED from the transcript; settle with the user (the shape-1 predecessor recorded no Original goal)",
                ),
                "",
                amended,
                "",
                f"Opening ask: see {chain[0]} § Original goal (shape-1 root, no verbatim ask recorded)",
            ]
    else:
        kept: list[str] = []
        skip = False
        for line in pred_goal:
            if skip:
                if _ends_opening_ask(line):
                    skip = False
                else:
                    continue
            if line.startswith(("Opening ask:", "**Next action serves it by:**")):
                skip = True
                continue
            kept.append(line.rstrip())
        pointer = f"Opening ask: see {chain[0]} § Original goal"
        if pred is not None and pred.shape in (None, 1):
            pointer += " (shape-1 root, no verbatim ask recorded)"
        goal = [*_trim_blank(kept), "", pointer]
    return [
        *goal,
        "",
        "**Next action serves it by:** "
        + _fill(
            "drift-check",
            "one sentence tying the first remaining action back to the goal; cannot state it → that is drift, say so and route it",
        ),
    ]


def _build_shape2_cumulative(title: str, spec: SkeletonSpec, hop: int) -> list[str]:
    name = CUMULATIVE_SLOT[title]
    if spec.pred is None:
        return [
            _fill(
                name,
                "one [h1]-tagged entry per line ('- [h1] …'), continuation lines indented; 'None.' plus a half-line of reason when nothing applies",
            )
        ]
    pred_body = spec.pred.section(title)
    if pred_body is None:
        lines = [f"None. (shape-1 predecessor had no {title})"]
    else:
        lines = _tag_carried(
            pred_body, hop - 1, spec.pred_failed, _settle_validate(spec.pred)
        )
    slot = _fill(
        f"{name}-new",
        f"optional: write new [h{hop}] entries on this line, above any 'Superseded:' marker (entries below one are read as superseded); move disproved ones under a 'Superseded:' line (never delete), re-tag re-verified ones [h{hop}]; delete this line when nothing changes",
    )
    return _splice_new_slot(lines, slot)


def _build_shape2_frontmatter(spec: SkeletonSpec) -> tuple[list[str], list[str]]:
    previous = (
        spec.pred.basename
        if spec.pred is not None
        else (spec.gone[0] if spec.gone else None)
    )
    if spec.pred is None:
        chain = [*([spec.gone[0]] if spec.gone else []), spec.target.name]
    elif spec.pred.shape in (None, 1):
        chain = legacy_chain(spec.pred) + [spec.target.name]
    else:
        chain = spec.pred.chain + [spec.target.name]
    fm = [
        "---",
        "type: handoff",
        "handoff_shape: 2",
        f"checks: {CHECKS}",
        f"date: {spec.date}",
        f"topic: {spec.slug}",
        f"session_id: {spec.session_id}",
        f"transcript: {spec.transcript}",
        _launch_frontmatter(spec.launch),
    ]
    if previous is not None:
        fm.append(f"previous_handoff: {previous}")
    if spec.gone is not None:
        fm.append(f"previous_status: {spec.gone[1]}")
    fm.append("chain:")
    fm.extend(f"  - {item}" for item in chain)
    fm.append("---")
    return fm, chain


def build_skeleton(spec: SkeletonSpec) -> str:
    fm, chain = _build_shape2_frontmatter(spec)
    hop = len(chain)
    body: list[str] = []

    def section(title: str, lines: list[str]) -> None:
        body.extend(["", f"## {title}", "", *_trim_blank(lines)])

    section("Original goal", _build_shape2_goal(spec.pred, chain))
    for title in SECTIONS_14[1:]:
        if title in CUMULATIVE:
            section(title, _build_shape2_cumulative(title, spec, hop))
        elif title == "Resumption brief":
            section(title, _brief_lines(spec.purpose, REWRITTEN[title][1]))
        else:
            name, instruction = REWRITTEN[title]
            if spec.purpose and title == "Suggested skills":
                instruction += PURPOSE_SKILLS
            section(title, [_fill(name, instruction)])
    section("This session", _this_session_lines())
    if spec.gone is not None:
        section(
            "Prior sessions", [PRIOR_HEADER, PRIOR_SEPARATOR, _gone_row(*spec.gone)]
        )
    elif spec.pred is None:
        section("Prior sessions", [FIRST_HOP_PRIOR])
    else:
        rows = _parse_prior_rows(spec.pred.section("Prior sessions"))
        own_row = _pred_row(spec.pred, spec.pred_transcript)
        section("Prior sessions", [PRIOR_HEADER, PRIOR_SEPARATOR, *rows, own_row])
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
            )
        ),
    )
    return "\n".join(fm + body) + "\n"
