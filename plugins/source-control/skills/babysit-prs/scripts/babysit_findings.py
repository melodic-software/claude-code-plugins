#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

from babysit_classify import (
    author_login,
    count_effective_classified,
    count_findings,
    normalize_self_logins,
)
from babysit_gh import (
    fetch_issue_comments,
    fetch_pull_request_reviews,
    fetch_review_threads,
    run_gh,
)
from babysit_util import configure_stdio, is_json_array, is_json_object


def _comment(
    item: dict[str, Any], thread: dict[str, Any] | None = None
) -> dict[str, Any]:
    state = thread or {}
    return {
        "author": author_login(item),
        "body": str(item.get("body") or ""),
        "in_review_thread": thread is not None,
        "isResolved": bool(state.get("isResolved")),
        "isOutdated": bool(state.get("isOutdated")),
    }


def load_comments_json(path: str) -> list[dict[str, Any]]:
    with Path(path).open(encoding="utf-8") as handle:
        data = json.load(handle)
    if not is_json_array(data):
        raise ValueError("comments JSON must be an array")
    return [item for item in data if is_json_object(item)]


def resolve_repo(explicit: str | None) -> str:
    if explicit:
        return explicit
    return run_gh(
        ["repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner"]
    ).strip()


def fetch_live_comments(repo: str, number: int) -> list[dict[str, Any]]:
    comments = [
        _comment(row)
        for rows in (
            fetch_issue_comments(repo, number),
            fetch_pull_request_reviews(repo, number),
        )
        for row in rows
    ]
    for thread in fetch_review_threads(repo, number, include_resolved=True):
        if not is_json_object(thread):
            continue
        if thread.get("comments_truncated"):
            raise RuntimeError(
                f"review thread {thread.get('id')} has "
                f"{thread.get('comments_total_count')} comments exceeding the "
                "per-thread fetch cap; failing closed to the bash finding count"
            )
        comments.extend(
            _comment(node, thread)
            for node in thread.get("comments") or []
            if is_json_object(node)
        )
    return comments


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(add_help=True, allow_abbrev=False)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--pr", type=int, help="live PR number to fetch and count")
    source.add_argument("--comments-json", help="comments JSON file (no network)")
    parser.add_argument("--self", dest="self_csv", default="", help="self logins, csv")
    parser.add_argument("--repo", help="owner/repo (default: current repo)")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    args = parse_args(sys.argv[1:] if argv is None else argv)
    self_logins = normalize_self_logins(args.self_csv.split(","))
    try:
        if args.comments_json:
            comments = load_comments_json(args.comments_json)
        else:
            comments = fetch_live_comments(resolve_repo(args.repo), args.pr)
    except (OSError, ValueError, RuntimeError) as exc:
        print(f"babysit_findings: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    findings = count_findings(comments, self_logins)
    classified = count_effective_classified(comments, self_logins)
    print(f"findings={findings} classified={classified}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
