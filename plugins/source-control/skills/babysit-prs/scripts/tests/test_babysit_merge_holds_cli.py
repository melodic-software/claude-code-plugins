# test-scope: docs/conventions/pr-pipeline.yaml .github/scripts/pr-merge/merge-holds.mjs plugins/source-control/lib/merge-holds.mjs lib/carry-refuses.json plugins/source-control/skills/babysit-prs/scripts/babysit_merge_holds_cli.py plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy*.py plugins/source-control/skills/babysit-prs/scripts/diff_risk.py
"""CLI boundary, worker lifecycle, and floor/carry-refuses coverage for `babysit_merge_holds_cli`."""

from __future__ import annotations

import json
import os
import pathlib
import shutil
import subprocess
import sys
import unittest
from collections.abc import Callable
from typing import Any, cast
from unittest import mock

os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_holds_cli as merge_holds_cli
import babysit_merge_policy as policy
import diff_risk as risk

from tests import node_gate

_needs_node: Callable[[Any], Any] = cast(Any, node_gate).needs_node

ROOT = pathlib.Path(__file__).resolve().parents[6]
ROWS = policy.floor_paths_in(
    (ROOT / "docs/conventions/pr-pipeline.yaml").read_text(encoding="utf-8")
)
FLOOR = risk.floor_for(ROWS)
MODULE = ROOT / ".github/scripts/pr-merge/merge-holds.mjs"
_NODE = shutil.which("node") or "node"
_HEAD = "a" * 40
_OLD = "c" * 40
_MAIN = "5" * 40


def _run_cli(
    *args: str, stdin: str | None = None, check: bool = True
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [_NODE, str(MODULE), *args],
        input=stdin,
        capture_output=True,
        text=True,
        check=check,
    )


def _pushed(files: list[str], **extra: Any) -> dict[str, Any]:
    return {
        "status": "ahead",
        "behind_by": 0,
        "files": [{"filename": f, "status": "modified", "patch": "+x"} for f in files],
        "commits": [{"sha": _HEAD}],
        "total_commits": 1,
    } | extra


class BundledMergeHoldsFloorCoverage(unittest.TestCase):
    def test_bundled_merge_holds_is_on_the_floor_and_carry_refuses(self) -> None:
        rel = policy.MERGE_HOLDS.resolve().relative_to(ROOT).as_posix()
        self.assertTrue(
            any(risk.glob_match(g, rel) for g in FLOOR.all),
            f"{rel} is not covered by FLOOR.all",
        )
        self.assertTrue(
            any(risk.glob_match(g, rel) for g in FLOOR.high),
            f"{rel} is not covered by FLOOR.high",
        )
        self.assertTrue(
            any(risk.glob_match(g, rel) for g in policy.CARRY_REFUSES),
            f"{rel} is not covered by CARRY_REFUSES",
        )


@_needs_node
class TheCliBoundaryDelegatesToMergeHolds(unittest.TestCase):
    """Contract and worker-lifecycle tests at the `merge-holds.mjs eval` CLI
    boundary."""

    def test_cli_eval_rejects_bad_usage_unknown_op_and_bad_json(self) -> None:
        for argv, stdin in (
            (("eval",), None),
            (("eval", "unknown-op"), "{}"),
            (("eval", "names-pull"), "{not-json"),
        ):
            with self.subTest(argv=argv):
                proc = _run_cli(*argv, stdin=stdin, check=False)
                self.assertEqual(proc.returncode, 2)
                self.assertIn("merge-holds eval:", proc.stderr)
        stream = _run_cli(
            "eval",
            "--stream",
            stdin='{"op":"names-pull","args":{"text":"see #7","number":7}}\n{"op":"nope","args":{}}\n',
        )
        replies = [json.loads(line) for line in stream.stdout.splitlines()]
        self.assertEqual(replies[0], {"ok": True, "result": True})
        self.assertFalse(replies[1]["ok"])
        self.assertIn("unknown eval operation", replies[1]["error"])

    def test_lifters_and_auto_dismissed_contract(self) -> None:
        review: dict[str, Any] = {
            "id": 41,
            "user": {"id": 1, "login": "u1", "type": "User"},
            "state": "APPROVED",
            "commit_id": _HEAD,
            "submitted_at": "2026-10-26T16:41:00Z",
        }
        dismissed = review | {"state": "DISMISSED", "commit_id": _OLD}
        stale = {
            "event": "review_dismissed",
            "actor": {"login": "lanes[bot]", "type": "Bot"},
            "dismissed_review": {
                "review_id": 41,
                "state": "approved",
                "dismissal_message": None,
                "dismissal_commit_id": _HEAD,
            },
        }
        cli = json.loads(
            _run_cli(
                "eval",
                "path-lifters",
                stdin=json.dumps({"reviews": [review], "humans": [1], "head": _HEAD}),
            ).stdout
        )
        self.assertEqual(policy.path_lifters([review], {1}, _HEAD), cli)
        self.assertEqual(policy.path_lifters([review], {2}, _HEAD), [])
        dismissed_map = policy.auto_dismissed([stale])
        self.assertEqual(dismissed_map, {"41": _HEAD})
        self.assertEqual(
            policy.lifts_of([dismissed], {1}, dismissed_map),
            [("u1", _OLD, _HEAD)],
        )

    def test_carry_and_net_change_contract(self) -> None:
        patch = {
            "filename": "a.tf",
            "status": "modified",
            "patch": "@@ -1 +1 @@\n-a\n+b",
        }
        then = {
            "files": [patch],
            "commits": [{"sha": _OLD, "parents": [{"sha": _MAIN}]}],
            "total_commits": 1,
        }
        now = {
            "files": [patch],
            "commits": [
                {"sha": _OLD, "parents": [{"sha": _MAIN}]},
                {"sha": _HEAD, "parents": [{"sha": _OLD}, {"sha": _MAIN}]},
            ],
            "total_commits": 2,
        }
        self.assertTrue(policy.same_net_change(then, now))
        self.assertTrue(policy.base_merges_only(then, now, _OLD, {_MAIN}))
        self.assertTrue(policy.base_merge_carry(then, now, _OLD, {_MAIN}))
        self.assertFalse(policy.base_merge_carry(then, now, _OLD, set()))
        self.assertTrue(
            policy.approval_carry(
                then, now, _OLD, {_MAIN}, None, None, None, None, floor=FLOOR
            )
        )
        self.assertTrue(policy.ungated_since(_pushed(["docs/a.md"]), [], floor=FLOOR))
        self.assertFalse(
            policy.ungated_since(_pushed(["docs/a.md"]), ["docs/**"], floor=FLOOR)
        )
        diff = "diff --git a/a.tf b/a.tf\n--- a/a.tf\n+++ b/a.tf\n@@ -1 +1 @@\n-a\n+b\n"
        parsed = policy.diff_files(diff)
        self.assertEqual(len(parsed or []), 1)
        self.assertTrue(policy.diff_covers({"files": [patch]}, parsed))
        self.assertFalse(policy.needs_diff({"files": [patch]}))

    def test_cost_decision_notices_exemptions_and_refs_contract(self) -> None:
        self.assertTrue(policy.names_pull("approved for #7.", 7))
        self.assertFalse(policy.names_pull("approved for #70.", 7))
        self.assertEqual(
            policy.decision_gaps('**Decision recorded.** Cost: ok\nverbatim: "yes"'), []
        )
        self.assertIn("quote", policy.decision_gaps("**Decision recorded.** Cost: ok"))
        self.assertEqual(
            policy.lane_change(
                {"files": [{"filename": ".github/workflows/pr-review-hosted.yml"}]}
            ),
            "a review-lane workflow",
        )
        self.assertIsNone(policy.lane_change({"files": [{"filename": "docs/a.md"}]}))
        msg = f"claude-lane-hold lane=claude-review sha={_HEAD} criteria=cost label=needs-human"
        notices = policy.cost_notices(
            [{"annotation_level": "notice", "message": msg}],
            _HEAD,
            "2026-01-02T12:00:00Z",
        )
        self.assertEqual(policy.decided_head(notices, "2026-01-03T00:00:00Z"), _HEAD)
        moves = [{"after": _HEAD, "timestamp": "2026-01-02T11:00:00Z"}]
        self.assertIsNone(
            policy.unran_head(moves, [[_HEAD], [_HEAD]], _HEAD, "2026-01-03T00:00:00Z")
        )
        repo = {"full_name": "o/r"}
        pull = {
            "user": {"login": "melodic-standards-sync[bot]", "id": 7, "type": "Bot"},
            "head": {"ref": "chore/standards-sync", "repo": repo},
            "base": {"repo": repo},
        }
        self.assertTrue(policy.synced_copy(pull, (7,), "chore/standards-sync"))
        self.assertFalse(policy.synced_copy(pull, (8,), "chore/standards-sync"))
        self.assertTrue(
            policy.baseline_only(
                {"user": {"login": "lanes[bot]", "type": "Bot"}},
                "lanes[bot]",
                "docs/base.json",
                ["docs/base.json"],
            )
        )
        self.assertEqual(policy.refs_issue("Refs: #42\n"), (42, None))
        self.assertEqual(
            policy.refs_issue("Refs: o/r#42\n"), (None, policy.REFS_NOT_PLAIN)
        )

    def test_missing_node_fails_closed_with_policy_read_error(self) -> None:
        merge_holds_cli._close_merge_holds_worker()
        try:
            with (
                mock.patch.object(merge_holds_cli.shutil, "which", return_value=None),
                self.assertRaisesRegex(policy.PolicyReadError, "node executable"),
            ):
                policy.names_pull("for #7", 7)
        finally:
            merge_holds_cli._close_merge_holds_worker()

    def test_worker_spawns_with_stderr_devnull(self) -> None:
        merge_holds_cli._close_merge_holds_worker()
        try:
            with (
                mock.patch.object(
                    merge_holds_cli.subprocess, "Popen", wraps=subprocess.Popen
                ) as popen,
                mock.patch.object(
                    merge_holds_cli.threading,
                    "Thread",
                    wraps=merge_holds_cli.threading.Thread,
                ) as thread_cls,
            ):
                self.assertTrue(policy.names_pull("for #7", 7))
                self.assertFalse(policy.names_pull("for #70", 7))
            self.assertEqual(popen.call_count, 1)
            self.assertEqual(thread_cls.call_count, 1)
            self.assertEqual(popen.call_args.kwargs.get("stderr"), subprocess.DEVNULL)
        finally:
            merge_holds_cli._close_merge_holds_worker()

    def test_worker_read_timeout_fails_closed_and_kills_hung_worker(self) -> None:
        merge_holds_cli._close_merge_holds_worker()
        spawned: list[subprocess.Popen[str]] = []
        real_popen = subprocess.Popen

        def spawn_hung(*_args: Any, **_kwargs: Any) -> subprocess.Popen[str]:
            proc = real_popen(
                [sys.executable, "-c", "import time; time.sleep(60)"],
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                encoding="utf-8",
                bufsize=1,
            )
            spawned.append(proc)
            return proc

        try:
            with (
                mock.patch.object(
                    merge_holds_cli.subprocess, "Popen", side_effect=spawn_hung
                ),
                mock.patch.object(merge_holds_cli, "_REPLY_TIMEOUT_S", 0.15),
                self.assertRaisesRegex(policy.PolicyReadError, "timed out"),
            ):
                merge_holds_cli.merge_holds_eval(
                    "names-pull", {"text": "for #7", "number": 7}
                )
            self.assertEqual(len(spawned), 1)
            self.assertIsNotNone(spawned[0].poll())
            self.assertTrue(policy.names_pull("for #7", 7))
        finally:
            merge_holds_cli._close_merge_holds_worker(force=True)
            for proc in spawned:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait(timeout=2.0)

    def test_review_lanes_contract(self) -> None:
        js_lanes: list[Any] = policy.merge_holds_eval("review-lanes", {})
        cli_lanes: list[Any] = json.loads(
            _run_cli("eval", "review-lanes", stdin="{}").stdout
        )
        self.assertEqual(js_lanes, cli_lanes)
        py_lanes = [(wf, list(checks)) for wf, checks in policy.REVIEW_LANES]
        legacy_checks: dict[str, list[str]] = {
            "pr-review-hosted.yml": [
                "PR Review / claude-review-status",
                "pr-review / claude-review-status",
                "PR Review / Claude",
                "pr-review / Claude",
            ],
            "pr-review-security-hosted.yml": [
                "PR Review Security / security-review",
                "pr-review-security / security-review",
                "PR Review Security / Claude",
                "pr-review-security / Claude",
            ],
        }
        self.assertEqual([wf for wf, _ in js_lanes], [wf for wf, _ in py_lanes])
        for (js_wf, js_checks), (py_wf, py_checks) in zip(
            js_lanes, py_lanes, strict=True
        ):
            with self.subTest(workflow=js_wf):
                self.assertEqual(js_wf, py_wf)
                extra = legacy_checks[py_wf]
                self.assertEqual(
                    [name for name in py_checks if name not in extra],
                    js_checks,
                )
                self.assertEqual(
                    [name for name in py_checks if name not in js_checks],
                    extra,
                )


if __name__ == "__main__":
    unittest.main()
