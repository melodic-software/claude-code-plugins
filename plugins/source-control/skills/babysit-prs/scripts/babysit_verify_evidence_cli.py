"""CLI argument parser, subcommand dispatch, and evidence report builder."""

from __future__ import annotations

import argparse
import importlib
import json
import sys
from datetime import datetime
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_util import json_object
from babysit_verify_evidence_constants import (
    CLOSE_REASONS,
    CLOSE_VERIFY,
    INELIGIBLE,
    PULL_ENV,
    UNREADABLE,
)
from babysit_verify_evidence_exemption import SYNCED_COPY
from babysit_verify_evidence_lane import SettleRequest
from babysit_verify_evidence_models import Evidence
from babysit_verify_evidence_pacer import RERUN_LOOKBACK
from babysit_verify_evidence_reader import Reader


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="babysit_verify_evidence.py", allow_abbrev=False
    )
    sub = parser.add_subparsers(dest="command", required=True)
    cmd = sub.add_parser("evidence", allow_abbrev=False)
    cmd.add_argument("--repo", required=True)
    cmd.add_argument("--branch", default="main")
    cmd.add_argument("--base-sha", required=True)
    cmd.add_argument("--lane-link", action="store_true")
    cmd.add_argument("--lane-reviews", action="store_true")
    cmd.add_argument("--lane-queue", action="store_true")
    cmd.add_argument("--rung", default=None)
    cmd.add_argument("--shared-listing", action="store_true")
    cmd.add_argument("--pass-out", default=None)
    cmd.add_argument("number", type=int)
    cmd.add_argument("head")
    room = sub.add_parser("lane-room", allow_abbrev=False)
    room.add_argument("--repo", required=True)
    room.add_argument("--postmerge-result", required=True)
    room.add_argument("--rung-cap", default=None)
    room.add_argument("--code-sha", required=True)
    close = sub.add_parser("capped-close", allow_abbrev=False)
    close.add_argument("--repo", required=True)
    close.add_argument("--branch", default="main")
    close.add_argument("--base-sha", required=True)
    close.add_argument("--hold-label", action="append", default=[])
    close.add_argument("--reason", choices=CLOSE_REASONS, default=CLOSE_VERIFY)
    close.add_argument("number", type=int)
    close.add_argument("head")
    settle = sub.add_parser("settle", allow_abbrev=False)
    settle.add_argument("--repo", required=True)
    settle.add_argument("--postmerge-result", required=True)
    settle.add_argument("--code-sha", required=True)
    settle.add_argument("--idle-tick", action="store_true")
    settle.add_argument("--fresh", action="store_true")
    settle.add_argument("--probe-unmoved", action="store_true")
    code = sub.add_parser("check-code", allow_abbrev=False)
    code.add_argument("--code-sha", required=True)
    legacy = sub.add_parser("legacy-fails", allow_abbrev=False)
    legacy.add_argument("--repo", required=True)
    legacy.add_argument("--branch", default="main")
    legacy.add_argument("--since", required=True)
    legacy.add_argument("--merge-sha", required=True)
    legacy.add_argument("--cutover", default=None)
    legacy.add_argument("--out", required=True)
    legacy.add_argument("--checkpoint", required=True)
    legacy.add_argument("--calls-per-second", type=float, default=0.5)
    legacy.add_argument("--window-cap", type=int, default=1800)
    legacy.add_argument("--min-remaining", type=int, default=2000)
    legacy.add_argument("--breaker-file", default=None)
    legacy.add_argument(
        "--rerun-lookback-days", type=float, default=RERUN_LOOKBACK.days
    )
    return parser


def _run_lane_room(args: argparse.Namespace) -> int:
    ve = _ve()
    mp = ve.merge_policy
    pm = ve.postmerge
    shared = pm.read_shared(args.postmerge_result)
    answer = mp.lane_room(
        args.repo,
        shared,
        lane_rung_cap=args.rung_cap,
        code_unchanged=mp.check_code_unchanged(args.code_sha),
        post_merge=pm.gate_reader(args.repo, (), lane_merges_only=True),
        runs_unchanged=lambda ans, branch: pm.pending_runs_unchanged(
            args.repo, ans, branch
        ),
    )
    print(json.dumps(answer.report()))
    return 0


def _run_settle_cmd(args: argparse.Namespace, parser: argparse.ArgumentParser) -> int:
    if args.fresh and not args.idle_tick:
        parser.error("--fresh needs --idle-tick")
    if args.probe_unmoved and (args.fresh or not args.idle_tick):
        parser.error("--probe-unmoved needs --idle-tick and no --fresh")
    return _ve()._settle(
        SettleRequest(
            args.repo,
            args.postmerge_result,
            args.code_sha,
            idle=args.idle_tick,
            fresh=args.fresh,
            unmoved=args.probe_unmoved,
        )
    )


def _run_evidence_cmd(
    args: argparse.Namespace, now: datetime | None, parser: argparse.ArgumentParser
) -> int:
    ve = _ve()
    if args.lane_queue and not args.lane_reviews:
        parser.error("--lane-queue needs --lane-reviews")

    def judged() -> dict[str, Any]:
        reader = ve.Reader(args.repo, args.branch, now=now)
        if args.shared_listing:
            reader.listing_max_age = None
        report = ve._evidence_report(args, reader)
        if args.pass_out:
            link = {"head": args.head, "verdicts": [], "record": None, "closing": None}
            if report.get("refusal") is None and report.get("head") == args.head:
                link = reader.pass_link(args.number, args.head)
            Path(args.pass_out).write_text(json.dumps(link) + "\n", encoding="utf-8")
        return report

    with ve.merge_policy.base_tips_remembered():
        print(json.dumps(ve._after_the_read_floor(judged)))
        return 0


def main(argv: list[str] | None = None, *, now: datetime | None = None) -> int:
    """CLI entrypoint for `evidence`, `lane-room`, `capped-close`, `settle`,
    `check-code`, and `legacy-fails`."""
    ve = _ve()
    parser = _build_parser()
    args = parser.parse_args(argv)
    if args.command in ("evidence", "capped-close") and not (
        ve.merge_policy.SHA_RE.fullmatch(args.head)
        and ve.merge_policy.SHA_RE.fullmatch(args.base_sha)
    ):
        parser.error("head and --base-sha must be full commit SHAs")
    if args.command == "legacy-fails":
        return ve._legacy_fails_main(args, now)
    if args.command == "capped-close":
        return ve._capped_close_main(args, now)
    if args.command == "check-code":
        return 0 if ve.merge_policy.check_code_unchanged(args.code_sha) else 1
    if args.command == "settle":
        return _run_settle_cmd(args, parser)
    if args.command == "lane-room":
        return _run_lane_room(args)
    return _run_evidence_cmd(args, now, parser)


def _attach_lane_reviews(
    args: argparse.Namespace,
    reader: Reader,
    context: tuple[Any, Any, Any],
    link: dict[str, Any],
) -> None:
    ve = _ve()
    mp = ve.merge_policy
    config, pr, exempt = context
    head = json_object(json_object(pr).get("head")).get("sha")
    link["reviewsPerson"] = False
    link["wholeReviewWanted"] = False
    if head != args.head:
        link["reviews"] = f"unreadable: the head is {head}, not {args.head}"
    elif exempt is not None and exempt.kind == SYNCED_COPY:
        link["reviews"] = None
    else:
        rung = mp.effective_rung(
            config_rung=config.rung,
            loop_merge=config.loop_merge,
            cap=args.rung if mp.rung_code(args.rung) in mp.RUNG_RANK else "off",
            demoted=False,
        ).rung
        held = (
            (f"unreadable: the lane's rung is {args.rung}", False, False)
            if rung == "off"
            else ve.lane_risk_refusal(
                args.repo,
                args.number,
                json_object(pr),
                config,
                reader.linked_issue.get(args.number),
                humans=reader._trusted_humans,
                verified=config.require_verifier_verdict,
            )
        )
        (
            link["reviews"],
            link["reviewsPerson"],
            link["wholeReviewWanted"],
        ) = held or (None, False, False)
    if args.lane_queue and link["reviews"] is None:
        link["queue"] = ve.lane_queue(
            args.repo,
            args.branch,
            args.number,
            args.head,
            config.max_queue_ejections,
            config.queue_ejection_infra_causes,
        )


def _load_evidence_config_and_pr(
    args: argparse.Namespace, reader: Reader, link: dict[str, Any]
) -> tuple[Any, Any] | dict[str, Any]:
    ve = _ve()
    mp = ve.merge_policy
    try:
        base = mp.config_at(args.repo, args.base_sha)
        if base.error:
            raise mp.PolicyReadError(base.error)
        config = mp.with_default_branch(args.repo, base)
    except mp.PolicyReadError as exc:
        refusal = Evidence(UNREADABLE, args.head, (), 0, f"config: {exc}")
        return refusal.report() | link
    ve._configure_evidence_reader(reader, config)
    if args.lane_reviews:
        try:
            pr = mp.pull_request(args.repo, args.number)
        except mp.PolicyReadError as exc:
            refusal = Evidence(UNREADABLE, args.head, (), 0, str(exc))
            return refusal.report() | link
    else:
        pr = mp.cached_pull_request(
            ve.os.environ.get(PULL_ENV), args.repo, args.number, args.head
        )
    return config, pr


def _evidence_report(args: argparse.Namespace, reader: Reader) -> dict[str, Any]:
    ve = _ve()
    link: dict[str, Any] = {}
    if args.lane_link:
        link["ineligible"] = reader.link_refusal(args.number)
        if link["ineligible"] is not None and not (
            args.lane_reviews and ve._link_shape(link["ineligible"])
        ):
            refusal = Evidence(INELIGIBLE, args.head, (), 0, link["ineligible"])
            return refusal.report() | link
    loaded = _load_evidence_config_and_pr(args, reader, link)
    if isinstance(loaded, dict):
        return loaded
    config, pr = loaded
    exempt = ve.verdict_exemption(args.repo, json_object(pr), config)
    if exempt is not None:
        link["ineligible"] = None
        evidence = Evidence(None, args.head, (), 0, exempt.detail)
    elif link.get("ineligible") is not None:
        refusal = Evidence(INELIGIBLE, args.head, (), 0, link["ineligible"])
        return refusal.report() | link
    else:
        evidence = reader.evidence(args.number, args.head, pr)
    if (
        evidence.refusal is None
        and reader.saved
        and not args.shared_listing
        and exempt is None
    ):
        reader.refresh()
        evidence = reader.evidence(args.number, args.head, pr)
    if args.lane_reviews and evidence.refusal is None:
        _attach_lane_reviews(args, reader, (config, pr, exempt), link)
    return evidence.report() | link


__all__ = ["_evidence_report", "main"]
