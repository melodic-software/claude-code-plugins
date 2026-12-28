# test-scope: plugins/source-control/skills/babysit-prs/scripts/babysit_merge_prefilter.py plugins/source-control/skills/babysit-prs/scripts/tests/repo_config_fake.py plugins/source-control/lib/merge-holds.mjs plugins/source-control/lib/merge-holds/*.mjs plugins/source-control/lib/hold-path-classes.json plugins/source-control/skills/babysit-prs/scripts/babysit_delta.py plugins/source-control/skills/babysit-prs/scripts/babysit_lease.py plugins/source-control/skills/babysit-prs/scripts/guarded_mutation.py plugins/source-control/skills/babysit-prs/scripts/refresh_pr_branch.py
# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge.py plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_async.py
# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_review_evidence.py plugins/source-control/skills/babysit-prs/scripts/tests/fixtures/review_evidence/*
# test-scope: .github/scripts/lib/fixtures/standards-list-commits.json .github/scripts/lib/trusted-actors.mjs plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_unattended.py shared-files.json shared-files.mjs .github/scripts/lib/pipeline-libraries.mjs
from __future__ import annotations

import json
import pathlib
import shutil
import subprocess
import sys
import unittest
from typing import Any

if str(_SCRIPTS_DIR := pathlib.Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))
if str(_TESTS_DIR := pathlib.Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_TESTS_DIR))

import babysit_merge_policy as policy
import babysit_verify_evidence as ve
from babysit_verify_evidence_reader import Reader
from test_babysit_verify_evidence import (
    HEAD,
    LIST_V1,
    LIST_V2,
    NOW,
    OPTED_IN,
    PR,
    REPO,
    TRUSTED_LIB,
    fresh_standards,
    git,
    github,
    named,
    passing,
    pull,
    record,
    temp_env,
)


def _node_bin() -> str:
    found = shutil.which("node")
    assert found is not None, "node must be on PATH"
    return found


class TheResolverAndTheGateAgreeOnTheList(unittest.TestCase):
    PASS_STARTED = "2026-10-10T00:00:00Z"

    def setUp(self) -> None:
        self.enterContext(fresh_standards())
        self.root = temp_env(self)
        git(self.root, "init", "-q")
        self.commit("2026-10-01T00:00:00Z", list_text=json.dumps(LIST_V1), readme="one")

    def commit(
        self, at: str, list_text: str | None = None, readme: str | None = None
    ) -> None:
        listed = self.root / policy.STANDARDS_TRUSTED_ACTORS
        if list_text is not None:
            listed.parent.mkdir(parents=True, exist_ok=True)
            listed.write_text(list_text)
        if readme is not None:
            (self.root / "README.md").write_text(readme)
        git(self.root, "add", "-A")
        git(self.root, "commit", "-q", "-m", "change", at=at)

    def node(self, script: str) -> Any:
        return json.loads(
            subprocess.run(
                [_node_bin(), "--input-type=module", "-e", script],
                check=True,
                capture_output=True,
                text=True,
            )
            .stdout.strip()
            .splitlines()[-1]
        )

    def judged_blob(self) -> str:
        listed = self.root / policy.STANDARDS_TRUSTED_ACTORS
        blob = self.node(
            f"import {{ readFileSync }} from 'node:fs';"
            f"import {{ listBlob }} from {json.dumps(TRUSTED_LIB.as_uri())};"
            f"console.log(JSON.stringify(listBlob(readFileSync({json.dumps(str(listed))}))));"
        )
        self.assertEqual(
            blob, git(self.root, "rev-parse", f"HEAD:{policy.STANDARDS_TRUSTED_ACTORS}")
        )
        return blob

    def list_changed(self) -> str:
        return git(
            self.root,
            "log",
            "-1",
            "--format=%cI",
            "--",
            policy.STANDARDS_TRUSTED_ACTORS,
        )

    def gate_stale(self, blob: str | None, copy: bool = True) -> bool:
        fake = passing()
        fake.records[named(HEAD, "pass")] = record(
            **({} if blob is None else {"trusted_actors_blob": blob})
        )
        live = (self.root / policy.STANDARDS_TRUSTED_ACTORS).read_text()
        fake.team_yaml, fake.standards_actors = OPTED_IN, json.loads(live)
        fake.standards_list_changed = self.list_changed()
        if not copy:
            fake.actors = None
        with github(fake):
            refusal = Reader(REPO, "main", now=NOW).evidence(PR, HEAD, pull()).refusal
        self.assertIn(refusal, (None, ve.SPEC_CHANGED))
        return refusal == ve.SPEC_CHANGED

    def test_a_list_change_after_the_pass_is_stale(self) -> None:
        blob = self.judged_blob()
        self.commit("2026-10-15T00:00:00Z", list_text=json.dumps(LIST_V2))
        self.assertTrue(self.gate_stale(blob))

    def test_another_standards_file_changed_after_the_pass_is_fresh(
        self,
    ) -> None:
        blob = self.judged_blob()
        self.commit("2026-10-15T00:00:00Z", readme="two")
        self.assertFalse(self.gate_stale(blob))

    def test_no_recorded_blob_with_the_copy_there_is_fresh(self) -> None:
        self.assertFalse(self.gate_stale(None))

    def test_no_recorded_blob_with_the_copy_gone_weighs_the_list_s_change_time(
        self,
    ) -> None:
        self.commit("2026-10-05T00:00:00Z", list_text=json.dumps(LIST_V2))
        fresh = self.gate_stale(None, copy=False)
        self.commit("2026-10-20T00:00:00Z", list_text=json.dumps(LIST_V1))
        stale = self.gate_stale(None, copy=False)
        self.assertEqual((fresh, stale), (False, True))


class LegacyPipelineConfigFallback(unittest.TestCase):
    def test_own_agent_spec_falls_back_to_docs_conventions_pipeline(self) -> None:
        import own_agent_fake as oaf

        ok, fake = oaf.judge(config_path=policy.CONFIG_PATH)
        self.assertTrue(ok)
        self.assertGreaterEqual(fake.reads.get("config", 0), 1)


if __name__ == "__main__":
    unittest.main()
