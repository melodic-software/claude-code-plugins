"""CLI argument parser, option validation, and repository policy resolution for babysit_merge."""

from __future__ import annotations

import argparse
import importlib
import json
import sys
from collections.abc import Callable
from dataclasses import replace
from pathlib import Path
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_classify import normalize_self_logins
from babysit_gh import parse_repo_number
from babysit_merge_constants import (
    EXPECTED_HEAD_RE,
    PENDING_MERGES_FILE,
    AutopilotMergeTierConfig,
    ReviewSettleConfig,
)
from babysit_state import resolve_state_dir
from babysit_util import (
    MIN_HEAD_SHA_PREFIX_LENGTH,
    parse_allowed_owners,
    parse_csv_set,
    split_owner,
)


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def build_cli_parser() -> argparse.ArgumentParser:
    parser = _bm()._new_parser()
    parser.add_argument("pr", help="owner/repo#number or PR URL")
    parser.add_argument(
        "--allowed-owners",
        default=None,
        help="comma-separated owners the helper may act under (required; empty refuses)",
    )
    parser.add_argument(
        "--self-logins",
        default=None,
        help=(
            "comma-separated logins treated as self (exempt from the "
            "unprotected-base hold on the DEFAULT branch only); '@me' resolves "
            "to your gh login"
        ),
    )
    parser.add_argument(
        "--merge",
        action="store_true",
        help="merge iff the PR is 100%% ready; default is check-only",
    )
    parser.add_argument(
        "--expected-head",
        default=None,
        help=(
            "require the live head SHA to match this hex SHA (or a prefix of at "
            f"least {MIN_HEAD_SHA_PREFIX_LENGTH} chars) before merging"
        ),
    )
    parser.add_argument(
        "--auto",
        action="store_true",
        help=(
            "merge lane only, with --merge and --expected-head: when the PR is "
            "ready except for running checks and both AI review lanes have "
            "completed on the live head, arm GitHub auto-merge (squash) instead "
            "of holding"
        ),
    )
    parser.add_argument(
        "--method",
        choices=("auto", "squash", "merge", "rebase"),
        default=None,
        help=(
            "force a merge method (must be enabled); auto or unset uses the repo "
            "convention, then squash"
        ),
    )
    parser.add_argument(
        "--allow-dependency",
        action="store_true",
        help="permit merging a dependency-manager-authored PR (held by default)",
    )
    parser.add_argument(
        "--extra-dependency-manager-logins",
        default=None,
        help=(
            "comma-separated extra dependency-manager bot logins beyond the "
            "built-in dependabot/renovate set; their PRs are held absent "
            "--allow-dependency, same as the built-ins"
        ),
    )
    parser.add_argument(
        "--allow-unprotected",
        action="store_true",
        help=(
            "permit merging on an unprotected base (held by default): a non-self "
            "PR anywhere, or a self PR onto a non-default base"
        ),
    )
    parser.add_argument(
        "--stacked-prs",
        action="store_true",
        help=(
            "treat a native stack layer as mergeable: judge it against the stack's "
            "trunk and run the full gate over every open layer below it, which the "
            "async merge lands with it. Unset, a stack layer is held as before"
        ),
    )
    parser.add_argument(
        "--state-dir",
        default=None,
        help=(
            "babysit state directory; records an async merge request left pending "
            "so every later run reports it as merge pending until GitHub finishes it"
        ),
    )
    parser.add_argument(
        "--allow-unpinned-head",
        action="store_true",
        help=(
            "permit --merge without --expected-head (interactive only); the merge "
            "still pins the head this run evaluates, but nothing ties that head "
            "to one you vetted"
        ),
    )
    parser.add_argument(
        "--review-bot-logins",
        default=None,
        help=(
            "comma-separated review-bot logins whose review of the LIVE head the "
            "gate waits for; requires --review-settle-minutes. Unset on both "
            "leaves the hold dormant and the gate exactly its prior self"
        ),
    )
    parser.add_argument(
        "--review-settle-minutes",
        default=None,
        help=(
            "how long after the head appears a --review-bot-logins re-review may "
            "still be in flight; the gate holds for that window when no review of "
            "the live head exists yet, then stops waiting. Requires "
            "--review-bot-logins"
        ),
    )
    parser.add_argument(
        "--autopilot-merge-tier",
        action="store_true",
        help=(
            "gate on the #476 autopilot-merge-tier criteria in addition to the "
            "base readiness gate: issue-linked, lane-authored, no blocking label, "
            "a distinct-bot approving review on the live head, and no human "
            "blocking comment. Fail-closed: requires --lane-logins, "
            "--approver-bot-logins, and --block-labels to be non-empty"
        ),
    )
    parser.add_argument(
        "--lane-logins",
        default=None,
        help="comma-separated pipeline lane author logins (autopilot merge tier)",
    )
    parser.add_argument(
        "--approver-bot-logins",
        default=None,
        help=(
            "comma-separated bot logins whose approving review satisfies the "
            "author != approver criterion (autopilot merge tier)"
        ),
    )
    parser.add_argument(
        "--block-labels",
        default=None,
        help=(
            "comma-separated labels that veto a tier merge, e.g. do-not-merge "
            "(autopilot merge tier)"
        ),
    )
    parser.add_argument(
        "--unattended",
        action="store_true",
        help=(
            "gate under the unattended merge policy (babysit_merge_policy): "
            "check-only reports the decision; with --merge an eligible, promoted "
            "pull request its risk score does not hold is enqueued at the pinned head under the "
            "configured merge.agent-identity. Refuses --allow-dependency, "
            "--auto, --allow-unpinned-head, --stacked-prs and --allow-unprotected"
        ),
    )
    parser.add_argument(
        "--authority",
        choices=(merge_policy.LOCAL_BABYSIT, merge_policy.PR_MERGE),
        default=None,
        help=(
            "with --unattended, the merge authority this run is (default "
            "local-babysit); merge.authority at the base and at the default "
            "branch head must name it. "
            "pr-merge is the CI lane: a CI-labeled C2 pull request off the "
            "denied paths, or a mergeable Dependabot pull request on a green "
            "ci-status, no promotion read, and nothing written while "
            "merge.report-only (merge.dependabot.mode short of enforce, for "
            "Dependabot) holds"
        ),
    )
    parser.add_argument(
        "--lane-kill-switch",
        default=None,
        help=(
            "with --authority pr-merge, the result of the workflow's own "
            "kill-switch check (the lane token cannot read Actions variables): "
            "only the exact value 'proceed' proceeds; missing or any other "
            "value stops the lane"
        ),
    )
    parser.add_argument(
        "--lane-rung-cap",
        default=None,
        help=(
            "with --authority pr-merge, the CLAUDE_LANES_MERGE_RUNG_CAP value the "
            "workflow read: empty is no cap, a rung name caps the rung; missing "
            "or any other value holds the rung at off"
        ),
    )
    parser.add_argument(
        "--postmerge-result",
        default=None,
        help=(
            "with --authority pr-merge, this run's babysit_postmerge.py report: "
            "its demotion, floor and post-merge verdict stand in for this pull "
            "request's own reads when its base has the same floor and no merge "
            "the check would judge landed since; unreadable or unbound, they "
            "are read as without it"
        ),
    )
    parser.add_argument(
        "--candidate-deadline-seconds",
        type=float,
        default=None,
        help=(
            "with --authority pr-merge, how long this pull request's gate may "
            "read: a read phase (the policy, then the verdict) starts no command "
            "past it and the gate reports the pull request unknown (exit 11) for "
            "a later run; a write is never stopped"
        ),
    )
    return parser


def _validate_settle_and_tier(
    args: argparse.Namespace, refuse: Callable[..., int]
) -> AutopilotMergeTierConfig | None | int:
    bm = _bm()
    if args.review_bot_logins is not None or args.review_settle_minutes is not None:
        missing = [
            name
            for name, value in (
                ("--review-bot-logins", args.review_bot_logins),
                ("--review-settle-minutes", args.review_settle_minutes),
            )
            if value is None
        ]
        if missing:
            return refuse(
                "the review-settle hold requires both "
                "--review-bot-logins and --review-settle-minutes; "
                "missing " + ", ".join(missing),
                2,
            )
        if (
            bm.build_settle(
                parse_csv_set(args.review_bot_logins), args.review_settle_minutes
            )
            is None
        ):
            return refuse(
                "--review-bot-logins must be non-empty and "
                "--review-settle-minutes must be a finite number "
                "that converts to at least one second; refusing to "
                "run the hold under-specified",
                2,
            )
    if args.autopilot_merge_tier:
        lane = parse_csv_set(args.lane_logins)
        approver = parse_csv_set(args.approver_bot_logins)
        missing = [
            name
            for name, value in (
                ("--lane-logins", lane),
                ("--approver-bot-logins", approver),
            )
            if not value
        ]
        if missing:
            return refuse(
                "--autopilot-merge-tier requires non-empty "
                + ", ".join(missing)
                + "; refusing to run the tier under-specified",
                3,
            )
        return AutopilotMergeTierConfig(
            lane_logins=frozenset(lane),
            approver_bot_logins=frozenset(approver),
            block_labels=frozenset(parse_csv_set(args.block_labels)),
        )
    if any((args.lane_logins, args.approver_bot_logins, args.block_labels)):
        return refuse(
            "--lane-logins / --approver-bot-logins / --block-labels "
            "are only meaningful with --autopilot-merge-tier",
            2,
        )
    return None


def _validate_unattended_flags(
    args: argparse.Namespace, refuse: Callable[..., int]
) -> int | None:
    bm = _bm()
    if args.auto and not (args.merge and args.expected_head):
        return refuse("--auto requires --merge and --expected-head", 2)
    if args.authority is not None and not args.unattended:
        return refuse("--authority is only meaningful with --unattended", 2)
    if args.authority != bm.merge_policy.PR_MERGE and (
        args.lane_kill_switch is not None
        or args.lane_rung_cap is not None
        or args.postmerge_result is not None
        or args.candidate_deadline_seconds is not None
    ):
        return refuse(
            "--lane-kill-switch, --lane-rung-cap, --postmerge-result and "
            "--candidate-deadline-seconds are only meaningful with --authority pr-merge",
            2,
        )
    if args.candidate_deadline_seconds is not None and not (
        0 < args.candidate_deadline_seconds < float("inf")
    ):
        return refuse("--candidate-deadline-seconds must be a positive number", 2)
    if not args.unattended:
        return None
    widening = [
        flag
        for flag, given in (
            ("--allow-dependency", args.allow_dependency),
            ("--auto", args.auto),
            ("--allow-unpinned-head", args.allow_unpinned_head),
            ("--stacked-prs", args.stacked_prs),
            ("--allow-unprotected", args.allow_unprotected),
        )
        if given
    ]
    if widening:
        return refuse(
            "--unattended refuses "
            + ", ".join(widening)
            + ": an unattended merge never merges a dependency-manager PR "
            "outside the pr-merge lane's Dependabot class, arms auto-merge, merges an unpinned head, lands a stack or "
            "merges onto an unprotected base",
            2,
        )
    if args.merge and not args.expected_head:
        return refuse("--unattended --merge requires --expected-head", 2)
    return None


def validate_cli_args(
    args: argparse.Namespace, refuse: Callable[..., int]
) -> tuple[str, int, set[str], AutopilotMergeTierConfig | None, Path | None] | int:
    allowed = parse_allowed_owners(args.allowed_owners)
    if not allowed:
        return refuse(
            "--allowed-owners is required and must be non-empty; "
            "refusing to act without an owner allowlist",
            3,
            inScope=False,
        )
    try:
        repo, number = parse_repo_number(args.pr)
    except ValueError as exc:
        print(json.dumps({"error": str(exc)}))
        return 2
    if args.expected_head and not EXPECTED_HEAD_RE.match(args.expected_head):
        return refuse(
            "--expected-head must be a hex SHA prefix of at least "
            f"{MIN_HEAD_SHA_PREFIX_LENGTH} characters (a shorter prefix "
            "is ambiguous and could match an unvetted push)",
            2,
        )
    owner = split_owner(repo)
    if owner not in allowed:
        return refuse(
            f"owner {owner!r} out of scope; allowed: {sorted(allowed)}",
            3,
            inScope=False,
        )
    tier = _validate_settle_and_tier(args, refuse)
    if isinstance(tier, int):
        return tier
    if (flag_err := _validate_unattended_flags(args, refuse)) is not None:
        return flag_err
    pending_path: Path | None = None
    if args.state_dir is not None:
        try:
            pending_path = resolve_state_dir(args.state_dir) / PENDING_MERGES_FILE
        except ValueError as exc:
            return refuse(str(exc), 2)
    return repo, number, allowed, tier, pending_path


def resolve_repo_policy_and_selves(
    args: argparse.Namespace,
    repo: str,
    tier: AutopilotMergeTierConfig | None,
    refuse: Callable[..., int],
) -> (
    tuple[
        Any, ReviewSettleConfig | None, AutopilotMergeTierConfig | None, frozenset[str]
    ]
    | int
):
    bm = _bm()
    try:
        policy = bm.repo_policy.resolve(repo, bm.repo_policy.fallback_from_args(args))
    except bm.repo_policy.RepoConfigError as exc:
        return refuse(
            f"repository policy unreadable: {exc}; refusing to run the gate without it",
            2,
        )
    if args.auto and policy.merge_method not in (None, "squash"):
        return refuse(
            "--auto arms a squash merge; the effective merge method must be "
            f"squash, not {policy.merge_method!r}",
            2,
        )
    settle: ReviewSettleConfig | None = None
    if policy.review_bot_logins is not None or policy.review_settle_minutes is not None:
        settle = bm.build_settle(
            policy.review_bot_logins or (), policy.review_settle_minutes or ""
        )
        if settle is None:
            return refuse(
                "the effective review-settle pair is under-specified; refusing "
                "to run the hold without it",
                2,
            )
    if tier is not None:
        if not policy.merge_block_labels:
            return refuse(
                "--autopilot-merge-tier requires non-empty block labels, from "
                "--block-labels or the repository's babysit_merge_block_labels; "
                "refusing to run the tier under-specified",
                3,
            )
        tier = replace(tier, block_labels=policy.merge_block_labels)
    try:
        self_logins = normalize_self_logins(bm.resolve_authors(args.self_logins))
    except RuntimeError:
        self_logins = normalize_self_logins(
            token
            for token in (args.self_logins or "").split(",")
            if token.strip().casefold() != "@me"
        )
    return policy, settle, tier, self_logins


__all__ = [
    "build_cli_parser",
    "resolve_repo_policy_and_selves",
    "validate_cli_args",
]
