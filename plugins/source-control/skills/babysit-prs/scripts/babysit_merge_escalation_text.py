"""Comment body renderers and text normalization helpers for merge escalations."""

from __future__ import annotations

from typing import Any

import diff_risk
from babysit_merge_constants import (
    _CONTROL,
    ATTEND_QUEUE_MARKER,
    MAJOR_ESCALATION_MARKER,
    RISK_MARKER,
    SHARED_COPY_ESCALATION_MARKER,
    VERIFY_ESCALATION_MARKER,
)


def _first_line(text: Any) -> str:
    return str(text or "").split("\n", 1)[0].rstrip("\r")


def _floor_held(risk: diff_risk.RiskResult) -> bool:
    """Whether the HIGH floor or a trust gate holds the pull request: a
    `high-path:` reason for a floor or configured path, or a `trust-gate:`
    one. An unsafe path scores HIGH with the floor off, so it is not a floor
    hold."""
    return any(
        r.severity is diff_risk.Risk.HIGH
        and r.code.startswith(("high-", diff_risk.TRUST_GATE_PREFIX))
        and r.code != diff_risk.UNSAFE_PATH_CODE
        for r in risk.reasons
    )


def _marker_lines(text: Any) -> list[str]:
    """The first two lines, where a lane comment carries its markers."""
    return [line.rstrip() for line in str(text or "").split("\n", 2)[:2]]


def _normalized(text: Any) -> str:
    """A comment body as compared for "unchanged": GitHub can return it with
    CRLF endings or trailing whitespace, which must not read as a change."""
    lines = str(text or "").replace("\r\n", "\n").split("\n")
    return "\n".join(line.rstrip() for line in lines).rstrip()


def risk_comment_body(risk: diff_risk.RiskResult, head: str) -> str:
    """The reasons comment: a function of the score, the reasons and the head
    only, so an unchanged assessment renders the same body."""
    wait = (
        "A floor path holds it: a human merges it in person, never an agent or a lane."
        if _floor_held(risk)
        else "This pull request waits for one."
        if diff_risk.person_reasons(diff_risk.holding(risk))
        else "The lanes clear its holding reasons (a size reason holds nothing); "
        "pr-merge judges it again each run."
    )
    lines = [
        RISK_MARKER,
        f"Unattended merge: risk **{risk.score.name}** at head `{head}`. Only LOW, "
        "or MED on class, size and reported review-finding reasons alone, merges "
        f"without a human. {wait}",
        "",
        "```text",
    ]
    for reason in risk.reasons:
        text = f"{reason.severity.name} {reason.code}: {reason.detail}"
        lines.append(_CONTROL.sub("?", text).replace("```", "'''"))
    lines.append("```")
    return "\n".join(lines)


def risk_cleared_body(head: str) -> str:
    """The reasons comment once the head's score no longer holds it: a refusal there later
    renders a different body, so its time starts then, not at the old one."""
    return "\n".join(
        [
            RISK_MARKER,
            f"Unattended merge: no risk reason holds the merge at head `{head}`. "
            "The earlier refusal no longer holds.",
        ]
    )


def verify_escalation_body(refusal: str, head: str) -> str:
    """The needs-human comment for a verifier refusal: a function of the
    refusal and the head only, so a rerun renders the same body."""
    return "\n".join(
        [
            VERIFY_ESCALATION_MARKER,
            f"Unattended merge: the verifier verdict refuses `{refusal}` at head "
            f"`{head}`. That refusal needs a human, who merges in person; the "
            "pr-merge lane will not merge this pull request.",
        ]
    )


def major_escalation_body(majors: str, head: str) -> str:
    """The needs-human comment for a Dependabot major update held under
    `merge.dependabot.majors: hold`: a function of the updates and the head
    only, so a rerun renders the same body."""
    return "\n".join(
        [
            ATTEND_QUEUE_MARKER,
            MAJOR_ESCALATION_MARKER,
            f"Unattended merge: `{majors}` is a major version update, one whose "
            "version cannot be read (`(unreadable)`), or one whose title and "
            f"commit metadata disagree (`(disagree)`), at head `{head}`. This "
            "repository "
            "holds those Dependabot updates for a human "
            "(`merge.dependabot.majors: hold`), whatever the review verdict "
            "says; the pr-merge lane will not merge this pull request.",
        ]
    )


def shared_copy_escalation_body(
    reason: str, sources: list[str], branch: str, merge_base: str, head: str
) -> str:
    """The needs-human comment for a pull request whose carried shared-copy
    canonicals changed on the base: a function of its arguments only, so a
    rerun at the same head renders the same body."""
    names = ", ".join("`" + s.replace("`", "'") + "`" for s in sources)
    return "\n".join(
        [
            SHARED_COPY_ESCALATION_MARKER,
            f"Unattended merge: the shared-library canonical source {names} changed "
            f"on `{branch}` since merge base `{merge_base}`, so the generated "
            f"copies this pull request carries are stale at head `{head}`.",
            "",
            f"Refusal: `{reason}`",
            "",
            "Updating the branch from the base cannot regenerate them, so the "
            "pr-merge lane will not enqueue it. To fix: merge "
            f"`{branch}` into this branch, run `scripts/sync-shared-copies.sh`, "
            "commit the regenerated copies, and push. pr-merge judges the new "
            "head afresh.",
        ]
    )


__all__ = [
    "_first_line",
    "_floor_held",
    "_marker_lines",
    "_normalized",
    "major_escalation_body",
    "risk_cleared_body",
    "risk_comment_body",
    "shared_copy_escalation_body",
    "verify_escalation_body",
]
