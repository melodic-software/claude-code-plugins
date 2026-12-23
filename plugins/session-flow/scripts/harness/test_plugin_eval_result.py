"""Tests for plugin_eval_result.py. test_resume_eval.py runs noise-report.py on its files."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import plugin_eval_result

OPUS = "claude-opus-5-6"


def _written(tmp_path: Path, *changes: dict[str, str]) -> dict[str, Any]:
    """The report of one row per change, each row on one model apart from its change."""
    names = {"model": OPUS, "judge_model": OPUS, "reader_model": OPUS}
    row = {"case": "re-a", "probes": {"p0": True}, "cli_version": "2.1.357", **names}
    path = tmp_path / "r.json"
    plugin_eval_result.write_report([{**row, **c} for c in changes], path, "before")
    return json.loads(path.read_text(encoding="utf-8"))


def test_a_report_names_only_the_models_that_all_its_runs_share(tmp_path: Path) -> None:
    suite = _written(tmp_path, {}, {"judge_model": "claude-opus-5-5"})["suite"]
    assert suite["modelOverride"] == OPUS
    assert suite["judgeModel"] is None


def test_a_reader_on_another_model_is_named_too(tmp_path: Path) -> None:
    older, newer = {"reader_model": "gpt-5.5-codex"}, {"reader_model": "gpt-5.6-codex"}

    def model(*changes: dict[str, str]) -> str | None:
        return _written(tmp_path, *changes)["suite"]["modelOverride"]

    assert model(older, older) == f"{OPUS} read by gpt-5.5-codex"
    assert model(newer, newer) == f"{OPUS} read by gpt-5.6-codex"
    assert model(older, newer) is None
    assert model({**older, "model": "claude-opus-5-5"}, older) is None


def test_a_report_names_the_claude_code_version_its_runs_share(tmp_path: Path) -> None:
    assert _written(tmp_path, {}, {})["claudeVersion"] == "2.1.357"
    mixed = _written(tmp_path, {}, {"cli_version": "2.1.353"})
    assert mixed["claudeVersion"] is None
