#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py .github/scripts/plugin-eval/select-plugins.mjs plugins/evals/scripts/case_covers.py
# test-scope: .github/actions/log-api-budget/rate-guard.mjs .github/scripts/lib/github-client.mjs .github/scripts/lib/trusted-actors.mjs .github/scripts/pr-merge/merge-holds.mjs
"""Tests for the compare-refused line of select-cases.py.

Copies the repository's own select-plugins.mjs into a throwaway fixture
repository, so the refusal rules come from that one script.
"""

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from node_gate import needs_node
from select_test_helpers import (
    SCRIPT,
    _build_fixture_repo,
    _commit_all,
    _git,
    _parse_blocks,
    _run_select,
    _write,
)

SELECT_PLUGINS = (
    Path(__file__).resolve().parents[5]
    / ".github"
    / "scripts"
    / "plugin-eval"
    / "select-plugins.mjs"
)


@needs_node
class CompareRefusedTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name)
        _build_fixture_repo(self.repo)
        target = self.repo / ".github/scripts/plugin-eval/select-plugins.mjs"
        target.parent.mkdir(parents=True)
        shutil.copyfile(SELECT_PLUGINS, target)
        _commit_all(self.repo, "add select-plugins.mjs")
        _git(self.repo, "branch", "-f", "base")

    def tearDown(self):
        self._tmp.cleanup()

    def _edit_skill_body(self):
        path = self.repo / "plugins/alpha/skills/one/SKILL.md"
        text = path.read_text(encoding="utf-8").replace("carefully", "strictly")
        path.write_text(text, encoding="utf-8")

    def test_hooks_file_beside_skill_change_is_refused(self):
        self._edit_skill_body()
        _write(self.repo, "plugins/alpha/hooks/hooks.json", "{}\n")
        _commit_all(self.repo, "skill and hooks")

        refusal = "plugins/alpha/hooks/hooks.json: outside skills/, agents/, context/, evals/, reference/ and README.md"
        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        line = _parse_blocks(res.stdout)["plugins/alpha"]["compare-refused"]
        self.assertIn(refusal, line)
        self.assertIn("suite run on the default branch after merge", line)
        self.assertNotIn("SKILL.md", line)

        data = json.loads(_run_select(self.repo, as_json=True).stdout)
        self.assertEqual([refusal], data["plugins/alpha"]["compare-refused"])

    def test_no_compare_refusals_runs_no_repository_script(self):
        self._edit_skill_body()
        _write(self.repo, "plugins/alpha/hooks/hooks.json", "{}\n")
        marker = self.repo.parent / (self.repo.name + "-select-plugins-ran")
        script = self.repo / ".github/scripts/plugin-eval/select-plugins.mjs"
        script.write_text(
            'import { writeFileSync } from "node:fs";\n'
            f"writeFileSync({json.dumps(str(marker))}, 'ran');\n",
            encoding="utf-8",
        )
        _commit_all(self.repo, "skill, hooks and a script that marks a run")

        res = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [
                sys.executable,
                str(SCRIPT),
                "base",
                "--json",
                "--no-compare-refusals",
                "--repo",
                str(self.repo),
            ],
            capture_output=True,
            text=True,
        )
        self.assertEqual(0, res.returncode, res.stderr)
        data = json.loads(res.stdout)
        self.assertEqual([], data["plugins/alpha"]["compare-refused"])
        self.assertTrue(data["plugins/alpha"]["cases"], "the cases are still named")
        self.assertFalse(
            marker.exists(), "the repository's select-plugins.mjs did not run"
        )

        _run_select(self.repo, as_json=True)
        self.assertTrue(marker.exists(), "control: without the flag the script runs")
        marker.unlink()

    def test_release_step_command_runs_nothing_from_a_hostile_head(self):
        markers = self.repo.parent / (self.repo.name + "-markers")
        markers.mkdir()
        self.addCleanup(shutil.rmtree, markers, ignore_errors=True)

        def mark(name):
            return json.dumps(str(markers / name))

        python_plants = [
            "sitecustomize.py",
            "usercustomize.py",
            "plugins/sitecustomize.py",
            "plugins/usercustomize.py",
            "plugins/evals/scripts/case_skills.py",
            "plugins/evals/skills/validate/scripts/validate-cases.py",
        ] + [
            f"plugins/evals/skills/plugin-eval/scripts/{name}.py"
            for name in (
                "select_mapping",
                "eval_visibility",
                "suite_refs",
                "no_run_text",
                "sitecustomize",
            )
        ]
        for rel in python_plants:
            _write(
                self.repo,
                rel,
                "open({}, 'w').close()\n".format(mark(rel.replace("/", "_"))),
            )
        select_plugins = ".github/scripts/plugin-eval/select-plugins.mjs"
        _write(
            self.repo,
            select_plugins,
            'import {{ writeFileSync }} from "node:fs";\n'
            "writeFileSync({}, 'ran');\n".format(mark("select-plugins.mjs")),
        )
        compare_arms = ".github/scripts/plugin-eval/compare-arms.sh"
        _write(
            self.repo,
            compare_arms,
            "#!/bin/sh\ntouch {}\n".format(mark("compare-arms.sh")),
        )
        (self.repo / compare_arms).chmod(0o755)
        yaml_tag = '!!python/object/apply:os.system ["touch %s"]' % (
            markers / "case-yaml-tag"
        )
        _write(
            self.repo,
            "plugins/alpha/evals/hostile/case.yaml",
            'schema_version: "1.1"\n'
            "name: hostile\n"
            "tags: [alpha:one]\n"
            f"description: {yaml_tag}\n",
        )
        _write(
            self.repo,
            "plugins/alpha/evals/hostile/prompt.md",
            f"---\ndescription: {yaml_tag}\n---\n\n/alpha:one check this item\n",
        )
        self._edit_skill_body()
        _commit_all(self.repo, "skill edit beside files that mark a run")

        python3_exe = shutil.which("python3") or sys.executable
        res = subprocess.run(  # noqa: S603  # trusted python3 executable resolved via shutil.which
            [
                python3_exe,
                "-I",
                str(SCRIPT),
                "base",
                "--json",
                "--no-compare-refusals",
                "--repo",
                str(self.repo),
            ],
            cwd=self.repo,
            capture_output=True,
            text=True,
        )
        self.assertEqual(0, res.returncode, res.stderr)
        self.assertEqual(
            [],
            sorted(p.name for p in markers.iterdir()),
            "no file of the head tree ran",
        )
        cases = json.loads(res.stdout)["plugins/alpha"]["cases"]
        self.assertIn("one-basic", cases, "the head's cases are still read")
        self.assertIn("hostile", cases, "the tagged case.yaml was read")

        for rel in python_plants:
            subprocess.run(  # noqa: S603  # trusted planted test script via sys.executable
                [sys.executable, "-I", str(self.repo / rel)], check=True
            )
        node_exe = shutil.which("node") or "node"
        subprocess.run(  # noqa: S603  # trusted node executable resolved via shutil.which
            [node_exe, str(self.repo / select_plugins)], check=True
        )
        subprocess.run(  # noqa: S603  # trusted planted test script
            [str(self.repo / compare_arms)], check=True
        )
        self.assertEqual(
            len(python_plants) + 2,
            len(list(markers.iterdir())),
            "control: each planted script marks a run when it does run",
        )

    def test_readme_and_reference_beside_skill_change_are_not_refused(self):
        self._edit_skill_body()
        _write(self.repo, "plugins/alpha/README.md", "# Alpha\n")
        _write(self.repo, "plugins/alpha/reference/notes.md", "Notes.\n")
        _commit_all(self.repo, "skill, readme and reference")

        data = json.loads(_run_select(self.repo, as_json=True).stdout)
        self.assertEqual([], data["plugins/alpha"]["compare-refused"])

    def test_script_under_skills_is_refused(self):
        path = self.repo / "plugins/alpha/skills/one/scripts/tool.py"
        path.write_text("def run():\n    return 2\n", encoding="utf-8")
        _commit_all(self.repo, "edit skill script")

        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        line = _parse_blocks(res.stdout)["plugins/alpha"]["compare-refused"]
        self.assertIn("plugins/alpha/skills/one/scripts/tool.py: not markdown", line)

    def test_markdown_only_skill_change_is_not_refused(self):
        self._edit_skill_body()
        _commit_all(self.repo, "reword skill body")

        res = _run_select(self.repo)
        self.assertEqual(0, res.returncode, res.stderr)
        self.assertEqual("", res.stderr)
        block = _parse_blocks(res.stdout)["plugins/alpha"]
        self.assertNotIn("compare-refused", block)
        self.assertIn("cases", block)

        data = json.loads(_run_select(self.repo, as_json=True).stdout)
        self.assertEqual([], data["plugins/alpha"]["compare-refused"])


if __name__ == "__main__":
    unittest.main()
