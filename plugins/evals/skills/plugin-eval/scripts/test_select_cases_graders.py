#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_classifier.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/skills/plugin-eval/scripts/grader_proof.py plugins/evals/skills/plugin-eval/scripts/eval_visibility.py plugins/evals/skills/plugin-eval/scripts/suite_refs.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/skills/validate/scripts/empty-bunfig.toml plugins/evals/scripts/case_skills.py
import json
import os
import shutil
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

import select_test_helpers

os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

HELPERS: Any = select_test_helpers
BUN_CONFIG = HELPERS.SCRIPT.parents[2] / "validate" / "scripts" / "empty-bunfig.toml"

CASE = "plugins/demo/evals/greets/"
YAML = CASE + "case.yaml"
SKILL = "plugins/demo/skills/one/SKILL.md"
CASE_YAML = """\
schema_version: "1"
name: greets
execution:
  allowed_tools: [Read, Skill]
graders:
  - name: says-hello
    type: regex
    pattern: "hello"
  - name: fired
    type: tool_used
    tool: Skill
    input_match: '"skill":"demo:one"'
  - name: few-writes
    type: tool_used
    tool: Write
    min: 0
    max: 0
  - name: order
    type: tool_order
    before: Read
    after: Write
  - name: made
    type: file_exists
    path: "a.md"
"""
FIX = ('pattern: "hello"', 'pattern: "hello|hi"')
SAMPLES: dict[str, Any] = {
    "pass": [{"answer": "hello there"}, {"answer": "hi there"}],
    "fail": [{"answer": "bye"}],
}
WRITE: dict[str, Any] = {"tool": "Write", "input": {}}
READ: dict[str, Any] = {"tool": "Read", "input": {}}


def _calls(skill: str) -> dict[str, Any]:
    return {"answer": [{"tool": "Skill", "input": {"skill": skill}}]}


@unittest.skipIf(os.name == "nt", "the engines on PATH are /bin/sh scripts")
@unittest.skipUnless(shutil.which("node"), "needs node")
class SampleProvenGraderTest(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name).resolve() / "repo"
        self.bin = self.repo.parent / "bin"
        self.bin.mkdir()
        bun = 'printf "%s\\n%s\\n" "$PWD" "$1" >"$0.log"\nshift\n'
        for name, program, before in (
            ("git", "git", ""),
            ("node", "node", ""),
            ("bun", "node", bun),
        ):
            path = self.bin / name
            path.write_text(
                f'#!/bin/sh\n{before}exec "{shutil.which(program)}" "$@"\n',
                encoding="utf-8",
            )
            path.chmod(0o755)
        patched = mock.patch.dict(os.environ, {"PATH": str(self.bin)})
        patched.start()
        self.addCleanup(patched.stop)
        self.write("plugins/demo/.claude-plugin/plugin.json", '{"name": "demo"}')
        self.write(SKILL, '---\ndescription: "Greet."\n---\n\n# One\n\nGreet.\n')
        self.write(CASE + "prompt.md", "/demo:one Greet me.\n")
        self.write(YAML, CASE_YAML)
        self.write(CASE + "graders/tone.md", "---\ntype: llm\n---\n\nIs it warm?\n")
        self.write(CASE + "graders/bye.md", "---\ntype: regex\n---\n\nbye\n")
        self.write("plugins/demo/evals/other/prompt.md", "/demo:one Again.\n")
        self.write(
            "plugins/demo/evals/other/case.yaml", CASE_YAML.replace("greets", "other")
        )
        HELPERS._git(self.repo, "init", "-q")
        HELPERS.commit_base(self.repo, "base")

    def write(self, rel_path: str, text: str) -> None:
        path = self.repo / rel_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def edit(self, rel_path: str, old: str, new: str) -> None:
        text = (self.repo / rel_path).read_text(encoding="utf-8")
        self.assertIn(old, text)
        self.write(rel_path, text.replace(old, new, 1))

    def samples(self, name: str, data: Any) -> None:
        self.write(f"{CASE}samples/{name}.json", json.dumps(data))

    def fix(self) -> None:
        self.edit(YAML, *FIX)
        self.samples("says-hello", SAMPLES)

    def reset(self) -> None:
        HELPERS._git(self.repo, "checkout", "-q", "-f", "--detach", "base")

    def selected(self) -> dict[str, Any]:
        HELPERS._commit_all(self.repo, "change")
        done = HELPERS._run_select(self.repo, as_json=True)
        self.assertEqual(0, done.returncode, done.stderr)
        return json.loads(done.stdout)["plugins/demo"]

    def assert_runs(self) -> None:
        self.assertIn("greets", self.selected()["cases"])

    def assert_no_run(self) -> None:
        block = self.selected()
        self.assertEqual([], block["cases"])
        self.assertEqual(["greets"], block["affected-no-run"])
        self.assertEqual(0, block["agent-runs"])

    def test_a_proven_grader_change_runs_nothing(self) -> None:
        for name, rel_path, edit, data in (
            ("says-hello", YAML, FIX, SAMPLES),
            (
                "bye",
                CASE + "graders/bye.md",
                ("\nbye\n", "\nbye|ciao\n"),
                {"pass": [{"answer": "ciao"}], "fail": [{"answer": "hi"}]},
            ),
            (
                "few-writes",
                YAML,
                ("max: 0", "max: 1"),
                {"pass": [{"answer": [WRITE]}], "fail": [{"answer": [WRITE, WRITE]}]},
            ),
            (
                "made",
                YAML,
                ("a.md", "*.md"),
                {"pass": [{"answer": ["b.md"]}], "fail": [{"answer": ["b.txt"]}]},
            ),
            (
                "fired",
                YAML,
                ('"demo:one"', '"(?:demo:)?one"'),
                {"pass": [_calls("one")], "fail": [_calls("demo:two")]},
            ),
        ):
            with self.subTest(name):
                self.reset()
                self.edit(rel_path, *edit)
                self.samples(name, data)
                self.assert_no_run()

    def test_bun_starts_in_the_callers_folder_without_its_bunfig(self) -> None:
        self.fix()
        self.assert_no_run()
        folder, option = (self.bin / "bun.log").read_text().splitlines()
        self.assertEqual(Path.cwd().resolve(), Path(folder).resolve())
        self.assertEqual(f"--config={BUN_CONFIG}", option)
        self.assertEqual("", BUN_CONFIG.read_text(encoding="utf-8"))

    def test_samples_that_do_not_prove_the_change_keep_the_run(self) -> None:
        hello = {"answer": "hello"}
        none: list[Any] = []
        for name, pattern, samples in (
            ("no must-pass", "hello|hi", {**SAMPLES, "pass": none}),
            ("no must-fail", "hello|hi", {**SAMPLES, "fail": none}),
            ("the old one was right", "hello|hi", {**SAMPLES, "pass": [hello]}),
            ("the new one is wrong", "hallo", SAMPLES),
            ("the new one does not compile", "hello|(hi", SAMPLES),
            ("Python-only syntax", "\\\\Ahi|hello", SAMPLES),
            ("not the sample shape", "hello|hi", {"passes": SAMPLES["pass"]}),
            ("no samples", "hello|hi", None),
        ):
            with self.subTest(name):
                self.reset()
                self.edit(YAML, FIX[0], f'pattern: "{pattern}"')
                if samples is not None:
                    self.samples("says-hello", samples)
                self.assert_runs()

    def test_any_other_change_keeps_the_run(self) -> None:
        regex = "    type: regex"
        for name, rel_path, old, new in (
            ("prompt", CASE + "prompt.md", "Greet me", "Greet us"),
            ("tools", YAML, "[Read, Skill]", "[Read, Grep, Skill]"),
            ("target", YAML, regex, regex + "\n    target: files"),
            ("weight", YAML, regex, regex + "\n    weight: 2"),
            ("arm", YAML, regex, regex + "\n    arm: both"),
            ("name", YAML, "says-hello", "says-hi"),
            ("option of another type", YAML, regex, regex + "\n    min: 1"),
            ("unproven grader", YAML, "max: 0", "max: 1"),
            ("a bound of another kind", YAML, "max: 0", "max: false"),
            ("judged grader", CASE + "graders/tone.md", "warm", "kind"),
            (
                "comment in a grader file",
                CASE + "graders/bye.md",
                "\n---",
                "\n# x\n---",
            ),
            ("added skill text", SKILL, "Greet.\n", "Greet.\n\nBe kind.\n"),
        ):
            with self.subTest(name):
                self.reset()
                self.fix()
                self.edit(rel_path, old, new)
                self.assert_runs()

    def test_an_added_file_keeps_the_run(self) -> None:
        for rel_path in (
            CASE + "graders/new.md",
            CASE + "setup.sh",
            "plugins/demo/evals/mocks/server/tool.md",
            "plugins/demo/hooks/hooks.json",
        ):
            with self.subTest(rel_path):
                self.reset()
                self.fix()
                self.write(rel_path, "---\ntype: regex\n---\n\nhi\n")
                self.assert_runs()

    def test_a_grader_whose_samples_cannot_stand_for_a_run_keeps_the_run(self) -> None:
        trace = "    type: regex\n    target: trace\n"
        for name, base, edit, data in (
            ("says-hello", ("    type: regex\n", trace), FIX, SAMPLES),
            (
                "few-writes",
                None,
                ("tool: Write", "tool: Read"),
                {"pass": [{"answer": [WRITE]}], "fail": [{"answer": [READ]}]},
            ),
            (
                "order",
                None,
                ("after: Write", "after: Edit"),
                {
                    "pass": [{"answer": [READ, {"tool": "Edit"}]}],
                    "fail": [{"answer": [READ]}],
                },
            ),
            (
                "fired",
                None,
                ("demo:one", "demo:two"),
                {"pass": [_calls("demo:two")], "fail": [_calls("demo:one")]},
            ),
        ):
            with self.subTest(name):
                self.reset()
                if base:
                    self.edit(YAML, *base)
                    HELPERS.commit_base(self.repo, "new base")
                self.edit(YAML, *edit)
                self.samples(name, data)
                self.assert_runs()

    def test_a_dropped_earlier_sample_keeps_the_run(self) -> None:
        self.samples("says-hello", {"pass": [], "fail": [{"answer": "high"}]})
        HELPERS.commit_base(self.repo, "a sample the new grader fails")
        self.fix()
        self.assert_runs()

    def test_a_case_that_can_reach_its_folder_keeps_the_run(self) -> None:
        self.edit(YAML, "execution:", "context:\n  add_dirs: [samples]\nexecution:")
        HELPERS.commit_base(self.repo, "a case that shows its samples")
        self.fix()
        self.assert_runs()

    def test_another_cases_change_does_not_borrow_the_proof(self) -> None:
        self.fix()
        self.edit("plugins/demo/evals/other/case.yaml", "hello", "hey")
        block = self.selected()
        self.assertEqual(["other"], block["cases"])
        self.assertEqual(["greets"], block["affected-no-run"])

    def test_without_the_engine_claude_code_uses_the_run_stays(self) -> None:
        (self.bin / "bun").unlink()
        self.fix()
        self.assert_runs()

    def test_a_shared_grader_file_keeps_the_run(self) -> None:
        self.edit(
            "plugins/demo/evals/other/case.yaml",
            "execution:",
            "context:\n  scaffold_script: scaffold.sh\nexecution:",
        )
        self.write(
            "plugins/demo/evals/other/scaffold.sh",
            '#!/usr/bin/env bash\ncat "$(dirname "${BASH_SOURCE[0]}")/../greets/graders/bye.md" >ref.md\n',
        )
        HELPERS.commit_base(self.repo, "another case cites greets grader")
        self.edit(CASE + "graders/bye.md", "\nbye\n", "\nbye|ciao\n")
        self.samples("bye", {"pass": [{"answer": "ciao"}], "fail": [{"answer": "hi"}]})
        block = self.selected()
        self.assertIn("greets", block["cases"])
        self.assertIn("other", block["cases"])

    def test_a_script_naming_a_changed_grader_file_keeps_the_run(self) -> None:
        self.edit(
            YAML,
            "execution:",
            "context:\n  scaffold_script: scaffold.sh\nexecution:",
        )
        self.write(
            CASE + "scaffold.sh",
            "#!/usr/bin/env bash\necho bye.md >out.txt\n",
        )
        HELPERS.commit_base(self.repo, "scaffold mentions changed grader basename")
        self.edit(CASE + "graders/bye.md", "\nbye\n", "\nbye|ciao\n")
        self.samples("bye", {"pass": [{"answer": "ciao"}], "fail": [{"answer": "hi"}]})
        self.assert_runs()

    def test_an_invalid_old_grader_keeps_the_run(self) -> None:
        self.edit(YAML, 'pattern: "hello"', 'pattern: "hello"\n    match: bogus')
        HELPERS.commit_base(self.repo, "old grader has invalid match")
        self.edit(YAML, 'pattern: "hello"\n    match: bogus', 'pattern: "hello|hi"')
        self.samples("says-hello", SAMPLES)
        self.assert_runs()


if __name__ == "__main__":
    unittest.main()
