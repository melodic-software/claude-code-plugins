from __future__ import annotations

import argparse
import contextlib
import io
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_repo_config as rc
import request_review
from repo_config_fake import RepoConfigFake

REPO_FILE = (
    'babysit_review_trigger_phrase: "@repo-bot review"\n'
    "babysit_review_bot_logins:\n  - repo-bot\n"
    "babysit_review_settle_minutes: 5\n"
)


def _args(**overrides: object) -> argparse.Namespace:
    values: dict[str, object] = {
        "pr": "owner/repo#1",
        "trigger_phrase": "@flag-bot review",
        "review_bot_logins": "flag-bot",
        "extra_bot_logins": None,
    }
    values.update(overrides)
    return argparse.Namespace(**values)


def _run_locked(opener: mock.Mock, args: argparse.Namespace) -> None:
    with (
        tempfile.TemporaryDirectory() as tmp,
        mock.patch.object(request_review, "begin_guarded_mutation", opener),
        contextlib.redirect_stderr(io.StringIO()),
    ):
        state_dir = pathlib.Path(tmp)
        request_review.run_locked(args, state_dir, state_dir / "state.json")


class TriggerConfigPerRepository(unittest.TestCase):
    def test_repo_phrase_and_repo_reviewers_are_ignored(self) -> None:
        RepoConfigFake({"owner/repo": REPO_FILE}).install(self)
        with contextlib.redirect_stderr(io.StringIO()):
            config = request_review.build_trigger_config(_args(), "owner/repo")
        self.assertEqual(config.trigger_phrase, "@flag-bot review")
        self.assertEqual(config.reviewer_logins, {"flag-bot"})

    def test_flags_apply_when_the_repo_declares_nothing(self) -> None:
        RepoConfigFake({}).install(self)
        with contextlib.redirect_stderr(io.StringIO()):
            config = request_review.build_trigger_config(_args(), "owner/repo")
        self.assertEqual(config.trigger_phrase, "@flag-bot review")
        self.assertEqual(config.reviewer_logins, {"flag-bot"})

    def test_two_repositories_get_the_same_phrase(self) -> None:
        RepoConfigFake({"owner/a": REPO_FILE}).install(self)
        with contextlib.redirect_stderr(io.StringIO()):
            a = request_review.build_trigger_config(_args(), "owner/a")
            b = request_review.build_trigger_config(_args(), "owner/b")
        self.assertEqual(a.trigger_phrase, b.trigger_phrase)
        self.assertEqual(a.reviewer_logins, b.reviewer_logins)

    def test_unreadable_repo_config_raises(self) -> None:
        RepoConfigFake({"owner/repo": 500}).install(self)
        with (
            self.assertRaises(rc.RepoConfigError),
            contextlib.redirect_stderr(io.StringIO()),
        ):
            request_review.build_trigger_config(_args(), "owner/repo")


class RunRefusesBeforeOpeningState(unittest.TestCase):
    def test_unreadable_repo_config_never_opens_a_guarded_mutation(self) -> None:
        RepoConfigFake({"owner/repo": 502}).install(self)
        opener = mock.Mock()
        with self.assertRaises(rc.RepoConfigError):
            _run_locked(opener, _args(apply=True))
        opener.assert_not_called()


class _ReachedError(Exception):
    pass


class PhraseComesOnlyFromUserConfig(unittest.TestCase):
    def test_cli_requires_the_flag(self) -> None:
        argv = [
            "request_review.py",
            "--pr",
            "owner/repo#1",
            "--expected-head-sha",
            "a" * 12,
            "--state-dir",
            "/state",
        ]
        run = mock.Mock(return_value={})
        with (
            mock.patch.object(sys, "argv", argv),
            mock.patch.object(request_review, "run_under_state_lock", run),
            contextlib.redirect_stderr(io.StringIO()),
            self.assertRaises(SystemExit),
        ):
            request_review.main()
        run.assert_not_called()

    def test_repo_phrase_without_the_flag_refuses_before_opening_state(self) -> None:
        RepoConfigFake({"owner/repo": REPO_FILE}).install(self)
        opener = mock.Mock(side_effect=_ReachedError)
        with self.assertRaisesRegex(RuntimeError, "review trigger phrase is required"):
            _run_locked(opener, _args(trigger_phrase=None, apply=True))
        opener.assert_not_called()

    def test_flag_phrase_reaches_the_guarded_mutation(self) -> None:
        RepoConfigFake({"owner/repo": REPO_FILE}).install(self)
        opener = mock.Mock(side_effect=_ReachedError)
        with self.assertRaises(_ReachedError):
            _run_locked(opener, _args(apply=True))
        opener.assert_called_once()


if __name__ == "__main__":
    unittest.main()
