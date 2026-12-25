from __future__ import annotations

import argparse
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_state as state
import guarded_mutation
from babysit_lease import LeaseHeldError

HEAD = "a" * 40
OTHER_LEASE_ID = "other-token"


def _args(
    *, apply: bool, token: str | None = None, pin: str = HEAD
) -> argparse.Namespace:
    return argparse.Namespace(
        pr="owner/repo#1",
        apply=apply,
        lease_token=token,
        expected_head_sha=pin,
    )


def _write_snapshot(state_dir: pathlib.Path, head: str = HEAD) -> None:
    state.write_state(
        state.state_path_for(state_dir),
        {
            "schema_version": state.STATE_SCHEMA_VERSION,
            "prs": {
                "owner/repo#1": {"head_sha": head},
            },
        },
    )


class GuardedMutationRefusalTest(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.state_dir = pathlib.Path(tmp.name)

    def _begin(self, args: argparse.Namespace) -> guarded_mutation.GuardedMutation:
        return guarded_mutation.begin_guarded_mutation(
            args, self.state_dir, state.state_path_for(self.state_dir)
        )

    def test_missing_snapshot_is_refused(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "missing snapshot state"):
            self._begin(_args(apply=False))

    def test_head_pin_mismatch_is_refused(self) -> None:
        _write_snapshot(self.state_dir)
        with self.assertRaisesRegex(RuntimeError, "does not match --expected-head-sha"):
            self._begin(_args(apply=False, pin="b" * 40))

    def test_apply_without_a_lease_token_is_refused(self) -> None:
        _write_snapshot(self.state_dir)
        with self.assertRaisesRegex(ValueError, "lease token is required"):
            self._begin(_args(apply=True, token=None))

    def test_apply_with_the_wrong_lease_token_is_refused(self) -> None:
        _write_snapshot(self.state_dir)
        leases = guarded_mutation.leases
        acquired = leases.acquire(
            leases.lease_path(self.state_dir, "worker", "owner/repo#1"),
            leases.LeaseRequest(
                "worker", "owner-token", None, leases.DEFAULT_WORKER_TTL_SECONDS
            ),
        )
        self.assertEqual(acquired["token"], "owner-token")
        with self.assertRaises(LeaseHeldError):
            self._begin(_args(apply=True, token=OTHER_LEASE_ID))

    def test_dry_run_returns_the_live_snapshot_record(self) -> None:
        _write_snapshot(self.state_dir)
        opened = self._begin(_args(apply=False, pin="a" * 12))
        self.assertEqual(opened.head_sha, HEAD)
        self.assertIs(opened.pr_state, opened.state["prs"]["owner/repo#1"])


if __name__ == "__main__":
    unittest.main()
