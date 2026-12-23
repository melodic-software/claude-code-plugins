# test-scope: .github/workflows/pr-require-checks.yml .github/scripts/pr-merge/merge-holds.mjs
# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_async.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_unattended.py
# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_review_evidence.py plugins/source-control/skills/babysit-prs/scripts/tests/fixtures/review_evidence/*
# test-scope: plugins/source-control/skills/babysit-prs/scripts/*.py
"""The merge-queue pass check (`merge-holds.mjs` `verdictHold`) agrees with the
Python verifier gate (`babysit_verify_evidence`) on which runs count as a pass.

The run records are the gate suite's own forgeries and unfinished runs.
"""

from __future__ import annotations

import json
import pathlib
import shutil
import subprocess
import sys
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_postmerge as postmerge
import babysit_verify_evidence as ve
import test_babysit_verify_evidence as gate

from tests.node_gate import needs_node

RUNS = {
    "a completed success": {},
    **gate.UnauthenticatedArtifactsAreIgnored.FORGERIES,
    **gate.AFailCountsWhateverTheRunConcluded.UNFINISHED,
}


def gate_counts(run: dict[str, Any], verdict: str) -> bool:
    fake = gate.FakeGitHub([], {1: run})
    with mock.patch.object(postmerge, "gh_capture", side_effect=fake):
        state = ve.Reader(gate.REPO, "main")._run_state(1)
    return state == ve.COUNTED or (verdict == "fail" and state == ve.ORIGIN)


QUEUE_CHECK = (
    pathlib.Path(__file__).resolve().parents[6]
    / ".github/scripts/pr-merge/merge-holds.mjs"
)
HEAD_ONLY = {"head_sha"}


def queue_allows(records: list[list[dict[str, Any]]]) -> list[bool]:
    script = (
        f"import {{ verdictHold }} from {json.dumps(QUEUE_CHECK.as_uri())};"
        " const { records, repo } = JSON.parse(process.argv[1]);"
        " console.log(JSON.stringify(records.map((r) => verdictHold(r, repo) === null)));"
    )
    proc = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [
            shutil.which("node") or "node",
            "--input-type=module",
            "-e",
            script,
            json.dumps({"records": records, "repo": gate.REPO}),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    return json.loads(proc.stdout)


def queue_counts(runs: list[dict[str, Any]]) -> list[bool]:
    return queue_allows(
        [[{"name": "n", "verdict": "pass", "runId": 1, "run": run}] for run in runs]
    )


def queue_should_count(label: str) -> bool:
    return set(RUNS[label]) <= HEAD_ONLY or gate_counts(
        gate.run(1, **RUNS[label]), "pass"
    )


@needs_node
class TheQueueCheckAndTheGateAgree(unittest.TestCase):
    """ci-status's merge-queue pass check (merge-holds.mjs verdictHold)
    counts a pass from the runs the gate counts."""

    def test_a_pass_counts_from_the_same_runs(self) -> None:
        counted = queue_counts(
            [gate.run(1, **overrides) for overrides in RUNS.values()]
        )
        for label, js in zip(RUNS, counted, strict=True):
            with self.subTest(label):
                self.assertEqual(js, queue_should_count(label))
        self.assertIn(True, counted)
        self.assertIn(False, counted)


if __name__ == "__main__":
    unittest.main()
