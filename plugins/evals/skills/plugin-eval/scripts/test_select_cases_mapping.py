#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py plugins/evals/skills/plugin-eval/scripts/select_mapping.py plugins/evals/skills/plugin-eval/scripts/suite_refs.py plugins/evals/skills/plugin-eval/scripts/eval_visibility.py plugins/evals/skills/plugin-eval/scripts/no_run_text.py plugins/evals/scripts/case_skills.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/evals/scripts/case_covers.py
import tempfile
import unittest
from pathlib import Path

from select_test_helpers import (
    _add_compare_arms,
    _build_fixture_repo,
    _commit_all,
    _commit_base,
    _git,
    _parse_blocks,
    _run_select,
    _write,
)


class SelectCasesMappingTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name)
        _build_fixture_repo(self.repo)

    def tearDown(self):
        self._tmp.cleanup()

    def _blocks(self) -> dict[str, dict[str, str]]:
        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        return _parse_blocks(res.stdout)

    def _add_ok_case(self, case_dir: str, prompt: str) -> None:
        _write(self.repo, f"{case_dir}/prompt.md", prompt)
        _write(
            self.repo,
            f"{case_dir}/graders/ok.md",
            '---\ntype: regex\npattern: "ok"\n---\n',
        )

    def test_finding_02_cut_description_includes_skill_linked_cases(self):
        path = self.repo / "plugins/alpha/skills/one/SKILL.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace(
                'description: "Run alpha one checks. Use when checking alpha items."',
                'description: "Run alpha one checks only."',
            ),
            encoding="utf-8",
        )
        _commit_all(self.repo, "shorten description")

        blocks = self._blocks()
        self.assertEqual(
            "control-no-fire one-basic one-trigger opt-case",
            blocks["plugins/alpha"]["cases"],
        )
        self.assertEqual("20", blocks["plugins/alpha"]["agent-runs"])

    def test_finding_03_description_addition_with_repeated_tokens_is_additive(self):
        _write(
            self.repo,
            "plugins/alpha/skills/logs/SKILL.md",
            """
            ---
            description: check check logs
            ---

            # Logs

            Read the logs.
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/logs-case",
            "/alpha:logs inspect\n",
        )
        _commit_base(self.repo, "add logs skill")

        path = self.repo / "plugins/alpha/skills/logs/SKILL.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace(
                "description: check check logs",
                "description: check logs and check logs",
            ),
            encoding="utf-8",
        )
        _commit_all(self.repo, "additive repeated tokens")

        blocks = self._blocks()
        self.assertNotIn("cases", blocks["plugins/alpha"])
        self.assertEqual(
            "control-no-fire one-trigger opt-case",
            blocks["plugins/alpha"]["run-after-merge"],
        )

    def test_case_owned_scaffold_selects_the_cases_that_call_it(self):
        for name, scaffold in (
            ("posture-necessary", 'mkdir -p out\necho "$1" > out/mode\n'),
            (
                "posture-none",
                'bash "$(dirname "${BASH_SOURCE[0]}")/../posture-necessary/scaffold.sh" none\n',
            ),
        ):
            _write(
                self.repo,
                f"plugins/alpha/evals/{name}/case.yaml",
                f'schema_version: "1.1"\nname: {name}\ncontext:\n  scaffold_script: scaffold.sh\n',
            )
            self._add_ok_case(f"plugins/alpha/evals/{name}", "/alpha:one check\n")
            _write(
                self.repo,
                f"plugins/alpha/evals/{name}/scaffold.sh",
                "#!/usr/bin/env bash\n" + scaffold,
            )
        _commit_base(self.repo, "add a scaffold another case calls")

        path = self.repo / "plugins/alpha/evals/posture-necessary/scaffold.sh"
        path.write_text(
            path.read_text(encoding="utf-8") + "touch out/ready\n", encoding="utf-8"
        )
        _commit_all(self.repo, "edit the shared scaffold")

        blocks = self._blocks()
        self.assertEqual(
            "posture-necessary posture-none", blocks["plugins/alpha"]["cases"]
        )

    def test_finding_04_transitive_fixture_dependency_through_helper(self):
        _write(
            self.repo,
            "plugins/alpha/evals/fixtures/checkout-service/src/pricing.js",
            """
            export const price = 10;
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/fixtures/seed-checkout-service.sh",
            """
            #!/usr/bin/env bash
            src="$(dirname "${BASH_SOURCE[0]}")/checkout-service"
            mkdir -p src
            cp "$src/src/pricing.js" src/pricing.js
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/find-unattended-run-cap-from-config/case.yaml",
            """
            schema_version: "1.1"
            name: find-unattended-run-cap-from-config
            context:
              scaffold_script: scaffold.sh
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/find-unattended-run-cap-from-config",
            "/alpha:one check checkout\n",
        )
        _write(
            self.repo,
            "plugins/alpha/evals/find-unattended-run-cap-from-config/scaffold.sh",
            """
            #!/usr/bin/env bash
            bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/seed-checkout-service.sh"
            """,
        )
        _commit_base(self.repo, "add transitive fixture")

        path = (
            self.repo / "plugins/alpha/evals/fixtures/checkout-service/src/pricing.js"
        )
        path.write_text("export const price = 20;\n", encoding="utf-8")
        _commit_all(self.repo, "edit nested fixture file")

        blocks = self._blocks()
        self.assertEqual(
            "find-unattended-run-cap-from-config",
            blocks["plugins/alpha"]["cases"],
        )
        self.assertNotIn("unmapped", blocks["plugins/alpha"])

    def test_finding_05_fixture_path_resolved_not_substring(self):
        _write(
            self.repo,
            "plugins/alpha/evals/fixtures/data.json",
            """
            {"source": "suite"}
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/group/local-fix/fixtures/data.json",
            """
            {"source": "case"}
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/group/local-fix",
            "/alpha:one read local fixture\n",
        )
        _write(
            self.repo,
            "plugins/alpha/evals/group/local-fix/scaffold.sh",
            """
            #!/usr/bin/env bash
            cp ./fixtures/data.json data.json
            """,
        )
        _commit_base(self.repo, "add local and suite fixtures")

        path = self.repo / "plugins/alpha/evals/fixtures/data.json"
        path.write_text('{"source": "suite-updated"}\n', encoding="utf-8")
        _commit_all(self.repo, "edit suite fixture")

        blocks = self._blocks()
        self.assertNotIn("cases", blocks["plugins/alpha"])
        self.assertEqual(
            "plugins/alpha/evals/fixtures/data.json",
            blocks["plugins/alpha"]["unmapped"],
        )

    def test_finding_06_cross_plugin_reference_consumer(self):
        _write(
            self.repo,
            "plugins/alpha/reference/rules.md",
            """
            # Rules

            Keep rules exact.
            """,
        )
        _write(
            self.repo,
            "plugins/beta/skills/check/SKILL.md",
            f"""
            ---
            description: "Check beta rules."
            ---

            # Check

            Follow [rules]({"../" * 3}alpha/reference/rules.md).
            """,
        )
        self._add_ok_case(
            "plugins/beta/evals/check",
            "/beta:check verify\n",
        )
        _commit_base(self.repo, "add cross-plugin reference")

        path = self.repo / "plugins/alpha/reference/rules.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace("exact", "strict"),
            encoding="utf-8",
        )
        _add_compare_arms(self.repo)
        _commit_all(self.repo, "reword alpha rules")

        blocks = self._blocks()
        self.assertEqual(["plugins/beta"], list(blocks))
        self.assertNotIn("cases", blocks["plugins/beta"])
        self.assertTrue(blocks["plugins/beta"]["suite-only"].startswith("check; "))

    def test_finding_07_relative_reference_path_with_spaces(self):
        _write(
            self.repo,
            "plugins/alpha/context/shared rules.md",
            """
            # Shared Rules

            Always report errors.
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/skills/check/SKILL.md",
            """
            ---
            description: "Check with spaced context."
            ---

            # Check

            Read [rules](<../../context/shared rules.md>).
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/check",
            "/alpha:check verify rules\n",
        )
        _commit_base(self.repo, "add spaced context reference")

        path = self.repo / "plugins/alpha/context/shared rules.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace("errors", "warnings"),
            encoding="utf-8",
        )
        _commit_all(self.repo, "reword spaced context")

        blocks = self._blocks()
        self.assertEqual("check", blocks["plugins/alpha"]["cases"])
        self.assertNotIn("unmapped", blocks["plugins/alpha"])

    def test_finding_08_relative_workflow_link_for_agent_cut(self):
        _write(
            self.repo,
            "plugins/alpha/agents/rel-helper.md",
            """
            ---
            name: rel-helper
            ---

            Inspect targets carefully.
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/workflows/check.js",
            """
            const AGENT = 'alpha:rel-helper'
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/skills/check/SKILL.md",
            """
            ---
            description: "Run relative workflow."
            ---

            # Check

            Run `../../workflows/check.js`.
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/check",
            "/alpha:check run now\n",
        )
        _commit_base(self.repo, "add relative workflow link")

        path = self.repo / "plugins/alpha/agents/rel-helper.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace("carefully", "strictly"),
            encoding="utf-8",
        )
        _commit_all(self.repo, "reword rel-helper")

        blocks = self._blocks()
        self.assertEqual("check", blocks["plugins/alpha"]["cases"])
        self.assertNotIn("uncovered", blocks["plugins/alpha"])

    def test_finding_09_grader_prefix_covers_matching_skill(self):
        _write(
            self.repo,
            "plugins/alpha/skills/check-files/SKILL.md",
            """
            ---
            description: "Check files in workspace."
            ---

            # Check Files

            Inspect all files.
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/prefix-case/prompt.md",
            """
            Please check the files in this repo.
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/prefix-case/graders/fired.md",
            """
            ---
            type: tool_used
            tool: Skill
            input_match: 'alpha:check'
            ---
            """,
        )
        _commit_base(self.repo, "add prefix grader case")

        path = self.repo / "plugins/alpha/skills/check-files/SKILL.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace("all files", "staged files"),
            encoding="utf-8",
        )
        _commit_all(self.repo, "cut check-files")

        blocks = self._blocks()
        self.assertEqual("prefix-case", blocks["plugins/alpha"]["cases"])
        self.assertNotIn("uncovered", blocks["plugins/alpha"])

    def test_finding_10_agent_rename_preserves_cut_classification(self):
        _write(
            self.repo,
            "plugins/alpha/agents/rename-helper.md",
            """
            ---
            name: rename-helper
            description: "Helper for check workflow"
            ---

            Inspect the target file and report every finding clearly.
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/workflows/check.js",
            """
            const AGENT = 'alpha:rename-helper'
            export const meta = { name: 'check' }
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/skills/check/SKILL.md",
            """
            ---
            description: "Run check workflow."
            ---

            # Check

            Launch `alpha:check`.
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/check",
            "/alpha:check run\n",
        )
        _commit_base(self.repo, "add renameable agent")

        (self.repo / "plugins/alpha/agents/rename-helper.md").unlink()
        _write(
            self.repo,
            "plugins/alpha/agents/rename-worker.md",
            """
            ---
            name: rename-worker
            description: "Helper for check workflow"
            ---

            Inspect the source file and report every finding strictly.
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/workflows/check.js",
            """
            const AGENT = 'alpha:rename-worker'
            export const meta = { name: 'check' }
            """,
        )
        _commit_all(self.repo, "rename and reword agent")

        blocks = self._blocks()
        self.assertEqual("check", blocks["plugins/alpha"]["cases"])
        self.assertNotIn("uncovered", blocks["plugins/alpha"])
        self.assertNotIn("affected-no-run", blocks["plugins/alpha"])

    def test_finding_11_case_name_uses_case_yaml_not_prompt_frontmatter(self):
        _write(
            self.repo,
            "plugins/alpha/evals/nested/dir-name/case.yaml",
            """
            schema_version: "1.1"
            name: registered
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/nested/dir-name",
            """
            ---
            name: display
            ---

            /alpha:one check
            """,
        )
        _commit_base(self.repo, "add case with prompt frontmatter name")

        path = self.repo / "plugins/alpha/evals/nested/dir-name/graders/ok.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace("ok", "done"),
            encoding="utf-8",
        )
        _commit_all(self.repo, "edit grader")

        blocks = self._blocks()
        self.assertEqual("registered", blocks["plugins/alpha"]["cases"])

    def test_finding_12_markdown_grader_body_paid_marker_classified_judged(self):
        _write(
            self.repo,
            "plugins/alpha/evals/check/prompt.md",
            """
            /alpha:one verify output
            """,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/check/graders/rule.md",
            """
            ---
            type: regex
            pattern: "ok"
            ---

            Example note documenting type: llm in prose.
            """,
        )
        _commit_base(self.repo, "add grader with paid marker in body")

        path = self.repo / "plugins/alpha/evals/check/prompt.md"
        path.write_text("/alpha:one verify updated output\n", encoding="utf-8")
        _commit_all(self.repo, "edit prompt")

        blocks = self._blocks()
        self.assertNotIn("cases", blocks["plugins/alpha"])
        self.assertEqual("check", blocks["plugins/alpha"]["judged"])

    def test_finding_13_duplicate_case_names_counted_in_agent_runs(self):
        _write(
            self.repo,
            "plugins/alpha/evals/group-a/check/case.yaml",
            """
            schema_version: "1.1"
            runs: 2
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/group-a/check",
            "/alpha:one check A\n",
        )
        _write(
            self.repo,
            "plugins/alpha/evals/group-b/check/case.yaml",
            """
            schema_version: "1.1"
            runs: 4
            """,
        )
        self._add_ok_case(
            "plugins/alpha/evals/group-b/check",
            "/alpha:one check B\n",
        )
        _commit_base(self.repo, "add duplicate case names")

        path_a = self.repo / "plugins/alpha/evals/group-a/check/prompt.md"
        path_a.write_text("/alpha:one check A updated\n", encoding="utf-8")
        _commit_all(self.repo, "edit only group-a check")

        blocks_one = self._blocks()
        self.assertEqual("check", blocks_one["plugins/alpha"]["cases"])
        self.assertEqual("12", blocks_one["plugins/alpha"]["agent-runs"])

        path_b = self.repo / "plugins/alpha/evals/group-b/check/prompt.md"
        path_b.write_text("/alpha:one check B updated\n", encoding="utf-8")
        _commit_all(self.repo, "edit group-b check too")

        blocks_both = self._blocks()
        self.assertEqual("check", blocks_both["plugins/alpha"]["cases"])
        self.assertEqual("12", blocks_both["plugins/alpha"]["agent-runs"])

    def test_finding_14_uncommitted_plugin_changes_exit_2(self):
        path = self.repo / "plugins/alpha/evals/one-basic/graders/check.md"
        path.write_text(
            path.read_text(encoding="utf-8").replace("ok", "passed"),
            encoding="utf-8",
        )
        _commit_all(self.repo, "edit grader")

        case_yaml = self.repo / "plugins/alpha/evals/one-basic/case.yaml"
        original_yaml = case_yaml.read_text(encoding="utf-8")
        case_yaml.write_text(
            original_yaml.replace("name: one-basic", "name: draft"),
            encoding="utf-8",
        )

        res = _run_select(self.repo)
        self.assertEqual(2, res.returncode)
        self.assertIn("committed", res.stderr.lower())

        case_yaml.write_text(original_yaml, encoding="utf-8")
        (self.repo / "docs/guide.md").write_text(
            "# Uncommitted outside plugins\n", encoding="utf-8"
        )
        blocks = self._blocks()
        self.assertEqual("one-basic", blocks["plugins/alpha"]["cases"])

    def test_finding_15_quoted_and_trailing_space_paths_from_git(self):
        quoted = self.repo / 'plugins/alpha/evals/one-basic/fixtures/input "quoted".txt'
        quoted.parent.mkdir(parents=True, exist_ok=True)
        quoted.write_text("v1\n", encoding="utf-8")
        trailing = self.repo / "plugins/alpha/evals/one-basic/fixtures/trailing "
        trailing.write_text("t1\n", encoding="utf-8")
        _commit_base(self.repo, "add special-char fixtures")

        quoted.write_text("v2\n", encoding="utf-8")
        _commit_all(self.repo, "edit quoted fixture")

        blocks_quoted = self._blocks()
        self.assertEqual("one-basic", blocks_quoted["plugins/alpha"]["cases"])

        _git(self.repo, "branch", "-f", "base")
        trailing.write_text("t2\n", encoding="utf-8")
        _commit_all(self.repo, "edit trailing-space fixture")

        blocks_trailing = self._blocks()
        self.assertEqual("one-basic", blocks_trailing["plugins/alpha"]["cases"])


class NormPathTest(unittest.TestCase):
    def test_norm_path_root_parent_dot_and_dot_segments(self):
        import suite_refs

        self.assertEqual(str(Path("/")), suite_refs.norm_path("/.."))
        self.assertEqual(str(Path("../a")), suite_refs.norm_path("../a"))
        self.assertEqual(str(Path("a/b")), suite_refs.norm_path("a/./b"))
        self.assertEqual("b", suite_refs.norm_path("a/../b"))
        self.assertEqual(".", suite_refs.norm_path("a/.."))

    def test_script_run_re_linear_on_unclosed_command_substitutions(self):
        import time

        import suite_refs

        self.assertIsNotNone(suite_refs.SCRIPT_RUN_RE.match('"$(pwd)/run.sh" --flag'))
        t0 = time.perf_counter()
        self.assertIsNone(suite_refs.SCRIPT_RUN_RE.match('"' + "$()" * 200 + "x"))
        elapsed_ms = (time.perf_counter() - t0) * 1000
        self.assertLess(elapsed_ms, 250.0)


if __name__ == "__main__":
    unittest.main()
