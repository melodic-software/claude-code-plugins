#!/usr/bin/env python3

from __future__ import annotations

import sys
import unittest
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

import audit_skill_visibility  # noqa: E402  (path set above)

engine: Any = audit_skill_visibility

BY_DESIGN = "By design: the description is kept out of the model's context."
NAME_ONLY = (
    "`skillOverrides` lists this skill by name only, so its "
    "description never reaches the model."
)


def _result(value: str, cause: str, remedy: str, evidence: str) -> dict[str, Any]:
    return {
        "value": value,
        "causes": [cause] if cause else [],
        "remedy": remedy,
        "evidence": evidence,
        "provenance": "documented",
    }


REACHABLE = _result("model-reachable", "", "", "frontmatter")
DISABLED = _result("user-only", "disable-model-invocation", BY_DESIGN, "frontmatter")


class ReachabilityResultTest(unittest.TestCase):
    """The whole result, for a skill a setting governs and for a plugin skill."""

    def check(
        self, expected: dict[str, Any], *, disabled: bool = False, **entry: Any
    ) -> None:
        frontmatter = {"description": "d", "disable_model_invocation": disabled}
        result = engine.reachability({"frontmatter": frontmatter, **entry})
        self.assertEqual(result, expected)
        self.assertEqual(list(result), list(expected))

    def test_a_skill_override_decides_the_result(self) -> None:
        user_only = _result(
            "user-only",
            "skill-override-user-invocable-only",
            BY_DESIGN,
            "skillOverrides",
        )
        for disabled in (False, True):
            self.check(
                user_only, disabled=disabled, skill_override="user-invocable-only"
            )
        self.check(
            _result(
                "model-reachable",
                "skill-override-name-only",
                NAME_ONLY,
                "skillOverrides",
            ),
            skill_override="name-only",
        )
        self.check(REACHABLE, skill_override="on")

    def test_frontmatter_outranks_the_on_and_name_only_overrides(self) -> None:
        for override in ("on", "name-only"):
            self.check(DISABLED, disabled=True, skill_override=override)

    def test_an_enabled_plugin_skill(self) -> None:
        self.check(REACHABLE, plugin_enabled=True)
        self.check(DISABLED, disabled=True, plugin_enabled=True)


class CapturedLengthTest(unittest.TestCase):
    def longer(self, override: str, rendered_chars: int) -> list[str]:
        name = "skill"
        entry = {
            "name": name,
            "rendered_chars": rendered_chars,
            "name_only": False,
            "alias_chars": 3,
        }
        model = engine.classify(
            [
                {
                    "qualified_name": name,
                    "source": "user",
                    "skill_override": override,
                    "frontmatter": {"description": "abcde"},
                }
            ],
            [],
            engine.Config(),
            datetime(2026, 8, 18, tzinfo=timezone.utc),
            {},
            listing_capture={
                "status": "read",
                "skill_count": 1,
                "chars": rendered_chars,
                "entries": [entry],
            },
        )
        return model["listing"]["capture"]["longer_in_capture"]

    def test_only_a_length_above_the_counted_one_is_longer(self) -> None:
        for override, counted in (("on", 17), ("name-only", 10)):
            self.assertEqual(self.longer(override, counted), [])
            self.assertEqual(self.longer(override, counted + 1), ["skill"])


if __name__ == "__main__":
    unittest.main()
