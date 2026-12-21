"""Demotion record lift-content parsing and lift evidence evaluation."""

from __future__ import annotations

import hashlib
import json
import re
from collections import Counter
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import TYPE_CHECKING, Any

if TYPE_CHECKING:
    from babysit_merge_policy_green_main import _GreenMain
import babysit_merge_policy_demotion as _demotion
import babysit_merge_policy_dependabot_files as _dependabot_files
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_green_main as _green_main
import babysit_merge_policy_queue as _queue
import babysit_merge_policy_types as _types
from babysit_util import is_json_object, json_array, json_object

LIFT_BLOCK = re.compile(r"^<!-- lift-content v1 (\{.*\}) -->$")


LIFT_HASH = re.compile(r"^[0-9a-f]{12}$")


LIFT_BLOCK_LIMIT = 40000


CANARY_RUNS = (
    "repos/{}/{}/actions/workflows/post-merge-detect-silent-revert.yml/runs"
    "?head_sha={}&event=push&status=success&per_page=100"
)


RECORD_PULL = re.compile(r"^- Pull request: (?:https://\S+/pull/|#)([1-9][0-9]*)$")


RECORD_CULPRIT = re.compile(r"`([0-9a-f]{40})`")


ACK_PATH = "scripts/silent-revert-acknowledged.txt"


ACK_ROW = re.compile(r"[ \t]*([0-9a-f]{40})(?:[ \t]|$)")


PIN_LINE = re.compile(
    r"^<!-- babysit-merge-pin sha=([0-9a-f]{40})(?: rung=(C2|C3))? -->$"
)


def line_hash(line: bytes) -> str:
    """A deleted line's hash in a lift block: its bytes, without the newline."""
    return hashlib.sha256(line).hexdigest()[:12]


def lift_block(lines: Iterable[tuple[str, bytes]]) -> str | None:
    """The lift block for `(path, line)` deletions, or None when a path is
    empty or holds a control character, or the block passes
    `LIFT_BLOCK_LIMIT`. No line at all is the block of a merge that deleted
    nothing."""
    paths: dict[str, Counter[str]] = {}
    for path, line in lines:
        if not path or any(ord(ch) < 32 for ch in path):
            return None
        paths.setdefault(path, Counter())[line_hash(line)] += 1
    text = json.dumps(
        {"paths": {p: dict(sorted(c.items())) for p, c in sorted(paths.items())}},
        separators=(",", ":"),
        ensure_ascii=True,
    ).replace(">", "\\u003e")
    block = f"<!-- lift-content v1 {text} -->"
    return block if len(block) <= LIFT_BLOCK_LIMIT else None


def read_lift_block(text: Any) -> dict[str, dict[str, int]] | None:
    """The paths of the first well-formed lift block line in `text`, or None."""
    for line in str(text or "").split("\n"):
        match = LIFT_BLOCK.match(line.rstrip("\r"))
        if not match:
            continue
        try:
            paths = json.loads(match[1]).get("paths")
        except (ValueError, AttributeError):
            return None
        if not is_json_object(paths) or not all(
            isinstance(p, str)
            and p
            and is_json_object(c)
            and all(
                LIFT_HASH.fullmatch(h) and type(n) is int and n > 0
                for h, n in c.items()
            )
            for p, c in paths.items()
        ):
            return None
        return paths
    return None


def _line_counts(text: str | None) -> Counter[str]:
    """The hash count of each line of `text`, as git counts lines: a final
    newline ends the last line and adds no empty one. None counts nothing."""
    lines = (text or "").split("\n")
    if lines[-1] == "":
        lines.pop()
    return Counter(line_hash(line.encode("utf-8", "surrogateescape")) for line in lines)


def _content_present(
    owner: str, name: str, paths: dict[str, dict[str, int]], ref: str, base: str
) -> bool:
    """Whether every deleted line a lift block counts is back in its path's
    file at `ref`, as often as it was deleted, over and above the copies the
    file held at `base`, the record's own SHA (the state just after the
    deletion): a copy the deletion left behind, such as a moved line or a
    common one, is no restore. A file missing at `ref` is not present, one
    missing at `base` held nothing; a failed read raises."""
    for path, wanted in paths.items():
        text = _dependabot_files._raw_at(owner, name, path, ref)
        if text is None:
            return False
        have = _line_counts(text)
        left = _line_counts(_dependabot_files._raw_at(owner, name, path, base))
        if any(have[h] < left[h] + n for h, n in wanted.items()):
            return False
    return True


def _canary_green_at(owner: str, name: str, sha: str) -> bool:
    """Whether a canary push run on main at `sha` passed."""
    status, answer = _gh._get(CANARY_RUNS.format(owner, name, sha))
    if status != 200:
        raise _types.PolicyReadError(f"canary runs at {sha}: {status}")
    return any(
        run.get("conclusion") == "success"
        and run.get("event") == "push"
        and run.get("head_sha") == sha
        and run.get("head_branch") == "main"
        and str(
            json_object(run.get("head_repository")).get("full_name") or ""
        ).casefold()
        == f"{owner}/{name}".casefold()
        for run in map(
            json_object,
            json_array(json_object(answer).get("workflow_runs")),
        )
    )


def _acknowledged(owner: str, name: str, ref: str) -> set[str]:
    """The commits `ACK_PATH` at `ref` clears as `scripts/check-silent-revert.sh`'s
    `ack_reason` reads it: each row's first field, a full SHA. A file absent
    at `ref` clears none; a failed read raises."""
    text = _dependabot_files._raw_at(owner, name, ACK_PATH, ref) or ""
    return {m[1] for line in text.split("\n") if (m := ACK_ROW.match(line))}


def _acknowledged_since(
    green: _GreenMain, culprits: set[str], created: datetime
) -> str | None:
    """main's tip when its `ACK_PATH` clears every culprit and main's newest
    commit before `created` cleared none, so each row reached main at or
    after the record; else None. A failed read raises."""
    owner, name, tip = green.owner, green.name, green.main_tip()
    if not culprits <= _acknowledged(owner, name, tip):
        return None
    until = _gh._stamp(created - timedelta(seconds=1))
    commits = json_array(
        green._read(f"repos/{owner}/{name}/commits?sha={tip}&until={until}&per_page=1")
    )
    before = str(json_object(commits[0]).get("sha") or "") if commits else ""
    if not _types.SHA_RE.fullmatch(before):
        raise _types.PolicyReadError(f"main before {until} names no commit")
    return None if culprits & _acknowledged(owner, name, before) else tip


def _filer_bodies(comments: dict[str, Any], identity: str | None) -> list[str]:
    """The bodies of a filer's (`github-actions[bot]` or the agent identity)
    unedited comments among the record's first 100, oldest first; none when
    it has more."""
    if json_object(comments.get("pageInfo")).get("hasNextPage") is not False:
        return []
    filers = {_types.DEMOTION_FILER, str(identity or "").strip().casefold()} - {""}
    return [
        str(comment.get("body") or "")
        for comment in map(json_object, json_array(comments.get("nodes")))
        if _queue.actor_key(comment.get("author")) in filers
        and not comment.get("lastEditedAt")
    ]


LIFT_EVIDENCE = re.compile(r"^<!-- lift-evidence sha=([0-9a-f]{40}) -->$")


def lift_evidence(sha: str) -> str:
    return f"<!-- lift-evidence sha={sha} -->"


@dataclass(frozen=True)
class Lift:
    """A record's lift: its clear time, what proved it, and for content found
    back on main the commit it was found at."""

    at: datetime
    why: str
    evidence: str | None = None


@dataclass(frozen=True)
class _LiftContext:
    sha: str
    signal: str
    created: datetime
    human: Callable[[Any], bool]
    green: _GreenMain
    identity: str | None


def _resolve_lift_block(signal: str, body: str, notes: list[str]) -> tuple[bool, Any]:
    if signal == "read-back":
        return True, None
    block = read_lift_block(body)
    if block is None and signal == "canary":
        block = next((p for n in notes if (p := read_lift_block(n)) is not None), None)
        if block is None:
            return False, None
    return True, block


def _direct_content_lift(
    ctx: _LiftContext, block: Any, notes: list[str]
) -> Lift | None:
    if not block:
        return None
    pinned = next(
        (
            m[1]
            for n in notes
            if (m := LIFT_EVIDENCE.match(n.split("\n", 1)[0].rstrip()))
        ),
        None,
    )
    ref = ctx.green.main_tip()
    if (
        pinned
        and ctx.green.on_main(pinned)
        and (pinned == ctx.sha or ctx.green.ahead(ctx.sha, pinned))
    ):
        ref = pinned
    if _content_present(ctx.green.owner, ctx.green.name, block, ref, ctx.sha):
        return Lift(ctx.created, f"the deleted content is on main at {ref}", ref)
    return None


def _qualifying_reference_merge(
    ctx: _LiftContext, node: dict[str, Any]
) -> tuple[datetime, str, Any] | None:
    pull = json_object(node.get("source"))
    oid = str(json_object(pull.get("mergeCommit")).get("oid") or "")
    expected_repo = f"{ctx.green.owner}/{ctx.green.name}".casefold()
    actor = node.get("actor")
    trusted_actor = ctx.human(actor) or bool(
        ctx.identity and _queue.actor_key(actor) == ctx.identity.strip().casefold()
    )
    if (
        pull.get("__typename") != "PullRequest"
        or not pull.get("merged")
        or "main"
        not in (
            pull.get("baseRefName"),
            json_object(pull.get("stack")).get("baseRefName"),
        )
        or str(
            json_object(pull.get("repository")).get("nameWithOwner") or ""
        ).casefold()
        != expected_repo
        or not _types.SHA_RE.fullmatch(oid)
        or _gh._time(pull.get("mergedAt")) <= ctx.created
        or _gh._time(node.get("referencedAt")) > _gh._time(pull.get("mergedAt"))
        or not trusted_actor
        or (
            ctx.signal == "read-back"
            and not _green_main._read_back_holds(
                pull, ctx.identity, ctx.green.holds_pins()
            )
        )
    ):
        return None
    return _gh._time(pull.get("mergedAt")), oid, pull.get("number")


def _reference_merge_lift(
    ctx: _LiftContext,
    issue_number: Any,
    timeline: dict[str, Any],
    block: Any,
) -> Lift | None:
    if json_object(timeline.get("pageInfo")).get("hasNextPage") is not False:
        raise _types.PolicyReadError(f"issue #{issue_number}: more than 100 references")
    merges = [
        found
        for node in map(json_object, json_array(timeline.get("nodes")))
        if (found := _qualifying_reference_merge(ctx, node)) is not None
    ]
    for merged_at, oid, pr in sorted(merges):
        if not ctx.green.on_main(oid):
            continue
        if ctx.signal == "canary" and not (
            _content_present(ctx.green.owner, ctx.green.name, block, oid, ctx.sha)
            if block
            else _canary_green_at(ctx.green.owner, ctx.green.name, oid)
        ):
            continue
        return Lift(merged_at, f"pull request #{pr} merged at {oid}")
    return None


def _lift(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    identity: str | None,
) -> Lift | None:
    """How a canary, revert or read-back record lifted, or None.

    (1) The record's own condition holds again on main: a canary or revert
    record whose lift block names deleted content, once every counted line is
    in its path's file at main's tip (`_content_present`), or at the commit a
    filer's unedited `lift-evidence` comment names when that commit is on
    main at or after the record's SHA, so a later edit does not re-demote a
    record the lane closed; a canary record whose body's pull request line
    names culprit commits, once main's `ACK_PATH` clears each in a row that
    reached main at or after the record (`_acknowledged_since`); a read-back
    record, once the pull request its body names, merged at the record's SHA,
    reads back (`_read_back_holds`). The record's creation is the clear time.
    (2) A pull request that references the record merges into main after it
    was filed, in this repository, at a merge commit on main's history, the
    reference made no later than the merge by a person with write access or
    the agent identity, and
    the record's own condition holds at that merge commit: a canary record's
    content is in the tree there, or, for a canary record whose block says
    nothing was deleted, a canary push run passed there; that pull request
    reads back, for a read-back record; and nothing more for a revert record,
    whose referencing merge confirms the revert. The earliest such merge is
    the clear time.

    None for any other record, one a non-human edited (its SHA, pull request
    and block come from its body), a canary record with no lift block in its
    body or a filer's unedited comment and no acknowledged culprit, or no such
    evidence; a failed read, or more than 100 references, raises."""
    body = str(issue.get("body") or "").lstrip()
    marker = _demotion.liftable_record(body.split("\n", 1)[0].rstrip())
    if marker is None or _demotion._edits_refusal(issue, human):
        return None
    sha, signal = marker
    created = _gh._time(issue.get("createdAt"))
    culprits = {
        c
        for line in body.split("\n")
        if line.startswith("- Pull request: ")
        for c in RECORD_CULPRIT.findall(line)
    }
    if signal == "canary" and culprits:
        tip = _acknowledged_since(green, culprits, created)
        if tip:
            return Lift(created, f"{ACK_PATH} acknowledges its culprit at {tip}")
    number = (
        next(
            (
                int(m[1])
                for line in body.split("\n")
                if (m := RECORD_PULL.match(line.rstrip()))
            ),
            None,
        )
        if signal == "read-back"
        else None
    )
    import babysit_merge_policy as _policy

    data = json_object(
        _gh._graphql(
            _policy.lift_query(number is not None),
            f"issue #{issue.get('number')} references",
            o=green.owner,
            r=green.name,
            n=issue.get("number"),
            p=number,
        ).get("repository")
    )
    record = json_object(data.get("issue"))
    notes = _filer_bodies(json_object(record.get("comments")), identity)
    valid_block, block = _resolve_lift_block(signal, body, notes)
    if not valid_block:
        return None
    own = json_object(data.get("pullRequest"))
    if (
        number is not None
        and own.get("number") == number
        and json_object(own.get("mergeCommit")).get("oid") == sha
        and _green_main._read_back_holds(own, identity, green.holds_pins())
    ):
        return Lift(created, f"pull request #{number} reads back")
    ctx = _LiftContext(sha, signal, created, human, green, identity)
    direct = _direct_content_lift(ctx, block, notes)
    if direct is not None:
        return direct
    timeline = json_object(record.get("timelineItems"))
    return _reference_merge_lift(ctx, issue.get("number"), timeline, block)


def _lifted_at(
    issue: dict[str, Any],
    human: Callable[[Any], bool],
    green: _GreenMain,
    identity: str | None,
) -> datetime | None:
    """`_lift`'s clear time, or None."""
    lift = _lift(issue, human, green, identity)
    return lift.at if lift else None


__all__ = (
    "ACK_PATH",
    "ACK_ROW",
    "CANARY_RUNS",
    "LIFT_BLOCK",
    "LIFT_BLOCK_LIMIT",
    "LIFT_EVIDENCE",
    "LIFT_HASH",
    "PIN_LINE",
    "RECORD_CULPRIT",
    "RECORD_PULL",
    "Lift",
    "_acknowledged",
    "_acknowledged_since",
    "_canary_green_at",
    "_content_present",
    "_filer_bodies",
    "_lift",
    "_lifted_at",
    "_line_counts",
    "lift_block",
    "lift_evidence",
    "line_hash",
    "read_lift_block",
)
