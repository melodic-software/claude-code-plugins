import os
import shutil
import unittest
from unittest import mock

from tests.node_gate import needs_node


def run(case):
    result = unittest.TestResult()
    unittest.TestLoader().loadTestsFromTestCase(case).run(result)
    return result


class NeedsNode(unittest.TestCase):
    def gated(self, node, env):
        class Sample(unittest.TestCase):
            ran = []

            @classmethod
            def setUpClass(cls):
                cls.ran.append("setUpClass")

            def test_one(self):
                self.ran.append("test_one")

            def test_two(self):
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


if __name__ == "__main__":
    unittest.main()
