# test-scope: plugins/source-control/skills/babysit-prs/scripts/tests/diff_risk_reference.py
from __future__ import annotations

import pathlib
import sys
import time
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_workflow_yaml as workflow_yaml
import diff_risk
from diff_risk import COST_CODE

from tests import test_diff_risk, test_diff_risk_cost

_risk: Any = diff_risk
_base: Any = test_diff_risk
_cost_tests: Any = test_diff_risk_cost
WORKFLOW: str = _cost_tests.WORKFLOW


def _codes(files: list[Any], public: bool | None, **kw: Any) -> tuple[str, ...]:
    return _base._codes(_cost_tests._cost(files, public=public, **kw))


def _file(path: str, patch: str, contents: tuple[str, str] | None) -> Any:
    return _base._file(path, patch=patch, contents=contents)


def _patch(*lines: str) -> str:
    return _cost_tests._patch(*lines)


CALLED = ".github/workflows/leg.yml"
LEG = (
    "on:\n  workflow_call:\n    inputs:\n      machine:\n        type: string\n"
    "jobs:\n  a:\n    runs-on: ${{ inputs.machine }}\n    steps: []\n"
)


def _call(uses: str, key: str, value: str) -> str:
    return f"  call:\n    uses: {uses}\n    with:\n      {key}: {value}\n"


class RunnerInputs(unittest.TestCase):
    """A runner handed to a reusable workflow through `with:`."""

    def _change(
        self, base: str, head: str, *also: Any, public: bool = True, **kw: Any
    ) -> tuple[str, ...]:
        return self._texts(
            f"jobs:\n{base}", f"jobs:\n{head}", *also, public=public, **kw
        )

    def _texts(
        self, base: str, head: str, *also: Any, public: bool = True, **kw: Any
    ) -> tuple[str, ...]:
        patch = _patch(
            *(f"-{line}" for line in base.splitlines()),
            *(f"+{line}" for line in head.splitlines()),
        )
        wf = _file(WORKFLOW, patch=patch, contents=(base, head))
        return _codes([wf, *also], public, **kw)

    def test_a_runner_named_input_holds_when_added_or_changed(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        for key in ("runner", "runs-on", "build-runner", "RUNNER_LABELS"):
            for base in ("", _call(uses, key, "small")):
                with self.subTest(key=key, base=base):
                    head = _call(uses, key, "big-runner")
                    self.assertIn(COST_CODE, self._change(base, head))

    def test_a_free_unchanged_or_other_input_does_not_hold(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        same = _call(uses, "runner", "big-runner")
        for base, head in (
            ("", _call(uses, "runner", "ubuntu-24.04")),
            (same, same + "    secrets: inherit\n"),
            ("", _call(uses, "machine", "big-runner")),
        ):
            with self.subTest(head=head):
                self.assertNotIn(COST_CODE, self._change(base, head))

    def test_a_repinned_call_with_the_same_runner_does_not_hold(self):
        old = _call("o/r/.github/workflows/build.yml@aaa", "runner", "ubuntu-24.04")
        new = old.replace("@aaa", "@bbb")
        for public in (True, False):
            with self.subTest(public=public):
                codes = self._change(old, new, public=public)
                self.assertNotIn(COST_CODE, codes)

    def test_any_new_runner_input_holds_on_a_private_repository(self):
        head = _call("o/r/.github/workflows/build.yml@v1", "runner", "ubuntu-24.04")
        self.assertIn(COST_CODE, self._change("", head, public=False))

    def test_a_runner_input_expression_gaining_a_larger_runner_holds(self):
        call = _call("o/r/.github/workflows/build.yml@v1", "runner", "${{ matrix.os }}")
        job = "    strategy:\n      matrix:\n        os: [{}]\n"
        base = call + job.format("ubuntu-24.04")
        head = call + job.format("ubuntu-24.04, big-runner")
        self.assertIn(COST_CODE, self._change(base, head))

    def test_a_block_scalar_runner_input_is_read_by_its_text(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        block = "  call:\n    uses: {}\n    with:\n      runner: >-\n        {}\n"
        free = block.format(uses, "ubuntu-24.04")
        self.assertNotIn(COST_CODE, self._change("", free))
        self.assertIn(COST_CODE, self._change(free, block.format(uses, "big-runner")))

    def test_many_expression_inputs_read_the_caller_once(self):
        text = "jobs:\n" + "".join(
            _call(
                "o/r/.github/workflows/b.yml@v1", "runner", "${{ matrix.os }}"
            ).replace("  call:", f"  call{n}:")
            for n in range(50)
        )
        text += "  m:\n    strategy:\n      matrix:\n        os: [big-runner]\n"
        with mock.patch.object(
            workflow_yaml, "yaml_entries", wraps=workflow_yaml.yaml_entries
        ) as read:
            found = _risk._runner_input_values(text, {})
        self.assertLessEqual(read.call_count, 2)
        self.assertIn("big-runner", [label for _, _, label in found])

    def test_a_flow_runner_input_expression_gaining_a_larger_runner_holds(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        call = (
            f'  call:\n    uses: {uses}\n    with: {{runner: "${{{{ matrix.os }}}}"}}\n'
        )
        job = "    strategy:\n      matrix:\n        os: [{}]\n"
        base = call + job.format("ubuntu-24.04")
        head = call + job.format("ubuntu-24.04, big-runner")
        self.assertIn(COST_CODE, self._change(base, head))

    def test_an_expression_matrix_entry_holds(self):
        job = (
            "  a:\n    runs-on: ${{{{ matrix.os }}}}\n    strategy:\n      matrix:\n{}"
        )
        base = job.format("        include:\n          - os: ubuntu-24.04\n")
        for entry in ('{os: "${{ vars.BIG }}"}', "os: ${{ vars.BIG }}"):
            with self.subTest(entry=entry):
                head = base + f"          - {entry}\n"
                self.assertIn(COST_CODE, self._change(base, head))
                found = _risk._referenced_runners(
                    f"jobs:\n{head}", ["${{ matrix.os }}"]
                )
                self.assertIn("${{ vars.BIG }}", found)

    def test_a_quoted_json_runner_list_in_a_flow_input_is_read_whole(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        call = (
            '  call:\n    uses: {}\n    with: {{runner: \'["ubuntu-24.04", "{}"]\'}}\n'
        )
        base = call.format(uses, "windows-latest")
        self.assertIn(COST_CODE, self._change(base, call.format(uses, "big-runner")))

    def test_apostrophes_in_plain_flow_values_keep_every_key(self):
        for text, key in (
            ("{note: don't, runner: big-runner, why: it's}", "runner"),
            (
                "{name: Bob's build, timeout-minutes: 600, run: echo it's done}",
                "timeout-minutes",
            ),
        ):
            with self.subTest(text=text):
                pairs = dict(workflow_yaml.flow_pairs((), text))
                self.assertIn((key,), pairs)

    def test_a_long_flow_word_without_a_colon_is_read_in_linear_time(self):
        started = time.process_time()
        for body in ("x" * 20000, 'a: "\\' * 10000):
            workflow_yaml.yaml_entries("jobs:\n  a:\n    with: {" + body + "}\n")
        self.assertLess(time.process_time() - started, 2)

    def test_many_unclosed_flow_expressions_are_read_in_linear_time(self):
        line = "{" + ", ".join(f"k{n}: ${{{{" for n in range(4000)) + "}"
        started = time.process_time()
        workflow_yaml.yaml_entries(f"jobs:\n  a:\n    with: {line}\n")
        self.assertLess(time.process_time() - started, 2)

    def test_a_runner_named_setting_that_is_not_a_runner_does_not_hold(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        for value in ("true", "false", "3"):
            with self.subTest(value=value):
                head = _call(uses, "cleanup-runner", value)
                self.assertNotIn(COST_CODE, self._change("", head))
        for line in ("+      runner-cache: false", "+    runs-on: ubuntu-24.04"):
            with self.subTest(line=line):
                wf = _file(WORKFLOW, patch=_patch(line), contents=None)
                self.assertNotIn(COST_CODE, _codes([wf], True))

    def test_a_runner_input_of_an_inline_job_holds(self):
        head = "  call: {uses: o/r/.github/workflows/b.yml@v1, with: {runner: big-runner}}\n"
        self.assertIn(COST_CODE, self._change("", head))
        head = "  call: {uses: o/r/.github/workflows/b.yml@v1, needs: build}\n"
        self.assertNotIn(COST_CODE, self._change("", head))

    def test_an_inline_job_with_input_matching_a_job_key_holds(self):
        called = LEG.replace("machine", "name")
        texts = ((CALLED, called),)
        head = f"  call: {{uses: ./{CALLED}, with: {{name: ubuntu-24.04-16-cores}}}}\n"
        self.assertIn(COST_CODE, self._change("", head, called_texts=texts))
        job_meta_only = f"  call: {{name: ubuntu-24.04-16-cores, uses: ./{CALLED}, with: {{other: ubuntu-24.04}}}}\n"
        self.assertNotIn(COST_CODE, self._change("", job_meta_only, called_texts=texts))

    def test_a_bracket_form_runner_input_reference_holds(self):
        forms = (
            "${{ inputs['machine'] }}",
            '${{ inputs["machine"] }}',
            "'${{ inputs[''machine''] }}'",
            "[\"${{ inputs['machine'] }}\"]",
        )
        for form in forms:
            with self.subTest(form=form):
                called = LEG.replace("${{ inputs.machine }}", form)
                texts = ((CALLED, called),)
                head = _call(f"./{CALLED}", "machine", "ubuntu-24.04-16-cores")
                self.assertIn(COST_CODE, self._change("", head, called_texts=texts))

    def test_a_long_unread_line_is_read_in_linear_time(self):
        line = "runner" * 4000
        started = time.process_time()
        _risk._new_runner_inputs(None, [line], {}, True)
        self.assertLess(time.process_time() - started, 1)

    def test_a_runner_named_input_in_unread_text_holds(self):
        for value, held in (("big-runner", True), ("ubuntu-24.04", False)):
            with self.subTest(value=value):
                patch = _patch(f"+      runner: {value}")
                wf = _file(WORKFLOW, patch=patch, contents=None)
                codes = _codes([wf], True)
                self.assertEqual(COST_CODE in codes, held)

    def test_an_input_the_called_workflow_runs_on_reads_holds(self):
        leg = _file(CALLED, patch=_patch("+# note"), contents=(LEG, LEG + "# note\n"))
        for base in ("", _call(f"./{CALLED}", "machine", "small")):
            with self.subTest(base=base):
                head = _call(f"./{CALLED}", "machine", "big-runner")
                self.assertIn(COST_CODE, self._change(base, head, leg))
        other = _call(f"./{CALLED}", "name", "big-runner")
        self.assertNotIn(COST_CODE, self._change("", other, leg))

    def test_an_input_a_runs_on_list_reads_holds(self):
        forms = ('["${{ inputs.machine }}"]', "${{ inputs.machine || 'ubuntu-24.04' }}")
        for form in forms:
            with self.subTest(form=form):
                called = LEG.replace("${{ inputs.machine }}", form)
                note = _patch("+# note")
                leg = _file(CALLED, patch=note, contents=(called, called + "# note\n"))
                head = _call(f"./{CALLED}", "machine", "big-runner")
                self.assertIn(COST_CODE, self._change("", head, leg))

    def test_an_input_an_unchanged_called_workflow_runs_on_reads_holds(self):
        texts = ((CALLED, LEG),)
        for base in ("", _call(f"./{CALLED}", "machine", "small")):
            with self.subTest(base=base):
                head = _call(f"./{CALLED}", "machine", "big-runner")
                self.assertIn(COST_CODE, self._change(base, head, called_texts=texts))
        for head in (
            _call(f"./{CALLED}", "name", "big-runner"),
            _call(f"./{CALLED}", "machine", "ubuntu-24.04"),
        ):
            with self.subTest(head=head):
                self.assertNotIn(COST_CODE, self._change("", head, called_texts=texts))

    def test_a_call_to_a_local_workflow_with_no_text_holds_any_input(self):
        for texts in ((), ((CALLED, None),)):
            with self.subTest(texts=texts):
                for value, held in (("big-runner", True), ("true", False)):
                    head = _call(f"./{CALLED}", "name", value)
                    codes = self._change("", head, called_texts=texts)
                    self.assertEqual(COST_CODE in codes, held, value)
                remote = _call(
                    "o/r/.github/workflows/build.yml@v1", "name", "big-runner"
                )
                self.assertNotIn(
                    COST_CODE, self._change("", remote, called_texts=texts)
                )

    def test_the_called_workflows_are_the_local_calls_the_change_leaves(self):
        def calls(*targets: str) -> str:
            return "jobs:\n" + "".join(
                _call(t, "machine", "x").replace("  call:", f"  call{n}:")
                for n, t in enumerate(targets)
            )

        base = calls("./.github/workflows/a.yml@main", f"./{CALLED}")
        head = calls(
            "./.github/workflows/b.yaml",
            f"./{CALLED}",
            "o/r/.github/workflows/c.yml@v1",
            "./.github/workflows/../../secret.yml",
            "./.github/workflows/sub/d.yml",
            "./other/e.yml",
        )
        files = (
            _file(WORKFLOW, patch=_patch("+x"), contents=(base, head)),
            _file(CALLED, patch=_patch("+# note"), contents=(LEG, LEG + "# note\n")),
            _file("docs/x.md", patch=_patch("+x"), contents=None),
        )
        self.assertEqual(
            _risk.called_workflows(files),
            (".github/workflows/a.yml", ".github/workflows/b.yaml"),
        )

    def test_a_block_scalar_input_default_is_read_by_its_text(self):
        text = (
            "on:\n  workflow_dispatch:\n    inputs:\n      runner:\n"
            "        default: >-\n          {}\njobs:\n"
            + _call(
                "o/r/.github/workflows/build.yml@v1",
                "runner",
                "${{{{ inputs.runner }}}}",
            )
        )
        small = text.format("ubuntu-24.04")
        self.assertIn(COST_CODE, self._texts(small, text.format("big-runner")))
        self.assertNotIn(COST_CODE, self._texts(small, small + "# note\n"))

    def test_an_escaped_double_quoted_json_runner_list_is_read_whole(self):
        uses = "o/r/.github/workflows/build.yml@v1"
        call = '  call:\n    uses: {}\n    with: {{runner: "[\\"ubuntu-24.04\\", \\"{}\\"]"}}\n'
        base = call.format(uses, "windows-latest")
        self.assertIn(COST_CODE, self._change(base, call.format(uses, "big-runner")))
        free = call.format(uses, "ubuntu-latest")
        self.assertNotIn(COST_CODE, self._change("", free))
        self.assertEqual(
            [v for _, k, v in _risk._call_inputs(f"jobs:\n{base}") if k == "runner"],
            ['["ubuntu-24.04", "windows-latest"]'],
        )

    def test_an_edit_to_a_wrapped_or_next_line_runner_value_holds(self):
        for job in (
            "  a:\n    runs-on:\n      group:\n        {}\n    steps: []\n",
            "  a:\n    runs-on:\n      group: g\n      labels:\n        {}\n",
            "  a:\n    runs-on:\n      labels: [gpu,\n        {}]\n",
            "  a:\n    runs-on:\n      group: g\n      labels: [x,\n        {}]\n",
        ):
            with self.subTest(job=job):
                head = job.format("big-runner")
                self.assertIn(COST_CODE, self._change(job.format("small"), head))

    def test_a_long_wrapped_list_is_read_in_linear_time(self):
        head = "jobs:\n  a:\n    runs-on:\n      labels: [x,\n" + "        y,\n" * 20000
        started = time.process_time()
        _risk._runners(head)
        self.assertLess(time.process_time() - started, 5)

    def test_a_changed_called_workflow_with_missing_contents_counts_all_inputs(
        self,
    ) -> None:
        caller = _call(f"./{CALLED}", "machine", "big-runner")
        files = [
            _file(
                WORKFLOW,
                patch=_patch(*[f"+{line}" for line in caller.splitlines()]),
                contents=("jobs:\n", f"jobs:\n{caller}"),
            ),
            _file(CALLED, patch=_patch("+# note"), contents=None),
        ]
        self.assertIn(COST_CODE, _codes(files, public=True))
