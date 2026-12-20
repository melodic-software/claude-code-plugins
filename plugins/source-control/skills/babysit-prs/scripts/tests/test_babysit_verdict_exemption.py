"""Which pull requests need a verifier verdict.

`babysit_verify_evidence.verdict_exemption` decides it once, and every path
that reads a verdict asks it: the merge gate (`babysit_merge.score_unattended`),
the dequeue judge (`Reader.queued_hold`) and the `evidence` command (invoked
manually or by `ci-status`). A dependency manager's pull request,
a `merge.synced-copy` App's sync and the lanes App's change to
`merge.baseline-file` alone need none on any path; any other pull request
needs one on every path, the lanes App's change to one other file included.

`TABLE` maps (pull request kind, path) to what the path says. The gate still
scores every diff but a synced copy's. With the `merge.baseline-file` and
`merge.synced-copy` keys unset, every path reads a verdict for those kinds too.
"""

from __future__ import annotations

import contextlib
import dataclasses
import io
import json
import pathlib
import sys
import unittest
from collections.abc import Callable
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge as merge  # noqa: E402
import babysit_merge_policy as policy  # noqa: E402
import babysit_verify_evidence as ve  # noqa: E402

REPO = "example-org/example-repo"
NUMBER = 41
HEAD = "a" * 40
BASE = "b" * 40
IDENTITY = "agent-lanes[bot]"
BASELINE = "docs/upstream/claude-code-native-surfaces.min.json"
SYNC_BRANCH = "chore/standards-sync"
SYNC_APP = 7
CONFIG = policy.PipelineConfig(
    "c" * 40, "C2", "pr-merge", IDENTITY, None, (), None,
    require_verifier_verdict=True,
    baseline_file=BASELINE,
    synced_copy_apps=(SYNC_APP,),
    synced_copy_branch=SYNC_BRANCH,
)  # fmt: skip
UNSET = dataclasses.replace(
    CONFIG, baseline_file=None, synced_copy_apps=(), synced_copy_branch=None
)
MISSING = ve.Evidence("verify:missing", HEAD, (), 0)
PASSING = ve.Evidence(None, HEAD, (), 0)
LANES_USER = {"login": IDENTITY, "type": "Bot", "id": 200}
ORDINARY = "ordinary"
OTHER_FILE = "one-other-file"
OTHER_PATH = "docs/a.md"
JUDGED = frozenset({ORDINARY, OTHER_FILE})
SCORED = "scored"


class ScoredError(Exception):
    """The gate went on to score the diff."""


def pull(
    user: dict[str, Any], *, ref: str = "feat/x", changed_files: int = 3
) -> dict[str, Any]:
    same = {"full_name": REPO}
    return {
        "number": NUMBER,
        "user": user,
        "changed_files": changed_files,
        "head": {"sha": HEAD, "ref": ref, "repo": same},
        "base": {"sha": BASE, "repo": same},
    }


PULLS = {
    ve.DEPENDENCY_MANAGER: pull(
        {"login": "dependabot[bot]", "type": "Bot", "id": 49699333}
    ),
    ve.NATIVE_BASELINE: pull(LANES_USER, changed_files=1),
    ve.SYNCED_COPY: pull(
        {"login": "standards-sync[bot]", "type": "Bot", "id": SYNC_APP}, ref=SYNC_BRANCH
    ),
    ORDINARY: pull(LANES_USER),
    OTHER_FILE: pull(LANES_USER, changed_files=1),
}
DEPENDENCY_MANAGERS = ("dependabot[bot]", "renovate[bot]")
DETAILS = {
    ve.DEPENDENCY_MANAGER: ve.DEPENDENCY_MANAGER_DETAIL,
    ve.NATIVE_BASELINE: ve.baseline_detail(BASELINE),
    ve.SYNCED_COPY: ve.synced_copy_detail(SYNC_BRANCH),
}


def changed(kind: str) -> tuple[tuple[mock.Mock, ...], bool]:
    """What `changed_files` reads for `kind`: `OTHER_PATH` for `OTHER_FILE`,
    else the baseline file alone."""
    path = OTHER_PATH if kind == OTHER_FILE else BASELINE
    return (mock.Mock(path=path, previous_path=None),), True


def the_gate(pr: dict[str, Any], config: policy.PipelineConfig) -> str | None:
    """The gate's refusal; for a pull request it does not score, the risk
    reason and the verify detail; `SCORED` once it scores the diff."""
    inputs = {
        "eligibility": policy.Eligibility(True, None, "C2"),
        "pr": pr,
        "config": config,
        "authority": policy.PR_MERGE,
        "branch": "main",
        "identity": IDENTITY,
        "permission": "write",
    }
    gated = policy.UnattendedPolicy(None, enabled=True, inputs=inputs)
    with mock.patch.object(merge, "_lane_evidence", side_effect=ScoredError):
        try:
            scored = merge.score_unattended(REPO, NUMBER, gated, frozenset())
        except ScoredError:
            return SCORED
    if scored.reason:
        return scored.reason
    return f"{scored.details['risk']['reason']}; {scored.details['verify']['detail']}"


def the_queue(pr: dict[str, Any], config: policy.PipelineConfig) -> str | None:
    """The dequeue judge's hold."""
    reader = ve.configured_reader(REPO, "main", config)
    with mock.patch.object(policy, "pull_request", return_value=pr):
        return reader.queued_hold(NUMBER)


def the_evidence_command(
    pr: dict[str, Any], config: policy.PipelineConfig
) -> str | None:
    """The `evidence` command's refusal, else the detail it reports."""
    out = io.StringIO()
    argv = ["evidence", "--lane-reviews", "--rung", "C2", "--repo", REPO]
    argv += ["--base-sha", BASE, str(NUMBER), HEAD]
    with (
        mock.patch.object(policy, "config_at", return_value=config),
        mock.patch.object(policy, "with_default_branch", return_value=config),
        mock.patch.object(policy, "pull_request", return_value=pr),
        mock.patch.object(ve, "lane_risk_refusal", return_value=None),
        contextlib.redirect_stdout(out),
    ):
        ve.main(argv)
    report = json.loads(out.getvalue())
    return report["refusal"] or report["detail"]


PATHS: dict[str, Callable[[dict[str, Any], policy.PipelineConfig], str | None]] = {
    "gate": the_gate,
    "queue": the_queue,
    "evidence": the_evidence_command,
}
DEP, BASELINE_ONLY, SYNCED = ve.DEPENDENCY_MANAGER, ve.NATIVE_BASELINE, ve.SYNCED_COPY

TABLE: dict[tuple[str, str], str | None] = {
    (DEP, "gate"): SCORED,
    (DEP, "queue"): None,
    (DEP, "evidence"): DETAILS[DEP],
    (BASELINE_ONLY, "gate"): SCORED,
    (BASELINE_ONLY, "queue"): None,
    (BASELINE_ONLY, "evidence"): DETAILS[BASELINE_ONLY],
    (SYNCED, "gate"): f"not-scored:{SYNCED}; {DETAILS[SYNCED]}",
    (SYNCED, "queue"): None,
    (SYNCED, "evidence"): DETAILS[SYNCED],
    (ORDINARY, "gate"): "verify:missing",
    (ORDINARY, "queue"): "verify:missing",
    (ORDINARY, "evidence"): "verify:missing",
    (OTHER_FILE, "gate"): "verify:missing",
    (OTHER_FILE, "queue"): "verify:missing",
    (OTHER_FILE, "evidence"): "verify:missing",
}


class EveryPathAsksOneExemption(unittest.TestCase):
    def test_each_kind_on_each_path(self) -> None:
        self.assertEqual(set(TABLE), {(kind, path) for kind in PULLS for path in PATHS})
        for (kind, path), want in TABLE.items():
            with (
                self.subTest(kind=kind, path=path),
                mock.patch.object(policy, "changed_files", return_value=changed(kind)),
                mock.patch.object(ve.Reader, "evidence", return_value=MISSING) as read,
            ):
                self.assertEqual(PATHS[path](PULLS[kind], CONFIG), want)
                self.assertEqual(read.called, kind in JUDGED)

    def test_every_dependency_manager_and_a_user_named_like_one(self) -> None:
        """Each dependency manager's Bot gets the `DEP` row on every path; a
        User with its login gets the `ORDINARY` one."""
        files = ((mock.Mock(path=BASELINE, previous_path=None),), True)
        for login in DEPENDENCY_MANAGERS + ("renovate",):
            for kind, user_type in ((DEP, "Bot"), (ORDINARY, "User")):
                pr = pull({"login": login, "type": user_type, "id": 9})
                for path in PATHS:
                    with (
                        self.subTest(login=login, type=user_type, path=path),
                        mock.patch.object(policy, "changed_files", return_value=files),
                        mock.patch.object(
                            ve.Reader, "evidence", return_value=MISSING
                        ) as read,
                    ):
                        self.assertEqual(PATHS[path](pr, CONFIG), TABLE[(kind, path)])
                        self.assertEqual(read.called, kind == ORDINARY)


class TheExemptionReadsItsSettings(unittest.TestCase):
    def test_a_reader_and_its_config_decide_alike(self) -> None:
        reader = ve.configured_reader(REPO, "main", CONFIG)
        for kind, pr in PULLS.items():
            with (
                self.subTest(kind=kind),
                mock.patch.object(policy, "changed_files", return_value=changed(kind)),
            ):
                want = None if kind in JUDGED else ve.Exemption(kind, DETAILS[kind])
                self.assertEqual(ve.verdict_exemption(REPO, pr, CONFIG), want)
                self.assertEqual(ve.verdict_exemption(REPO, pr, reader), want)

    def test_an_unset_key_exempts_nothing(self) -> None:
        """With `merge.baseline-file` and `merge.synced-copy` unset, the
        baseline change and the synced copy need a verdict like any other
        pull request: every path reads it and holds on a missing one, and the
        gate scores the diff once the verdict allows the merge."""
        runs = [(path, MISSING, "verify:missing") for path in PATHS]
        runs.append(("gate", PASSING, SCORED))
        for kind in (BASELINE_ONLY, SYNCED):
            self.assertIsNone(ve.verdict_exemption(REPO, PULLS[kind], UNSET))
            for path, verdict, want in runs:
                with (
                    self.subTest(kind=kind, path=path, verdict=verdict.refusal),
                    mock.patch.object(
                        policy, "changed_files", return_value=changed(kind)
                    ),
                    mock.patch.object(
                        ve.Reader, "evidence", return_value=verdict
                    ) as read,
                ):
                    self.assertEqual(PATHS[path](PULLS[kind], UNSET), want)
                    self.assertTrue(read.called)

    def test_every_dependency_manager_is_exempt(self) -> None:
        reader = ve.configured_reader(REPO, "main", CONFIG)
        want = ve.Exemption(DEP, DETAILS[DEP])
        for login in DEPENDENCY_MANAGERS:
            bot = pull({"login": login, "type": "Bot", "id": 9})
            with self.subTest(login=login):
                self.assertEqual(ve.verdict_exemption(REPO, bot, CONFIG), want)
                self.assertEqual(ve.verdict_exemption(REPO, bot, reader), want)

    def test_a_user_named_like_a_dependency_manager_is_not_exempt(self) -> None:
        for login in DEPENDENCY_MANAGERS + ("renovate",):
            person = pull({"login": login, "type": "User", "id": 9})
            with self.subTest(login=login):
                self.assertIsNone(ve.verdict_exemption(REPO, person, CONFIG))


if __name__ == "__main__":
    unittest.main()
