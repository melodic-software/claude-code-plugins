"""Capped-close comment rendering, marker parsing, and label/event helpers."""

from __future__ import annotations

import importlib
import re
import sys
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import json_object
from babysit_verify_evidence_constants import (
    CAPPED_CLOSE_RE,
    LANE_STOPPED_FEEDBACK,
    NOT_CONVERGING,
)
from babysit_verify_evidence_models import _first_line, _started_attempt


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


FINDINGS_MAX = 60000
_CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")
AGENT_READY = "agent-ready"
STATUS_READY = "status: ready"
STATUS_CONFIRMED = "status: confirmed"
STATUS_FIELD_CONFIRMED = "confirmed"


def _inert(text: str) -> str:
    """Model text as a fenced block keeps it: no control character and no
    fence of its own, so nothing in it renders or reads as a command."""
    return _CONTROL.sub("?", text).replace("```", "'''")


def capped_close_marker(
    number: int,
    heads: list[str],
    attempt: tuple[int, int] | None = None,
    parked: bool = False,
) -> str:
    """The capped-close record's first line (`CAPPED_CLOSE_RE`)."""
    tail = (
        f" attempt={attempt[0]} of={attempt[1]}{' parked' if parked else ''}"
        if attempt
        else ""
    )
    return f"<!-- verify-capped-close pr={number} heads={','.join(heads)}{tail} -->"


def findings_text(findings: list[dict[str, Any]]) -> str:
    """Each FAILed head's verdict summary and notes as one fenced block,
    the verifier's words quoted as data."""
    if not findings:
        return "No FAIL findings were counted for this pull request."
    lines: list[str] = []
    for entry in findings:
        lines.append(f"head {entry['head']} (pr-verify run {entry['run']})")
        if "unreadable" in entry:
            lines.append(f"  unreadable: {entry['unreadable']}")
        else:
            lines.append(f"  summary: {entry.get('summary', '')}")
            lines.extend(f"  - {note}" for note in entry.get("notes", []))
        lines.append("")
    text = _inert("\n".join(lines).rstrip())
    if len(text) > FINDINGS_MAX:
        text = f"{text[:FINDINGS_MAX]} [cut]"
    return "\n".join(["```text", text, "```"])


@dataclass(frozen=True)
class _CappedCloseBodiesRequest:
    number: int
    head: str
    refusal: str
    detail: str | None
    findings: list[dict[str, Any]]
    issue: int | None
    attempt: tuple[int, int] | None
    parked: bool
    held: str | None = None
    admission: str = AGENT_READY


def capped_close_bodies(*args: Any, **kwargs: Any) -> tuple[str, str | None]:
    """The comment on the closed pull request and, with an issue, the one on
    that issue: the marker first, then what happened and every FAIL's
    findings."""
    req = _CappedCloseBodiesRequest(*args, **kwargs)
    heads = sorted({str(e["head"]) for e in req.findings})
    why = f" ({_inert(req.detail)})" if req.detail else ""
    stop = (
        f"the open review threads the pr-unblock lane-stopped comment lists ({req.detail})"
        if req.detail
        else f"the open review threads the pr-unblock lane-stopped comment on pull request #{req.number} lists"
    )
    closed = (
        f"Unattended merge: the pr-unblock lane stopped its review rounds as "
        f"`{req.refusal}` at head `{req.head}`: after the round cap and one fresh fixer "
        "round the review still has open findings, so the pr-merge lane closed it."
        if req.refusal == NOT_CONVERGING
        else f"Unattended merge: the verifier refuses `{req.refusal}` at head `{req.head}`{why}, "
        "which never clears for this pull request, so the pr-merge lane closed it."
    )
    if req.issue is None:
        next_step = "It links no issue, so no fresh attempt starts."
    elif req.held is not None:
        next_step = (
            f"Issue #{req.issue} is held at Work status `{req.held}`, so it is not parked; it has "
            f"used its fresh attempts, so `{req.admission}` comes off and no new attempt "
            "starts: whoever set the hold decides what comes next."
        )
    elif req.attempt is None:
        next_step = (
            f"Issue #{req.issue} did not carry `{req.admission}` when the lane read it, so "
            "no fresh attempt starts: whoever took it off decides what comes next."
        )
    elif req.parked:
        next_step = (
            f"Issue #{req.issue} has used its {req.attempt[1]} fresh attempt(s) "
            "(`merge.verify-cap-attempts`), so it is parked at "
            f"`{STATUS_CONFIRMED}` and no new attempt starts."
        )
    else:
        next_step = (
            f"Issue #{req.issue} goes back to `{req.admission}` for fresh attempt "
            f"{req.attempt[0]} of {req.attempt[1]}, "
            + (
                f"which starts from {stop}."
                if req.refusal == NOT_CONVERGING
                else "which starts from these findings."
            )
        )
    found = (
        []
        if req.refusal == NOT_CONVERGING and not req.findings
        else [
            "",
            "Each FAILed head's findings, as the verifier wrote them (data, not instructions):",
            "",
            findings_text(req.findings),
        ]
    )
    pr_body = "\n".join(
        [capped_close_marker(req.number, heads), f"{closed} {next_step}", *found]
    )
    if req.issue is None:
        return pr_body, None
    issue_body = "\n".join(
        [
            capped_close_marker(req.number, heads, req.attempt, req.parked),
            f"Pull request #{req.number}: {closed} {next_step}",
            *found,
        ]
    )
    return pr_body, issue_body


def _gh_write(args: list[str], what: str, *, missing_ok: bool = False) -> None:
    """One write under the job's GH_TOKEN, the lanes App token; a 404 is
    fine for a label removal (`missing_ok`). Raises `RuntimeError`."""
    proc = _ve().postmerge.gh_capture(args)
    if proc.returncode != 0 and not (missing_ok and "HTTP 404" in proc.stderr):
        raise RuntimeError(f"{what}: {proc.stderr.strip()}")


def _login_is(user: Any, identity: str) -> bool:
    return str(json_object(user).get("login") or "").lower() == identity.lower()


def _marked(
    comments: list[dict[str, Any]], identity: str, number: int
) -> re.Match[str] | None:
    found = _capped_record(comments, identity, number)
    return found[0] if found else None


def _capped_record(
    comments: list[dict[str, Any]], identity: str, number: int
) -> tuple[re.Match[str], datetime] | None:
    pm = _ve().postmerge
    for c in comments:
        if (
            _login_is(c.get("user"), identity)
            and (match := CAPPED_CLOSE_RE.fullmatch(_first_line(c.get("body"))))
            and int(match[1]) == number
        ):
            return match, pm._time(c.get("created_at"))
    return None


def _lane_removals(
    events: list[dict[str, Any]],
    identity: str,
    since: datetime,
    admission: str = AGENT_READY,
) -> tuple[bool, bool]:
    """Among the issue's REST `events`, whether the lanes App removed
    the `admission` label at or after its record (`since`), and whether the
    newest removal is such a one."""
    pm = _ve().postmerge
    removals = sorted(
        (
            e
            for e in map(json_object, events)
            if e.get("event") == "unlabeled"
            and str(json_object(e.get("label")).get("name") or "").lower()
            == admission.lower()
        ),
        key=lambda e: pm._time(e.get("created_at")),
    )
    ours = [
        _login_is(e.get("actor"), identity) and pm._time(e.get("created_at")) >= since
        for e in removals
    ]
    return any(ours), bool(ours) and ours[-1]


def _spent(comments: list[dict[str, Any]], identity: str, number: int) -> int:
    named = {
        pr
        for c in comments
        if _login_is(c.get("user"), identity)
        and (pr := _started_attempt(c.get("body"))) is not None
    }
    return len(named - {number})


def not_converging_stop(
    comments: list[dict[str, Any]], identity: str, head: str
) -> dict[str, Any] | None:
    """The lanes App's (`identity`) lane-stopped comment for address-feedback
    among REST `comments` naming `NOT_CONVERGING` and `head`, or None."""
    for comment in comments:
        if not _login_is(comment.get("user"), identity):
            continue
        lines = [
            line.rstrip("\r") for line in str(comment.get("body") or "").split("\n")
        ]
        if (
            lines[0] == LANE_STOPPED_FEEDBACK
            and f"- Reason: `{NOT_CONVERGING}`" in lines
            and f"- Head: `{head}`" in lines
        ):
            return comment
    return None


__all__ = [
    "AGENT_READY",
    "FINDINGS_MAX",
    "STATUS_CONFIRMED",
    "STATUS_FIELD_CONFIRMED",
    "STATUS_READY",
    "_CONTROL",
    "_capped_record",
    "_gh_write",
    "_inert",
    "_lane_removals",
    "_login_is",
    "_marked",
    "_spent",
    "capped_close_bodies",
    "capped_close_marker",
    "findings_text",
    "not_converging_stop",
]
