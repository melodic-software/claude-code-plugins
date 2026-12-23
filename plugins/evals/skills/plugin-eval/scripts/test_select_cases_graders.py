#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_classifier.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/skills/plugin-eval/scripts/grader_proof.py plugins/evals/skills/plugin-eval/scripts/eval_visibility.py plugins/evals/skills/plugin-eval/scripts/suite_refs.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/skills/plugin-eval/scripts/select_test_helpers.py
"""Sample-proven grader edits in plugins/evals/skills/plugin-eval/scripts/select-cases.py."""

import importlib.util
import json
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))

from select_test_helpers import SCRIPT, _commit_all, _git, _write

_spec = importlib.util.spec_from_file_location("evals_select_cases", SCRIPT)
select = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(select)
grader_proof = select.grader_proof

CASE = "plugins/demo/evals/greets/"
CASE_YAML = """
schema_version: "1"
name: greets
execution:
  allowed_tools: [Read]
graders:
  - name: says-hello
    type: regex
    pattern: "{pattern}"
  - name: no-write
    type: tool_used
    tool: Write
    min: 0
    max: 0
"""
SAMPLES = {
    "pass": [{"answer": "hello there"}, {"answer": "hi there"}],
    "fail": [{"answer": ""}],
}
LLM = "---\ntype: llm\n---\n\n{}\n"


def _case_yaml(pattern="hello"):
    return CASE_YAML.replace("{pattern}", pattern)


def _put_samples(repo, data, name="says-hello"):
    _write(repo, f"{CASE}samples/{name}.json", json.dumps(data))


@unittest.skipUnless(shutil.which("node") or shutil.which("bun"), "needs a JS engine")
class SampleProvenGraderTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name).resolve()
        _git(self.repo, "init", "-q")
        _write(self.repo, "plugins/demo/.claude-plugin/plugin.json", '{"name": "demo"}')
        _write(
            self.repo,
            "plugins/demo/skills/one/SKILL.md",
            '---\ndescription: "Greet."\n---\n\n# One\n\nGreet the user.\n',
        )
        _write(self.repo, CASE + "prompt.md", "/demo:one Greet me.\n")
        _write(self.repo, CASE + "case.yaml", _case_yaml())
        _write(self.repo, CASE + "graders/tone.md", LLM.format("Is it warm?"))
        _write(self.repo, "plugins/demo/evals/other/prompt.md", "/demo:one Again.\n")
        _write(
            self.repo,
            "plugins/demo/evals/other/case.yaml",
            _case_yaml().replace("greets", "other"),
        )
        _commit_all(self.repo, "base")
        _git(self.repo, "tag", "base")
        self.fix()

    def fix(self, pattern="hello|hi", samples=SAMPLES):
        _write(self.repo, CASE + "case.yaml", _case_yaml(pattern))
        _put_samples(self.repo, samples)

    def edit(self, rel_path, old, new):
        path = self.repo / rel_path
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new), encoding="utf-8")

    def selected(self):
        _commit_all(self.repo, "change")
        base = _git(self.repo, "rev-parse", "base").strip()
        block = select.select_cases(str(self.repo), "base", base, False)["plugins/demo"]
        return block["cases"], block["affected-no-run"], block["agent-runs"]

    def assert_runs(self):
        cases, _, runs = self.selected()
        self.assertIn("greets", cases)
        self.assertGreater(runs, 0)

    def test_a_proven_grader_fix_needs_no_run(self):
        self.assertEqual(self.selected(), ([], ["greets"], 0))

    def test_a_proven_fix_in_a_grader_file_needs_no_run(self):
        grader = CASE + "graders/bye.md"
        _write(self.repo, CASE + "case.yaml", _case_yaml())
        (self.repo / CASE / "samples/says-hello.json").unlink()
        _write(self.repo, grader, "---\ntype: regex\n---\n\nbye\n")
        _commit_all(self.repo, "a grader file")
        _git(self.repo, "tag", "-f", "base")
        self.edit(grader, "\nbye\n", "\nbye|ciao\n")
        data = {"pass": [{"answer": "ciao"}], "fail": [{"answer": "hello"}]}
        _put_samples(self.repo, data, "bye")
        self.assertEqual(self.selected(), ([], ["greets"], 0))

    def test_a_proven_tool_grader_fix_needs_no_run(self):
        self.fix("hello")
        self.edit(CASE + "case.yaml", "max: 0", "max: 1")
        call = {"tool": "Write", "input": {}}
        data = {"pass": [{"answer": [call]}], "fail": [{"answer": [call, call]}]}
        _put_samples(self.repo, data, "no-write")
        self.assertEqual(self.selected(), ([], ["greets"], 0))

    def test_samples_that_do_not_prove_the_change_keep_the_run(self):
        hello = {"answer": "hello"}
        for name, pattern, samples in (
            ("no must-pass", "hello|hi", {"pass": [], "fail": [{"answer": "bye"}]}),
            ("no must-fail", "hello|hi", {"pass": [{"answer": "hi"}], "fail": []}),
            ("the old one was right", "hello|hi", {**SAMPLES, "pass": [hello]}),
            ("the new one is wrong", "hallo", SAMPLES),
            ("the new one does not compile", "hello|(hi", SAMPLES),
            ("JavaScript reads it differently", "\\\\Ahi|hello", SAMPLES),
            ("not the sample shape", "hello|hi", {"passes": []}),
        ):
            with self.subTest(name):
                self.fix(pattern, samples)
                self.assert_runs()

    def test_no_samples_keep_the_run(self):
        (self.repo / CASE / "samples/says-hello.json").unlink()
        self.assert_runs()

    def test_a_dropped_earlier_sample_keeps_the_run(self):
        _write(self.repo, CASE + "case.yaml", _case_yaml())
        _put_samples(self.repo, {"pass": [], "fail": [{"answer": "high"}]})
        _commit_all(self.repo, "a sample the new grader fails")
        _git(self.repo, "tag", "-f", "base")
        self.fix()
        self.assert_runs()

    def test_any_other_change_keeps_the_run(self):
        yaml = CASE + "case.yaml"
        skill = "plugins/demo/skills/one/SKILL.md"
        for name, rel_path, old, new in (
            ("prompt", CASE + "prompt.md", "Greet me", "Greet us"),
            ("tools", yaml, "[Read]", "[Read, Grep]"),
            ("target", yaml, "    type: regex", "    type: regex\n    target: trace"),
            ("weight", yaml, "    type: regex", "    type: regex\n    weight: 2"),
            ("arm", yaml, "    type: regex", "    type: regex\n    arm: both"),
            ("name", yaml, "says-hello", "says-hi"),
            ("unproven grader", yaml, "max: 0", "max: 1"),
            ("judged grader", CASE + "graders/tone.md", "warm", "kind"),
            ("added skill text", skill, "the user.", "the user.\n\nBe kind."),
        ):
            with self.subTest(name):
                _git(self.repo, "checkout", "-q", "-f", "base")
                self.fix()
                self.edit(rel_path, old, new)
                self.assert_runs()

    def test_an_added_file_keeps_the_run(self):
        for rel_path in (
            CASE + "graders/new.md",
            CASE + "setup.sh",
            "plugins/demo/evals/mocks/server/tool.md",
            "plugins/demo/hooks/hooks.json",
        ):
            with self.subTest(rel_path):
                _git(self.repo, "checkout", "-q", "-f", "base")
                self.fix()
                _write(self.repo, rel_path, "---\ntype: regex\n---\n\nhi\n")
                self.assert_runs()

    def test_a_case_that_can_reach_its_folder_keeps_the_run(self):
        self.edit(
            CASE + "case.yaml", "execution:", "context:\n  add_dirs: [.]\nexecution:"
        )
        self.fix_from_head_context()
        self.assert_runs()

    def fix_from_head_context(self):
        path = self.repo / CASE / "case.yaml"
        fixed = path.read_text(encoding="utf-8")
        path.write_text(fixed.replace("hello|hi", "hello"), encoding="utf-8")
        (self.repo / CASE / "samples/says-hello.json").unlink()
        _commit_all(self.repo, "a case that adds its own folder")
        _git(self.repo, "tag", "-f", "base")
        path.write_text(fixed, encoding="utf-8")
        _put_samples(self.repo, SAMPLES)

    def test_another_cases_change_does_not_borrow_the_proof(self):
        self.edit("plugins/demo/evals/other/case.yaml", "hello", "hey")
        self.assertEqual(self.selected()[:2], (["other"], ["greets"]))

    def test_no_javascript_engine_keeps_the_run(self):
        options = {"type": "regex", "pattern": "hello"}
        with (
            mock.patch.dict(os.environ, {"PATH": os.devnull}),
            self.assertRaises(grader_proof.UnprovenError),
        ):
            grader_proof._findings("says-hello", options, SAMPLES)


if __name__ == "__main__":
    unittest.main()
