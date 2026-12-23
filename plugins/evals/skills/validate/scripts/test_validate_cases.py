#!/usr/bin/env python3
# test-scope: plugins/evals/skills/*/SKILL.md
# test-scope: plugins/evals/evals/*
# test-scope: plugins/evals/scripts/case_skills.py
# test-scope: plugins/evals/scripts/case_covers.py .github/standards/tsconfig/tsconfig.json tsconfig.json
"""Fixture suite for validate-cases.py.

Every fixture is built in a temporary directory from the inline strings here, so
no fixture tree is tracked: a tracked *.yaml has no test-selection mapping and a
tracked prompt.md would be linted as prose. One test runs the validator against
this repository's own pilot suite under plugins/evals/evals, which is the live
fixture for the clean path.

The suite is executed by validate-cases.test.sh, which run-plugin-tests.sh
discovers. Run it directly with: python3 test_validate_cases.py
"""

import importlib.util
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from textwrap import dedent

from node_gate import needs_node

SCRIPT = Path(__file__).resolve().parent / "validate-cases.py"
REPO_ROOT = Path(__file__).resolve().parents[5]
PILOT_SUITE = REPO_ROOT / "plugins" / "evals" / "evals"

FAIL_LINE = re.compile(
    r"^FAIL .*(unknown frontmatter key|duplicate grader|no grader|runs|not parsed"
    r"|not loadable|schema_version|is required|requires|no prompt|sample"
    r"|JavaScript|is not a value|history_file|names no|does not exist)",
    re.MULTILINE,
)

CLEAN_PROMPT = """\
---
description: A read-only question
tags: [smoke]
runs: 3
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
---

Answer the question in under 100 words.
"""

REGEX_GRADER = """\
---
type: regex
pattern: "conftest\\\\.py"
flags: i
arm: both
---
"""

SKILL_GRADER = """\
---
type: tool_used
tool: Skill
input_match: '"skill"\\\\s*:\\\\s*"(?:evals:)?methodology"'
---
"""


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(dedent(text), encoding="utf-8")


def run_validator(*args):
    return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
        [sys.executable, str(SCRIPT), *args],
        capture_output=True,
        text=True,
    )


class ValidatorTestCase(unittest.TestCase):
    """Builds one throwaway eval dir per test."""

    def setUp(self):
        self._tmp = tempfile.mkdtemp(prefix="validate-cases-")
        self.addCleanup(shutil.rmtree, self._tmp, True)
        self.eval_dir = Path(self._tmp) / "evals"
        self.eval_dir.mkdir()

    def case(
        self,
        name: str,
        prompt: "str | None" = None,
        case_yaml: "str | None" = None,
        graders: "dict[str, str] | None" = None,
    ) -> Path:
        case_dir = self.eval_dir / name
        case_dir.mkdir(parents=True, exist_ok=True)
        if prompt is not None:
            write(case_dir / "prompt.md", prompt)
        if case_yaml is not None:
            write(case_dir / "case.yaml", case_yaml)
        for grader_name, body in (graders or {}).items():
            write(case_dir / "graders" / (grader_name + ".md"), body)
        return case_dir

    def samples(self, case_name, grader_name, passing=(), failing=()):
        path = self.eval_dir / case_name / "samples" / (grader_name + ".json")
        path.parent.mkdir(parents=True, exist_ok=True)
        data = {
            "pass": [{"answer": answer} for answer in passing],
            "fail": [{"answer": answer} for answer in failing],
        }
        path.write_text(json.dumps(data), encoding="utf-8")

    def validate(self, *args):
        return run_validator(str(self.eval_dir), *args)

    def validate_without_node(self) -> "subprocess.CompletedProcess[str]":
        """Run with an empty PATH, so only the offline Python check grades."""
        return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), str(self.eval_dir)],
            capture_output=True,
            text=True,
            env={"PATH": ""},
        )

    def plugins_case(self, plugins: str) -> "subprocess.CompletedProcess[str]":
        self.case(
            "two-plugins",
            prompt=CLEAN_PROMPT,
            case_yaml=f'schema_version: "1.1"\nname: two-plugins\nplugins: {plugins}\n',
            graders={"names-conftest": REGEX_GRADER},
        )
        return self.validate_without_node()

    def engine_dir(self, **scripts):
        """A PATH directory holding one /bin/sh executable per keyword."""
        directory = Path(tempfile.mkdtemp(prefix="bin-", dir=self._tmp))
        for name, body in scripts.items():
            path = directory / name
            path.write_text("#!/bin/sh\n" + body, encoding="utf-8")
            path.chmod(0o755)
        return directory

    def validate_on_path(self, directory, *args):
        """Run with `directory` as the whole PATH, so only its engines run."""
        return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), str(self.eval_dir), *args],
            capture_output=True,
            text=True,
            env=dict(os.environ, PATH=str(directory)),
        )

    def assert_fail(
        self, result: "subprocess.CompletedProcess[str]", *substrings: str
    ) -> None:
        self.assertEqual(
            1, result.returncode, "expected exit 1\n" + result.stdout + result.stderr
        )
        self.assertRegex(result.stdout, FAIL_LINE)
        for substring in substrings:
            self.assertIn(substring, result.stdout)

    def assert_clean(self, result: "subprocess.CompletedProcess[str]") -> None:
        self.assertEqual(
            0, result.returncode, "expected exit 0\n" + result.stdout + result.stderr
        )
        self.assertNotIn("FAIL", result.stdout)
        self.assertNotIn("samples not checked", result.stdout)


class UnknownKeyFixture(ValidatorTestCase):
    def test_unknown_prompt_frontmatter_key_fails(self):
        self.case(
            "unknown-key",
            prompt="""\
            ---
            description: An unknown key the binary rejects
            run_count: 3
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, 'unknown frontmatter key "run_count"')
        self.assertIn("unknown-key/prompt.md", result.stdout)

    def test_undocumented_keys_the_binary_accepts_warn_without_failing(self):
        self.case(
            "undocumented-keys",
            prompt="""\
            ---
            description: Two keys that load but are not documented
            artifact_publish: true
            growthbook_overrides: {some_flag: true}
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        self.samples("undocumented-keys", "criteria", ["conftest.py"], ["no"])
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        self.assertNotIn("FAIL", result.stdout)
        for key in ("artifact_publish", "growthbook_overrides"):
            self.assertIn(
                f'WARN undocumented-keys/prompt.md: frontmatter key "{key}" loads but '
                "is undocumented",
                result.stdout,
            )

    def test_removed_tool_is_diagnosed_not_offered_a_grant(self):
        self.case(
            "removed-tool",
            prompt=CLEAN_PROMPT.replace("Skill]", "Skill, TaskOutput]"),
            graders={"criteria": REGEX_GRADER},
        )
        self.samples("removed-tool", "criteria", ["conftest.py"], ["no"])
        result = self.validate()
        self.assertNotIn("FAIL", result.stdout)
        self.assertIn("lists TaskOutput, which Claude Code removed", result.stdout)
        self.assertNotIn("--allow-tools", result.stdout)


class DuplicateGraderFixture(ValidatorTestCase):
    def test_duplicate_grader_name_across_yaml_and_dir_fails(self):
        self.case(
            "duplicate-grader",
            case_yaml="""\
            schema_version: "1.1"
            name: duplicate-grader
            execution:
              prompt: Do the thing.
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
              - name: criteria
                type: regex
                pattern: "other"
            """,
        )
        result = self.validate()
        self.assert_fail(result, 'duplicate grader name "criteria"')

    def test_grader_list_and_grader_files_share_one_namespace(self):
        self.case(
            "duplicate-across-layouts",
            prompt=CLEAN_PROMPT,
            case_yaml="""\
            schema_version: "1.1"
            name: duplicate-across-layouts
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, 'duplicate grader name "criteria"')


class NoGraderFixture(ValidatorTestCase):
    def test_case_without_any_grader_fails(self):
        self.case("no-grader", prompt=CLEAN_PROMPT)
        result = self.validate()
        self.assert_fail(result, "no grader")
        self.assertIn("no-grader/", result.stdout)


class OverBoundsFixture(ValidatorTestCase):
    def test_every_bound_over_the_maximum_fails(self):
        self.case(
            "over-bounds",
            prompt="""\
            ---
            runs: 99
            max_turns: 500
            timeout_seconds: 7200
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, "runs 99", "max_turns 500", "timeout_seconds 7200")

    def test_non_positive_grader_weight_fails(self):
        self.case(
            "zero-weight",
            prompt=CLEAN_PROMPT,
            graders={
                "criteria": """\
                ---
                type: regex
                pattern: "thing"
                weight: 0
                ---
                """
            },
        )
        result = self.validate()
        self.assertEqual(1, result.returncode, result.stdout)
        self.assertIn("weight 0", result.stdout)


class BadEnvKeyFixture(ValidatorTestCase):
    def test_env_key_without_the_eval_prefix_fails(self):
        self.case(
            "bad-env-key",
            prompt="""\
            ---
            env: { DEBUG: "1", EVAL_MODE: "fast" }
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, 'env key "DEBUG"')
        self.assertNotIn("EVAL_MODE", result.stdout)


class PrecedenceFixture(ValidatorTestCase):
    def test_prompt_frontmatter_overrides_case_yaml(self):
        self.case(
            "precedence",
            prompt="""\
            ---
            runs: 99
            ---

            Do the thing.
            """,
            case_yaml="""\
            schema_version: "1.1"
            name: precedence
            runs: 3
            execution:
              max_turns: 10
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, "runs 99")
        self.assertIn("precedence/prompt.md", result.stdout)

    def test_case_yaml_execution_bounds_are_read(self):
        self.case(
            "nested-bounds",
            case_yaml="""\
            schema_version: "1.1"
            name: nested-bounds
            execution:
              prompt: Do the thing.
              max_turns: 500
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assertEqual(1, result.returncode, result.stdout)
        self.assertIn("max_turns 500", result.stdout)
        self.assertIn("nested-bounds/case.yaml", result.stdout)


class UnparsedFixture(ValidatorTestCase):
    def test_block_scalars_load(self):
        self.case(
            "block-scalars",
            prompt="""\
            ---
            description: >
              A folded
              description.
            append_system_prompt: |
              Two lines
              of system prompt.
            ---

            Do the thing.
            """,
            graders={
                "judged": """\
                ---
                type: llm
                criteria: |
                  Names conftest.py.
                  # Stays under 100 words.
                ---
                """,
                "names-conftest": """\
                ---
                type: regex
                pattern: |-
                  conftest\\.py
                ---
                """,
            },
        )
        self.samples(
            "block-scalars",
            "names-conftest",
            passing=["edit conftest.py"],
            failing=["edit conftestXpy"],
        )
        self.assert_clean(self.validate_without_node())

    def test_malformed_block_scalar_header_fails_closed(self):
        self.case(
            "unparsed-block-scalar",
            prompt="""\
            ---
            append_system_prompt: |x
              Two lines.
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (block scalar)", "simplify or run the CLI")

    def test_anchor_fails_closed(self):
        self.case(
            "unparsed-anchor",
            case_yaml="""\
            schema_version: "1.1"
            name: unparsed-anchor
            tags: &defaults [smoke]
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (anchor)")

    def test_unquoted_value_holding_colon_space_fails_closed(self):
        self.case(
            "unparsed-colon",
            case_yaml="""\
            schema_version: "1.1"
            name: unparsed-colon
            expected_outcome: The reply's Your answer settles: line names the choice.
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (unquoted value holding `: `")

    def test_unquoted_value_holding_colon_tab_fails_closed(self):
        self.case(
            "unparsed-colon-tab",
            case_yaml="""\
            schema_version: "1.1"
            name: unparsed-colon-tab
            expected_outcome: Answer:\tyes
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (unquoted value holding `: `")

    def test_unsupported_double_quoted_escape_fails_closed(self):
        self.case(
            "unparsed-escape",
            prompt=CLEAN_PROMPT,
            graders={
                "criteria": """\
                ---
                type: regex
                pattern: "\\d+"
                ---
                """
            },
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (unsupported escape)")

    def test_indented_nested_sequence_fails_closed(self):
        self.case(
            "unparsed-nested-sequence",
            case_yaml="""\
            schema_version: "1.1"
            name: unparsed-nested-sequence
            tags:
              -
                - smoke
                - slow
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (nested sequence)")

    def test_unterminated_frontmatter_fails_closed(self):
        self.case(
            "unparsed-open",
            prompt="""\
            ---
            runs: 3

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (unterminated frontmatter)")

    def test_dashes_inside_a_grader_frontmatter_value_fail(self):
        self.case(
            "dashes-in-grader",
            prompt=CLEAN_PROMPT,
            graders={
                "table": """\
                ---
                type: regex
                pattern: '\\|---\\|---\\|'
                ---
                """
            },
        )
        result = self.validate()
        self.assert_fail(
            result,
            "FAIL dashes-in-grader/graders/table.md: frontmatter not loadable:"
            " line 3 holds `---`",
        )

    def test_dashes_inside_prompt_frontmatter_fail(self):
        self.case(
            "dashes-in-prompt",
            prompt="""\
            ---
            description: "a --- b"
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(
            result,
            "FAIL dashes-in-prompt/prompt.md: frontmatter not loadable:"
            " line 2 holds `---`",
        )

    def test_unterminated_frontmatter_wins_over_dashes_after_it(self):
        self.case(
            "unparsed-open-table",
            prompt="""\
            ---
            runs: 3

            |---|---|
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, "not parsed (unterminated frontmatter)")
        self.assertNotIn("not loadable", result.stdout)

    def test_dashes_in_the_body_or_spelled_as_a_quantifier_stay_quiet(self):
        self.case(
            "dashes-outside-frontmatter",
            prompt="""\
            ---
            description: A table question
            ---

            | Flag | Meaning |
            |---|---|
            """,
            graders={
                "table": """\
                ---
                type: regex
                pattern: '\\|-{3}\\|'
                ---

                ---
                """
            },
        )
        self.samples(
            "dashes-outside-frontmatter", "table", passing=["|---|"], failing=["|--|"]
        )
        result = self.validate()
        self.assert_clean(result)


class SchemaFixture(ValidatorTestCase):
    def test_case_yaml_alone_requires_schema_version_and_name(self):
        self.case(
            "yaml-only",
            case_yaml="""\
            execution:
              prompt: Do the thing.
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assert_fail(
            result,
            'yaml-only/case.yaml: "schema_version" is required',
            'yaml-only/case.yaml: "name" is required',
        )

    def test_case_yaml_beside_prompt_md_still_requires_name(self):
        case_dir = self.case(
            "demo",
            prompt="""\
            ---
            description: "demo"
            allowed_tools: [Read]
            ---
            Say hi.
            """,
            case_yaml="""\
            schema_version: "1.1"
            context:
              scaffold_script: scaffold.sh
            """,
            graders={
                "says-hi": """\
                ---
                type: regex
                pattern: 'hi'
                ---
                """
            },
        )
        write(case_dir / "scaffold.sh", "#!/usr/bin/env bash\ntrue\n")
        result = self.validate()
        self.assert_fail(result, 'demo/case.yaml: "name" is required')
        self.assertNotIn('"schema_version" is required', result.stdout)

    def test_name_in_prompt_md_frontmatter_satisfies_a_case_yaml(self):
        self.case(
            "named-in-prompt",
            prompt=CLEAN_PROMPT.replace("---\n", "---\nname: named-in-prompt\n", 1),
            case_yaml="""\
            schema_version: "1.1"
            """,
            graders={"names-conftest": REGEX_GRADER, "skill-fired": SKILL_GRADER},
        )
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertNotIn("FAIL", result.stdout)

    def test_without_case_yaml_the_identity_defaults(self):
        self.case(
            "prose-only",
            prompt=CLEAN_PROMPT,
            graders={"names-conftest": REGEX_GRADER, "skill-fired": SKILL_GRADER},
        )
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertNotIn("FAIL", result.stdout)

    def test_an_empty_case_yaml_keeps_the_identity_default(self):
        for name, text in (("empty", ""), ("comment", "# x\n"), ("marker", "---\n")):
            self.case(
                name,
                prompt="Say hi.\n",
                case_yaml=text,
                graders={"names-conftest": REGEX_GRADER},
            )
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertNotIn("is required", result.stdout)

    def test_a_case_with_no_prompt_fails(self):
        self.case(
            "no-prompt",
            case_yaml="""\
            schema_version: "1.1"
            name: no-prompt
            execution:
              max_turns: 3
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        self.assert_fail(self.validate(), "no-prompt/case.yaml: no prompt")

    def test_unsupported_schema_version_major_fails(self):
        self.case(
            "future-major",
            prompt="""\
            ---
            schema_version: "99.0"
            ---

            Do the thing.
            """,
            graders={"criteria": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_fail(result, 'schema_version "99.0" is a major newer than 1')
        self.assertIn("future-major/prompt.md", result.stdout)

    def test_unsupported_schema_version_major_in_case_yaml_fails(self):
        self.case(
            "future-major-yaml",
            case_yaml="""\
            schema_version: "2.0"
            name: future-major-yaml
            execution:
              prompt: Do the thing.
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        result = self.validate()
        self.assert_fail(result, 'schema_version "2.0" is a major newer than 1')

    def test_a_schema_version_with_no_leading_major_fails(self):
        self.case(
            "odd-version",
            prompt="""\
            ---
            schema_version: "next"
            ---

            Do the thing.
            """,
            graders={"names-conftest": REGEX_GRADER, "skill-fired": SKILL_GRADER},
        )
        self.assert_fail(
            self.validate(),
            'odd-version/prompt.md: schema_version "next" is not a valid version string',
        )

    def test_an_unquoted_schema_version_fails(self):
        self.case(
            "float-version",
            case_yaml="""\
            schema_version: 1.1
            name: float-version
            execution:
              prompt: Do the thing.
            graders:
              - name: criteria
                type: regex
                pattern: "thing"
            """,
        )
        self.assert_fail(
            self.validate(), "float-version/case.yaml: schema_version must be a quoted"
        )

    def test_each_grader_type_requires_its_options(self):
        self.case(
            "missing-options",
            prompt="Say hi.\n",
            case_yaml="""\
            schema_version: "1.1"
            name: missing-options
            graders:
              - name: made
                type: file_exists
            """,
            graders={
                "g": "---\ntype: regex\n---\n",
                "t": "---\ntype: tool_used\n---\n",
                "l": "---\ntype: llm\n---\nSays hi politely.\n",
            },
        )
        result = self.validate()
        self.assert_fail(
            result,
            'missing-options/case.yaml: grader type file_exists requires "path"',
            'missing-options/graders/g.md: grader type regex requires "pattern"',
            'missing-options/graders/t.md: grader type tool_used requires "tool"',
        )
        self.assertNotIn("graders/l.md: grader type llm requires", result.stdout)


class UnknownGraderOptionFixture(ValidatorTestCase):
    def test_unknown_option_for_the_declared_type_fails(self):
        self.case(
            "unknown-option",
            prompt=CLEAN_PROMPT,
            graders={
                "criteria": """\
                ---
                type: regex
                patterns: "thing"
                ---
                """
            },
        )
        result = self.validate()
        self.assertEqual(1, result.returncode, result.stdout)
        self.assertIn('unknown grader option "patterns"', result.stdout)

    def test_missing_type_reports_the_binary_message(self):
        self.case(
            "no-type",
            prompt=CLEAN_PROMPT,
            graders={
                "criteria": """\
                ---
                pattern: "thing"
                ---
                """
            },
        )
        result = self.validate()
        self.assertEqual(1, result.returncode, result.stdout)
        self.assertIn(
            'must include "type:" (regex | tool_order | tool_used | file_exists'
            " | llm | baseline)",
            result.stdout,
        )


class GraderLookAtFixture(ValidatorTestCase):
    def test_an_unknown_focus_or_target_fails_naming_the_file_and_field(self):
        self.case(
            "bad-focus",
            case_yaml="""\
            schema_version: "1.1"
            name: bad-focus
            execution:
              prompt: Do the thing.
            graders:
              - name: judged
                type: llm
                criteria: Says hi.
                focus: reply
            """,
            graders={
                "listed": """\
                ---
                type: regex
                pattern: "hello"
                target: { source: stdout }
                ---
                """,
            },
        )
        self.assert_fail(
            self.validate(),
            'bad-focus/case.yaml: focus "reply" is not a value',
            "bad-focus/graders/listed.md: target \"{'source': 'stdout'}\" is not",
        )

    def test_every_documented_focus_and_target_loads(self):
        self.case(
            "good-focus",
            case_yaml="""\
            schema_version: "1.1"
            name: good-focus
            execution:
              prompt: Do the thing.
            graders:
              - name: last
                type: llm
                criteria: Says hi.
                focus: last_message
              - name: whole
                type: llm
                criteria: Says hi.
                focus: trace
              - name: mocks
                type: llm
                criteria: Says hi.
                focus: mock_calls
              - name: contents
                type: llm
                criteria: Says hi.
                focus: { source: file, path: out.txt }
              - name: created
                type: regex
                pattern: "out"
                target: files
            """,
        )
        result = self.validate_without_node()
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        self.assertNotIn("FAIL", result.stdout)
        self.assertNotIn("is not a value", result.stdout)

    def test_an_undocumented_match_value_fails(self):
        self.case(
            "bad-match",
            prompt=CLEAN_PROMPT,
            graders={
                "boolean": regex_grader("TODO", "match: false\n"),
                "spelled": regex_grader("ok", 'match: "count:two"\n'),
            },
        )
        self.assert_fail(
            self.validate_without_node(),
            'bad-match/graders/boolean.md: match "false" is not a value',
            'bad-match/graders/spelled.md: match "count:two" is not a value',
        )


class CleanFixture(ValidatorTestCase):
    def test_clean_case_exits_zero(self):
        self.case(
            "clean",
            prompt=CLEAN_PROMPT,
            graders={"names-conftest": REGEX_GRADER, "skill-fired": SKILL_GRADER},
        )
        self.assert_clean(self.validate())

    def test_flow_mapping_target_and_with_only_arm_parse(self):
        self.case(
            "flow-mapping",
            prompt=CLEAN_PROMPT,
            graders={
                "contents": """\
                ---
                type: regex
                pattern: "hello"
                target: { source: file, path: out.txt }
                arm: with-only
                ---
                """,
                "skill-fired": SKILL_GRADER,
            },
        )
        self.assert_clean(self.validate())

    def test_a_colon_inside_a_flow_mapping_value_is_not_a_key_separator(self):
        self.case(
            "flow-colons",
            prompt="""\
            ---
            env: { EVAL_URL: https://example.com, EVAL_AT: 12:30 }
            ---

            Do the thing.
            """,
            graders={"names-conftest": REGEX_GRADER, "skill-fired": SKILL_GRADER},
        )
        result = self.validate()
        self.assert_clean(result)
        self.assertNotIn("https", result.stdout)

    def test_grader_list_item_may_carry_a_block_mapping(self):
        self.case(
            "block-target",
            case_yaml="""\
            schema_version: "1.1"
            name: block-target
            execution:
              prompt: Do the thing.
            graders:
              - name: contents
                type: regex
                pattern: "hello"
                target:
                  source: file
                  path: out.txt
            """,
        )
        self.assert_clean(self.validate())

    def test_a_fourth_mapping_level_still_fails_closed(self):
        self.case(
            "too-deep",
            case_yaml="""\
            schema_version: "1.1"
            name: too-deep
            execution:
              prompt: Do the thing.
            graders:
              - name: contents
                type: regex
                pattern: "hello"
                target:
                  source:
                    kind: file
                    path: out.txt
            """,
        )
        result = self.validate()
        self.assertEqual(1, result.returncode, result.stdout)
        self.assertIn("nesting deeper than three levels", result.stdout)

    def test_results_directory_is_not_a_case(self):
        self.case(
            "clean",
            prompt=CLEAN_PROMPT,
            graders={"names-conftest": REGEX_GRADER},
        )
        write(
            self.eval_dir / "results" / "2026-09-12T00-00-00-000Z" / "aggregate.json",
            '{"schemaVersion": 1}\n',
        )
        self.assert_clean(self.validate())

    def test_cases_may_be_grouped_under_a_non_case_directory(self):
        self.case(
            "group/nested",
            prompt=CLEAN_PROMPT,
            graders={"names-conftest": REGEX_GRADER},
        )
        result = self.validate()
        self.assert_clean(result)


class WarnTier(ValidatorTestCase):
    def test_warnings_do_not_change_the_exit_code(self):
        self.case(
            "warn-only",
            prompt="""\
            ---
            allowed_tools: [Read, Bash]
            ---

            Do the thing.
            """,
            graders={
                "created": """\
                ---
                type: file_exists
                path: "out/*.txt"
                ---
                """,
                "listed": """\
                ---
                type: regex
                pattern: "(?i)hello"
                target: files
                ---
                """,
            },
        )
        result = self.validate_without_node()
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        self.assertNotIn("FAIL", result.stdout)
        self.assertIn("WARN", result.stdout)
        self.assertIn("Bash", result.stdout)
        self.assertIn("(?i)", result.stdout)
        self.assertIn("target: files", result.stdout)

    def test_judge_only_case_warns_about_the_missing_deterministic_grader(self):
        self.case(
            "judge-only",
            prompt=CLEAN_PROMPT,
            graders={
                "criteria": """\
                ---
                type: llm
                ---

                PASS when the answer names conftest.py.
                """
            },
        )
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("WARN", result.stdout)
        self.assertIn("judge grader", result.stdout)

    def test_a_sibling_write_case_does_not_silence_a_read_only_case(self):
        self.case(
            "writes",
            prompt="""\
            ---
            allowed_tools: [Read, Write]
            ---

            Write out/report.txt.
            """,
            graders={"names-conftest": REGEX_GRADER},
        )
        self.case(
            "reads-only",
            prompt=CLEAN_PROMPT,
            graders={
                "created": """\
                ---
                type: file_exists
                path: "out/*.txt"
                ---
                """
            },
        )
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("WARN reads-only/graders/created.md", result.stdout)
        self.assertEqual(1, result.stdout.count("file_exists in a read-only case"))

    def test_file_exists_does_not_warn_when_the_case_can_write(self):
        self.case(
            "writes",
            prompt="""\
            ---
            allowed_tools: [Read, Write]
            ---

            Write out/report.txt.
            """,
            graders={
                "created": """\
                ---
                type: file_exists
                path: "out/*.txt"
                ---
                """
            },
        )
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertNotIn("only files created during the run", result.stdout)


class SkillBashGrant(ValidatorTestCase):
    def skill(self, name, body):
        write(Path(self._tmp) / "skills" / name / "SKILL.md", body)

    def bash_case(self, tools, prompt_line="/sample:setup check", tags="[other]"):
        self.case(
            "setup-check",
            prompt=f"---\ntags: {tags}\nallowed_tools: [{tools}]\n---\n\n{prompt_line}\n",
            graders={"names-conftest": REGEX_GRADER},
        )
        return self.validate_without_node()

    def test_slash_skill_with_a_precomputed_line_warns_without_bash(self):
        self.skill(
            "setup", "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        )
        result = self.bash_case("Read, Glob, Grep, Skill")
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn(
            "WARN setup-check/prompt.md: skills/setup/SKILL.md has a pre-computed "
            "context line, which loads only when the run grants Bash (--allow-tools)",
            result.stdout,
        )
        self.assertIn(
            "this case does not declare Bash, so a run granting only what its "
            "selected cases declare fails the skill load",
            result.stdout,
        )
        self.assertNotIn("the skill fails to load", result.stdout)

    def test_prose_mention_after_whitespace_warns(self):
        self.skill(
            "setup",
            "---\ndescription: x\n---\n\nInline it\nwith `` !`command` `` at load.\n",
        )
        result = self.bash_case("Read, Skill", prompt_line="/sample:setup. Rewrite it.")
        self.assertIn("skills/setup/SKILL.md has a pre-computed", result.stdout)

    def test_prose_mention_after_another_character_does_not_warn(self):
        self.skill(
            "setup",
            "---\ndescription: x\n---\n\nA (``!`command` ``) line needs a writable TMPDIR.\n",
        )
        self.assertNotIn("pre-computed", self.bash_case("Read, Skill").stdout)

    def test_a_fenced_block_warns(self):
        self.skill("setup", "---\ndescription: x\n---\n\n```!\nnode --version\n```\n")
        self.assertIn("pre-computed", self.bash_case("Read, Skill").stdout)

    def test_a_case_yaml_tag_names_the_skill(self):
        self.skill(
            "setup", "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        )
        self.case(
            "setup-check",
            prompt="Is node there?\n",
            case_yaml='schema_version: "1.1"\nname: setup-check\ntags: [setup]\n'
            "execution:\n  allowed_tools: [Read, Skill]\n",
            graders={"names-conftest": REGEX_GRADER},
        )
        result = self.validate_without_node()
        self.assertIn("skills/setup/SKILL.md has a pre-computed", result.stdout)

    def test_a_tag_names_the_skill_too(self):
        self.skill(
            "setup", "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        )
        result = self.bash_case("Read", prompt_line="Is node there?", tags="[setup]")
        self.assertIn("skills/setup/SKILL.md has a pre-computed", result.stdout)

    def test_no_warning_with_bash_or_without_a_precomputed_line(self):
        self.skill(
            "setup", "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        )
        self.assertNotIn("pre-computed", self.bash_case("Read, Skill, Bash").stdout)
        self.assertNotIn("pre-computed", self.bash_case("Read, 'Bash(node *)'").stdout)
        self.skill("setup", "---\ndescription: x\n---\n\nRead the doc.\n")
        self.assertNotIn("pre-computed", self.bash_case("Read, Skill").stdout)

    def test_skills_named_order_and_bare_tag_handling(self):
        pre = "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        self.skill("prompt-skill", pre)
        self.skill("tag-skill", pre)
        self.skill("yaml-tag-skill", pre)
        self.case(
            "order-slash",
            prompt="---\ntags: [tag-skill]\nallowed_tools: [Read, Skill]\n---\n\n"
            "/sample:prompt-skill go\n",
            case_yaml='schema_version: "1.1"\nname: order-slash\n'
            "tags: [yaml-tag-skill]\n",
            graders={"names-conftest": REGEX_GRADER},
        )
        self.case(
            "order-tags",
            prompt="---\ntags: [sample:prompt-skill, tag-skill]\n"
            "allowed_tools: [Read, Skill]\n---\n\nCheck this.\n",
            case_yaml='schema_version: "1.1"\nname: order-tags\n'
            "tags: [yaml-tag-skill]\n",
            graders={"names-conftest": REGEX_GRADER},
        )
        result = self.validate_without_node()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn(
            "WARN order-slash/prompt.md: skills/prompt-skill/SKILL.md has a pre-computed",
            result.stdout,
        )
        self.assertNotIn("order-slash/prompt.md: skills/tag-skill", result.stdout)
        self.assertIn(
            "WARN order-tags/prompt.md: skills/tag-skill/SKILL.md has a pre-computed",
            result.stdout,
        )
        self.assertNotIn("order-tags/prompt.md: skills/prompt-skill", result.stdout)
        self.assertNotIn("order-tags/prompt.md: skills/yaml-tag-skill", result.stdout)

    def test_leading_other_plugin_slash_skill_still_warns(self):
        self.skill(
            "setup", "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        )
        result = self.bash_case("Read, Skill", prompt_line="/other:setup check")
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("skills/setup/SKILL.md has a pre-computed", result.stdout)

    def test_dotted_skill_name_warns(self):
        self.skill(
            "setup.v2", "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        )
        slash = self.bash_case("Read, Skill", prompt_line="/sample:setup.v2 check")
        self.assertIn("skills/setup.v2/SKILL.md has a pre-computed", slash.stdout)
        bare_tag = self.bash_case(
            "Read, Skill", prompt_line="Check this.", tags="[setup.v2]"
        )
        self.assertIn("skills/setup.v2/SKILL.md has a pre-computed", bare_tag.stdout)

    def test_check_skill_bash_stops_at_first_hit(self):
        pre = "---\ndescription: x\n---\n\n- `node`: !`command -v node`\n"
        self.skill("first", pre)
        self.skill("second", pre)
        result = self.bash_case(
            "Read, Skill", prompt_line="/sample:first check", tags="[second]"
        )
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertEqual(1, result.stdout.count("pre-computed"))
        self.assertIn("skills/first/SKILL.md has a pre-computed", result.stdout)
        self.assertNotIn("skills/second/SKILL.md", result.stdout)


_UP3 = "../" * 3
_UP4 = "../" * 4


class PluginsContainment(ValidatorTestCase):
    """The fixture's plugin directory is the temporary root above evals/."""

    def test_entry_outside_the_plugin_fails(self):
        result = self.plugins_case(f'["../..", "{_UP3}elsewhere"]')
        self.assert_fail(
            result,
            f'FAIL two-plugins/case.yaml: plugins entry "{_UP3}elsewhere" is not '
            "loadable",
        )

    def test_prompt_md_entry_outside_the_plugin_fails(self):
        self.case(
            "two-plugins",
            prompt=f'---\nplugins: ["../..", "{_UP3}elsewhere"]\n---\n\nHi.\n',
            graders={"names-conftest": REGEX_GRADER},
        )
        self.assert_fail(
            self.validate_without_node(),
            "FAIL two-plugins/prompt.md: plugins entry",
        )

    def test_entries_inside_the_plugin_pass(self):
        self.assert_clean(self.plugins_case('["../..", "stub"]'))

    def test_shared_stub_outside_the_case_fails(self):
        result = self.plugins_case('["../..", "../fixtures/stub"]')
        self.assert_fail(
            result,
            'FAIL two-plugins/case.yaml: plugins entry "../fixtures/stub" is not '
            "loadable: a second plugin must sit in a subdirectory",
        )

    def test_case_directory_itself_fails(self):
        self.assert_fail(
            self.plugins_case('["../..", "."]'),
            'plugins entry "." is not loadable: a second plugin must sit',
        )

    def test_nested_stub_inside_the_case_passes(self):
        self.assert_clean(self.plugins_case('["../..", "stubs/speech"]'))

    def test_eval_directory_covering_the_case_fails(self):
        self.assert_fail(
            self.plugins_case('["../..", ".."]'),
            'plugins entry ".." is not loadable: a second plugin must sit',
        )

    def test_plugins_beside_the_suite_pass(self):
        self.assert_clean(self.plugins_case('["../../plugins/a", "../../plugins/b"]'))

    def test_stub_in_the_plugin_outside_the_suite_passes(self):
        write(Path(self._tmp) / ".claude-plugin" / "plugin.json", '{"name": "x"}')
        self.assert_clean(self.plugins_case('["../..", "../../stubs/b"]'))

    def test_entry_outside_the_suite_covering_the_case_fails(self):
        write(Path(self._tmp) / ".claude-plugin" / "plugin.json", '{"name": "x"}')
        self.eval_dir = Path(self._tmp) / "evals" / "nested"
        self.eval_dir.mkdir()
        self.assert_fail(
            self.plugins_case('["../../..", "../.."]'),
            'plugins entry "../.." is not loadable: a second plugin must sit',
        )

    def test_manifest_sets_the_root(self):
        write(Path(self._tmp) / ".claude-plugin" / "plugin.json", '{"name": "x"}')
        self.eval_dir = Path(self._tmp) / "evals" / "nested"
        self.eval_dir.mkdir()
        self.assert_clean(self.plugins_case('["../../.."]'))


class SiblingPlugins(ValidatorTestCase):
    """The suite sits at plugins/demo/evals beside plugins/partner, a plugin."""

    def setUp(self):
        super().setUp()
        self.plugins = Path(self._tmp) / "plugins"
        write(
            self.plugins / "demo" / ".claude-plugin" / "plugin.json", '{"name": "demo"}'
        )
        write(
            self.plugins / "partner" / ".claude-plugin" / "plugin.json",
            '{"name": "partner"}',
        )
        write(
            self.plugins / "partner" / "skills" / "s" / "SKILL.md",
            "---\nname: s\n---\n",
        )
        (self.plugins / "bare").mkdir()
        write(Path(self._tmp) / "outside" / ".claude-plugin" / "plugin.json", "{}")
        self.eval_dir = self.plugins / "demo" / "evals"
        self.eval_dir.mkdir()

    def sibling_paths(self) -> "list[str]":
        spec = importlib.util.spec_from_file_location("validate_cases", SCRIPT)
        if spec is None or spec.loader is None:
            raise AssertionError("failed to load validate-cases spec")
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module.sibling_plugins(str(self.eval_dir))

    def siblings(self) -> "list[str]":
        return [Path(path).name for path in self.sibling_paths()]

    def test_sibling_plugin_passes_and_is_listed(self):
        self.assert_clean(self.plugins_case(f'["../..", "{_UP3}partner"]'))
        self.assertEqual(
            [str((self.plugins / "partner").resolve())], self.sibling_paths()
        )

    def test_prompt_md_sibling_is_listed(self):
        self.case(
            "two-plugins",
            prompt=f'---\nplugins: ["../..", "{_UP3}partner"]\n---\n\nHi.\n',
            graders={"names-conftest": REGEX_GRADER},
        )
        self.assertEqual(["partner"], self.siblings())

    def test_prompt_md_plugins_win_over_case_yaml(self):
        write(
            self.plugins / "other" / ".claude-plugin" / "plugin.json",
            '{"name": "other"}',
        )
        case_yaml = 'schema_version: "1.1"\nname: c\nplugins: %s\n'
        prompt = "---\nplugins: %s\n---\n\nHi.\n"
        self.case(
            "prompt-adds",
            prompt=prompt % f'["../..", "{_UP3}partner"]',
            case_yaml=case_yaml % '["../.."]',
        )
        self.case(
            "prompt-drops",
            prompt=prompt % '["../.."]',
            case_yaml=case_yaml % f'["../..", "{_UP3}other"]',
        )
        self.assertEqual(["partner"], self.siblings())

    def test_sibling_without_a_manifest_fails(self):
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}bare"]'),
            f'plugins entry "{_UP3}bare" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    def test_directory_inside_a_sibling_fails(self):
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}partner/skills"]'),
            f'plugins entry "{_UP3}partner/skills" is not loadable',
        )
        self.assertEqual([], self.siblings())

    def test_plugin_outside_the_plugins_directory_fails(self):
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP4}outside"]'),
            f'plugins entry "{_UP4}outside" is not loadable',
        )
        self.assertEqual([], self.siblings())

    def test_suite_without_siblings_lists_none(self):
        self.plugins_case('["../.."]')
        self.assertEqual([], self.siblings())

    def test_case_yaml_after_a_document_marker_lists_its_sibling(self):
        self.case(
            "marked",
            prompt=CLEAN_PROMPT,
            case_yaml='---\nschema_version: "1.1"\nname: marked\n'
            f'plugins: ["../..", "{_UP3}partner"]\n',
            graders={"names-conftest": REGEX_GRADER},
        )
        self.assert_clean(self.validate_without_node())
        self.assertEqual(["partner"], self.siblings())

    def test_the_plugin_named_through_the_parent_is_no_sibling(self):
        self.assert_clean(self.plugins_case(f'["{_UP3}demo"]'))
        self.assertEqual([], self.siblings())

    @unittest.skipIf(os.name == "nt", "a directory symlink needs a privilege")
    def test_sibling_reached_through_a_symlink_fails(self):
        (self.plugins / "alias").symlink_to("partner", target_is_directory=True)
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}alias"]'),
            f'plugins entry "{_UP3}alias" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    def test_absolute_sibling_entry_fails(self):
        entry = (self.plugins / "partner").as_posix()
        self.assert_fail(
            self.plugins_case(f'["../..", "{entry}"]'),
            f'plugins entry "{entry}" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    def test_absolute_entry_inside_the_plugin_fails(self):
        for target in (self.plugins / "demo", self.plugins / "demo" / "nested"):
            with self.subTest(target=target.name):
                entry = target.as_posix()
                self.assert_fail(
                    self.plugins_case(f'["{entry}"]'),
                    f'plugins entry "{entry}" is not loadable: it is an absolute path',
                )

    def test_climb_through_the_parent_s_own_name_fails(self):
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP4}plugins/partner"]'),
            f'plugins entry "{_UP4}plugins/partner" is not loadable',
        )
        self.assertEqual([], self.siblings())

    def test_sibling_whose_name_is_not_plain_fails(self):
        write(
            self.plugins / "bad name" / ".claude-plugin" / "plugin.json",
            '{"name": "bad"}',
        )
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}bad name"]'),
            f'plugins entry "{_UP3}bad name" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    def test_sibling_whose_name_has_a_dot_fails(self):
        write(
            self.plugins / "demo.checkout" / ".claude-plugin" / "plugin.json",
            '{"name": "demo-checkout"}',
        )
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}demo.checkout"]'),
            f'plugins entry "{_UP3}demo.checkout" is not loadable: it resolves',
        )
        self.assertEqual([], self.siblings())

    @unittest.skipIf(os.name == "nt", "a directory symlink needs a privilege")
    def test_sibling_whose_manifest_directory_is_a_symlink_fails(self):
        (self.plugins / "linked").mkdir()
        (self.plugins / "linked" / ".claude-plugin").symlink_to(
            Path("..") / "partner" / ".claude-plugin", target_is_directory=True
        )
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}linked"]'),
            f'plugins entry "{_UP3}linked" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    @unittest.skipIf(os.name == "nt", "a symlink needs a privilege")
    def test_sibling_whose_manifest_is_a_symlink_fails(self):
        (self.plugins / "linked" / ".claude-plugin").mkdir(parents=True)
        (self.plugins / "linked" / ".claude-plugin" / "plugin.json").symlink_to(
            Path(self._tmp) / "outside" / ".claude-plugin" / "plugin.json"
        )
        self.assert_fail(
            self.plugins_case(f'["../..", "{_UP3}linked"]'),
            f'plugins entry "{_UP3}linked" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    @unittest.skipIf(os.name == "nt", "a directory symlink needs a privilege")
    def test_entry_through_a_symlink_that_lands_elsewhere_fails(self):
        (self.eval_dir / "two-plugins").mkdir()
        (self.eval_dir / "two-plugins" / "hop").symlink_to(
            self.plugins, target_is_directory=True
        )
        entry = f"hop/{_UP4}partner"
        self.assert_fail(
            self.plugins_case(f'["../..", "{entry}"]'),
            f'plugins entry "{entry}" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    @unittest.skipIf(os.name == "nt", "a directory symlink needs a privilege")
    def test_entry_through_a_symlink_that_lands_on_the_sibling_fails(self):
        deep = self.eval_dir / "two-plugins" / "deep"
        deep.mkdir(parents=True)
        (deep.parent / "hop").symlink_to(deep, target_is_directory=True)
        entry = f"hop/{_UP4}partner"
        self.assert_fail(
            self.plugins_case(f'["../..", "{entry}"]'),
            f'plugins entry "{entry}" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())

    def test_suite_holding_its_own_manifest_loads_no_sibling(self):
        write(self.eval_dir / "plugin.json", '{"name": "suite"}')
        write(
            self.plugins / "demo" / "nested" / ".claude-plugin" / "plugin.json",
            '{"name": "nested"}',
        )
        self.assert_fail(
            self.plugins_case('["../../nested"]'),
            'plugins entry "../../nested" is not loadable: it resolves outside',
        )
        self.assertEqual([], self.siblings())


class OutputContract(ValidatorTestCase):
    def test_json_carries_one_object_per_finding(self):
        self.case("no-grader", prompt=CLEAN_PROMPT)
        result = self.validate("--json")
        self.assertEqual(1, result.returncode, result.stdout)
        findings = json.loads(result.stdout)
        self.assertTrue(findings)
        for finding in findings:
            self.assertEqual({"level", "case", "file", "message"}, set(finding))
        self.assertEqual("FAIL", findings[0]["level"])
        self.assertEqual("no-grader", findings[0]["case"])

    def test_empty_eval_dir_fails(self):
        result = self.validate()
        self.assertEqual(1, result.returncode, result.stdout)
        self.assertIn("no eval cases found", result.stdout)

    def test_missing_directory_is_a_usage_error(self):
        result = run_validator(str(self.eval_dir / "absent"))
        self.assertEqual(2, result.returncode, result.stdout + result.stderr)

    def test_no_argument_is_a_usage_error(self):
        self.assertEqual(2, run_validator().returncode)

    def test_help_prints_the_module_header(self):
        result = run_validator("--help")
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertIn("validate-cases", result.stdout)
        self.assertIn("exit", result.stdout.lower())


def regex_grader(pattern, extra=""):
    return f'---\ntype: regex\npattern: "{pattern}"\n{extra}---\n'


class SampleAnswers(ValidatorTestCase):
    def test_a_must_pass_answer_the_regex_rejects_fails(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        self.samples("c", "g", passing=["use conftest.py", "a fixtures module"])
        result = self.validate()
        self.assert_fail(result, "must-pass sample 2 fails the grader")
        self.assertIn("c/samples/g.json", result.stdout)
        self.assertNotIn("must-pass sample 1", result.stdout)

    def test_a_must_fail_answer_the_regex_accepts_fails(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        self.samples("c", "g", passing=["conftest.py"], failing=["a conftest file"])
        self.assert_fail(self.validate(), "must-fail sample 1 passes the grader")

    def test_samples_the_grader_sorts_correctly_are_clean(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        self.samples("c", "g", passing=["conftest.py"], failing=["", "I don't know."])
        result = self.validate()
        self.assert_clean(result)
        self.assertNotIn("no sample answers", result.stdout)

    def test_the_why_label_appears_in_the_finding(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        path = self.eval_dir / "c" / "samples" / "g.json"
        path.parent.mkdir(parents=True)
        path.write_text(
            json.dumps({"pass": [{"answer": "nope", "why": "R2 phrasing"}]}),
            encoding="utf-8",
        )
        self.assert_fail(self.validate(), 'must-pass sample 1 ("R2 phrasing") fails')

    def test_flags_i_is_honored_and_no_flags_is_case_sensitive(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "loose": regex_grader("conftest", "flags: i\n"),
                "strict": regex_grader("conftest"),
            },
        )
        self.samples("c", "loose", passing=["CONFTEST.PY"], failing=["pytest"])
        self.samples("c", "strict", passing=["conftest.py"], failing=["CONFTEST.PY"])
        self.assert_clean(self.validate())

    def test_multiline_and_dotall_flags_change_the_match(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "line": regex_grader("^two$", "flags: m\n"),
                "span": regex_grader("one.two", "flags: s\n"),
            },
        )
        self.samples("c", "line", passing=["one\ntwo\nthree"], failing=["one two"])
        self.samples("c", "span", passing=["one\ntwo"], failing=["one\n\ntwo"])
        self.assert_clean(self.validate())

    def test_not_contains_and_count_modes(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "absent": regex_grader("TODO", "match: not_contains\n"),
                "twice": regex_grader("ok", 'match: "count:2"\n'),
            },
        )
        self.samples("c", "absent", passing=["done"], failing=["a TODO left"])
        self.samples("c", "twice", passing=["ok, ok"], failing=["ok", "ok ok ok"])
        self.assert_clean(self.validate())

    def test_a_javascript_named_group_is_translated(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={"g": regex_grader("(?<word>ab)\\\\k<word>")},
        )
        self.samples("c", "g", passing=["abab"], failing=["ab"])
        self.assert_clean(self.validate())

    def test_tool_used_matches_the_compact_json_input_and_its_bounds(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "fired": """\
                ---
                type: tool_used
                tool: Skill
                input_match: '"skill":"(?:evals:)?methodology"'
                ---
                """,
                "never": """\
                ---
                type: tool_used
                tool: Skill
                min: 0
                max: 0
                arm: both
                ---
                """,
            },
        )
        skill = {"tool": "Skill", "input": {"skill": "evals:methodology"}}
        other = {"tool": "Skill", "input": {"skill": "evals:design"}}
        read = {"tool": "Read", "input": {"file_path": "a.md"}}
        self.samples(
            "c", "fired", passing=[[skill], [read, skill]], failing=[[], [other]]
        )
        self.samples("c", "never", passing=[[], [read]], failing=[[skill], [other]])
        self.assert_clean(self.validate())

    def test_tool_order_compares_the_first_matching_calls(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "order": """\
                ---
                type: tool_order
                before: Read
                after: { tool: Skill, input_match: "design" }
                ---
                """
            },
        )
        read = {"tool": "Read", "input": {}}
        design = {"tool": "Skill", "input": {"skill": "evals:design"}}
        self.samples(
            "c",
            "order",
            passing=[[read, design], [read, design, read]],
            failing=[[design, read], [read], [design]],
        )
        self.assert_clean(self.validate())

    def test_file_exists_uses_the_anchored_glob(self):
        self.case(
            "c",
            prompt="""\
            ---
            allowed_tools: [Read, Write]
            ---

            Write the report.
            """,
            graders={
                "made": """\
                ---
                type: file_exists
                path: "out/**/*.txt"
                ---
                """,
                "absent": """\
                ---
                type: file_exists
                path: "*.log"
                exists: false
                ---
                """,
            },
        )
        self.samples(
            "c",
            "made",
            passing=[["out/a.txt"], ["out/x/y/b.txt"]],
            failing=[[], ["out/a.md"], ["src/out/a.txt"]],
        )
        self.samples(
            "c", "absent", passing=[[], ["logs/run.log"]], failing=[["run.log"]]
        )
        self.assert_clean(self.validate())

    def test_a_deterministic_grader_without_samples_warns(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": REGEX_GRADER})
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("WARN c/graders/g.md: no sample answers", result.stdout)

    def test_a_one_sided_sample_file_warns(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        self.samples("c", "g", passing=["conftest.py"])
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("no must-fail answers", result.stdout)

    def test_judge_samples_warn_for_calibration_and_are_never_graded(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "judge": "---\ntype: llm\n---\n\nPASS when the answer names conftest.py.\n",
                "g": REGEX_GRADER,
            },
        )
        self.samples("c", "judge", passing=[""], failing=["conftest.py"])
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("2 sample answers need judge calibration", result.stdout)
        self.assertNotIn("graders/judge.md: no sample answers", result.stdout)

    def test_samples_for_a_grader_in_case_yaml_are_found_by_name(self):
        self.case(
            "c",
            case_yaml="""\
            schema_version: "1.1"
            name: c
            execution:
              prompt: Do the thing.
            graders:
              - name: listed
                type: regex
                pattern: "thing"
            """,
        )
        self.samples("c", "listed", passing=["other"], failing=["nothing"])
        result = self.validate()
        self.assert_fail(
            result, "must-pass sample 1 fails", "must-fail sample 1 passes"
        )

    def test_malformed_samples_fail_closed(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "a": regex_grader("x"),
                "b": regex_grader("x"),
                "d": regex_grader("x"),
            },
        )
        directory = self.eval_dir / "c" / "samples"
        directory.mkdir()
        (directory / "a.json").write_text("{not json", encoding="utf-8")
        (directory / "b.json").write_text('{"passes": []}', encoding="utf-8")
        (directory / "d.json").write_text('{"pass": [{"answer": 3}]}', encoding="utf-8")
        result = self.validate()
        self.assert_fail(
            result,
            "c/samples/a.json: samples not parsed",
            'unknown key "passes"',
            "answer must be a string for a regex grader",
        )

    def test_samples_for_no_grader_warn(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("x")})
        self.samples("c", "g", passing=["x"], failing=["y"])
        self.samples("c", "renamed", passing=["x"], failing=["y"])
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn('no grader named "renamed"', result.stdout)

    def test_an_unmirrorable_flag_warns_instead_of_grading(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={"g": regex_grader("x", "flags: y\n")},
        )
        self.samples("c", "g", passing=["no match here", "x"], failing=["x"])
        result = self.validate_without_node()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("samples not checked: flag y", result.stdout)
        self.assertEqual(1, result.stdout.count("samples not checked"))


class R2Regression(ValidatorTestCase):
    """The tracked samples catch the regex that scored R2's with-arm 0."""

    R2_PATTERN = (
        "showpiece|fastest, most reliable, most scalable|headline (metric|number)"
        "|read(ing)? (a )?samples?"
    )

    def test_the_r2_regex_fails_the_tracked_samples(self):
        case_dir = self.eval_dir / "grading-method-choice"
        shutil.copytree(PILOT_SUITE / "grading-method-choice", case_dir)
        write(
            case_dir / "graders" / "methodology-wording.md",
            regex_grader(self.R2_PATTERN, "flags: i\narm: both\n"),
        )
        result = self.validate()
        self.assert_fail(
            result,
            "must-pass sample 1 (",
            "must-pass sample 5 (",
            "must-fail sample 7 (",
        )

    def test_the_tracked_regex_passes_the_tracked_samples(self):
        shutil.copytree(
            PILOT_SUITE / "grading-method-choice",
            self.eval_dir / "grading-method-choice",
        )
        self.assert_clean(self.validate())


HAS_NODE = shutil.which("node") is not None
REAL_NODE = 'PATH={}\nexport PATH\nexec node "$@"\n'.format(
    shlex.quote(os.environ.get("PATH", ""))
)


class JavaScriptSyntax(ValidatorTestCase):
    """Python's `re` accepts syntax that the binary's JavaScript engine does not."""

    def validate(self, *args):
        """Run with node alone, so an installed bun does not reword the findings.
        Windows cannot run the /bin/sh wrapper, so it keeps the inherited PATH."""
        if os.name == "nt":
            return ValidatorTestCase.validate(self, *args)
        scripts = {"node": REAL_NODE} if HAS_NODE else {}
        return self.validate_on_path(self.engine_dir(**scripts), *args)

    TOKENS = (
        ("backslash-A", "\\\\Aabc", "\\A"),
        ("backslash-Z", "abc\\\\Z", "\\Z"),
        ("backslash-z", "abc\\\\z", "\\z"),
        ("possessive-star", "a*+b", 'possessive quantifier "*+"'),
        ("possessive-plus", "a++b", 'possessive quantifier "++"'),
        ("possessive-question", "a?+b", 'possessive quantifier "?+"'),
        ("possessive-brace", "a{2,3}+b", 'possessive quantifier "{2,3}+"'),
        ("atomic-group", "(?>ab)c", "atomic group (?>"),
        ("named-group", "(?P<w>ab)c", "named group (?P<"),
        ("named-backreference", "(?P<w>a)(?P=w)", "named backreference (?P="),
        ("comment-group", "ab(?#note)c", "comment group (?#"),
        ("conditional-group", "(a)?(?(1)b|c)", "conditional group (?("),
    )

    def test_each_python_only_token_fails_naming_the_grader_and_token(self):
        for label, pattern, token in self.TOKENS:
            with self.subTest(label):
                self.setUp()
                self.case(
                    "c",
                    prompt=CLEAN_PROMPT,
                    graders={"my-grader": regex_grader(pattern)},
                )
                result = self.validate()
                self.assert_fail(result, 'grader "my-grader"', token, "Python-only")
                self.assertIn("c/graders/my-grader.md", result.stdout)

    def test_python_only_syntax_in_an_input_match_fails(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "used": "---\ntype: tool_used\ntool: Skill\ninput_match: 'a++'\n---\n",
                "order": "---\ntype: tool_order\nbefore: Read\n"
                "after: { tool: Skill, input_match: '\\Aabc' }\n---\n",
            },
        )
        result = self.validate()
        self.assert_fail(result, 'grader "used" input_match', 'grader "order" after')

    def test_javascript_valid_quantifiers_and_escapes_are_not_flagged(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "g": regex_grader("a+?b*?c{2}d{1,2}?\\\\+\\\\+(?:x)(?=y)[+]z"),
            },
        )
        self.assertNotIn("Python-only", self.validate().stdout)

    def test_brace_escapes_and_class_members_are_not_flagged(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={"g": regex_grader("\\\\u{41}+\\\\p{L}+", "flags: u\n")},
        )
        self.assertNotIn("Python-only", self.validate().stdout)
        self.case("d", prompt=CLEAN_PROMPT, graders={"g": regex_grader("[\\\\A]x")})
        self.assertNotIn("Python-only", self.validate().stdout)

    def test_class_escape_is_flagged_under_the_unicode_flags(self):
        for flag in ("u", "v"):
            self.case(
                "c",
                prompt=CLEAN_PROMPT,
                graders={"g": regex_grader("[\\\\A]x", f"flags: {flag}\n")},
            )
            self.assertIn("Python-only", self.validate().stdout)

    @needs_node
    def test_a_sample_javascript_sorts_the_other_way_fails(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("\\\\Aabc")})
        self.samples("c", "g", passing=["abc here"], failing=["nothing"])
        result = self.validate()
        self.assert_fail(result, "Python-only", "must-pass sample 1 fails grader")
        self.assertIn("under JavaScript", result.stdout)
        self.assertIn("c/samples/g.json", result.stdout)

    @needs_node
    def test_a_pattern_javascript_does_not_compile_fails(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("(abc")})
        result = self.validate()
        self.assert_fail(result, 'grader "g" pattern does not compile under JavaScript')

    @needs_node
    def test_a_u_flag_with_an_invalid_escape_fails(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={"g": regex_grader("\\\\Aabc", "flags: u\n")},
        )
        self.assert_fail(self.validate(), "does not compile under JavaScript")

    @needs_node
    def test_count_and_not_contains_modes_are_graded_by_javascript(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "twice": regex_grader("ok", 'match: "count:2"\n'),
                "absent": regex_grader("TODO", "match: not_contains\n"),
            },
        )
        self.samples("c", "twice", passing=["ok, ok"], failing=["ok", "ok ok ok"])
        self.samples("c", "absent", passing=["done"], failing=["a TODO left"])
        result = self.validate()
        self.assert_clean(result)
        self.assertNotIn("JavaScript", result.stdout)

    @needs_node
    def test_a_javascript_only_pattern_is_graded_where_python_cannot(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={"g": regex_grader("^\\\\p{L}+$", "flags: u\n")},
        )
        self.samples("c", "g", passing=["abc"], failing=["123"])
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertNotIn("FAIL", result.stdout)
        self.assertIn("samples not checked", result.stdout)
        self.samples("c", "g", passing=["123"], failing=["abc"])
        self.assert_fail(self.validate(), "under JavaScript")

    @needs_node
    def test_an_input_match_is_graded_by_javascript(self):
        self.case(
            "c",
            prompt=CLEAN_PROMPT,
            graders={
                "g": "---\ntype: tool_used\ntool: Bash\n"
                'input_match: \'"command":"[^]*?curl\'\nmax: 0\nmin: 0\n---\n'
            },
        )
        bash_curl = [{"tool": "Bash", "input": {"command": "ls && curl x"}}]
        read_curl = [{"tool": "Read", "input": {"command": "curl x"}}]
        self.samples("c", "g", passing=[[], read_curl], failing=[bash_curl])
        result = self.validate()
        self.assertEqual(0, result.returncode, result.stdout)
        self.assertIn("samples not checked", result.stdout)
        self.samples("c", "g", passing=[bash_curl], failing=[read_curl])
        result = self.validate()
        self.assert_fail(
            result,
            'must-pass sample 1 fails grader "g" under JavaScript (1 matches)',
            'must-fail sample 1 passes grader "g" under JavaScript (0 matches)',
        )

    def test_without_node_only_the_token_check_runs(self):
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        self.samples("c", "g", passing=["conftest.py"], failing=["nothing"])
        result = self.validate_without_node()
        self.assert_clean(result)
        self.assertNotIn("JavaScript", result.stdout)


def probe_stub(output, status=0, stderr=""):
    """A stand-in engine that drains stdin, prints `output` and exits `status`."""
    body = f"while read -r _; do :; done\nprintf '%s' '{output}'\n"
    if stderr:
        body += f"printf '%s\\n' '{stderr}' >&2\n"
    return f"{body}exit {status}\n"


SORTED = '[{"answers":[{"found":true,"count":1},{"found":false,"count":0}]}]'
NO_MATCH = '[{"answers":[{"found":false,"count":0},{"found":false,"count":0}]}]'


@unittest.skipIf(os.name == "nt", "the stub engines are /bin/sh scripts")
class BunEngine(ValidatorTestCase):
    """With bun on PATH, samples are graded under bun (JavaScriptCore) as well
    as node (V8). Stub engines stand in for both, so no real bun is needed."""

    def setUp(self):
        ValidatorTestCase.setUp(self)
        self.case("c", prompt=CLEAN_PROMPT, graders={"g": regex_grader("conftest")})
        self.samples("c", "g", passing=["conftest.py"], failing=["nothing"])

    def run_engines(self, **outputs):
        return self.validate_on_path(self.engine_dir(**outputs))

    def test_a_sample_the_engines_disagree_on_fails_naming_both_verdicts(self):
        result = self.run_engines(node=probe_stub(SORTED), bun=probe_stub(NO_MATCH))
        self.assert_fail(
            result,
            'must-pass sample 1: JavaScript engines disagree on grader "g": '
            "node passes it (1 matches), bun fails it (0 matches)",
            "c/samples/g.json",
        )

    def test_a_sample_both_engines_sort_the_other_way_fails_once(self):
        result = self.run_engines(node=probe_stub(NO_MATCH), bun=probe_stub(NO_MATCH))
        self.assert_fail(
            result,
            'must-pass sample 1 fails grader "g" under JavaScript '
            "(node: 0 matches, bun: 0 matches)",
        )
        self.assertEqual(1, result.stdout.count("under JavaScript"))

    def test_a_pattern_only_bun_rejects_fails_naming_bun(self):
        result = self.run_engines(
            node=probe_stub(SORTED), bun=probe_stub('[{"error":"bad pattern"}]')
        )
        self.assert_fail(
            result,
            'grader "g" pattern does not compile under JavaScript (bun: bad pattern)',
        )
        self.assertNotIn("(node:", result.stdout)

    def test_bun_alone_grades_the_samples(self):
        result = self.run_engines(bun=probe_stub(NO_MATCH))
        self.assert_fail(result, 'fails grader "g" under JavaScript (bun: 0 matches)')

    def test_a_failing_bun_run_warns_and_keeps_node_findings(self):
        result = self.run_engines(
            node=probe_stub(SORTED), bun=probe_stub("", status=3, stderr="boom")
        )
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        self.assertIn(
            "graders not checked under JavaScript: bun failed (boom)", result.stdout
        )
        self.assertNotIn("FAIL", result.stdout)

    def test_without_bun_node_findings_are_unchanged(self):
        result = self.run_engines(node=probe_stub(NO_MATCH))
        self.assert_fail(
            result, 'must-pass sample 1 fails grader "g" under JavaScript (0 matches)'
        )
        self.assertNotRegex(result.stdout, r"\bbun\b")

    def test_engines_that_agree_with_the_labels_add_nothing(self):
        result = self.run_engines(node=probe_stub(SORTED), bun=probe_stub(SORTED))
        self.assert_clean(result)
        self.assertNotIn("JavaScript", result.stdout)


def history_records(*links):
    records = []
    for number, (uuid, parent) in enumerate(links, start=1):
        record = {"type": "user" if number % 2 else "assistant"}
        if uuid is not Ellipsis:
            record["uuid"] = uuid
        if parent is not Ellipsis:
            record["parentUuid"] = parent
        record["message"] = {"role": record["type"], "content": f"turn {number}"}
        records.append(json.dumps(record))
    return "\n".join(records) + "\n"


CHAINED = (("u1", None), ("u2", "u1"), ("u3", "u2"))


class HistoryChain(ValidatorTestCase):
    HISTORY_CASE = """\
    schema_version: "1.1"
    name: resumed
    context:
      history_file: turn-1.jsonl
    """

    def resumed(self, history):
        case_dir = self.case(
            "resumed",
            prompt=CLEAN_PROMPT,
            case_yaml=self.HISTORY_CASE,
            graders={"criteria": REGEX_GRADER},
        )
        self.samples("resumed", "criteria", ["conftest.py"], ["no"])
        (case_dir / "turn-1.jsonl").write_text(history, encoding="utf-8")

    def test_a_chained_history_file_passes(self):
        self.resumed(history_records(*CHAINED))
        self.assert_clean(self.validate())

    def test_a_single_record_needs_no_chain(self):
        self.resumed(history_records((Ellipsis, Ellipsis)))
        self.assert_clean(self.validate())

    def test_an_unchained_history_file_fails(self):
        self.resumed(history_records((Ellipsis, Ellipsis), (Ellipsis, Ellipsis)))
        result = self.validate()
        self.assert_fail(
            result,
            "FAIL resumed/turn-1.jsonl: history_file record 1 has no uuid",
            "every record before the break is dropped",
        )

    def test_each_broken_link_names_its_record(self):
        broken = {
            "a missing first parentUuid": (
                (("u1", Ellipsis), ("u2", "u1")),
                "record 1 is the first record and needs parentUuid null",
            ),
            "a first record with a parent": (
                (("u1", "u0"), ("u2", "u1")),
                "record 1 is the first record and needs parentUuid null",
            ),
            "a later record off the chain": (
                (("u1", None), ("u2", "u1"), ("u3", "u1")),
                'record 3 needs parentUuid "u2", the previous record\'s uuid',
            ),
            "a later record with no uuid": (
                (("u1", None), (Ellipsis, "u1")),
                "record 2 has no uuid",
            ),
            "a repeated uuid": (
                (("u1", None), ("u1", "u1")),
                'record 2 repeats uuid "u1"',
            ),
        }
        for label, (links, message) in broken.items():
            with self.subTest(label):
                self.resumed(history_records(*links))
                self.assert_fail(self.validate(), "history_file " + message)

    def test_non_message_records_without_a_uuid_are_skipped(self):
        summary = json.dumps({"type": "summary", "summary": "x", "leafUuid": "u2"})
        snapshot = json.dumps({"type": "file-history-snapshot", "messageId": "m"})
        lines = history_records(("u1", None), ("u2", "u1")).split("\n")
        history = "\n".join([summary, lines[0], snapshot, lines[1]]) + "\n"
        self.resumed(history)
        self.assert_clean(self.validate())

    def test_a_message_record_without_a_uuid_still_fails(self):
        summary = json.dumps({"type": "summary", "summary": "x", "leafUuid": "u2"})
        self.resumed(summary + "\n" + history_records(("u1", None), (Ellipsis, "u1")))
        self.assert_fail(self.validate(), "history_file record 3 has no uuid")

    def test_a_record_that_is_not_json_fails(self):
        self.resumed(history_records(*CHAINED) + "{not json\n")
        self.assert_fail(self.validate(), "history_file record 4 is not JSON")


class StaleReferences(ValidatorTestCase):
    """The suite sits at plugins/demo/evals, so plugins/ is the plugins root,
    holding demo (skill `real`, agent `helper`) and discovery (agent
    `explorer`)."""

    def setUp(self):
        super().setUp()
        plugins = Path(self._tmp) / "plugins"
        self.eval_dir = plugins / "demo" / "evals"
        self.eval_dir.mkdir(parents=True)
        write(
            plugins / "demo" / "skills" / "real" / "SKILL.md", "---\nname: real\n---\n"
        )
        write(plugins / "demo" / "agents" / "helper.md", "---\nname: helper\n---\n")
        write(plugins / "demo" / "agents" / "code-reviewer.md", "---\nname: cr\n---\n")
        write(plugins / "discovery" / "agents" / "explorer.md", "---\nname: x\n---\n")

    def ref_case(
        self, prompt_line="/demo:real go", tags="[smoke]", context="", graders=""
    ):
        return self.case(
            "refs",
            case_yaml=f'schema_version: "1.1"\nname: refs\ntags: {tags}\n{context}'
            f"execution:\n  prompt: '{prompt_line}'\n  allowed_tools: [Read, Skill, Agent]\n"
            f"graders:\n  - name: says-done\n    type: regex\n    pattern: done\n{graders}",
        )

    @staticmethod
    def tool_grader(name, tool, input_match):
        return f"  - name: {name}\n    type: tool_used\n    tool: {tool}\n    input_match: '{input_match}'\n"

    def test_a_leading_slash_skill_that_resolves_to_no_skill_fails(self):
        self.ref_case(prompt_line="/demo:gone go")
        self.assert_fail(
            self.validate_without_node(),
            "FAIL refs/case.yaml: the prompt's leading /demo:gone names no skill: "
            "plugins/demo/skills/gone/SKILL.md does not exist",
        )

    def test_a_scaffold_or_fixture_path_that_does_not_exist_fails(self):
        self.ref_case(
            context="context:\n  scaffold_script: scaffold.sh\n"
            "  history_file: turn-1.jsonl\n  add_dirs: [resources]\n"
        )
        result = self.validate_without_node()
        for field, value in (
            ("scaffold_script", "scaffold.sh"),
            ("history_file", "turn-1.jsonl"),
            ("add_dirs", "resources"),
        ):
            self.assert_fail(
                result,
                f'FAIL refs/case.yaml: context.{field} "{value}" names no file or directory '
                "in the case directory",
            )

    def test_a_skill_or_agent_input_match_naming_nothing_fails(self):
        self.ref_case(
            graders=self.tool_grader("loads", "Skill", '"skill":"demo:gone"')
            + self.tool_grader("dispatches", "Agent", '"subagent_type":"demo:nobody"')
            + self.tool_grader("open-prefix", "Agent", "demo:nob|demo:helper")
            + self.tool_grader("slash-skill", "Agent", "/demo:helper\\b")
        )
        result = self.validate_without_node()
        self.assert_fail(
            result,
            'FAIL refs/case.yaml: grader "loads" input_match names demo:gone, but '
            "plugins/demo/skills/gone/SKILL.md does not exist",
            'FAIL refs/case.yaml: grader "dispatches" input_match names '
            "demo:nobody, but plugins/demo/agents/nobody.md does not exist",
            'FAIL refs/case.yaml: grader "open-prefix" input_match names '
            "demo:nob, but plugins/demo/agents/nob*.md does not exist",
            'FAIL refs/case.yaml: grader "slash-skill" input_match names '
            "demo:helper, but plugins/demo/skills/helper/SKILL.md does not exist",
        )
        self.assertNotIn('"open-prefix" input_match names demo:helper', result.stdout)

    def test_a_reference_inside_a_group_is_checked_against_what_follows_it(self):
        write(
            self.eval_dir.parent / "skills" / "gone-replacement" / "SKILL.md",
            "---\nname: gone-replacement\n---\n",
        )
        self.ref_case(
            graders=self.tool_grader(
                "non-capturing", "Skill", '"skill":"(?:demo:gone)"'
            )
            + self.tool_grader("capturing", "Skill", '"skill":"(demo:gone)"')
            + self.tool_grader("open-group", "Skill", '"skill":"(demo:gone)')
            + self.tool_grader("alternative", "Skill", '"(?:demo:real|demo:gone)"')
        )
        result = self.validate_without_node()
        for grader in ("non-capturing", "capturing", "alternative"):
            self.assert_fail(
                result,
                f'FAIL refs/case.yaml: grader "{grader}" input_match names demo:gone, but '
                "plugins/demo/skills/gone/SKILL.md does not exist",
            )
        self.assertNotIn('"open-group" input_match', result.stdout)

    def test_a_plugin_skill_tag_naming_no_skill_fails(self):
        self.ref_case(tags="[smoke, demo:gone]")
        self.assert_fail(
            self.validate_without_node(),
            'FAIL refs/case.yaml: tag "demo:gone" names no skill: '
            "plugins/demo/skills/gone/SKILL.md does not exist",
        )

    def test_references_that_resolve_and_non_literal_parts_pass(self):
        case_dir = self.ref_case(
            tags="[smoke, demo:real]",
            context="context:\n  scaffold_script: scaffold.sh\n",
            graders=self.tool_grader("loads", "Skill", '"skill":"demo:real"')
            + self.tool_grader("optional-prefix", "Skill", '"(?:demo:)?real"')
            + self.tool_grader("lookahead", "Skill", "^(?=.*demo:gone)")
            + self.tool_grader("class", "Skill", "[demo:gone]")
            + self.tool_grader("agent", "Agent", "demo:helper")
            + self.tool_grader(
                "explorer", "Agent", '"subagent_type":"discovery:explorer"'
            )
            + self.tool_grader("prose", "Agent", "Intent: not stated")
            + self.tool_grader("open-prefix", "Agent", "discovery:explore")
            + self.tool_grader("slash-skill", "Agent", "/demo:real\\b")
            + self.tool_grader("hyphen-wildcard", "Agent", "demo:code-.*")
            + self.tool_grader("optional-suffix", "Agent", "demo:code-review(er)?")
            + self.tool_grader("split-name", "Agent", "demo:(code|security)-reviewer"),
        )
        write(case_dir / "scaffold.sh", "#!/usr/bin/env bash\ntrue\n")
        result = self.validate_without_node()
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        self.assertNotIn("names no", result.stdout)
        self.assertNotIn("does not exist", result.stdout)

    def test_a_suite_outside_any_plugins_directory_skips_name_checks(self):
        self.eval_dir = Path(self._tmp) / "evals"
        self.ref_case(prompt_line="/demo:gone go", tags="[demo:gone]")
        result = self.validate_without_node()
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)


def load_validator():
    spec = importlib.util.spec_from_file_location("validate_cases", str(SCRIPT))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


VALIDATOR = load_validator()


class CoversFile(unittest.TestCase):
    """covers.txt entries resolve against plugins/demo: skill `real` with a section."""

    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp(prefix="validate-covers-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.eval_dir = self.root / "plugins" / "demo" / "evals"
        skill = self.root / "plugins" / "demo" / "skills" / "real"
        (skill / "context").mkdir(parents=True)
        (skill / "SKILL.md").write_text(
            "---\nname: real\n---\n\n# Real\n\n## Step 1. Ask\n\nAsk.\n\n"
            "```md\n## Fenced\n```\n",
            encoding="utf-8",
        )
        (skill / "context" / "spoke.md").write_text("# Spoke\n", encoding="utf-8")
        self.case_dir = self.eval_dir / "refs"
        self.case_dir.mkdir(parents=True)
        (self.case_dir / "case.yaml").write_text(
            'schema_version: "1.1"\nname: refs\nexecution:\n  prompt: "/demo:real go"\n'
            "graders:\n  - name: says-done\n    type: regex\n    pattern: done\n",
            encoding="utf-8",
        )

    def covers(self, text: str) -> "subprocess.CompletedProcess[str]":
        (self.case_dir / "covers.txt").write_text(text, encoding="utf-8")
        return subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(SCRIPT), str(self.eval_dir)],
            capture_output=True,
            text=True,
            env={"PATH": ""},
            check=False,
        )

    def expect_fail(
        self, result: "subprocess.CompletedProcess[str]", *lines: str
    ) -> None:
        self.assertEqual(1, result.returncode, result.stdout + result.stderr)
        for line in lines:
            self.assertIn(line, result.stdout)

    def test_entries_that_resolve_pass(self) -> None:
        result = self.covers(
            "# what this case guards\n\nskills/real/SKILL.md#Step 1. Ask\n"
            "skills/real/context/spoke.md\n"
        )
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        self.assertNotIn("covers.txt", result.stdout)

    def test_a_missing_file_fails(self) -> None:
        self.expect_fail(
            self.covers("skills/real/context/gone.md\n"),
            'FAIL refs/covers.txt: "skills/real/context/gone.md" names no file: '
            "plugins/demo/skills/real/context/gone.md does not exist",
        )

    def test_a_missing_or_fenced_heading_fails(self) -> None:
        self.expect_fail(
            self.covers(
                "skills/real/SKILL.md#Step 2. Answer\nskills/real/SKILL.md#Fenced\n"
            ),
            'FAIL refs/covers.txt: "skills/real/SKILL.md#Step 2. Answer" names no '
            "heading of plugins/demo/skills/real/SKILL.md",
            'FAIL refs/covers.txt: "skills/real/SKILL.md#Fenced" names no heading',
        )

    def test_a_path_outside_a_skill_fails(self) -> None:
        self.expect_fail(
            self.covers("reference/shared.md\n"),
            "FAIL refs/covers.txt: line 1: 'reference/shared.md' is not a "
            "plugin-relative path under skills/<skill>/",
        )

    def test_an_empty_list_fails(self) -> None:
        self.expect_fail(
            self.covers("# nothing yet\n"),
            "FAIL refs/covers.txt: no entry; delete the file to cover everything",
        )


class BlockScalars(unittest.TestCase):
    """Expected values are the YAML 1.2.2 spec's, chapter 8.1."""

    parse = staticmethod(VALIDATOR.parse_yaml)

    def test_chomping_indicators(self):
        self.assertEqual(
            {"strip": "text", "clip": "text\n", "keep": "text\n\n", "after": 1},
            self.parse(
                "strip: |-\n  text\nclip: |\n  text\n\nkeep: |+\n  text\n\nafter: 1\n"
            ),
        )

    def test_folding_keeps_more_indented_lines_and_blank_lines(self):
        self.assertEqual(
            {
                "folded": "\nfolded line\nnext line\n  * bullet\n\n  * list\n"
                "  * lines\n\nlast line\n"
            },
            self.parse(
                "folded: >\n\n  folded\n  line\n\n  next\n  line\n    * bullet\n\n"
                "    * list\n    * lines\n\n  last\n  line\n\n# Comment\n"
            ),
        )

    def test_literal_keeps_comment_lines_and_inner_indentation(self):
        self.assertEqual(
            {"literal": "# not a comment\n  indented\nbase\n"},
            self.parse("literal: |\n  # not a comment\n    indented\n  base\n"),
        )

    def test_indentation_indicator_sets_the_content_indent(self):
        self.assertEqual(
            {"value": "  indented\nbase\n"},
            self.parse("value: |2\n    indented\n  base\n"),
        )

    def test_leading_blank_line_wider_than_the_content_fails_closed(self):
        with self.assertRaises(VALIDATOR.ParseError):
            self.parse("pattern: |-\n    \n  ok\n")

    def test_leading_blank_lines_no_wider_than_the_content_load(self):
        self.assertEqual({"pattern": "\nok\n"}, self.parse("pattern: |\n  \n  ok\n"))

    def test_block_scalar_inside_a_grader_list_entry(self):
        self.assertEqual(
            {"graders": [{"name": "j", "criteria": "One\nTwo\n", "type": "llm"}]},
            self.parse(
                "graders:\n  - name: j\n    criteria: |\n      One\n      Two\n"
                "    type: llm\n"
            ),
        )


class PilotSuite(unittest.TestCase):
    def test_tracked_pilot_suite_passes(self):
        self.assertTrue(
            PILOT_SUITE.is_dir(),
            "the tracked pilot suite is missing at " + str(PILOT_SUITE),
        )
        result = run_validator(str(PILOT_SUITE))
        self.assertEqual(
            0,
            result.returncode,
            "the live fixture must validate clean\n" + result.stdout + result.stderr,
        )
        self.assertNotIn("FAIL", result.stdout)
        self.assertNotIn("no sample answers", result.stdout)
        self.assertNotIn("samples not checked", result.stdout)


if __name__ == "__main__":
    unittest.main()
