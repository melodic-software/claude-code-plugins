"""Finding-count entrypoint the readiness gate shells out to.

`babysit_findings` builds the live-PR finding corpus across the three feedback
surfaces and prints the `findings=<n> classified=<n>` line the gate parses. The
load-bearing safety property is what it does when the GraphQL review-thread
paginator returns a thread truncated at the per-thread comment cap: it must NOT
emit a count line, so the gate stays on its complete REST/bash degrade count
instead of a Python count missing every comment past the cap (which could drop
a later open finding and let the gate declare READINESS_OK).

Network is stubbed by monkeypatching the fetch seams in the `babysit_findings`
namespace, where they are imported by name; no real gh process is spawned.
"""

from __future__ import annotations

import io
import pathlib
import sys
import unittest
from collections.abc import Iterator, Sequence
from contextlib import contextmanager, redirect_stdout
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_findings as bf


def _thread(
    comments: list[dict[str, Any]], *, truncated: bool = False, total: int | None = None
) -> dict[str, Any]:
    return {
        "id": "t1",
        "isResolved": False,
        "isOutdated": False,
        "comments": comments,
        "comments_total_count": total if total is not None else len(comments),
        "comments_truncated": truncated,
    }


def _comment(body: str = "[CRITICAL] a") -> dict[str, Any]:
    return {"author": {"__typename": "Bot", "login": "codex[bot]"}, "body": body}


@contextmanager
def _fetch_seams(
    *,
    issue: Sequence[dict[str, Any]] = (),
    reviews: Sequence[dict[str, Any]] = (),
    threads: Sequence[dict[str, Any]] = (),
) -> Iterator[None]:
    with (
        mock.patch.object(bf, "fetch_issue_comments", return_value=list(issue)),
        mock.patch.object(bf, "fetch_pull_request_reviews", return_value=list(reviews)),
        mock.patch.object(bf, "fetch_review_threads", return_value=list(threads)),
    ):
        yield


def _run_main() -> tuple[int, str]:
    buffer = io.StringIO()
    with (
        mock.patch.object(bf, "resolve_repo", return_value="owner/repo"),
        redirect_stdout(buffer),
    ):
        code = bf.main(["--pr", "1", "--self", "me[bot]"])
    return code, buffer.getvalue()


class FetchLiveCommentsTruncationTests(unittest.TestCase):
    """A truncated thread must fail closed rather than under-count silently."""

    def test_truncated_thread_raises(self) -> None:
        with (
            _fetch_seams(threads=[_thread([_comment()], truncated=True, total=150)]),
            self.assertRaises(RuntimeError),
        ):
            bf.fetch_live_comments("owner/repo", 1)

    def test_untruncated_thread_collects_comments(self) -> None:
        with _fetch_seams(threads=[_thread([_comment("[CRITICAL] open")])]):
            comments = bf.fetch_live_comments("owner/repo", 1)
        self.assertEqual([c["body"] for c in comments], ["[CRITICAL] open"])


class SurfaceStampingTests(unittest.TestCase):
    """#642: the corpus must record which surface a comment lives on so the
    classifier can credit classifications per surface. Thread comments are
    stamped `in_review_thread`; issue-level and review-summary comments are
    not."""

    def test_thread_comments_stamped_pr_level_comments_not(self) -> None:
        with _fetch_seams(
            issue=[{"author": "human", "body": "issue-level note"}],
            reviews=[{"author": "codex[bot]", "body": "review summary"}],
            threads=[_thread([_comment("[CRITICAL] inline")])],
        ):
            comments = bf.fetch_live_comments("owner/repo", 1)
        by_body = {c["body"]: c["in_review_thread"] for c in comments}
        self.assertEqual(by_body["issue-level note"], False)
        self.assertEqual(by_body["review summary"], False)
        self.assertEqual(by_body["[CRITICAL] inline"], True)


class Main642FailOpenTests(unittest.TestCase):
    """End-to-end: a fresh finding in an OPEN review thread plus a stale
    classification pipe-row in a PR-level review summary must BLOCK, not
    false-pass. Before the per-surface credit the row inflated `classified` to
    1 == findings and `main` printed a passing count."""

    def test_stale_pr_level_row_blocks_open_thread_finding(self) -> None:
        stale_row = {
            "author": "me[bot]",
            "body": "| 1 | old resolved finding | VALID | fixed |",
        }
        fresh = _thread([_comment("[CRITICAL] fresh unclassified finding")])
        with _fetch_seams(reviews=[stale_row], threads=[fresh]):
            code, out = _run_main()
        self.assertEqual(code, 0)
        self.assertIn("findings=1 classified=0", out)


class MainTruncationContractTests(unittest.TestCase):
    """The gate parses stdout: on truncation `main` must exit 2 and print NO
    `findings=` line, so the gate's regex misses and the bash count stands."""

    def test_main_exits_2_with_no_count_line_on_truncation(self) -> None:
        with _fetch_seams(threads=[_thread([_comment()], truncated=True, total=150)]):
            code, out = _run_main()
        self.assertEqual(code, 2)
        self.assertNotIn("findings=", out)


if __name__ == "__main__":
    unittest.main()
