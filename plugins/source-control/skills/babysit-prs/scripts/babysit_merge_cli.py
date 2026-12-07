"""CLI entry point and orchestration for babysit_merge."""

from __future__ import annotations

import argparse
import functools
import importlib
import json
import sys
from collections.abc import Callable
from dataclasses import replace
from pathlib import Path
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_gh import candidate_reads
from babysit_merge_cli_exec import execute_merge_phase, handle_prior_pending
from babysit_merge_cli_parser import (
    build_cli_parser,
    resolve_repo_policy_and_selves,
    validate_cli_args,
)
from babysit_util import (
    DeadlineReached,
    configure_stdio,
    deadline_after,
    read_deadline,
)


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def _resolve_unattended_cli(
    args: argparse.Namespace,
    repo: str,
    number: int,
    pending_path: Path | None,
    helpers: tuple[float | None, Callable[..., int], Callable[[], int]],
) -> tuple[merge_policy.UnattendedPolicy | None, bool] | int:
    bm = _bm()
    deadline, refuse, deadline_stop = helpers
    if not args.unattended:
        if not args.merge:
            return None, False
        try:
            return bm.merge_policy.resolve(repo, number), False
        except (RuntimeError, ValueError, OSError) as exc:
            return refuse(f"unattended merge policy unreadable: {exc}", 10)
    bot_selves = frozenset(
        token.strip()
        for token in (args.self_logins or "").split(",")
        if token.strip().casefold().endswith("[bot]")
    )
    shared = (
        bm.postmerge.read_shared(args.postmerge_result)
        if args.postmerge_result is not None
        else None
    )
    try:
        with read_deadline(deadline):
            unattended = bm.assess_unattended(
                repo,
                number,
                self_logins=bot_selves,
                authority=args.authority or bm.merge_policy.LOCAL_BABYSIT,
                lane_kill_switch=args.lane_kill_switch,
                lane_rung_cap=args.lane_rung_cap,
                shared=shared,
                stop_when_closed=pending_path is None,
                postmerge_result=args.postmerge_result,
                share=(
                    None
                    if args.postmerge_result is None
                    else functools.partial(
                        bm.postmerge.write_shared, args.postmerge_result
                    )
                ),
            )
    except (RuntimeError, ValueError, OSError) as exc:
        return refuse(f"unattended merge policy unreadable: {exc}", 10)
    except DeadlineReached:
        return deadline_stop()
    if args.postmerge_result is not None and shared is None:
        unattended = replace(
            unattended,
            details={
                **(unattended.details or {}),
                "postMergeShared": "unused:unreadable",
            },
        )
    report_only = bool((unattended.details or {}).get("reportOnly"))
    if report_only:
        args.merge = False
    if args.merge:
        writes = bm.unattended_writes(repo, number, unattended)
        unattended = replace(
            unattended, details={**(unattended.details or {}), "writes": writes}
        )
    return unattended, report_only


def _check_plain_merge_identity(
    args: argparse.Namespace,
    unattended: merge_policy.UnattendedPolicy | None,
    refuse: Callable[..., int],
) -> int | None:
    bm = _bm()
    identity = unattended.agent_identity if unattended is not None else None
    if not (args.merge and not args.unattended and identity):
        return None
    try:
        acting = (bm.resolve_author("@me") or "").strip()
    except (RuntimeError, ValueError, OSError) as exc:
        return refuse(
            f"the token's acting login could not be read ({exc}) while "
            f"merge.agent-identity is {identity!r}; refusing a plain --merge",
            10,
            actingLogin=None,
            agentIdentity=identity,
        )
    named = [
        str(i) for i in (unattended.details or {}).get("agentIdentities") or [identity]
    ]
    matched = next(
        (i for i in named if acting.casefold() == i.strip().casefold()), None
    )
    if not acting or matched:
        identity = matched or identity
        return refuse(
            f"the token acts as {acting or 'an unknown login'!r}, the configured "
            f"merge.agent-identity {identity!r}; it merges only through "
            "--unattended, never plain --merge",
            10,
            actingLogin=acting or None,
            agentIdentity=identity,
        )
    return None


def _evaluate_cli_candidate(
    args: argparse.Namespace,
    repo: str,
    number: int,
    eval_ctx: tuple[
        set[str], Any, Any, Any, frozenset[str], merge_policy.UnattendedPolicy | None
    ],
    deadline_ctx: tuple[float | None, Callable[[], int]],
) -> dict[str, Any] | int:
    bm = _bm()
    allowed, policy, settle, tier, self_logins, unattended = eval_ctx
    deadline, deadline_stop = deadline_ctx
    lane_dependabot = getattr(
        ((unattended.inputs or {}) if unattended else {}).get("eligibility"),
        "dependabot",
        None,
    )
    try:
        with read_deadline(deadline):
            result = bm.evaluate(
                repo,
                number,
                args.expected_head,
                allowed,
                self_logins,
                args.allow_dependency
                or (
                    args.unattended
                    and lane_dependabot is not None
                    and lane_dependabot.mergeable
                ),
                args.allow_unprotected,
                tier,
                extra_dependency_manager_logins=policy.extra_dependency_manager_logins,
                settle=settle,
                stacked=args.stacked_prs,
                unattended=unattended if args.unattended else None,
            )
    except (RuntimeError, ValueError, json.JSONDecodeError) as exc:
        print(json.dumps({"pr": args.pr, "error": f"{type(exc).__name__}: {exc}"}))
        return 2
    except DeadlineReached:
        return deadline_stop()
    result["action"] = "merge" if args.merge else "check"
    result["merged"] = False
    result["merge"] = None
    return result


def _read_prior_pending(
    repo: str,
    number: int,
    pending_path: Path | None,
    report_only: bool,
    refuse: Callable[..., int],
) -> tuple[dict[str, Any] | None, int | None]:
    if pending_path is None:
        return None, None
    try:
        prior = _bm().check_pending_request(
            repo, number, pending_path, write=not report_only
        )
    except (RuntimeError, OSError) as exc:
        return None, refuse(f"pending merge record unreadable: {exc}", 2)
    return prior, None


def _prepare_cli_context(
    args: argparse.Namespace,
    deadline: float | None,
    refuse: Callable[..., int],
    deadline_stop: Callable[[], int],
) -> (
    tuple[str, int, set[str], Any, Any, Any, frozenset[str], Any, Path | None, bool]
    | int
):
    validated = validate_cli_args(args, refuse)
    if isinstance(validated, int):
        return validated
    repo, number, allowed, tier, pending_path = validated
    unattended_outcome = _resolve_unattended_cli(
        args, repo, number, pending_path, (deadline, refuse, deadline_stop)
    )
    if isinstance(unattended_outcome, int):
        return unattended_outcome
    unattended, report_only = unattended_outcome
    if (id_err := _check_plain_merge_identity(args, unattended, refuse)) is not None:
        return id_err
    resolved = resolve_repo_policy_and_selves(args, repo, tier, refuse)
    if isinstance(resolved, int):
        return resolved
    policy, settle, tier, self_logins = resolved
    return (
        repo,
        number,
        allowed,
        policy,
        settle,
        tier,
        self_logins,
        unattended,
        pending_path,
        report_only,
    )


def main() -> int:
    with candidate_reads():
        return _bm()._main()


def _main() -> int:
    bm = _bm()
    configure_stdio()
    bm.SHARED_RULES.clear()
    bm.merge_policy.SHARED_DEFAULT_BRANCHES.clear()
    bm.merge_policy.SHARED_HEAD_CONFIGS.clear()
    args = build_cli_parser().parse_args()
    bm.SHARE_BASE_READS = bool(args.unattended)
    deadline = deadline_after(args.candidate_deadline_seconds)

    def _refuse(message: str, code: int, **envelope: object) -> int:
        print(json.dumps({"pr": args.pr, **envelope, "error": message}))
        return code

    def _deadline_stop() -> int:
        return _refuse(
            "unknown:candidate-deadline; the gate passed its "
            f"{args.candidate_deadline_seconds:g}-second limit for one pull request "
            "before its next read and stopped there, with no write cut short; "
            "a later run gates it again",
            11,
        )

    prepared = _prepare_cli_context(args, deadline, _refuse, _deadline_stop)
    if isinstance(prepared, int):
        return prepared
    (
        repo,
        number,
        allowed,
        policy,
        settle,
        tier,
        self_logins,
        unattended,
        pending_path,
        report_only,
    ) = prepared

    prior, prior_err = _read_prior_pending(
        repo, number, pending_path, report_only, _refuse
    )
    if prior_err is not None:
        return prior_err

    result = _evaluate_cli_candidate(
        args,
        repo,
        number,
        (allowed, policy, settle, tier, self_logins, unattended),
        (deadline, _deadline_stop),
    )
    if isinstance(result, int):
        return result

    if prior is not None:
        prior_code = handle_prior_pending(args, repo, prior, result, unattended)
        if prior_code is not None:
            return prior_code

    if not args.merge:
        return bm._emit(result, 0 if result["ready"] else 10)
    return execute_merge_phase(
        args, repo, number, result, (policy, unattended, pending_path)
    )


__all__ = [
    "_main",
    "main",
]
