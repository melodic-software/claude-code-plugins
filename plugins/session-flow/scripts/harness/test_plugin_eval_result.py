"""Tests for plugin_eval_result.py. test_resume_eval.py runs noise-report.py on its files."""

from __future__ import annotations

import json
from pathlib import Path

import plugin_eval_result


def test_a_report_names_only_the_models_that_all_its_runs_share(tmp_path: Path) -> None:
    models = {"model": "claude-opus-5-6", "judge_model": "claude-opus-5-6"}
    rows = [{"case": "re-a", "probes": {"p0": True}, **models} for _ in range(2)]
    rows[1]["judge_model"] = "claude-opus-5-5"
    plugin_eval_result.write_report(rows, tmp_path / "r.json", "before")
    suite = json.loads((tmp_path / "r.json").read_text(encoding="utf-8"))["suite"]
    assert suite["modelOverride"] == "claude-opus-5-6"
    assert suite["judgeModel"] is None
