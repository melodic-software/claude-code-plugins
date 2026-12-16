"""Secondary CLI mode handlers: preflight, uncovered-at, judge-run, and settle-from."""

from __future__ import annotations

import argparse
import importlib
import json
import sys
from collections.abc import Collection, Sequence
from datetime import datetime
from functools import partial
from pathlib import Path
from types import ModuleType
from typing import Any

import babysit_merge_policy as pol
from babysit_postmerge_constants import (
    EXIT_FAILURE,
    EXIT_UNCOVERED,
    EXIT_UNREADABLE,
)
from babysit_postmerge_models import (
    PostMergeReadError,
    Run,
    _login_key,
    _split_repo,
)
from babysit_util import is_json_object, json_array


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _print_json(payload: Any, indent: int | None = 2) -> None:
    json.dump(payload, sys.stdout, indent=indent)
    sys.stdout.write("\n")


def _acting_login() -> str | None:
    pol = _pm().policy
    try:
        return pol.read_acting_login()
    except pol.PolicyReadError:
        return None


def _preflight(repo: str, identity: str | None, self_logins: Collection[str]) -> int:
    """The merge gate's identity rule and credential chokepoint alone: a lane
    writes nothing unless both pass. With no identity given, the one the
    repository configures on its default branch is checked (push-branch.sh's
    lane path). Pushes are bound to the identity at push time by
    scripts/lane-push.sh, not here."""
    pm = _pm()
    pol = pm.policy
    if identity is None:
        try:
            identity = pol.resolve(repo).agent_identity
        except pol.PolicyReadError as exc:
            _print_json({"ok": False, "error": f"config-unreadable: {exc}"})
            return 2
    resolved = pol.resolve_identity(identity, pm._acting_login(), self_logins)
    refusal = resolved.reason
    if refusal is None and resolved.login:
        credentials = pol.credential_refusal(resolved.login)
        refusal = f"credentials:{credentials}" if credentials else None
    _print_json(
        {"ok": False, "error": refusal}
        if refusal
        else {"ok": True, "identity": resolved.login}
    )
    return 2 if refusal else 0


def _uncovered_at(repo: str, branch: str, lane_sha: str) -> int:
    """`--uncovered-at`: EXIT_UNCOVERED (6) when `newest_dispatch_lacks`, 0
    when not, 3 when the read failed; a rate limit exits 75 through
    babysit_gh. Only 6 ends a pr-merge wake; any other code runs its check."""
    pm = _pm()
    try:
        uncovered = pm.newest_dispatch_lacks(repo, branch, lane_sha)
    except PostMergeReadError as exc:
        print(f"uncovered-at: {exc}", file=sys.stderr)
        return EXIT_UNREADABLE
    _print_json({"uncovered": uncovered, "lane": lane_sha}, indent=None)
    return EXIT_UNCOVERED if uncovered else 0


def _check_lines(path: str) -> frozenset[str]:
    with Path(path).open(encoding="utf-8") as handle:
        return frozenset(line.strip() for line in handle if line.strip())


def _judge_run(args: argparse.Namespace) -> int:
    """`--judge-run`: which of one red full run's newly failing checks demote
    (`_Context.demoting`), with the identity read from the default branch
    when not given. Exit 0 none, 1 some, 2 a refused identity or no check,
    3 unreadable, 4 a quarantine write failed. Writes only with
    --file-quarantine."""
    pm = _pm()
    pol = pm.policy
    report: dict[str, Any] = {"ok": False}
    try:
        checks = _check_lines(args.checks_file)
        kept: frozenset[str] = (
            _check_lines(args.baseline_checks_file)
            if args.baseline_checks_file
            else frozenset()
        )
        identity = args.agent_identity or (
            pol.read_config_at(
                args.repo, pol._default_branch_head(args.repo)[1]
            ).agent_identity
        )
        refusal = pol.resolve_identity(identity, identity, args.self_login).reason
        if refusal or not identity or not (checks or kept):
            report["error"] = refusal or "no agent identity or no checks"
            code = 2
        else:
            owner, name = _split_repo(args.repo)
            run = Run.from_api(
                pm._read(
                    [
                        "api",
                        f"repos/{owner}/{name}/actions/runs/{args.judge_run}"
                        f"/attempts/{args.attempt}",
                    ],
                    f"run {args.judge_run}",
                )
            )
            ctx = pm._Context(
                owner, name, _login_key(identity), branch=run.head_branch or ""
            )
            demoting = (
                ctx.demoting(run, args.attempt, checks) if checks else frozenset()
            ) | ctx.expired(run, args.attempt, kept - checks)
            quarantines = list(ctx.quarantines.values())
            report = {
                "ok": not demoting,
                "run": f"{run.url}/attempts/{args.attempt}",
                "demoting": sorted(demoting),
                "quarantines": [
                    {"suite": q.suite, "run": q.run_url, "sha": q.sha}
                    for q in quarantines
                ],
            }
            code = EXIT_FAILURE if demoting else 0
            code = pm._apply_judge_quarantine(
                args, report, quarantines, (ctx, run, identity, code)
            )
    except (OSError, PostMergeReadError, pol.PolicyReadError) as exc:
        report = {"ok": False, "error": f"unreadable: {exc}"}
        code = EXIT_UNREADABLE
    _print_json(report)
    return code


def _settle_from(
    repo: str,
    path: str,
    identity: str,
    *,
    branch: str | None = None,
    since: datetime | None = None,
    self_logins: Sequence[str] = (),
    lane_merges_only: bool = False,
) -> int:
    """`--settle-from`: mark settled each merge a readable check report lists
    in `settle` after re-verifying it against a fresh live check. Nothing here
    changes that check's verdict, so every outcome exits 0 and an unverified
    entry, a failed post, or a report that cannot be read is a warning; the
    next check lists the merge again."""
    pm = _pm()
    try:
        report = pm._read_json_object(path)
    except (OSError, ValueError) as exc:
        report = {"error": f"{type(exc).__name__}: {exc}"}
    if report.get("readable") is not True:
        _print_json(
            {
                "settled": [],
                "warnings": [f"settle-unposted: no readable report at {path}"],
            }
        )
        return 0
    requested = json_array(report.get("settle"))
    if not requested:
        _print_json({"settled": [], "warnings": []})
        return 0
    check_since = since
    if check_since is None:
        try:
            check_since, _ = pm.default_floor(repo, identity, list(self_logins))
        except pol.PolicyReadError as exc:
            _print_json(
                {
                    "settled": [],
                    "warnings": [f"settle-unverified: floor unreadable: {exc}"],
                }
            )
            return 0
    reader = pm.pin_reader(repo, identity)
    live = pm.check(
        repo,
        agent_identity=identity,
        is_human=pm._default_is_human(repo, identity, list(self_logins)),
        merged_since=check_since,
        branch=branch,
        pinned_sha=reader,
        lane_merges_only=lane_merges_only,
        settled=reader.settled,
        pin_hold=partial(pm.policy.pin_holds, repo),
    )
    if not live.readable:
        _print_json(
            {
                "settled": [],
                "warnings": [
                    f"settle-unverified: live check unreadable: {live.reason}"
                ],
            }
        )
        return 0
    allowed = {
        (entry["number"], entry["mergeCommit"])
        for entry in json_array(live.report().get("settle"))
        if is_json_object(entry)
    }
    confirmed: list[Any] = []
    warnings: list[str] = []
    for entry in requested:
        if (
            is_json_object(entry)
            and (entry.get("number"), entry.get("mergeCommit")) in allowed
        ):
            confirmed.append(entry)
        else:
            warnings.append(
                f"settle-unverified: {entry!r} not confirmed settleable by live check"
            )
    posted, post_warnings = (
        pm.settle(repo, confirmed, identity) if confirmed else ([], [])
    )
    _print_json({"settled": posted, "warnings": warnings + post_warnings})
    return 0


__all__ = [
    "_acting_login",
    "_check_lines",
    "_judge_run",
    "_preflight",
    "_print_json",
    "_settle_from",
    "_uncovered_at",
]
