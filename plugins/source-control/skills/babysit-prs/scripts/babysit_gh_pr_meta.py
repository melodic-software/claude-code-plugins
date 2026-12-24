from __future__ import annotations

import json
import re
from collections.abc import Callable
from typing import Any
from urllib.parse import quote

import babysit_gh_reviews as _reviews
import babysit_gh_transport as _transport
from babysit_gh_pulls import parse_repo_number
from babysit_gh_seam import GraphQLUnavailableError
from babysit_util import dig, is_json_array, is_json_object, json_array, json_object


def fetch_base_compare(
    repo: str,
    base_ref: str,
    head_sha: str,
    *,
    run_json: Callable[[list[str]], Any] | None = None,
) -> dict[str, Any] | None:
    if not base_ref or not re.fullmatch(r"[0-9a-fA-F]{7,40}", head_sha):
        return None
    runner = _transport.gh_json if run_json is None else run_json
    try:
        data = runner(
            ["api", f"repos/{repo}/compare/{quote(base_ref, safe='')}...{head_sha}"]
        )
    except (RuntimeError, json.JSONDecodeError):
        return None
    if not is_json_object(data):
        return None
    status = str(data.get("status") or "")
    ahead_by = data.get("ahead_by")
    behind_by = data.get("behind_by")
    if (
        status not in {"identical", "ahead", "behind", "diverged"}
        or not isinstance(ahead_by, int)
        or not isinstance(behind_by, int)
    ):
        return None
    return {"status": status, "ahead_by": ahead_by, "behind_by": behind_by}


def compare_shows_behind(compare: Any) -> bool:
    return (
        is_json_object(compare)
        and compare.get("status") in {"behind", "diverged"}
        and isinstance(compare.get("behind_by"), int)
        and compare["behind_by"] > 0
    )


def base_requires_merge_queue(repo: str, base_ref: str) -> bool | None:
    try:
        rules = _transport.gh_json(
            ["api", f"repos/{repo}/rules/branches/{quote(base_ref, safe='')}"]
        )
    except (RuntimeError, json.JSONDecodeError):
        return None
    if not is_json_array(rules):
        return None
    return any(
        is_json_object(rule) and rule.get("type") == "merge_queue"
        for rule in json_array(rules)
    )


def fetch_unresolved_review_comments(repo: str, number: int) -> list[dict[str, Any]]:
    try:
        threads = _reviews.fetch_review_threads(repo, number)
    except GraphQLUnavailableError:
        return [
            {
                "author": _reviews.normalized_rest_author(row),
                "body": str(row.get("body") or ""),
                "path": str(row.get("path") or ""),
                "url": str(row.get("html_url") or ""),
                "createdAt": str(row.get("created_at") or ""),
                "updatedAt": str(row.get("updated_at") or ""),
                "databaseId": row.get("id"),
                "threadIsOutdated": False,
                "threadResolutionUnproven": True,
            }
            for row in _reviews.fetch_pull_request_review_comments(repo, number)
        ]
    return [
        {**comment, "threadIsOutdated": thread["isOutdated"]}
        for thread in threads
        for comment in thread["comments"]
    ]


def find_open_prs_for_head_ref(pr: dict[str, Any]) -> list[str]:
    head_repo = str(
        pr.get("head_repository")
        or json_object(pr.get("headRepository")).get("nameWithOwner")
        or ""
    ).casefold()
    head_ref = str(pr.get("head_ref") or pr.get("headRefName") or "")
    head_sha = str(pr.get("head_sha") or pr.get("headRefOid") or "")
    if (
        not head_repo
        or not head_ref
        or not re.fullmatch(r"[0-9a-fA-F]{40,64}", head_sha)
    ):
        raise RuntimeError("head repository/ref/SHA metadata is incomplete")
    rows = _transport.fetch_paginated_api(
        f"repos/{head_repo}/commits/{head_sha}/pulls?per_page=100",
        f"{head_repo}@{head_sha} associated pull requests",
    )
    matches: list[str] = []
    for row in rows:
        state = row.get("state")
        if not isinstance(state, str):
            raise RuntimeError("Associated pull request has no state")
        if state.casefold() != "open":
            continue
        base_repo = dig(row, "base", "repo", "full_name")
        candidate_head_repo = dig(row, "head", "repo", "full_name")
        candidate_head_ref = dig(row, "head", "ref")
        number = row.get("number")
        if (
            not isinstance(base_repo, str)
            or not isinstance(candidate_head_repo, str)
            or not isinstance(candidate_head_ref, str)
            or not isinstance(number, int)
        ):
            raise RuntimeError("Associated open pull request metadata is incomplete")
        if (
            candidate_head_repo.casefold() != head_repo
            or candidate_head_ref != head_ref
        ):
            continue
        canonical_repo, canonical_number = parse_repo_number(f"{base_repo}#{number}")
        matches.append(f"{canonical_repo}#{canonical_number}")
    return sorted(set(matches))


__all__ = (
    "base_requires_merge_queue",
    "compare_shows_behind",
    "fetch_base_compare",
    "fetch_unresolved_review_comments",
    "find_open_prs_for_head_ref",
)
