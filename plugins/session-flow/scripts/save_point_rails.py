from __future__ import annotations

import re
import shlex
from collections.abc import Iterator

from handoff_chain import BULLET_RE
from save_point_doc import Doc, Findings, _posix, _same_file
from save_point_schema import (
    ASCII_RAIL_RE,
    COPY_LINE,
    DIRECTIVE_CLAUSE,
    GOAL_CONDITION_MAX,
    GOAL_COPY_LINE,
    NEXT_CLOSED,
    NEXT_MAX,
    PRIOR_SESSION_RE,
    RAIL_RE,
    THEN_RE,
)
from save_point_standing import _check_standing_directive, _directive_paths


def _rail_regions(
    body: list[str], rails: list[int]
) -> Iterator[tuple[list[str], list[str], int]]:
    previous = 0
    for top, bottom in zip(rails[::2], rails[1::2], strict=False):
        yield (
            [line.strip() for line in body[previous:top]],
            body[top + 1 : bottom],
            bottom,
        )
        previous = bottom + 1


def _classify_rail_regions(
    body: list[str], rails: list[int], f: Findings
) -> tuple[list[str] | None, int, list[list[str]]]:
    between: list[str] | None = None
    resume_bottom = 0
    goals: list[list[str]] = []
    for above, region, bottom in _rail_regions(body, rails):
        if any(not line.strip() for line in region):
            f.fail("Resume prompt: blank line between the rails")
        region = [line for line in region if line.strip()]
        if any(line.lstrip().startswith("/goal") for line in region):
            f.fail(
                "Resume prompt: a line between the rails starts with '/goal'; the user types the command, the region holds the condition only"
            )
        if COPY_LINE in above:
            if between is not None:
                f.fail("Resume prompt: more than one resume region")
            between, resume_bottom = region, bottom
        elif GOAL_COPY_LINE in above:
            goals.append(region)
        else:
            f.fail(
                f"Resume prompt: no copy instruction line above a top rail (resume region {COPY_LINE!r}, goal region {GOAL_COPY_LINE!r})"
            )
    return between, resume_bottom, goals


def _check_goal_regions(
    goals: list[list[str]], between: list[str], f: Findings
) -> None:
    if len(goals) > 1:
        f.fail("Resume prompt: more than one goal region")
    for goal in goals:
        size = len("\n".join(goal))
        if size > GOAL_CONDITION_MAX:
            f.fail(
                f"Resume prompt: goal region holds {size} characters (max {GOAL_CONDITION_MAX}); shorten the condition text"
            )
        if len(goal) < 2 or not goal[-1].startswith("Read @"):
            f.fail(
                "Resume prompt: goal region must be condition text ending in the 'Read @' directive line"
            )
        elif between and goal[-1] != between[0]:
            f.fail(
                "Resume prompt: goal region's last line must equal the resume region's 'Read @' directive line"
            )


def _check_directive_line(doc: Doc, directive: str, f: Findings) -> None:
    standing_part, path_part = _directive_paths(directive)
    _check_standing_directive(doc, f, standing_part)
    if "\\" in path_part or not (
        path_part.startswith("/") or re.match(r"^[A-Za-z]:/", path_part)
    ):
        f.fail(
            f"Resume prompt: 'Read @' path must be absolute and forward-slash (got {path_part!r})"
        )
    elif not _same_file(path_part, doc.path):
        if path_part.rsplit("/", 1)[-1] == doc.basename:
            f.warn(
                f"Resume prompt: 'Read @' path {path_part!r} names this file's basename under another directory; this file is {_posix(doc.path)} (relocated chain; emit substitutes the real path)"
            )
        else:
            f.fail(
                f"Resume prompt: 'Read @' path {path_part!r} does not name this file ({_posix(doc.path)})"
            )
    if DIRECTIVE_CLAUSE not in directive:
        f.fail(f"Resume prompt: directive lacks the clause {DIRECTIVE_CLAUSE!r}")


def _check_next_then_lines(headlines: list[str], f: Findings) -> None:
    thens = [i for i, line in enumerate(headlines) if line.startswith("Then:")]
    if len(thens) > 1:
        f.fail("Resume prompt: at most one 'Then: /<skill>' line")
    elif thens and thens[0] != len(headlines) - 1:
        f.fail(
            "Resume prompt: 'Then: /<skill>' must be the last line between the rails"
        )
    for i in thens:
        if not THEN_RE.match(headlines[i]):
            f.fail(
                f"Resume prompt: 'Then:' must name exactly one skill as /<skill> (got {headlines[i]!r})"
            )


def _check_next_block(next_line: str, headlines: list[str], f: Findings) -> None:
    if next_line == NEXT_CLOSED:
        if headlines:
            f.fail(
                f"Resume prompt: {NEXT_CLOSED!r} admits no headline lines (found {len(headlines)})"
            )
        return
    if next_line.strip() != "Next:":
        f.fail(
            f"Resume prompt: 'Next:' must be bare or exactly {NEXT_CLOSED!r} (got {next_line!r})"
        )
        return
    if not headlines:
        f.fail("Resume prompt: 'Next:' needs 1 to 5 headline lines")
    if len(headlines) > NEXT_MAX:
        f.fail(
            f"Resume prompt: 'Next:' has {len(headlines)} headline lines (max {NEXT_MAX})"
        )
    for line in headlines:
        if BULLET_RE.match(line):
            f.fail(
                f"Resume prompt: 'Next:' headline must not be a bullet (got {line!r})"
            )
    _check_next_then_lines(headlines, f)


def _check_resume_headers(between: list[str], session_id: str, f: Findings) -> None:
    pos = 1
    if pos >= len(between) or not (m := PRIOR_SESSION_RE.match(between[pos])):
        f.fail(
            "Resume prompt: 'Prior session: <UUID>.' line missing after the directive"
        )
        return
    if m.group(1).lower() != session_id.lower():
        f.fail(
            f"Resume prompt: 'Prior session:' {m.group(1)} differs from session_id {session_id}"
        )
    pos += 1
    if pos >= len(between) or not between[pos].startswith("Handoff origin: "):
        f.fail("Resume prompt: 'Handoff origin:' line missing after 'Prior session:'")
        return
    try:
        slots = shlex.split(between[pos][len("Handoff origin: ") :], posix=True)
    except ValueError:
        slots = []
    if len(slots) != 2:
        f.fail(
            f"Resume prompt: 'Handoff origin:' must carry exactly two slots (found {len(slots)})"
        )
    pos += 1
    if pos >= len(between) or not between[pos].startswith("Next:"):
        f.fail("Resume prompt: 'Next:' line missing after 'Handoff origin:'")
        return
    _check_next_block(between[pos], between[pos + 1 :], f)


def _check_rails_block(doc: Doc, f: Findings, session_id: str) -> None:
    body = doc.section("Resume prompt")
    if body is None:
        return
    rails = [i for i, line in enumerate(body) if RAIL_RE.match(line.strip())]
    if len(rails) not in (2, 4):
        detail = f"found {len(rails)}"
        ascii_rails = sum(1 for line in body if ASCII_RAIL_RE.match(line.strip()))
        if ascii_rails:
            detail += f", plus {ascii_rails} ASCII rail line(s); rails are U+2500 only"
        f.fail(
            f"Resume prompt: two U+2500 rails (resume region) or four (goal region plus resume region) required ({detail})"
        )
        return
    between, resume_bottom, goals = _classify_rail_regions(body, rails, f)
    if between is None:
        if len(goals) > 1:
            f.fail("Resume prompt: more than one goal region")
        f.fail(
            f"Resume prompt: copy instruction line {COPY_LINE!r} missing above the resume region's top rail"
        )
        return
    _check_goal_regions(goals, between, f)
    if not between or not between[0].startswith("Read @"):
        f.fail(
            "Resume prompt: first line between the resume region's rails must be the 'Read @' directive"
        )
        return
    _check_directive_line(doc, between[0], f)
    _check_resume_headers(between, session_id, f)
    resume_line = f"claude --resume {session_id}"
    if not any(resume_line in line for line in body[resume_bottom + 1 :]):
        f.fail(f"Resume prompt: below-rail line carrying {resume_line!r} missing")
