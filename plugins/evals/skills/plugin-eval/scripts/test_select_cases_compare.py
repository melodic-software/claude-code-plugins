#!/usr/bin/env python3
# test-scope: plugins/evals/skills/plugin-eval/scripts/select-cases.py .github/scripts/plugin-eval/select-plugins.mjs .github/scripts/pr-merge/release-eval-hold.mjs
# test-scope: .github/actions/log-api-budget/rate-guard.mjs .github/scripts/lib/github-client.mjs .github/scripts/lib/trusted-actors.mjs .github/scripts/pr-merge/merge-holds.mjs
"""Tests for the compare-refused line of select-cases.py.

Copies the repository's own select-plugins.mjs into a throwaway fixture
repository, so the refusal rules come from that one script.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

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
RELEASE_EVAL_HOLD = (
    Path(__file__).resolve().parents[5]
    / ".github"
    / "scripts"
    / "pr-merge"
    / "release-eval-hold.mjs"
)


@unittest.skipUnless(shutil.which("node"), "needs node to run select-plugins.mjs")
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
            "writeFileSync(%s, 'ran');\n" % json.dumps(str(marker)),
            encoding="utf-8",
        )
        _commit_all(self.repo, "skill, hooks and a script that marks a run")

        res = subprocess.run(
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
            "plugins/evals/skills/plugin-eval/scripts/%s.py" % name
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
                "open(%s, 'w').close()\n" % mark(rel.replace("/", "_")),
            )
        select_plugins = ".github/scripts/plugin-eval/select-plugins.mjs"
        _write(
            self.repo,
            select_plugins,
            'import { writeFileSync } from "node:fs";\n'
            "writeFileSync(%s, 'ran');\n" % mark("select-plugins.mjs"),
        )
        compare_arms = ".github/scripts/plugin-eval/compare-arms.sh"
        _write(
            self.repo,
            compare_arms,
            "#!/bin/sh\ntouch %s\n" % mark("compare-arms.sh"),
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
            "description: %s\n" % yaml_tag,
        )
        _write(
            self.repo,
            "plugins/alpha/evals/hostile/prompt.md",
            "---\ndescription: %s\n---\n\n/alpha:one check this item\n" % yaml_tag,
        )
        self._edit_skill_body()
        _commit_all(self.repo, "skill edit beside files that mark a run")

        res = subprocess.run(
            [
                "python3",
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
            [], sorted(os.listdir(markers)), "no file of the head tree ran"
        )
        cases = json.loads(res.stdout)["plugins/alpha"]["cases"]
        self.assertIn("one-basic", cases, "the head's cases are still read")
        self.assertIn("hostile", cases, "the tagged case.yaml was read")

        for rel in python_plants:
            subprocess.run([sys.executable, "-I", str(self.repo / rel)], check=True)
        subprocess.run(["node", str(self.repo / select_plugins)], check=True)
        subprocess.run([str(self.repo / compare_arms)], check=True)
        self.assertEqual(
            len(python_plants) + 2,
            len(os.listdir(markers)),
            "control: each planted script marks a run when it does run",
        )

    def test_split_coverage_reads_the_real_json(self):
        self._edit_skill_body()
        _commit_all(self.repo, "skill edit")
        res = subprocess.run(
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
        affected = json.loads(res.stdout)
        cases = affected["plugins/alpha"]["cases"]
        self.assertTrue(cases, "the fixture edit selects cases")

        def coverage(graded):
            script = (
                "import { splitCoverage } from %s;\n"
                "const [affected, graded] = JSON.parse(process.argv[1]);\n"
                "console.log(JSON.stringify(splitCoverage({ affected, plugins: ['alpha'], "
                "passRuns: [{ plugin: 'alpha', cases: graded }] })));\n"
            ) % json.dumps(RELEASE_EVAL_HOLD.as_uri())
            out = subprocess.run(
                [
                    "node",
                    "--input-type=module",
                    "-e",
                    script,
                    json.dumps([affected, graded]),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(0, out.returncode, out.stderr)
            return json.loads(out.stdout)

        self.assertEqual({"covered": True, "missing": []}, coverage(cases))
        self.assertEqual(
            {"covered": False, "missing": ["alpha/" + cases[-1]]},
            coverage(cases[:-1]),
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
