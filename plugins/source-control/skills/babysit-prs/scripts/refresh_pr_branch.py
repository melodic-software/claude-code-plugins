#!/usr/bin/env python3
"""Request one guarded default-merge refresh for a behind PR branch."""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections.abc import Mapping
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, cast
from urllib.parse import quote

import babysit_dependabot as dependabot
import babysit_postmerge as postmerge
import babysit_repo_config as repo_policy
from babysit_classify import is_dependency_author
from babysit_delta import compute_branch_freshness, head_repository_scope
from babysit_feedback import fetch_current_human_stop, human_stop_blocks_automation
from babysit_gh import (
    base_requires_merge_queue,
    fetch_paginated_api,
    find_open_prs_for_head_ref,
    gh_json,
    run_gh,
    view_pr,
)
from babysit_merge import branch_update_decision
from babysit_state import write_state
from babysit_util import configure_stdio, json_object
from guarded_mutation import (
    add_head_pin_arguments,
    add_worker_arguments,
    begin_guarded_mutation,
    require_worker_lease,
    run_under_state_lock,
)


def allowed_owners_from_policy(policy: dict[str, Any]) -> frozenset[str]:
    """Rebuild the owner allowlist the snapshot already blessed for this PR.

    The snapshot computed and stored `mutation_policy` under the configured
    watched-owner set, and this run only reaches the live re-check after the
    stored policy proved the head writable -- so the base and head owners it
    recorded were both inside that set. Re-deriving `head_repository_scope` on
    the LIVE PR against exactly those two owners re-checks archived-status,
    head-metadata, and head-owner drift without re-importing any ambient owner
    configuration; deriving the allowlist from the live PR's own owners instead
    would make it trivially true and detect no drift at all.
    """
    owners = {str(policy.get(key) or "") for key in ("base_owner", "head_owner")}
    return frozenset(owner for owner in owners if owner)


class DependabotHeadError(RuntimeError):
    """The PR's head is Dependabot's own branch: it is never updated from the
    base, and its rebase is asked for instead (`request_dependabot_rebase`)."""

    def __init__(self, pr: dict[str, Any]) -> None:
        super().__init__(
            "PR head is a Dependabot branch; refusing branch refresh (an extra "
            "commit stops its own rebases: ask it to rebase instead)"
        )
        self.pr = pr


def validate_current_candidate(
    repo: str,
    number: int,
    expected_head_sha: str,
    allowed_owners: frozenset[str],
    fallback: Mapping[str, str | None] | None = None,
) -> dict[str, Any]:
    current = view_pr(repo, number)
    if str(current.get("state") or "").upper() != "OPEN":
        raise RuntimeError("PR is no longer open")
    author = str(json_object(current.get("author")).get("login") or "")
    dependabot_head = dependabot.is_dependabot_head(current.get("headRefName"), author)
    extra = repo_policy.resolve(repo, fallback or {}).extra_dependency_manager_logins
    if not dependabot_head and is_dependency_author(author, extra):
        raise RuntimeError(
            f"PR is authored by dependency manager {author}; refusing branch refresh "
            "(an extra commit stops its own rebases: ask it to rebase instead)"
        )
    refuse_standards_sync(repo, number)
    current_policy = head_repository_scope(current, allowed_owners)
    if (
        not current_policy["head_metadata_complete"]
        or not current_policy["branch_write_allowed"]
    ):
        raise RuntimeError("current PR head repository is outside branch-write scope")
    if current.get("headRefOid") != expected_head_sha:
        raise RuntimeError("PR head changed after the snapshot")
    if str(current.get("mergeable") or "").upper() == "CONFLICTING":
        raise RuntimeError("PR has a merge conflict; refusing branch refresh")
    if compute_branch_freshness(current)["state"] != "behind":
        raise RuntimeError("PR is no longer behind its base branch")
    if (
        base_requires_merge_queue(repo, str(current.get("baseRefName") or ""))
        is not False
    ):
        raise RuntimeError(
            "base uses a merge queue or its rules are unreadable; refusing branch refresh"
        )
    if human_stop_blocks_automation(fetch_current_human_stop(repo, number, current)):
        raise RuntimeError("human review stop is active; refusing branch refresh")
    matching_prs = find_open_prs_for_head_ref(current)
    if matching_prs != [f"{repo}#{number}"]:
        raise RuntimeError(
            "head branch is shared or its uniqueness could not be verified"
        )
    if dependabot_head:
        raise DependabotHeadError(current)
    return current


def refuse_standards_sync(repo: str, number: int) -> None:
    """Refuse a PR carrying the standards-sync role label: a merge commit from
    the base fails its managed-files guard, so the sync cannot re-arm. An
    unreadable label refuses too."""
    owner, name = repo.split("/", 1)
    pull = json_object(gh_json(["api", f"repos/{repo}/pulls/{number}"]))
    try:
        skip = postmerge.standards_sync_skip(owner, name, pull.get("labels"))
    except postmerge.PostMergeReadError as exc:
        skip = f"the standards-sync role label is unreadable ({exc})"
    if skip:
        raise RuntimeError(f"{skip}; refusing branch refresh")


def disarm_auto_merge(repo: str, number: int) -> None:
    """Disable an armed auto-merge before the branch moves; a failure raises.

    A push by a writer keeps GitHub auto-merge armed, so the new head could merge
    on `ci-status` before the AI review lanes re-review it. Nothing re-arms it.
    """
    if json_object(gh_json(["api", f"repos/{repo}/pulls/{number}"])).get("auto_merge"):
        run_gh(["pr", "merge", str(number), "-R", repo, "--disable-auto"])


def _validate_snapshot_for_refresh(
    key: str, pr_state: dict[str, Any]
) -> dict[str, Any]:
    if str(pr_state.get("mergeable") or "").upper() == "CONFLICTING":
        raise RuntimeError("snapshot classifies the PR as conflicting")
    if json_object(pr_state.get("branch_freshness")).get("state") != "behind":
        raise RuntimeError(
            f"snapshot does not classify the PR as behind its base branch; re-run 'pr_queue_snapshot.py --pr {key} --write-state' to refresh the stored state, then retry"
        )
    snapshot_policy = json_object(pr_state.get("mutation_policy"))
    if not (
        snapshot_policy.get("head_metadata_complete")
        and snapshot_policy.get("branch_write_allowed")
    ):
        raise RuntimeError("snapshot does not allow writes to this PR head repository")
    if human_stop_blocks_automation(json_object(pr_state.get("human_stop"))):
        raise RuntimeError("snapshot has an active human review stop")
    uniqueness = json_object(pr_state.get("head_ref_uniqueness"))
    if not uniqueness.get("checked") or not uniqueness.get("unique"):
        raise RuntimeError("snapshot does not prove that the head branch is unique")
    return snapshot_policy


def run_locked(
    args: argparse.Namespace, state_dir: Path, state_path: Path
) -> dict[str, object]:
    opened = begin_guarded_mutation(args, state_dir, state_path)
    repo, number, key, state, pr_state, expected_head_sha = opened
    snapshot_policy = _validate_snapshot_for_refresh(key, pr_state)
    allowed_owners = allowed_owners_from_policy(snapshot_policy)
    fallback = repo_policy.fallback_from_args(args)

    prior = json_object(pr_state.get("branch_refresh"))
    ledger_entry = cast(
        dict[str, Any], state.setdefault("mutation_ledger", {}).setdefault(key, {})
    )
    history = json_object(pr_state.get("branch_refresh_history"))
    history.update(json_object(ledger_entry.get("branch_refresh_history")))
    if expected_head_sha in history:
        raise RuntimeError("a refresh was already attempted for this source SHA")
    if prior.get("requested_source_sha") == expected_head_sha:
        raise RuntimeError("a refresh was already requested for this source SHA")

    try:
        current = validate_current_candidate(
            repo, number, expected_head_sha, allowed_owners, fallback
        )
    except DependabotHeadError as head:
        return request_dependabot_rebase(
            args,
            state_dir,
            RebaseContext(repo, number, key, expected_head_sha, head.pr),
        )

    decision = branch_update_decision(repo, number, expected_head_sha)
    if decision["method"] == "delegate":
        return request_dependabot_rebase(
            args,
            state_dir,
            RebaseContext(repo, number, key, expected_head_sha, current),
        )
    result: dict[str, object] = {
        "key": key,
        "expected_head_sha": expected_head_sha,
        "apply": args.apply,
        "eligible": True,
    }
    if decision["method"] == "hold":
        result.update(
            eligible=False, held="branch-update-hold", reason=decision["reason"]
        )
        return result
    if not args.apply:
        return result

    requested_at = datetime.now(UTC).isoformat()
    record = {
        "requested_source_sha": expected_head_sha,
        "requested_at": requested_at,
        "status": "requesting",
    }
    pr_state["branch_refresh"] = record
    history[expected_head_sha] = record
    pr_state["branch_refresh_history"] = history
    ledger_entry["branch_refresh_history"] = history
    state["updated_at"] = requested_at
    write_state(state_path, state)

    try:
        validate_current_candidate(
            repo, number, expected_head_sha, allowed_owners, fallback
        )
        require_worker_lease(args, state_dir, repo, number, renew=True)
        disarm_auto_merge(repo, number)
        response = gh_json(
            [
                "api",
                "--method",
                "PUT",
                f"repos/{repo}/pulls/{number}/update-branch",
                "-f",
                f"expected_head_sha={expected_head_sha}",
            ]
        )
    except Exception as exc:
        failed_at = datetime.now(UTC).isoformat()
        record.update({"status": "failed", "failed_at": failed_at, "error": str(exc)})
        state["updated_at"] = failed_at
        write_state(state_path, state)
        raise

    accepted_at = datetime.now(UTC).isoformat()
    record.update(
        {"status": "accepted", "accepted_at": accepted_at, "response": response}
    )
    state["updated_at"] = accepted_at
    write_state(state_path, state)
    result.update({"requested": True, **record})
    return result


def acting_login() -> str:
    """The login the session's gh credentials act as, so an App identity
    (association NONE) counts its own earlier request; unreadable raises."""
    try:
        data = json_object(
            gh_json(["api", "graphql", "-f", "query=query{viewer{login}}"])
        )
        login = json_object(json_object(data.get("data")).get("viewer")).get("login")
    except RuntimeError:
        login = json_object(gh_json(["api", "user"])).get("login")
    if not isinstance(login, str) or not login:
        raise RuntimeError(
            "the acting login is unreadable; refusing the rebase request"
        )
    return login


@dataclass(frozen=True)
class RebaseContext:
    repo: str
    number: int
    key: str
    expected_head_sha: str
    current: dict[str, Any]


def request_dependabot_rebase(
    args: argparse.Namespace,
    state_dir: Path,
    context: RebaseContext,
) -> dict[str, object]:
    """Ask Dependabot to rebase (or recreate) its behind head with a comment,
    never `update-branch`, once per base tip (`dependabot.rebase_request`);
    `--apply` posts it under the worker lease. The PR is held either way. An
    unreadable base tip, comment list or commit list raises."""
    repo = context.repo
    number = context.number
    key = context.key
    expected_head_sha = context.expected_head_sha
    current = context.current
    if current.get("headRefOid") != expected_head_sha:
        raise RuntimeError("PR head changed after the snapshot")
    base = str(current.get("baseRefName") or "")
    ref = json_object(
        gh_json(["api", f"repos/{repo}/git/ref/heads/{quote(base, safe='/')}"])
    )
    tip = str(json_object(ref.get("object")).get("sha") or "")
    if not re.fullmatch(r"[0-9a-f]{40}", tip):
        raise RuntimeError(
            f"base {base} tip is unreadable; refusing the Dependabot rebase request"
        )
    comments = fetch_paginated_api(
        f"repos/{repo}/issues/{number}/comments?per_page=100", f"#{number} comments"
    )
    commits = fetch_paginated_api(
        f"repos/{repo}/pulls/{number}/commits?per_page=100", f"#{number} commits"
    )
    hold, body, why = dependabot.rebase_request(
        dependabot.RebaseTarget(repo, base, tip),
        comments,
        commits,
        lambda ep: gh_json(["api", ep]),
        dependabot.RebaseOptions(identities=(acting_login(),)),
    )
    result: dict[str, object] = {
        "key": key,
        "expected_head_sha": expected_head_sha,
        "apply": args.apply,
        "eligible": False,
        "held": hold,
        "base_sha": tip,
        "reason": why,
    }
    if body is None:
        result["rebase"] = "none"
        return result
    command = body.split("\n", 1)[0]
    if not args.apply:
        result["rebase"] = f"would-request {command}"
        return result
    require_worker_lease(args, state_dir, repo, number, renew=True)
    endpoint = f"repos/{repo}/issues/{number}/comments"
    gh_json(["api", "-X", "POST", endpoint, "-f", f"body={body}"])
    result["rebase"] = command
    return result


def main() -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    add_head_pin_arguments(parser)
    add_worker_arguments(parser, "request the guarded branch update")
    args = parser.parse_args()
    try:
        print(
            json.dumps(run_under_state_lock(args, run_locked), indent=2, sort_keys=True)
        )
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
