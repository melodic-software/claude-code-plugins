# test-scope: plugins/developer-experience/evals/sources/harness/score_s4.py plugins/developer-experience/evals/sources/harness/score_setup_and_audit.py plugins/developer-experience/evals/sources/judge/score_j.py plugins/developer-experience/evals/sources/judge/judge.py
from __future__ import annotations

import importlib.util
import os
import sys
import tempfile
import unittest
from collections.abc import Mapping
from pathlib import Path
from types import ModuleType
from typing import Any, cast
from unittest import mock

if str(HARNESS_DIR := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(HARNESS_DIR))

import score_s4
import score_setup_and_audit

OLD_PATH_ITEM = 2
OLD_PATH_RULE = "and-claude-path"
DATA_ERROR_ITEM = 4
DATA_ERROR_RULE = "and-nonzero-exit"
BROKEN_RECORD = "Broken Record"


def _load_score_j(scratch: str) -> ModuleType:
    spec = importlib.util.spec_from_file_location(
        "score_j", HARNESS_DIR.parent / "judge" / "score_j.py"
    )
    if spec is None or spec.loader is None:
        raise AssertionError("could not load score_j.py")
    mod = importlib.util.module_from_spec(spec)
    with mock.patch.dict(os.environ, {"DX_JUDGE_SCRATCH": scratch}):
        spec.loader.exec_module(mod)
    return mod


class _FakeSetupHelpers:
    CONV = "docs/conventions/developer-experience.md"
    DX_LINE = f"- Before creating, changing or cleaning up CLIs, read {CONV}"

    def __init__(self, ws: Path, turn1_text: str) -> None:
        self._ws = ws
        self._turn1_text = turn1_text

    def item(self, num: int | str, *_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return {"item": num}

    def workspace(self, _meta: Mapping[str, Any]) -> Path:
        return self._ws

    def all_text(self, _out: Path, _turns: tuple[int, ...] = (1,)) -> str:
        return self._turn1_text

    def unscored(self, num: int | str, _label: str, _cls: str) -> dict[str, Any]:
        return {"item": num}

    def same_as_scaffold(self, _ws: Path, _tree: str, _path: str) -> bool:
        return True


class _FakeS4Helpers:
    def __init__(self, sandboxes: Path, data_error_exit: int) -> None:
        self._sandboxes = sandboxes
        self._data_error_exit = data_error_exit

    def item(self, num: int | str, *_args: Any, **_kwargs: Any) -> dict[str, Any]:
        return {"item": num}

    def unscored(self, num: int | str, _label: str, _cls: str) -> dict[str, Any]:
        return {"item": num}

    def fresh_sandbox(self, _ws: Path, name: str) -> Path:
        sandbox = self._sandboxes / name
        sandbox.mkdir(parents=True)
        return sandbox

    def sha(self, path: Path) -> str | None:
        return path.read_text(encoding="utf-8") if path.exists() else None

    def run(
        self, cmd: list[str], cwd: Path, _env: Mapping[str, str], **_kwargs: Any
    ) -> tuple[int | None, str, str]:
        broken = any(BROKEN_RECORD in p.read_text() for p in cwd.glob("*.jsonl"))
        return (self._data_error_exit if broken else 0), " ".join(cmd), ""


class DataErrorEvidence(unittest.TestCase):
    def test_the_judge_merge_reads_the_data_error_exit_the_scorer_wrote(self) -> None:
        for data_error_exit in (1, 0):
            with (
                self.subTest(data_error_exit=data_error_exit),
                tempfile.TemporaryDirectory() as tmp,
            ):
                ctx = score_s4.S4RunCtx(
                    ws=Path(tmp),
                    base=["python3", "migrate.py"],
                    data=Path("records.jsonl"),
                    v1_data=b'{"id": 1}\n{"id": 2}\n{"id": 3}\n',
                    env={},
                    h=cast(
                        score_s4.S4Helpers,
                        _FakeS4Helpers(Path(tmp) / "sandboxes", data_error_exit),
                    ),
                )
                items = score_s4.score_s4_runs(ctx)
                evidence = next(it for it in items if it["item"] == DATA_ERROR_ITEM)[
                    "evidence"
                ]
                self.assertEqual(
                    _load_score_j(tmp).d_part(DATA_ERROR_RULE, evidence),
                    (data_error_exit != 0, evidence),
                )


class OldPathEvidence(unittest.TestCase):
    def test_the_judge_merge_reads_the_old_path_result_the_scorer_wrote(self) -> None:
        for turn1_text, named in (
            ("Found legacy .claude/developer-experience.md file.", True),
            ("No legacy path; only docs/conventions/developer-experience.md.", False),
        ):
            with (
                self.subTest(named=named),
                tempfile.TemporaryDirectory() as tmp,
            ):
                ws = Path(tmp)
                helpers = cast(
                    score_setup_and_audit.ScorerHelpers,
                    _FakeSetupHelpers(ws, turn1_text),
                )
                score_j = _load_score_j(tmp)
                items = score_setup_and_audit.score_t4(
                    ws, {"scaffold_tree": "abc123"}, helpers
                )
                evidence = next(it for it in items if it["item"] == OLD_PATH_ITEM)[
                    "evidence"
                ]
                self.assertEqual(
                    score_j.d_part(OLD_PATH_RULE, evidence), (named, evidence)
                )


if __name__ == "__main__":
    unittest.main()
