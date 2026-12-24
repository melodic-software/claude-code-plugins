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
    def test_main_exits_2_with_no_count_line_on_truncation(self) -> None:
        with _fetch_seams(threads=[_thread([_comment()], truncated=True, total=150)]):
            code, out = _run_main()
        self.assertEqual(code, 2)
        self.assertNotIn("findings=", out)


if __name__ == "__main__":
    unittest.main()
