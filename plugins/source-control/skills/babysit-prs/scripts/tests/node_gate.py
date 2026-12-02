import os
import shutil
import unittest


def needs_node(test):
    """Skip a test function or TestCase class without node on PATH, or fail
    each of its tests instead when PLUGIN_TEST_REQUIRE_NODE=1, as CI sets it."""
    if shutil.which("node"):
        return test
    if os.environ.get("PLUGIN_TEST_REQUIRE_NODE") != "1":
        return unittest.skip(
            "node is not on PATH (PLUGIN_TEST_REQUIRE_NODE=1 fails instead)"
        )(test)

    def missing(self):
        self.fail("node is not on PATH and PLUGIN_TEST_REQUIRE_NODE=1")

    if not isinstance(test, type):
        return missing
    names = unittest.TestLoader().getTestCaseNames(test)
    return type(
        test.__name__,
        (unittest.TestCase,),
        {"__module__": test.__module__, **dict.fromkeys(names, missing)},
    )
