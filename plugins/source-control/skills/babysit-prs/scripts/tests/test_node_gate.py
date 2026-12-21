# test-scope: .github/actions/pr-require-checks/test-bash/action.yml .github/actions/pr-require-checks/test-python/action.yml .github/workflows/maintenance-audit-test-selection.yml
# test-scope: lib/ui-feedback/node_gate.py plugins/evals/skills/plugin-eval/scripts/node_gate.py plugins/evals/skills/validate/scripts/node_gate.py
# test-scope: plugins/harness-ops/skills/behavior-probes/scripts/node_gate.py plugins/harness-ops/skills/inventory/scripts/node_gate.py
import os
import pathlib
import shutil
import unittest
from typing import ClassVar
from unittest import mock

from tests.node_gate import needs_node

ROOT = pathlib.Path(__file__).resolve().parents[6]
REQUIRE_WORKFLOWS = (
    ".github/actions/pr-require-checks/test-bash/action.yml",
    ".github/actions/pr-require-checks/test-python/action.yml",
    ".github/workflows/maintenance-audit-test-selection.yml",
)
NODE_GATE_COPIES = (
    "lib/ui-feedback/node_gate.py",
    "plugins/evals/skills/plugin-eval/scripts/node_gate.py",
    "plugins/evals/skills/validate/scripts/node_gate.py",
    "plugins/harness-ops/skills/behavior-probes/scripts/node_gate.py",
    "plugins/harness-ops/skills/inventory/scripts/node_gate.py",
)


def run(case):
    result = unittest.TestResult()
    unittest.TestLoader().loadTestsFromTestCase(case).run(result)
    return result


class NeedsNode(unittest.TestCase):
    def gated(self, node, env):
        class Sample(unittest.TestCase):
            ran: ClassVar[list[str]] = []

            @classmethod
            def setUpClass(cls):
                cls.ran.append("setUpClass")

            def test_one(self):
                # cant-fail-ok: a sample case the gate runs; NeedsNode asserts on what ran
                self.ran.append("test_one")

            def test_two(self):
                # cant-fail-ok: a sample case the gate runs; NeedsNode asserts on what ran
                self.ran.append("test_two")

        base = {k: v for k, v in os.environ.items() if k != "PLUGIN_TEST_REQUIRE_NODE"}
        with (
            mock.patch.object(shutil, "which", return_value=node),
            mock.patch.dict(os.environ, base | env, clear=True),
        ):
            return Sample, needs_node(Sample)

    def test_node_on_path_runs_the_tests(self):
        for env in ({}, {"PLUGIN_TEST_REQUIRE_NODE": "1"}):
            with self.subTest(env=env):
                sample, gated = self.gated("/usr/bin/node", env)
                self.assertIs(gated, sample)
                result = run(gated)
                self.assertEqual((result.testsRun, len(result.skipped)), (2, 0))
                self.assertEqual(sample.ran, ["setUpClass", "test_one", "test_two"])

    def test_no_node_skips_unless_the_switch_is_1(self):
        for env in ({}, {"PLUGIN_TEST_REQUIRE_NODE": "0"}):
            with self.subTest(env=env):
                sample, gated = self.gated(None, env)
                result = run(gated)
                self.assertEqual(len(result.skipped), 2)
                self.assertEqual((result.failures, result.errors), ([], []))
                self.assertEqual(sample.ran, [])

    def test_no_node_with_the_switch_fails_every_test(self):
        sample, gated = self.gated(None, {"PLUGIN_TEST_REQUIRE_NODE": "1"})
        result = run(gated)
        self.assertEqual(result.testsRun, 2)
        self.assertEqual(
            (len(result.failures), result.errors, result.skipped), (2, [], [])
        )
        for _, trace in result.failures:
            self.assertIn("node is not on PATH and PLUGIN_TEST_REQUIRE_NODE=1", trace)
        self.assertEqual(sample.ran, [])

    def test_no_node_with_the_switch_fails_a_gated_method(self):
        with (
            mock.patch.object(shutil, "which", return_value=None),
            mock.patch.dict(os.environ, {"PLUGIN_TEST_REQUIRE_NODE": "1"}),
        ):

            class Sample(unittest.TestCase):
                @needs_node
                def test_gated(self):
                    pass

        result = run(Sample)
        self.assertEqual((result.testsRun, len(result.failures)), (1, 1))


class EveryCopyIsTheTestedGate(unittest.TestCase):
    def test_each_node_gate_copy_matches_the_tested_one(self):
        tested = (pathlib.Path(__file__).parent / "node_gate.py").read_bytes()
        for rel in NODE_GATE_COPIES:
            with self.subTest(copy=rel):
                self.assertEqual((ROOT / rel).read_bytes(), tested)


def indent(line):
    return len(line) - len(line.lstrip())


class CiLegsRequireNode(unittest.TestCase):
    def test_every_env_requiring_acorn_also_requires_node(self):
        for rel in REQUIRE_WORKFLOWS:
            lines = (ROOT / rel).read_text(encoding="utf-8").splitlines()
            starts = [
                i
                for i, line in enumerate(lines)
                if line.strip() == "INVENTORY_REQUIRE_ACORN: '1'"
            ]
            with self.subTest(workflow=rel):
                self.assertTrue(starts)
                for i in starts:
                    first = last = i
                    while first > 0 and indent(lines[first - 1]) == indent(lines[i]):
                        first -= 1
                    while last + 1 < len(lines) and indent(lines[last + 1]) == indent(
                        lines[i]
                    ):
                        last += 1
                    block = [line.strip() for line in lines[first : last + 1]]
                    self.assertIn(
                        "PLUGIN_TEST_REQUIRE_NODE: '1'", block, f"{rel}:{i + 1}"
                    )


if __name__ == "__main__":
    unittest.main()
