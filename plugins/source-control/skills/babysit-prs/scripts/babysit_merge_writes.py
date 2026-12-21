"""Unattended pre-merge writes: queue sweeping, risk comments, escalations, and Dependabot rebase."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Mapping
from datetime import datetime, timedelta
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
import babysit_verify_evidence as verify_evidence
from babysit_merge_constants import (
    MAJOR_ESCALATION_MARKER,
    RISK_ESCALATION_LINE,
    RISK_MARKER,
    STOP_REFUSALS,
    SWEEP,
)
from babysit_util import json_object


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _queued_verify_hold(verifier: verify_evidence.Reader, number: int) -> str | None:
    try:
        return verifier.queued_hold(number)
    except Exception:
        return verify_evidence.UNREADABLE


def _sweep_key(repo: str, branch: str, identity: str, number: int) -> str:
    return f"{repo}|{branch}|{identity.casefold()}|{number}"


def _kept_recently(repo: str, branch: str, identity: str, number: int) -> bool:
    bm = _bm()
    stamp = bm.run_cache.get(SWEEP, _sweep_key(repo, branch, identity, number), None)
    try:
        at = datetime.fromisoformat(stamp)
    except (TypeError, ValueError):
        return False
    return (
        at.tzinfo is not None
        and timedelta(0) <= bm.run_cache.now() - at <= bm.run_cache.MAX_AGE
    )


def _select_sweep_holds(
    repo: str,
    branch: str,
    identity: str,
    number: int,
    inputs: Mapping[str, Any],
) -> tuple[dict[int, str], dict[int, datetime], set[int]]:
    bm = _bm()
    config = inputs.get("config")
    risk = inputs.get("risk")
    queued, _ = bm.postmerge.identity_queue(repo, branch, identity)
    verifier = inputs.get("verify_reader") or (
        bm.verify_evidence.configured_reader(repo, branch, config)
        if inputs.get("authority") == bm.merge_policy.PR_MERGE
        and config is not None
        and config.require_verifier_verdict
        else None
    )
    kept_at: dict[int, datetime] = {}

    def judge(n: int) -> str | None:
        with bm.run_cache.track() as taken:
            began = bm.run_cache.now()
            hold = bm.merge_policy.entry_hold(
                repo,
                n,
                identity,
                self_logins=inputs.get("self_logins") or frozenset(),
                permission=inputs.get("permission"),
                authority=inputs.get("authority"),
            ) or (
                _queued_verify_hold(verifier, n)
                if verifier is not None and n != number
                else None
            )
        if hold == bm.verify_evidence.QUEUE_READS:
            return None
        kept_at[n] = min([began, *taken])
        return hold

    holds = {
        n: hold
        for n in queued
        if (n == number or not _kept_recently(repo, branch, identity, n))
        and (hold := judge(n))
    }
    own = inputs.get("own_refusal") or (
        f"risk:{risk.score.name}"
        if risk is not None and bm.diff_risk.holds(risk)
        else None
    )
    if number in queued and own:
        holds.setdefault(number, own)
    return holds, kept_at, set(holds)


def _sweep_identity_queue(
    repo: str,
    number: int,
    inputs: Mapping[str, Any],
    stopped: bool,
    report: dict[str, Any],
) -> None:
    bm = _bm()
    identity, branch = str(inputs["identity"]), str(inputs["branch"])
    try:
        kept_at: dict[int, datetime] = {}
        if stopped:
            numbers: set[int] | None = None
        else:
            report["holds"], kept_at, numbers = _select_sweep_holds(
                repo, branch, identity, number, inputs
            )
        if numbers is None or numbers:
            unknown = bm.postmerge.dequeue_identity_entries(
                repo, branch, identity, numbers=numbers, dequeued=report["dequeued"]
            )
            if unknown:
                report["errors"].append(
                    f"{unknown} queue entries have an unknown enqueuer"
                )
        for n, at in kept_at.items() if numbers is not None else ():
            if n != number and n not in numbers:
                bm.run_cache.put(
                    SWEEP, _sweep_key(repo, branch, identity, n), at.isoformat()
                )
    except (bm.postmerge.PostMergeReadError, bm.postmerge.PostMergeWriteError) as exc:
        report["errors"].append(f"dequeue: {exc}")


def _write_holding_risk_comment(
    repo: str,
    number: int,
    policy: merge_policy.UnattendedPolicy,
    inputs: Mapping[str, Any],
    report: dict[str, Any],
) -> None:
    bm = _bm()
    identity = str(inputs["identity"])
    risk = inputs["risk"]
    config = inputs.get("config")
    head = str(json_object(inputs["pr"].get("head")).get("sha"))
    body = bm.risk_comment_body(risk, head)
    try:
        comments = bm._issue_comments(repo, number, inputs.get("comments"))
        minutes = (
            config.risk_escalation_minutes
            if config is not None
            else bm.merge_policy.RISK_ESCALATION_MINUTES
        )
        prior = bm._newest_marker_comment(comments, identity, RISK_MARKER)
        body, report["wholeReview"] = _whole_review_record(
            repo, policy, body, head, prior
        )
        escalated = f"{body}\n\n{RISK_ESCALATION_LINE}"
        text = bm._normalized((prior or {}).get("body"))
        person = bm.diff_risk.person_reasons(bm.diff_risk.holding(risk))
        if (
            person
            and prior is not None
            and (
                text == bm._normalized(escalated)
                or (
                    text.endswith(RISK_ESCALATION_LINE) and f" at head `{head}`" in text
                )
                or bm._stood_unchanged(prior, body, minutes)
            )
        ):
            escalation = bm.escalate(
                repo,
                number,
                identity,
                escalated,
                RISK_MARKER,
                {**inputs, "comments": comments},
            )
            report["riskComment"] = escalation["comment"]
            report["riskEscalation"] = escalation
        else:
            report["riskComment"] = bm.upsert_marker_comment(
                repo, number, identity, body, comments
            )
        if report["wholeReview"] == {"toggle": True}:
            node_id = str(json_object(inputs.get("pr")).get("node_id") or "")
            report["wholeReview"] = bm.whole_review.toggle(
                node_id,
                human_gated=bm.human_gated_label(repo),
                holds=bm.hold_labels(repo),
            )
    except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
        report["errors"].append(f"reasons comment: {exc}")
    if report.get("wholeReview") is None:
        report.pop("wholeReview", None)


def _write_cleared_risk_comment(
    repo: str,
    number: int,
    inputs: Mapping[str, Any],
    report: dict[str, Any],
) -> None:
    bm = _bm()
    identity = str(inputs["identity"])
    head = str(json_object(inputs["pr"].get("head")).get("sha"))
    prior = bm._newest_marker_comment(inputs["comments"], identity, RISK_MARKER)
    text = bm._normalized((prior or {}).get("body"))
    cleared = bm.whole_review.with_records(
        bm.risk_cleared_body(head), bm.whole_review.record_lines(text)
    )
    if (
        prior is not None
        and f" at head `{head}`" in text
        and text != bm._normalized(cleared)
        and not text.endswith(RISK_ESCALATION_LINE)
    ):
        try:
            report["riskComment"] = bm.upsert_marker_comment(
                repo, number, identity, cleared, inputs["comments"]
            )
        except RuntimeError as exc:
            report["errors"].append(f"reasons comment: {exc}")


def _write_verify_and_major_escalations(
    repo: str,
    number: int,
    policy: merge_policy.UnattendedPolicy,
    inputs: Mapping[str, Any],
    report: dict[str, Any],
) -> None:
    bm = _bm()
    identity, branch = str(inputs["identity"]), str(inputs["branch"])
    config = inputs.get("config")
    verify = json_object((policy.details or {}).get("verify"))
    if verify.get("needsHuman") is True:
        try:
            report["escalation"] = bm.escalate_verify(
                repo, number, identity, str(verify.get("refusal")), inputs
            )
        except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
            report["errors"].append(f"escalation: {exc}")
    if verify.get("refusal") in bm.verify_evidence.VERIFY_FINAL and config is not None:
        try:
            report["cappedClose"] = bm.close_capped(
                repo, number, identity, branch, config, inputs
            )
        except (
            RuntimeError,
            ValueError,
            json.JSONDecodeError,
            bm.postmerge.PostMergeReadError,
        ) as exc:
            report["errors"].append(f"capped close: {exc}")
    held = f"{bm.merge_policy.MAJOR_HELD}:"
    eligibility = str(
        json_object((policy.details or {}).get("eligibility")).get("reason") or ""
    )
    if eligibility.startswith(held):
        try:
            report["majorEscalation"] = bm.escalate(
                repo,
                number,
                identity,
                bm.major_escalation_body(
                    eligibility.removeprefix(held), bm._inputs_head(inputs)
                ),
                MAJOR_ESCALATION_MARKER,
                inputs,
            )
        except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
            report["errors"].append(f"major escalation: {exc}")


def unattended_writes(
    repo: str, number: int, policy: merge_policy.UnattendedPolicy
) -> dict[str, Any]:
    """The writes that come before any merge decision, under `--merge` only.

    A stop refusal (kill switch, post-merge, rung off) dequeues every entry
    the identity enqueued; otherwise each queued identity entry carrying a
    hold (D3) leaves the queue, as does this pull request's own entry when
    this run refused it for itself (`own_refusal`) or its score holds it
    (`risk:<score>`). Then the reasons comment for an eligible
    pull request its score holds, on a path not stopped, escalated (`escalate`)
    when a holding reason is one only a person clears
    (`diff_risk.person_reasons`) and the comment read before this run
    already says the same and has for `merge.risk-escalation-minutes`
    (`_stood_unchanged`), the comment first rewritten to end with
    `RISK_ESCALATION_LINE` (once); once the score no longer holds it, a refusal
    comment naming the head becomes `risk_cleared_body`; and the escalation
    (`escalate_verify`) for a verifier refusal that needs a human, or for a
    Dependabot update held under `merge.dependabot.majors: hold`, keyed on the
    eligibility reason. Nothing is written before
    the identity and the credential chokepoint passed (`inputs["identity"]`)."""
    bm = _bm()
    inputs = policy.inputs or {}
    identity, branch = inputs.get("identity"), inputs.get("branch")
    report: dict[str, Any] = {"dequeued": [], "holds": {}, "errors": []}
    if not identity or not branch:
        return report
    stopped = (policy.reason or "").startswith(STOP_REFUSALS)
    risk = inputs.get("risk")
    config = inputs.get("config")
    _sweep_identity_queue(repo, number, inputs, stopped, report)
    author = json_object(json_object(inputs.get("pr")).get("user")).get("id")
    quiet = stopped or (config is not None and author in config.self_merging_apps)
    if not quiet and risk is not None and bm.diff_risk.holds(risk):
        _write_holding_risk_comment(repo, number, policy, inputs, report)
    elif not quiet and risk is not None and inputs.get("comments") is not None:
        _write_cleared_risk_comment(repo, number, inputs, report)
    if not stopped:
        _write_verify_and_major_escalations(repo, number, policy, inputs, report)
    return report


def _whole_review_record(
    repo: str,
    policy: merge_policy.UnattendedPolicy,
    body: str,
    head: str,
    prior: dict[str, Any] | None,
) -> tuple[str, dict[str, Any] | None]:
    bm = _bm()
    text = bm._normalized((prior or {}).get("body"))
    kept = bm.whole_review.with_records(body, bm.whole_review.record_lines(text))
    inputs = policy.inputs or {}
    pr = json_object(inputs.get("pr"))
    user = json_object(pr.get("user"))
    author = bm.merge_policy.actor_key(
        {"__typename": user.get("type"), "login": user.get("login")}
    )
    adopted = getattr(inputs.get("eligibility"), "adoption", None)
    if (
        (policy.details or {}).get("wholeReviewWanted") is not True
        or (author != str(inputs.get("identity") or "").casefold() and not adopted)
        or text.endswith(RISK_ESCALATION_LINE)
    ):
        return kept, None
    lines, answer = bm.whole_review.request(
        bm.whole_review.WholeReviewTarget(
            repo,
            head,
            str(pr.get("node_id") or ""),
            str(inputs.get("identity") or ""),
        ),
        text,
        bm._now(),
    )
    return bm.whole_review.with_records(body, lines), answer


def request_dependabot_rebase(
    repo: str,
    number: int,
    branch: str,
    inputs_read: dict[str, Any],
    inputs: Mapping[str, Any],
) -> tuple[str, str]:
    """Ask Dependabot to rebase (or recreate) a stale Dependabot head with a
    comment, never `update-branch`, once per base tip
    (`dependabot.rebase_request`); returns the hold and why. Every outcome
    holds: the stale head would fail the queue's merge."""
    bm = _bm()
    tip = str(inputs_read.get("baseTip") or "")
    if not bm.merge_policy.SHA_RE.match(tip):
        inputs_read["rebase"] = "base-tip-unreadable"
        return (
            bm.dependabot.REBASE_HOLD,
            "the base tip is unreadable, so nothing was asked",
        )
    try:
        comments = bm._issue_comments(repo, number, inputs.get("comments"))
        commits = bm.fetch_paginated_api(
            f"repos/{repo}/pulls/{number}/commits?per_page=100", f"#{number} commits"
        )
        hold, body, why = bm.dependabot.rebase_request(
            bm.dependabot.RebaseTarget(repo, branch, tip),
            comments,
            commits,
            lambda ep: bm.gh_json(["api", ep]),
            bm.dependabot.RebaseOptions(
                identities=(str(inputs.get("identity") or ""),),
                conflicting=json_object(inputs.get("pr")).get("mergeable_state")
                == "dirty",
            ),
        )
        if body is None:
            inputs_read["rebase"] = why
            return hold, why
        proc = bm.gh_capture(
            [
                "api",
                "-X",
                "POST",
                f"repos/{repo}/issues/{number}/comments",
                "-f",
                f"body={body}",
            ]
        )
    except (RuntimeError, ValueError, OSError) as exc:
        inputs_read["rebase"] = f"error: {exc}"[:500]
        return bm.dependabot.REBASE_HOLD, f"the request could not be made ({exc})"
    if proc.returncode != 0:
        inputs_read["rebase"] = f"error: {proc.stderr.strip()}"[:500]
        return bm.dependabot.REBASE_HOLD, (
            f"the request could not be posted ({proc.stderr.strip()})"
        )
    inputs_read["rebase"] = body.split("\n", 1)[0]
    return hold, f"{why}; the new head is enqueued once its checks pass"


__all__ = [
    "_kept_recently",
    "_queued_verify_hold",
    "_sweep_key",
    "_whole_review_record",
    "request_dependabot_rebase",
    "unattended_writes",
]
