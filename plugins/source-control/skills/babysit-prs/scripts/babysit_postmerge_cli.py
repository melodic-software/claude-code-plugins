"""CLI argument parsing and main entrypoint for babysit_postmerge."""

from __future__ import annotations

import argparse
import importlib
import sys
from datetime import UTC, datetime
from functools import partial
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import (
    _FULL_SHA,
    EXIT_UNCOVERED,
    EXIT_UNREADABLE,
    EXIT_WRITE_FAILED,
)
from babysit_postmerge_models import (
    PostMergeVerdict,
    PostMergeWriteError,
    UncoveredMergeStopError,
)


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _since(value: str) -> datetime:
    parsed = datetime.fromisoformat(value)
    if parsed.utcoffset() is None:
        raise argparse.ArgumentTypeError("--since needs a timezone offset")
    return parsed


def _full_sha(value: str) -> str:
    if not _FULL_SHA.fullmatch(value):
        raise argparse.ArgumentTypeError("needs a full 40-character commit id")
    return value


def _build_parser() -> argparse.ArgumentParser:
    parser = _pm()._new_parser()
    parser.add_argument("--repo", required=True, help="owner/repo")
    parser.add_argument(
        "--agent-identity",
        help=(
            "the merge.agent-identity login (required except with --preflight, "
            "which reads it from the default branch when omitted)"
        ),
    )
    parser.add_argument(
        "--since",
        type=_since,
        help=(
            "ISO 8601 floor with an offset (default: the floor the merge gate "
            "uses, the later of the enabling config commit and the newest human "
            "close of a demotion record)"
        ),
    )
    parser.add_argument(
        "--branch",
        help="the branch to judge (default: the repository's default branch)",
    )
    parser.add_argument(
        "--self-login",
        action="append",
        default=[],
        help="a lane or bot self login (repeatable)",
    )
    parser.add_argument(
        "--lane-merges-only",
        action="store_true",
        help=(
            "judge only merges the agent identity enqueued (the pr-merge lane); "
            "another App's or a person's merge is not the lane's"
        ),
    )
    parser.add_argument(
        "--stop-uncovered",
        action="store_true",
        help=(
            "exit 6 with no verdict, once the runs are listed, when a judged merge "
            "has no dispatch run created since it: the verdict would need a "
            "dispatch or be unreadable (a pr-merge wake, which dispatches nothing)"
        ),
    )
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--remediate",
        action="store_true",
        help=(
            "trigger the one attribution re-run, dispatch a full run when no run covers an "
            "unverified merge, dequeue, file the demotion issue (the only writes)"
        ),
    )
    mode.add_argument(
        "--judge-run",
        type=int,
        metavar="RUN_ID",
        help=(
            "judge one red full run's newly failing checks (--checks-file, one "
            "per line) by suite: exit 0 when none demotes, 1 when one does "
            "(file-demotion-issues.yml); read-only unless --file-quarantine"
        ),
    )
    parser.add_argument("--attempt", type=int, default=1, help="with --judge-run")
    parser.add_argument("--checks-file", help="with --judge-run")
    parser.add_argument(
        "--baseline-checks-file",
        help=(
            "with --judge-run: the failing checks also failing on the baseline run, "
            "one per line; each whose suite's quarantine expired demotes"
        ),
    )
    parser.add_argument(
        "--file-quarantine",
        action="store_true",
        help="with --judge-run: file or comment on each excused suite's quarantine issue",
    )
    mode.add_argument(
        "--uncovered-at",
        type=_full_sha,
        metavar="LANE_SHA",
        help=(
            "with --branch: exit 6 when the branch's newest full dispatch run's "
            "head commit does not contain LANE_SHA (a full commit id, ancestry "
            "read from a local clone), 0 when it does or cannot be told, 3 "
            "unreadable; one read, before any of the check's (a pr-merge wake's "
            "pre-check)"
        ),
    )
    mode.add_argument(
        "--settle-from",
        metavar="REPORT",
        help=(
            "post the identity's settled marker on each merge the check report "
            "REPORT lists in `settle` after re-verifying each entry against "
            "live GitHub state (the only write); an unverified entry or failed "
            "post is a warning, exit 0, or 2 on a refused identity"
        ),
    )
    mode.add_argument(
        "--preflight",
        action="store_true",
        help=(
            "check only that the session acts as the identity and holds no "
            "other account (the lane identity gate, run every cycle); exit 0 or 2"
        ),
    )
    return parser


def _validate_early_flags(
    args: argparse.Namespace, parser: argparse.ArgumentParser
) -> None:
    if args.stop_uncovered and (
        args.remediate
        or args.preflight
        or args.settle_from
        or args.judge_run is not None
        or args.uncovered_at is not None
    ):
        parser.error("--stop-uncovered is for a read-only check alone")
    if args.uncovered_at is not None and not args.branch:
        parser.error("--uncovered-at needs --branch")
    if args.file_quarantine and args.judge_run is None:
        parser.error("--file-quarantine needs --judge-run")
    if args.judge_run is not None and not args.checks_file:
        parser.error("--judge-run needs --checks-file")


def _dispatch_early_mode(
    args: argparse.Namespace, parser: argparse.ArgumentParser
) -> int | None:
    pm = _pm()
    _validate_early_flags(args, parser)
    if args.uncovered_at is not None:
        return pm._uncovered_at(args.repo, args.branch, args.uncovered_at)
    if args.preflight:
        return pm._preflight(args.repo, args.agent_identity, args.self_login)
    if args.judge_run is not None:
        return pm._judge_run(args)
    if args.agent_identity is None:
        parser.error(
            "--agent-identity is required except with --preflight or --judge-run"
        )
    return None


def _resolve_check_floor(
    args: argparse.Namespace,
) -> tuple[datetime, dict[str, Any] | None] | int:
    pm = _pm()
    since = args.since
    shared: dict[str, Any] | None = None
    if since is not None:
        return since, shared
    computed_at = pm.datetime.now(UTC)
    try:
        since, read_from = pm.default_floor(
            args.repo, args.agent_identity, args.self_login
        )
        if args.branch is None and not args.remediate:
            shared = {
                **read_from,
                "identity": args.agent_identity,
                "selfLogins": list(args.self_login),
                "laneMergesOnly": args.lane_merges_only,
                "computedAt": computed_at.isoformat(),
                "policyFloor": since.isoformat(),
            }
    except pm.policy.PolicyReadError as exc:
        pm._print_json({"ok": False, "error": f"floor unreadable: {exc}"}, indent=None)
        return EXIT_UNREADABLE
    return since, shared


def _run_remediation(
    args: argparse.Namespace,
    verdict: PostMergeVerdict,
    report: dict[str, Any],
    branch: str,
    code: int,
) -> int:
    pm = _pm()
    errors: list[str] = []
    try:
        report["rerunsTriggered"] = pm.attribute(args.repo, verdict)
    except PostMergeWriteError as exc:
        errors.append(f"re-run: {exc}")
    report["dispatched"] = False
    if verdict.needs_dispatch:
        try:
            pm.dispatch_full_run(args.repo, ref=branch)
            report["dispatched"] = True
        except PostMergeWriteError as exc:
            errors.append(f"dispatch: {exc}")
    report["remediation"] = pm.remediate(
        args.repo, verdict, agent_identity=args.agent_identity
    )
    report["remediation"]["errors"] = errors + report["remediation"]["errors"]
    if report["remediation"]["errors"]:
        return EXIT_WRITE_FAILED
    return code


def main(argv: list[str] | None = None) -> int:
    pm = _pm()
    parser = _build_parser()
    args = parser.parse_args(argv)
    early = _dispatch_early_mode(args, parser)
    if early is not None:
        return early

    acting = (
        pm._acting_login()
        if args.remediate or args.settle_from
        else args.agent_identity
    )
    refusal = pm.policy.resolve_identity(
        args.agent_identity, acting, args.self_login
    ).reason
    if refusal:
        pm._print_json({"ok": False, "error": refusal})
        return 2
    if args.settle_from:
        return pm._settle_from(
            args.repo,
            args.settle_from,
            args.agent_identity,
            branch=args.branch,
            since=args.since,
            self_logins=args.self_login,
            lane_merges_only=args.lane_merges_only,
        )

    is_human = pm._default_is_human(args.repo, args.agent_identity, args.self_login)
    floor_state = _resolve_check_floor(args)
    if isinstance(floor_state, int):
        return floor_state
    since, shared = floor_state
    try:
        verdict = pm.check(
            args.repo,
            agent_identity=args.agent_identity,
            is_human=is_human,
            merged_since=since,
            branch=args.branch,
            pinned_sha=(reader := pm.pin_reader(args.repo, args.agent_identity)),
            lane_merges_only=args.lane_merges_only,
            settled=reader.settled,
            stop_uncovered=args.stop_uncovered,
            pin_hold=partial(pm.policy.pin_holds, args.repo),
        )
    except UncoveredMergeStopError as stop:
        pm._print_json(
            {
                "ok": False,
                "readable": False,
                "stopped": "uncovered-merge",
                "number": stop.number,
                "since": since.isoformat(),
            }
        )
        return EXIT_UNCOVERED
    report = verdict.report()
    report["since"] = since.isoformat()
    if shared is not None:
        report["shared"] = shared
    code = pm._finish_check_verdict(args, verdict, report)
    pm._print_json(report)
    return code


__all__ = [
    "_full_sha",
    "_since",
    "main",
]
