#!/usr/bin/env python3
"""Per-PR classification and the fan-out delta engine.

Owns branch-freshness classification, the trust-boundary mutation policy, the
per-PR classifier with its suppressible/unsuppressible worker-dispatch deltas,
the head-ref uniqueness guard, and cadence recommendation.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from typing import Any

from babysit_checks import (
    check_identity_key,
    classify_approval_held_checks,
    classify_checks,
    classify_stuck_checks,
    persisted_check_identity_keys,
)
from babysit_classify import (
    DEFAULT_FEEDBACK_CONFIG,
    FeedbackConfig,
    actor_kind,
    author_login,
    is_self_login,
    normalize_self_logins,
)
from babysit_feedback import collect_feedback, human_stop_from_feedback
from babysit_gh import compare_shows_behind, find_open_prs_for_head_ref
from babysit_review_trigger import (
    DEFAULT_REVIEW_TRIGGER_CONFIG,
    ReviewRequestSignals,
    ReviewTriggerConfig,
    classify_review_request,
    issue_comment_database_id,
    review_gate_state,
    trigger_regex,
)
from babysit_util import (
    is_json_array,
    is_json_object,
    json_array,
    json_object,
    parse_timestamp,
)

ACTIONABLE_MERGE_STATES = {"CLEAN", "HAS_HOOKS"}
HEAD_REF_ALIAS_ERROR_MARKER = "head-ref alias check:"
DEFAULT_MAX_QUIET_RECHECK_SECONDS = 4 * 60 * 60
DEFAULT_STUCK_CHECK_AGE_SECONDS = 30 * 60
ADVISORY_FIX_ROUND_CAP = 100
ADVISORY_ROUND_CLASSES = ("a", "b", "c")


def legacy_check_identity_keys(names: Any) -> set[tuple[str, str, str]]:
    """Key a pre-identity snapshot's display names into the identity tuple shape.

    `LegacyDisplayName` is a type no live rollup entry carries, so a migrated
    name can only ever compare equal to another migrated name: a one-cycle
    display-name comparison, never a false match against a real
    StatusContext/CheckRun identity.
    """
    return {("LegacyDisplayName", str(name), "") for name in json_array(names)}


def advisory_round_composition(record: Any) -> str:
    """Classify one recorded advisory round as `all-c`, `mixed`, or `unknown`.

    `unknown` is the answer for every round recorded before per-finding classes
    were persisted, and for any record whose counts are unreadable. It is not a
    synonym for "no (c) findings": the tripwire treats it as fail-closed.
    """
    if not is_json_object(record):
        return "unknown"
    classes = json_object(record.get("finding_classes"))
    counts: dict[str, int] = {}
    for name in ADVISORY_ROUND_CLASSES:
        value = classes.get(name)
        if not isinstance(value, int) or isinstance(value, bool) or value < 0:
            return "unknown"
        counts[name] = value
    if not sum(counts.values()):
        return "unknown"
    return "all-c" if counts["c"] and not counts["a"] and not counts["b"] else "mixed"


def advisory_round_sequence(record: Any) -> int:
    """The explicit write sequence of one recorded round, 0 when absent."""
    if not is_json_object(record):
        return 0
    value = record.get("sequence")
    if isinstance(value, int) and not isinstance(value, bool) and value > 0:
        return value
    return 0


def ordered_advisory_rounds(rounds: Any) -> list[tuple[str, dict[str, Any]]]:
    """Recorded advisory rounds oldest first, by their explicit write sequence.

    The sequence is the chronology: the ledger serializes with sorted keys, so
    after a reload the mapping order is head-SHA order, and a timestamp can tie
    or be unreadable -- neither survives as write order. Rounds recorded before
    sequences were persisted have only their write-ahead timestamp; they sort
    before every sequenced round, which is when they were written, with equal
    or unreadable timestamps left to the stable sort.
    """

    def order(item: tuple[str, dict[str, Any]]) -> tuple[int, str, int]:
        sequence = advisory_round_sequence(item[1])
        if not sequence:
            return (0, str(item[1].get("recorded_at") or ""), 0)
        return (1, "", sequence)

    records = json_object(rounds)
    return sorted(
        ((str(head), json_object(record)) for head, record in records.items()),
        key=order,
    )


def _advisory_round_summary(entry: tuple[str, dict[str, Any]]) -> dict[str, Any]:
    head, record = entry
    return {"head_sha": head, "composition": advisory_round_composition(record)}


def advisory_non_convergence_tripwire(rounds: Any) -> dict[str, Any]:
    """Evaluate `safety.md`'s second-consecutive-all-(c) tripwire from the ledger.

    The test is over consecutive ADVISORY rounds -- the only rounds the ledger
    records -- and it fails closed on an unclassified predecessor, so a round
    recorded before classification was persisted arms the tripwire rather than
    silently resetting the count.
    """
    ordered = ordered_advisory_rounds(rounds)
    result: dict[str, Any] = {
        "armed": False,
        "latest": _advisory_round_summary(ordered[-1]) if ordered else {},
        "previous": _advisory_round_summary(ordered[-2]) if len(ordered) > 1 else {},
    }
    if len(ordered) < 2:
        return {**result, "basis": "fewer than two recorded advisory rounds"}
    latest = str(result["latest"]["composition"])
    previous = str(result["previous"]["composition"])
    if latest != "all-c":
        return {
            **result,
            "basis": f"the latest advisory round is {latest}, not all-(c)",
        }
    if previous == "all-c":
        basis = "two consecutive all-(c) advisory rounds"
    elif previous == "unknown":
        basis = (
            "the latest advisory round is all-(c) and the round before it is "
            "unclassified; an unclassified predecessor fails closed"
        )
    else:
        return {
            **result,
            "basis": f"the latest advisory round is all-(c) but the round before it is {previous}",
        }
    return {**result, "armed": True, "basis": basis}


@dataclass(frozen=True)
class ClassifyConfig:
    """All identity sets ship empty and every scalar carries its safe default,
    so an unconfigured classifier is dormant on every optional integration and
    fail-closed on every trust boundary.
    """

    allowed_owners: frozenset[str] = field(default_factory=frozenset)
    self_logins: frozenset[str] = field(default_factory=frozenset)
    intended_write_identity: str = ""
    feedback: FeedbackConfig = DEFAULT_FEEDBACK_CONFIG
    review_trigger: ReviewTriggerConfig = DEFAULT_REVIEW_TRIGGER_CONFIG
    max_quiet_recheck_seconds: float = DEFAULT_MAX_QUIET_RECHECK_SECONDS
    stuck_check_age_seconds: float = DEFAULT_STUCK_CHECK_AGE_SECONDS
    advisory_fix_round_cap: int = ADVISORY_FIX_ROUND_CAP


DEFAULT_CLASSIFY_CONFIG = ClassifyConfig()


def _validated_positive_seconds(value: float, flag: str) -> float:
    message = f"{flag} must be a finite number greater than zero"
    try:
        seconds = float(value)
    except (TypeError, ValueError) as error:
        raise ValueError(message) from error
    if not math.isfinite(seconds) or seconds <= 0:
        raise ValueError(message)
    return seconds


def validated_max_quiet_recheck_seconds(value: float) -> float:
    return _validated_positive_seconds(value, "--max-quiet-recheck-seconds")


def validated_stuck_check_age_seconds(value: float) -> float:
    return _validated_positive_seconds(value, "--stuck-check-age-seconds")


def compute_branch_freshness(pr: dict[str, Any]) -> dict[str, Any]:
    """Classify branch staleness from `mergeStateStatus`, with one fallback.

    Pure function: the only I/O this depends on (the base compare, and for a
    behind CLEAN/HAS_HOOKS head the merge-queue rules read) happens once, in
    `view_pr`, and is read here off `pr["_base_compare"]` and
    `pr["_base_merge_queue"]`. This keeps classification network-free and keeps
    `view_pr` the single choke point both the snapshot orchestrator and the
    branch-refresh CLI's revalidation already call, so a live re-check gets the
    same enrichment for free.

    Falls back to the compare-confirmed signal only when the compare proves
    outstanding base commits (`behind_by > 0`, `status` in {behind, diverged})
    and `mergeStateStatus` is BLOCKED, or CLEAN/HAS_HOOKS on a base whose rules
    were read and require no merge queue (a queue tests the PR against the
    latest base itself; an unread answer leaves the head not behind this cycle).
    Every other cause of BLOCKED (a real merge conflict, a pending human review,
    ...) is untouched by this function -- it only ever flips those states to
    "behind"; conflict, human-stop, lease, unique head-ref, and the
    per-source-SHA refresh ledger are all still enforced independently by the
    caller.
    """
    merge_state = str(pr.get("mergeStateStatus") or "").upper()
    mergeable = str(pr.get("mergeable") or "").upper()
    if merge_state == "DIRTY" or mergeable == "CONFLICTING":
        return {"state": "conflicting", "source": "mergeStateStatus"}
    if merge_state == "BEHIND":
        return {"state": "behind", "source": "mergeStateStatus"}
    if merge_state in {"", "UNKNOWN"}:
        return {"state": "unknown", "source": "mergeStateStatus"}
    compare = pr.get("_base_compare")
    if compare_shows_behind(compare) and (
        merge_state == "BLOCKED"
        or (
            merge_state in {"CLEAN", "HAS_HOOKS"}
            and pr.get("_base_merge_queue") is False
        )
    ):
        return {"state": "behind", "source": "compare_api", "compare": compare}
    return {"state": "not_reported_behind", "source": "mergeStateStatus"}


def head_repository_scope(
    pr: dict[str, Any], allowed_owners: frozenset[str]
) -> dict[str, Any]:
    """Resolve the branch-write trust boundary for one PR.

    `allowed_owners` is the caller-supplied allowlist, resolved at decision
    time -- there is no ambient owner configuration to inherit.
    """
    repo = str(pr.get("repo") or "")
    base_owner = repo.split("/", 1)[0].casefold() if "/" in repo else ""
    head_repo = pr.get("headRepository")
    head_repo_name = (
        str(head_repo.get("nameWithOwner") or "") if is_json_object(head_repo) else ""
    )
    head_owner_value = pr.get("headRepositoryOwner")
    head_owner = (
        str(head_owner_value.get("login") or "")
        if is_json_object(head_owner_value)
        else str(head_owner_value or "")
    ).casefold()
    cross_repository = pr.get("isCrossRepository")
    same_repository = (
        bool(head_repo_name) and head_repo_name.casefold() == repo.casefold()
    )
    if same_repository and not head_owner:
        head_owner = base_owner
    configured_owners = {owner.casefold() for owner in allowed_owners}
    base_repo_allowed = base_owner in configured_owners
    base_repo_archived = bool(pr.get("baseRepositoryArchived"))
    review_trigger_allowed = base_repo_allowed and not base_repo_archived
    head_metadata_complete = bool(head_repo_name) and cross_repository in {
        True,
        False,
    }
    branch_write_allowed = (
        review_trigger_allowed
        and head_metadata_complete
        and (
            same_repository
            or (cross_repository is True and head_owner in configured_owners)
        )
    )
    return {
        "base_owner": base_owner,
        "base_repo_allowed": base_repo_allowed,
        "base_repo_archived": base_repo_archived,
        "review_trigger_allowed": review_trigger_allowed,
        "head_repo": head_repo_name,
        "head_owner": head_owner,
        "is_cross_repository": cross_repository,
        "head_metadata_complete": head_metadata_complete,
        "maintainer_can_modify": bool(pr.get("maintainerCanModify")),
        "branch_write_allowed": branch_write_allowed,
    }


def _ledgered_comment_ids(prior: dict[str, Any]) -> set[str]:
    recorded: set[str] = set()
    for history_key in ("request_history", "request_attempt_history"):
        for entry in json_object(prior.get(history_key)).values():
            if is_json_object(entry) and entry.get("comment_id") is not None:
                recorded.add(str(entry["comment_id"]))
    return recorded


def detect_foreign_activity(
    pr: dict[str, Any],
    previous: dict[str, Any] | None,
    config: ClassifyConfig,
) -> dict[str, Any]:
    """Detect same-login activity our mutation ledger never recorded.

    Every mutation this system performs under the operator's login is recorded
    in the mutation ledger before or alongside the act. A trigger-phrase
    comment authored by one of `self_logins` whose comment id appears in no
    ledger history therefore proves a SECOND driver (another session, another
    machine, another tool) is working this PR under the same identity --
    dispatching our own worker on top of it would double-act. Observable only
    through the configured trigger phrase; with no phrase or no self logins
    the arm is dormant.
    """
    recognizer = trigger_regex(config.review_trigger.trigger_phrase)
    self_logins = normalize_self_logins(config.self_logins)
    if recognizer is None or not self_logins:
        return {"detected": False, "evidence": []}
    prior = json_object((previous or {}).get("review_trigger"))
    known_comment_ids = _ledgered_comment_ids(prior)
    evidence: list[dict[str, str]] = []
    for comment in json_array(pr.get("comments")):
        if not is_json_object(comment):
            continue
        if not is_self_login(author_login(comment), self_logins):
            continue
        if not recognizer.fullmatch(str(comment.get("body") or "")):
            continue
        comment_id = issue_comment_database_id(comment)
        if comment_id and comment_id in known_comment_ids:
            continue
        evidence.append(
            {
                "comment_id": comment_id,
                "author": author_login(comment),
                "url": str(comment.get("url") or ""),
                "created_at": str(comment.get("createdAt") or ""),
            }
        )
    return {"detected": bool(evidence), "evidence": evidence}


def detect_attribution_drift(
    pr: dict[str, Any],
    previous: dict[str, Any] | None,
    config: ClassifyConfig,
) -> dict[str, Any]:
    """Detect a recorded write that landed under the wrong self-identity.

    `detect_foreign_activity` asks whether a self-login timeline event is
    unaccounted for in our ledger; this asks the complementary question about
    the events that ARE ours. `self_logins` defines *acceptable-as-mine*, not
    *intended-as-author*: when a bot write-identity degrades to the operator's
    personal login (e.g. a bot-token mint fails and the write silently falls
    back), the write still lands under an accepted self-login, so no existing
    arm notices. Here a write the ledger recorded performing whose landed
    author is a self-login OTHER than `intended_write_identity` is attribution
    drift. Pure authorship verification against our own ledger -- it needs no
    signal from the identity wrapper that minted (or failed to mint) the token.

    Coverage is bounded to the write class the mutation ledger records with a
    recoverable landed author: review-trigger comments (`request_history` /
    `request_attempt_history`, keyed by `comment_id`). Reactions, classification
    replies, and branch pushes are not yet ledgered with authorship, so drift on
    them is out of reach until the ledger records their identifiers (tracked as
    a follow-up). Dormant when no `intended_write_identity` is configured, so an
    unconfigured classifier never fires false positives.
    """
    intended = config.intended_write_identity.casefold()
    self_logins = normalize_self_logins(config.self_logins)
    if not intended or not self_logins:
        return {"detected": False, "evidence": []}
    prior = json_object((previous or {}).get("review_trigger"))
    recorded_comment_ids = _ledgered_comment_ids(prior)
    if not recorded_comment_ids:
        return {"detected": False, "evidence": []}
    evidence: list[dict[str, str]] = []
    for comment in json_array(pr.get("comments")):
        if not is_json_object(comment):
            continue
        comment_id = issue_comment_database_id(comment)
        if not comment_id or comment_id not in recorded_comment_ids:
            continue
        landed = author_login(comment)
        landed_cf = landed.casefold()
        if landed_cf == intended or not is_self_login(landed, self_logins):
            continue
        evidence.append(
            {
                "comment_id": comment_id,
                "landed_author": landed,
                "intended_author": config.intended_write_identity,
                "url": str(comment.get("url") or ""),
                "created_at": str(comment.get("createdAt") or ""),
            }
        )
    return {"detected": bool(evidence), "evidence": evidence}


@dataclass(frozen=True)
class ClassifyInputs:
    inline_comments: list[dict[str, Any]] | None = None
    review_evidence: list[dict[str, str]] | None = None
    reaction_signals: list[dict[str, str]] | None = None
    checks: dict[str, Any] | None = None


DEFAULT_CLASSIFY_INPUTS = ClassifyInputs()


def _compute_branch_refresh(
    prev: dict[str, Any], head_sha: str
) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any], str]:
    branch_refresh = dict(prev.get("branch_refresh") or {})
    branch_refresh_history = dict(prev.get("branch_refresh_history") or {})
    if branch_refresh.get("requested_source_sha"):
        branch_refresh_history.setdefault(
            str(branch_refresh["requested_source_sha"]), dict(branch_refresh)
        )
    refresh_for_head = dict(branch_refresh_history.get(head_sha) or {})
    refresh_status = (
        str(refresh_for_head.get("status") or "attempted") if refresh_for_head else ""
    )
    return branch_refresh, branch_refresh_history, refresh_for_head, refresh_status


def _compute_feedback_delta(
    feedback: dict[str, list[dict[str, str]]],
    prev: dict[str, Any],
    self_logins: frozenset[str],
    head_sha_changed: bool,
    dispositions_at_head: set[str],
) -> dict[str, Any]:
    prev_blocking = set(prev.get("blocking_feedback_ids") or [])
    prev_material = set(prev.get("material_feedback_ids") or [])
    prev_human = set(prev.get("human_feedback_ids") or [])
    prev_human_blocking = set(prev.get("human_blocking_feedback_ids") or [])
    human_items = (*feedback["human_blocking"], *feedback["human"])
    return {
        "prev_blocking_ids": prev_blocking,
        "ids": {
            "blocking": [item["id"] for item in feedback["blocking"]],
            "material": [item["id"] for item in feedback["material"]],
            "human": [item["id"] for item in human_items],
            "human_blocking": [item["id"] for item in feedback["human_blocking"]],
        },
        "new": {
            "blocking": [
                item for item in feedback["blocking"] if item["id"] not in prev_blocking
            ],
            "material": [
                item
                for item in feedback["material"]
                if (item["id"] not in prev_material and item["id"] not in prev_blocking)
                or (head_sha_changed and item["id"] not in dispositions_at_head)
            ],
            "human": [
                item
                for item in human_items
                if item["id"] not in prev_human
                and not is_self_login(item.get("author"), self_logins)
            ],
            "human_blocking": [
                item
                for item in feedback["human_blocking"]
                if item["id"] not in prev_human_blocking
                and not is_self_login(item.get("author"), self_logins)
            ],
        },
    }


def _append_branch_signals(
    rec: dict[str, Any],
    refresh_for_head: dict[str, Any],
    refresh_status: str,
    blockers: list[str],
    material: list[str],
) -> None:
    if rec["is_draft"]:
        material.append("draft")
    if rec["merge_state"] == "DIRTY" or rec["mergeable"] == "CONFLICTING":
        blockers.append("merge conflict; dedicated conflict-resolution agent required")
    if refresh_for_head:
        if refresh_status == "accepted":
            blockers.append("branch refresh accepted; awaiting a new head and fresh CI")
            material.append("pending branch refresh")
        else:
            blockers.append(f"branch refresh {refresh_status}; user decision required")
            material.append("branch refresh must not be retried automatically")
    elif rec["branch_freshness"]["state"] == "behind":
        base_label = rec["base_ref"] or "base"
        suffix = (
            ""
            if rec["merge_state"] == "BEHIND"
            else f"; reported {rec['merge_state']} (confirmed via base compare)"
        )
        blockers.append(f"branch behind {base_label}{suffix}")
    mp = rec["mutation_policy"]
    if mp["base_repo_archived"]:
        blockers.append("base repository is archived; user decision required")
        material.append("GitHub mutations are disabled for archived repositories")
    elif not mp["base_repo_allowed"] or not mp["head_metadata_complete"]:
        blockers.append("head repository scope could not be verified")
        material.append("user decision required before any branch write")
    elif not mp["branch_write_allowed"]:
        material.append("head-branch writes disabled for external fork")


def _append_check_and_activity_signals(
    rec: dict[str, Any],
    fixable_failing: list[Any],
    intended_write_identity: str,
    blockers: list[str],
    material: list[str],
) -> None:
    checks = rec["checks"]
    if fixable_failing:
        blockers.append(f"{len(fixable_failing)} failing check(s)")
    if checks["approval_held"]:
        material.append(
            f"{len(checks['approval_held'])} check(s) held for approval "
            "(action_required); only a maintainer can release them in the web UI "
            "-- escalate, never re-run, push, or wait"
        )
    if checks["pending"]:
        blockers.append(f"{len(checks['pending'])} pending check(s)")
    if rec["review_decision"] == "CHANGES_REQUESTED":
        blockers.append("review decision changes requested")
    if rec["foreign_activity"]["detected"]:
        material.append(
            "foreign same-login activity detected; a concurrent babysit session "
            "appears to be driving this PR (worker dispatch suppressed)"
        )
    if rec["attribution_drift"]["detected"]:
        material.append(
            f"attribution drift: {len(rec['attribution_drift']['evidence'])} recorded "
            f"write(s) landed under a self-login other than the intended write "
            f"identity '{intended_write_identity}' -- a degraded bot "
            "write-identity (e.g. bot-token fallback to a personal login), not a "
            "concurrent session; investigate the identity binding"
        )


def _append_feedback_signals(
    rec: dict[str, Any], blockers: list[str], material: list[str]
) -> None:
    feedback, new_fb = rec["feedback"], rec["new_feedback"]
    if feedback["blocking"]:
        blockers.append(f"{len(feedback['blocking'])} blocking bot feedback item(s)")
    if feedback["material"]:
        material.append(f"{len(feedback['material'])} material bot feedback item(s)")
    if rec["advisory_fix_rounds"]["cap_reached"]:
        material.append(
            "advisory fix-round cap reached; new advisory bot findings are report-only pending user decision"
        )
    tripwire = rec["advisory_fix_rounds"]["non_convergence_tripwire"]
    if tripwire["armed"]:
        material.append(
            f"non-convergence tripwire armed ({tripwire['basis']}); change METHOD per safety.md's Verify Before Escalating Non-Convergence"
        )
    if feedback["human_blocking"]:
        blockers.append(
            f"{len(feedback['human_blocking'])} unresolved or blocking human-authored feedback item(s) require user triage"
        )
    for key, label in (
        ("blocking", "new blocking bot feedback item(s)"),
        ("material", "new material bot feedback item(s)"),
        ("human", "new human-authored feedback item(s)"),
    ):
        if new_fb[key]:
            material.append(f"{len(new_fb[key])} {label}")


def _append_review_and_change_signals(
    rec: dict[str, Any],
    changed: bool,
    new_to_state: bool,
    blockers: list[str],
    material: list[str],
) -> None:
    merge_state, head_sha = rec["merge_state"], rec["head_sha"]
    if merge_state in {"", "UNKNOWN"}:
        material.append("merge state unknown")
    elif merge_state not in {"BEHIND", "CLEAN", "HAS_HOOKS"}:
        material.append(f"merge state {merge_state}")
    if rec["checks"]["stuck"]:
        material.append(
            f"{len(rec['checks']['stuck'])} check(s) holding mergeStateStatus at "
            "UNSTABLE without completing (stuck/orphaned/never-settling); "
            "escalate for routing rather than auto-fix"
        )
    rt = rec["review_trigger"]
    review_state_blockers = {
        "gate_success_unverified": "review gate succeeded without current-head review evidence; user decision required",
        "engagement_signal_unverified": "reviewer reaction cannot be tied authoritatively to the current head; user decision required",
        "engaged_reaction_reviewing": "reviewer reacted with eyes; awaiting a current-head review",
    }
    state_blocker = review_state_blockers.get(str(rt.get("state") or ""))
    if state_blocker:
        blockers.append(state_blocker)
    attempt_status = str(
        json_object(json_object(rt.get("request_attempt_history")).get(head_sha)).get(
            "status"
        )
        or ""
    )
    if attempt_status in {"ambiguous", "failed", "requesting"}:
        blockers.append(f"review request {attempt_status}; user decision required")
        material.append("review request must not be retried automatically")
    elif rt["request_eligible"]:
        material.append("review trigger eligible")
    elif (
        head_sha in json_object(rt.get("request_history"))
        or rt["requested_head_sha"] == head_sha
    ) and rt["gate_state"] == "pending":
        material.append("awaiting requested review")
    if changed:
        material.append("changed since previous snapshot")
    if new_to_state:
        material.append("new to babysit state")


def _compute_checks_changed(
    prev: dict[str, Any],
    checks: dict[str, Any],
    approval_held_keys: set[tuple[str, ...]],
) -> bool:
    has_failing = "checks_failing_identities" in prev
    if has_failing != ("checks_pending_identities" in prev):
        raise ValueError(
            "persisted check identity state must contain both failing and pending arrays"
        )
    if has_failing:
        prev_fail = persisted_check_identity_keys(
            prev.get("checks_failing_identities"), "checks_failing_identities"
        )
        prev_pend = persisted_check_identity_keys(
            prev.get("checks_pending_identities"), "checks_pending_identities"
        )
        cur_fail = {check_identity_key(i) for i in checks["failing_identities"]}
        cur_pend = {check_identity_key(i) for i in checks["pending_identities"]}
    else:
        prev_fail = legacy_check_identity_keys(prev.get("checks_failing"))
        prev_pend = legacy_check_identity_keys(prev.get("checks_pending"))
        cur_fail = legacy_check_identity_keys(checks["failing"])
        cur_pend = legacy_check_identity_keys(checks["pending"])
    return bool(prev) and (
        bool(cur_fail - prev_fail - approval_held_keys)
        or (not cur_pend and bool(prev_fail - cur_fail))
        or (bool(prev_pend) and not cur_pend)
    )


def _apply_worker_dispatch(
    rec: dict[str, Any],
    pr: dict[str, Any],
    prev: dict[str, Any],
    observed_at: str,
    meta: dict[str, Any],
) -> None:
    head_sha, pr_clean = rec["head_sha"], rec["pr_clean_ready_for_direct_gate"]
    merge_state_actionable = (
        bool(prev)
        and rec["merge_state"] in ACTIONABLE_MERGE_STATES
        and str(prev.get("merge_state") or "") not in ACTIONABLE_MERGE_STATES
    )
    resolved_human_blocking = bool(
        json_object(prev.get("human_stop")).get("required")
        and not rec["feedback"]["human_blocking"]
    )
    cleared_blocking = (
        meta["prev_blocking_ids"]
        - set(rec["feedback_ids"]["blocking"])
        - set(rec["feedback_ids"]["material"])
    )
    resolved_blocking = bool(cleared_blocking) and not rec["feedback"]["blocking"]
    prev_was_draft = bool(prev.get("is_draft")) if "is_draft" in prev else bool(prev)
    became_ready = bool(prev_was_draft and not pr.get("isDraft"))
    last_checkin_sha = str(prev.get("last_worker_checkin_head_sha") or "")
    checkin_unconfirmed = bool(prev and last_checkin_sha != head_sha)
    last_checkin = parse_timestamp(prev.get("last_worker_checkin_at"))
    prev_dispatch_sha = str(prev.get("pending_worker_dispatch_head_sha") or "")
    prev_dispatch_unsup = bool(prev.get("pending_worker_dispatch_unsuppressible", True))
    prev_dispatch_at = parse_timestamp(prev.get("pending_worker_dispatch_recorded_at"))
    dispatch_confirmed = bool(
        prev_dispatch_at is not None
        and last_checkin is not None
        and last_checkin >= prev_dispatch_at
    )
    dispatch_pending = bool(
        prev_dispatch_sha
        and prev_dispatch_sha == head_sha
        and (prev_dispatch_unsup or not pr_clean)
        and not dispatch_confirmed
    )
    suppressible_delta = bool(
        meta["new_to_state"]
        or meta["head_sha_changed"]
        or resolved_human_blocking
        or resolved_blocking
        or meta["checks_changed"]
        or merge_state_actionable
        or checkin_unconfirmed
    )
    unsuppressible_delta = bool(
        rec["new_feedback"]["blocking"]
        or rec["new_feedback"]["material"]
        or meta["new_human_blocking"]
        or became_ready
    )
    actionable = bool(
        (suppressible_delta and not pr_clean)
        or unsuppressible_delta
        or dispatch_pending
    )
    observed = parse_timestamp(observed_at)
    quiet_due = bool(
        not actionable
        and not pr_clean
        and str(pr.get("state") or "").upper() == "OPEN"
        and not pr.get("isDraft")
        and (
            last_checkin is None
            or (
                observed is not None
                and (observed - last_checkin).total_seconds()
                >= meta["quiet_recheck_seconds"]
            )
        )
    )
    suppressed = (
        meta["refresh_accepted_awaiting_head"] or rec["foreign_activity"]["detected"]
    )
    needs_worker = bool((actionable or quiet_due) and not suppressed)
    reasons = (
        []
        if suppressed
        else [
            reason
            for reason, present, suppressible in (
                ("new_to_state", meta["new_to_state"], True),
                ("head_sha_changed", meta["head_sha_changed"], True),
                ("new_blocking_feedback", bool(rec["new_feedback"]["blocking"]), False),
                ("new_material_feedback", bool(rec["new_feedback"]["material"]), False),
                (
                    "new_human_blocking_feedback",
                    bool(meta["new_human_blocking"]),
                    False,
                ),
                ("resolved_human_blocking", resolved_human_blocking, True),
                ("resolved_blocking_feedback", resolved_blocking, True),
                ("checks_changed", meta["checks_changed"], True),
                ("merge_state_became_actionable", merge_state_actionable, True),
                ("became_ready_for_review", became_ready, False),
                (
                    "worker_checkin_head_unconfirmed",
                    checkin_unconfirmed,
                    not dispatch_pending,
                ),
                ("dispatch_pending_unconfirmed", dispatch_pending, False),
                ("quiet_recheck_due", quiet_due, True),
            )
            if present and (not suppressible or not pr_clean)
        ]
    )
    rec["needs_worker"] = needs_worker
    rec["needs_worker_reasons"] = reasons
    rec["last_worker_checkin_head_sha"] = last_checkin_sha
    rec["pending_worker_dispatch_head_sha"] = head_sha if needs_worker else ""
    rec["pending_worker_dispatch_unsuppressible"] = bool(
        needs_worker and unsuppressible_delta
    )
    rec["pending_worker_dispatch_recorded_at"] = observed_at if needs_worker else ""


def classify_pr(
    pr: dict[str, Any],
    previous: dict[str, Any] | None,
    observed_at: str,
    *,
    inputs: ClassifyInputs = DEFAULT_CLASSIFY_INPUTS,
    config: ClassifyConfig = DEFAULT_CLASSIFY_CONFIG,
) -> dict[str, Any]:
    """`inputs.checks` is `classify_checks` of the PR's rollup when the caller already ran it."""
    quiet_recheck_seconds = validated_max_quiet_recheck_seconds(
        config.max_quiet_recheck_seconds
    )
    stuck_age_seconds = validated_stuck_check_age_seconds(
        config.stuck_check_age_seconds
    )
    repo, number = pr["repo"], int(pr["number"])
    checks = (
        {**inputs.checks}
        if inputs.checks is not None
        else classify_checks(pr.get("statusCheckRollup"))
    )
    gate = review_gate_state(checks, config.review_trigger)
    prev = previous or {}
    dispositions = dict(prev.get("feedback_dispositions") or {})
    feedback = collect_feedback(
        pr, inputs.inline_comments, dispositions, config.feedback
    )
    self_logins = normalize_self_logins(config.self_logins)
    human_stop = human_stop_from_feedback(feedback, self_logins)
    merge_state = str(pr.get("mergeStateStatus") or "").upper()
    checks["stuck"] = classify_stuck_checks(
        checks["checks"],
        observed_at,
        merge_state=merge_state,
        age_threshold_seconds=stuck_age_seconds,
    )
    checks["approval_held"] = classify_approval_held_checks(checks["checks"])
    approval_held_keys = {check_identity_key(c) for c in checks["approval_held"]}
    fixable_failing = [
        i
        for i in checks["failing_identities"]
        if check_identity_key(i) not in approval_held_keys
    ]
    head_sha, updated_at = (
        str(pr.get("headRefOid") or ""),
        str(pr.get("updatedAt") or ""),
    )
    branch_freshness = compute_branch_freshness(pr)
    head_sha_changed = bool(prev) and prev.get("head_sha") != head_sha
    dispositions_at_head = {
        fid
        for fid, record in dispositions.items()
        if is_json_object(record) and record.get("head_sha") == head_sha
    }
    mutation_policy = head_repository_scope(pr, config.allowed_owners)
    review_trigger = classify_review_request(
        pr,
        gate,
        prev,
        observed_at,
        ReviewRequestSignals(
            review_evidence=inputs.review_evidence,
            reaction_signals=inputs.reaction_signals,
            human_stop_required=bool(human_stop["required"]),
            review_trigger_allowed=bool(mutation_policy["review_trigger_allowed"]),
            branch_behind=branch_freshness["state"] == "behind",
            config=config.review_trigger,
        ),
    )
    recorded_advisory = dict(
        dict(prev.get("advisory_fix_rounds") or {}).get("rounds") or {}
    )
    branch_refresh, refresh_history, refresh_for_head, refresh_status = (
        _compute_branch_refresh(prev, head_sha)
    )
    fb_delta = _compute_feedback_delta(
        feedback, prev, self_logins, head_sha_changed, dispositions_at_head
    )
    changed = head_sha_changed or (bool(prev) and prev.get("updated_at") != updated_at)
    new_to_state = not prev
    blockers: list[str] = []
    material: list[str] = []
    rec: dict[str, Any] = {
        "key": f"{repo}#{number}",
        "repo": repo,
        "number": number,
        "url": pr.get("url"),
        "title": pr.get("title"),
        "author": author_login(pr),
        "author_type": actor_kind(pr, config.feedback),
        "head_ref": pr.get("headRefName"),
        "head_sha": head_sha,
        "base_ref": pr.get("baseRefName"),
        "graphql_available": bool(pr.get("_graphql_available", True)),
        "head_repository": mutation_policy["head_repo"],
        "head_repository_owner": mutation_policy["head_owner"],
        "is_cross_repository": mutation_policy["is_cross_repository"],
        "maintainer_can_modify": mutation_policy["maintainer_can_modify"],
        "mutation_policy": mutation_policy,
        "head_ref_uniqueness": {
            "checked": False,
            "unique": False,
            "matching_prs": [],
            "shared_with": [],
        },
        "updated_at": updated_at,
        "is_draft": bool(pr.get("isDraft")),
        "review_decision": str(pr.get("reviewDecision") or ""),
        "human_stop": human_stop,
        "merge_state": merge_state,
        "mergeable": str(pr.get("mergeable") or "").upper(),
        "branch_freshness": branch_freshness,
        "branch_refresh": branch_refresh,
        "branch_refresh_history": refresh_history,
        "advisory_fix_rounds": {
            "count": len(recorded_advisory),
            "cap": config.advisory_fix_round_cap,
            "cap_reached": len(recorded_advisory) >= config.advisory_fix_round_cap,
            "non_convergence_tripwire": advisory_non_convergence_tripwire(
                recorded_advisory
            ),
        },
        "checks": checks,
        "review_trigger": review_trigger,
        "foreign_activity": detect_foreign_activity(pr, prev, config),
        "attribution_drift": detect_attribution_drift(pr, prev, config),
        "feedback": {
            k: feedback[k] for k in ("blocking", "material", "human_blocking", "human")
        },
        "new_feedback": {
            k: fb_delta["new"][k] for k in ("blocking", "material", "human")
        },
        "classification": "idle",
        "blockers": blockers,
        "material_findings": material,
        "feedback_ids": fb_delta["ids"],
        "needs_worker": False,
        "needs_worker_reasons": [],
        "pr_clean_ready_for_direct_gate": False,
        "last_worker_checkin_at": prev.get("last_worker_checkin_at") or "",
        "last_worker_checkin_head_sha": "",
        "pending_worker_dispatch_head_sha": "",
        "pending_worker_dispatch_unsuppressible": False,
        "pending_worker_dispatch_recorded_at": "",
    }
    _append_branch_signals(rec, refresh_for_head, refresh_status, blockers, material)
    _append_check_and_activity_signals(
        rec, fixable_failing, config.intended_write_identity, blockers, material
    )
    _append_feedback_signals(rec, blockers, material)
    _append_review_and_change_signals(rec, changed, new_to_state, blockers, material)
    rec["classification"] = (
        "active"
        if blockers
        else "normal"
        if (changed or new_to_state)
        else "quiet"
        if pr.get("state") == "OPEN"
        else "idle"
    )
    untriaged_material = [
        item for item in feedback["material"] if item["id"] not in dispositions_at_head
    ]
    rec["pr_clean_ready_for_direct_gate"] = bool(
        not pr.get("isDraft")
        and merge_state in ACTIONABLE_MERGE_STATES
        and not blockers
        and not untriaged_material
    )
    _apply_worker_dispatch(
        rec,
        pr,
        prev,
        observed_at,
        {
            "prev_blocking_ids": fb_delta["prev_blocking_ids"],
            "new_human_blocking": fb_delta["new"]["human_blocking"],
            "new_to_state": new_to_state,
            "head_sha_changed": head_sha_changed,
            "checks_changed": _compute_checks_changed(prev, checks, approval_held_keys),
            "refresh_accepted_awaiting_head": refresh_status == "accepted",
            "quiet_recheck_seconds": quiet_recheck_seconds,
        },
    )
    return rec


def apply_head_ref_guard(
    pr: dict[str, Any],
    *,
    checked: bool,
    matching_prs: list[str],
    prev_unique: bool | None = None,
) -> None:
    current_key = str(pr.get("key") or "")
    peers = sorted(key for key in set(matching_prs) if key != current_key)
    unique = checked and not peers
    pr["head_ref_uniqueness"] = {
        "checked": checked,
        "unique": unique,
        "matching_prs": sorted(set(matching_prs)),
        "shared_with": peers,
    }
    if unique:
        if (
            prev_unique is False
            and not pr.get("needs_worker")
            and not pr.get("pr_clean_ready_for_direct_gate")
        ):
            pr["needs_worker"] = True
            reasons = pr.get("needs_worker_reasons")
            if is_json_array(reasons) and "branch_uniqueness_cleared" not in reasons:
                reasons.append("branch_uniqueness_cleared")
            pr["pending_worker_dispatch_head_sha"] = str(pr.get("head_sha") or "")
        return
    pr["mutation_policy"]["branch_write_allowed"] = False
    if peers:
        blocker = "head branch is shared by multiple open PRs; user decision required"
        material = "shared head ref: " + ", ".join(peers)
    else:
        blocker = "head-branch uniqueness could not be verified"
        material = "branch writes disabled until a complete alias check succeeds"
    if blocker not in pr["blockers"]:
        pr["blockers"].append(blocker)
    if material not in pr["material_findings"]:
        pr["material_findings"].append(material)
    pr["classification"] = "active"


def prev_head_ref_unique(
    pr: dict[str, Any], previous_prs: dict[str, Any] | None
) -> bool | None:
    if not previous_prs:
        return None
    prev = json_object(previous_prs.get(str(pr.get("key") or "")))
    prev_uniqueness = json_object(prev.get("head_ref_uniqueness"))
    return bool(prev_uniqueness.get("unique")) if prev_uniqueness else None


def is_head_ref_alias_error(message: str) -> bool:
    """True for an advisory head-ref alias cross-check failure (valid snapshot)."""
    return HEAD_REF_ALIAS_ERROR_MARKER in message


def annotate_queue_head_refs(
    prs: list[dict[str, Any]],
    complete: bool,
    errors: list[str] | None = None,
    previous_prs: dict[str, Any] | None = None,
) -> None:
    """Prove branch uniqueness globally for each distinct watched head ref."""

    def guard(pr: dict[str, Any], checked: bool, matches: list[str]) -> None:
        apply_head_ref_guard(
            pr,
            checked=checked,
            matching_prs=matches,
            prev_unique=prev_head_ref_unique(pr, previous_prs),
        )

    groups: dict[tuple[str, str], list[dict[str, Any]]] = {}
    for pr in prs:
        head_repo = str(pr.get("head_repository") or "").casefold()
        head_ref = str(pr.get("head_ref") or "")
        if complete and head_repo and head_ref:
            groups.setdefault((head_repo, head_ref), []).append(pr)
        else:
            guard(pr, False, [])

    for group_prs in groups.values():
        representative = group_prs[0]
        try:
            matches = find_open_prs_for_head_ref(representative)
            expected = {str(pr["key"]).casefold() for pr in group_prs}
            checked = expected.issubset({key.casefold() for key in matches})
            if not checked:
                raise RuntimeError("association query did not return every watched PR")
        except Exception as exc:
            message = f"{representative['key']} {HEAD_REF_ALIAS_ERROR_MARKER} {exc}"
            if errors is not None:
                errors.append(message)
            checked, matches = False, []
        for pr in group_prs:
            guard(pr, checked, matches)


def recommend_cadence(classifications: list[str]) -> str:
    if not classifications:
        return "idle"
    if "active" in classifications:
        return "active"
    if "normal" in classifications:
        return "normal"
    return "quiet"
