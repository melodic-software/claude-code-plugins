from __future__ import annotations

import pathlib
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import diff_risk
from diff_risk import COST_CODE
from test_diff_risk import _codes, _file
from test_diff_risk_cost import WORKFLOW, _cost, _Finding, _patch

CALLED = ".github/workflows/leg.yml"
LEG = (
    "on:\n  workflow_call:\n    inputs:\n      machine:\n        type: string\n"
    "jobs:\n  a:\n    runs-on: ${{ inputs.machine }}\n    steps: []\n"
)


def _call(uses: str, key: str, value: str) -> str:
    return f"  call:\n    uses: {uses}\n    with:\n      {key}: {value}\n"


class RunnerInputs(_Finding):
    """A runner handed to a reusable workflow through `with:`."""

    def _change(self, base: str, head: str, *also, public: bool = True):
        patch = _patch(
            *(f"-{line}" for line in base.splitlines()),
            *(f"+{line}" for line in head.splitlines()),
        )
        wf = _file(WORKFLOW, patch=patch, contents=(f"jobs:\n{base}", f"jobs:\n{head}"))
        return _codes(_cost([wf, *also], public=public))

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

    def test_a_runner_named_input_in_unread_text_holds(self):
        for value, held in (("big-runner", True), ("ubuntu-24.04", False)):
            with self.subTest(value=value):
                patch = _patch(f"+      runner: {value}")
                wf = _file(WORKFLOW, patch=patch, contents=None)
                codes = _codes(_cost([wf], public=True))
                self.assertEqual(COST_CODE in codes, held)

    def test_an_input_the_called_workflow_runs_on_reads_holds(self):
        leg = _file(CALLED, patch=_patch("+# note"), contents=(LEG, LEG + "# note\n"))
        for base in ("", _call(f"./{CALLED}", "machine", "small")):
            with self.subTest(base=base):
                head = _call(f"./{CALLED}", "machine", "big-runner")
                self.assertIn(COST_CODE, self._change(base, head, leg))
        other = _call(f"./{CALLED}", "name", "big-runner")
        self.assertNotIn(COST_CODE, self._change("", other, leg))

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
        diff_risk._runners(head)
        self.assertLess(time.process_time() - started, 5)
