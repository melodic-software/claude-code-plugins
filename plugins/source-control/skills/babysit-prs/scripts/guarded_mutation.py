#!/usr/bin/env python3
from __future__ import annotations

import argparse
from collections.abc import Callable
from pathlib import Path
from typing import Any, NamedTuple, TypeVar, cast

import babysit_lease as leases
from babysit_gh import parse_repo_number
from babysit_state import (
    add_state_dir_argument,
    load_state,
    require_pr_state,
    resolve_expected_head_sha,
    resolve_state_dir,
    state_lock,
    state_path_for,
)
from babysit_util import MIN_HEAD_SHA_PREFIX_LENGTH

T = TypeVar("T")


class GuardedMutation(NamedTuple):
    repo: str
    number: int
    key: str
    state: dict[str, Any]
    pr_state: dict[str, Any]
    head_sha: str


def require_worker_lease(
    args: argparse.Namespace,
    state_dir: Path,
    repo: str,
    number: int,
    *,
    renew: bool = False,
) -> None:
    if not args.apply:
        return
    path = leases.lease_path(state_dir, "worker", f"{repo}#{number}")
    with state_lock(path):
        token = getattr(args, "lease_token", None)
        if renew:
            leases.heartbeat(path, token, None, leases.DEFAULT_WORKER_TTL_SECONDS)
        else:
            leases.require_owned_lease(path, token)


def begin_guarded_mutation(
    args: argparse.Namespace,
    state_dir: Path,
    state_path: Path,
) -> GuardedMutation:
    repo, number = parse_repo_number(args.pr)
    key = f"{repo}#{number}"
    require_worker_lease(args, state_dir, repo, number)
    state = load_state(state_path)
    pr_state = require_pr_state(state, key)
    head_sha = resolve_expected_head_sha(
        str(pr_state.get("head_sha") or ""), args.expected_head_sha
    )
    return GuardedMutation(repo, number, key, state, pr_state, head_sha)


def ledger_entry_for(state: dict[str, Any], key: str) -> dict[str, Any]:
    return cast(
        dict[str, Any], state.setdefault("mutation_ledger", {}).setdefault(key, {})
    )


def run_under_state_lock(
    args: argparse.Namespace,
    run_locked: Callable[[argparse.Namespace, Path, Path], T],
) -> T:
    state_dir = resolve_state_dir(args.state_dir)
    state_path = state_path_for(state_dir)
    with state_lock(state_path):
        return run_locked(args, state_dir, state_path)


def add_head_pin_arguments(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--pr", required=True, help="PR URL or owner/repo#number")
    parser.add_argument(
        "--expected-head-sha",
        required=True,
        help=(
            "snapshot head SHA, full or a hex prefix of at least "
            f"{MIN_HEAD_SHA_PREFIX_LENGTH} characters"
        ),
    )


def add_worker_arguments(parser: argparse.ArgumentParser, apply_help: str) -> None:
    add_state_dir_argument(parser)
    parser.add_argument("--lease-token", help="opaque token for this PR's worker lease")
    parser.add_argument("--apply", action="store_true", help=apply_help)
