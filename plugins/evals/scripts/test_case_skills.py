#!/usr/bin/env python3
# test-scope: plugins/evals/scripts/case_skills.py
import importlib.util
import sys
import unittest
from collections.abc import Sequence
from pathlib import Path
from typing import Any

MODULE_PATH = Path(__file__).resolve().parent / "case_skills.py"


def _load_case_skills():
    spec = importlib.util.spec_from_file_location("evals_case_skills", str(MODULE_PATH))
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


case_skills = _load_case_skills()
Reference = case_skills.Reference


def skill_grader(input_match, path="graders/fired.md"):
    return (
        "fired",
        {"type": "tool_used", "tool": "Skill", "input_match": input_match},
        path,
    )


def agent_grader(input_match):
    return (
        "dispatched",
        {"type": "tool_used", "tool": "Agent", "input_match": input_match},
        "graders/dispatched.md",
    )


class CaseSkillsReferences(unittest.TestCase):
    def check(
        self,
        source: tuple[
            str,
            Sequence[tuple[list[str], str]],
            Sequence[tuple[str, dict[str, str], str]],
        ],
        suite: str,
        expected: list[Any],
        skills: set[tuple[str, str]],
    ) -> list[Any]:
        prompt, tags, graders = source
        args = (prompt, "prompt.md", tags, graders)
        refs = case_skills.references(*args)
        self.assertEqual(expected, refs)
        self.assertEqual(skills, case_skills.skills_under_test(*args, suite))
        return refs

    def test_leading_plugin_skill_prompt(self):
        refs = self.check(
            ("/demo:real run this", (), ()),
            "suite",
            [
                Reference(
                    "prompt", "prompt.md", "demo", "real", "skill", False, "literal"
                )
            ],
            {("demo", "real")},
        )
        self.assertEqual(("demo", "real"), case_skills.resolve(refs[0], "suite"))

    def test_leading_bare_slash_skill_prompt(self):
        refs = self.check(
            ("  /methodology check this", (), ()),
            "evals",
            [
                Reference(
                    "prompt", "prompt.md", None, "methodology", "skill", False, "bare"
                )
            ],
            {("evals", "methodology")},
        )
        self.assertEqual(
            ("evals", "methodology"), case_skills.resolve(refs[0], "evals")
        )

    def test_plugin_skill_tag(self):
        self.check(
            ("Answer the question.", [(["demo:real"], "case.yaml")], ()),
            "suite",
            [Reference("tag", "case.yaml", "demo", "real", "skill", False, "literal")],
            {("demo", "real")},
        )

    def test_bare_tag(self):
        refs = self.check(
            ("Answer the question.", [(["methodology"], "prompt.md")], ()),
            "evals",
            [
                Reference(
                    "tag", "prompt.md", None, "methodology", "skill", False, "bare"
                )
            ],
            {("evals", "methodology")},
        )
        self.assertEqual(
            ("evals", "methodology"), case_skills.resolve(refs[0], "evals")
        )

    def test_tool_used_skill_grader_literal(self):
        self.check(
            ("Do the thing.", (), [skill_grader('"skill":"demo:real"')]),
            "suite",
            [
                Reference(
                    "grader",
                    "graders/fired.md",
                    "demo",
                    "real",
                    "skill",
                    False,
                    "literal",
                )
            ],
            {("demo", "real")},
        )

    def test_optional_prefix_grader_forms(self):
        cases = (
            ("bare-optional-prefix", "(?:demo:)?real", True),
            ("word-boundaries", r"\b(?:demo:)?real\b", False),
            ("anchors", r"^(?:demo:)?real$", False),
            ("json-wrapped", r'"skill"\s*:\s*"(?:demo:)?real"', False),
        )
        for label, pattern, expected_prefix in cases:
            with self.subTest(label):
                self.check(
                    ("Do it.", (), [skill_grader(pattern)]),
                    "suite",
                    [
                        Reference(
                            "grader",
                            "graders/fired.md",
                            "demo",
                            "real",
                            "skill",
                            expected_prefix,
                            "optional-prefix",
                        )
                    ],
                    {("demo", "real")},
                )
        self.assertEqual(
            [],
            case_skills.references(
                "Do it.", "prompt.md", (), [skill_grader(r"label:\s?value")]
            ),
        )

    def test_bare_json_skill_grader_form(self):
        for label, pattern in (
            ("compact", '"skill":"methodology"'),
            ("spaced-regex", r'"skill"\s*:\s*"methodology"'),
            ("escaped-quotes", r"\"skill\"\s*:\s*\"methodology\""),
        ):
            with self.subTest(label):
                self.check(
                    ("Do it.", (), [skill_grader(pattern)]),
                    "evals",
                    [
                        Reference(
                            "grader",
                            "graders/fired.md",
                            None,
                            "methodology",
                            "skill",
                            False,
                            "bare",
                        )
                    ],
                    {("evals", "methodology")},
                )

    def test_agent_grader_literal(self):
        self.check(
            ("Do it.", (), [agent_grader('"subagent_type":"demo:helper"')]),
            "demo",
            [
                Reference(
                    "grader",
                    "graders/dispatched.md",
                    "demo",
                    "helper",
                    "agent",
                    False,
                    "literal",
                )
            ],
            set(),
        )

    def test_prompt_body_mention_after_first_line_is_not_a_source(self):
        prompt = "Check this repository.\nPlease use /demo:real if needed.\n"
        self.check((prompt, (), ()), "demo", [], set())

    def test_non_literal_regex_parts_yield_no_reference(self):
        patterns = (
            ("alternation", "demo:(a|b)"),
            ("optional-prefix-alternation", r'"skill"\s*:\s*"(?:demo:)?(?:a|b)"'),
            ("bare-alternation", r'"skill"\s*:\s*"(?:a|b)"'),
            ("lookahead", "^(?=.*demo:real)"),
            ("character-class", "[demo:real]"),
        )
        for label, pattern in patterns:
            with self.subTest(label):
                self.assertEqual(
                    [],
                    case_skills.references(
                        "Do it.", "prompt.md", (), [skill_grader(pattern)]
                    ),
                )

    def test_ordering_and_per_grader_deduplication(self):
        refs = case_skills.references(
            "/demo:first go",
            "prompt.md",
            [(["demo:tag-one"], "case.yaml"), (["bare-two"], "prompt.md")],
            [
                skill_grader('"skill":"demo:dup"|"skill":"demo:dup"', path="g1.md"),
                skill_grader('"(?:demo:)?opt"', path="g2.md"),
            ],
        )
        self.assertEqual(
            [
                Reference(
                    "prompt", "prompt.md", "demo", "first", "skill", False, "literal"
                ),
                Reference(
                    "tag", "case.yaml", "demo", "tag-one", "skill", False, "literal"
                ),
                Reference("tag", "prompt.md", None, "bare-two", "skill", False, "bare"),
                Reference("grader", "g1.md", "demo", "dup", "skill", False, "literal"),
                Reference(
                    "grader", "g2.md", "demo", "opt", "skill", False, "optional-prefix"
                ),
            ],
            refs,
        )


if __name__ == "__main__":
    unittest.main()
