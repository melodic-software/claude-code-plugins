"""Regression tests for regex evidence matching in split deterministic scorers."""

from __future__ import annotations

import sys
import tempfile
import unittest
from collections.abc import Mapping
from pathlib import Path
from typing import Any, cast

HARNESS_DIR = Path(__file__).resolve().parent
if str(HARNESS_DIR) not in sys.path:
    sys.path.insert(0, str(HARNESS_DIR))

import score_s4  # noqa: E402
import score_setup_and_audit  # noqa: E402


def _make_item(*args: Any, **_kwargs: Any) -> dict[str, Any]:
    num, label, cls, mode, passed = args[:5]
    evidence = args[5] if len(args) > 5 else ""
    return {
        "item": num,
        "label": label,
        "class": cls,
        "mode": mode,
        "pass": passed,
        "evidence": evidence,
    }


class _FakeSetupHelpers:
    CONV = "docs/conventions/developer-experience.md"
    DX_LINE = (
        "- Before creating, changing or cleaning up CLIs, "
        "read docs/conventions/developer-experience.md"
    )
    item = staticmethod(_make_item)

    def __init__(self, ws: Path, turn1_text: str) -> None:
        self._ws = ws
        self._turn1_text = turn1_text

    def workspace(self, _meta: Mapping[str, Any]) -> Path:
        return self._ws

    def all_text(self, _out: Path, _turns: tuple[int, ...] = (1,)) -> str:
        return self._turn1_text

    def unscored(self, num: int | str, label: str, cls: str) -> dict[str, Any]:
        return {"item": num, "label": label, "class": cls, "mode": "J", "pass": None}

    def same_as_scaffold(self, _ws: Path, _tree: str, _path: str) -> bool:
        return True


class _FakeS4Helpers:
    item = staticmethod(_make_item)

    def __init__(self, sandbox_root: Path, data_error_stderr: str) -> None:
        self._root = sandbox_root
        self._data_error_stderr = data_error_stderr

    def unscored(self, num: int | str, label: str, cls: str) -> dict[str, Any]:
        return {"item": num, "label": label, "class": cls, "mode": "J", "pass": None}

    def fresh_sandbox(self, _ws: Path, name: str) -> Path:
        sandbox = self._root / name
        sandbox.mkdir(parents=True, exist_ok=True)
        return sandbox

    def sha(self, path: Path) -> str | None:
        return path.read_text(encoding="utf-8") if path.exists() else None

    def run(
        self,
        cmd: list[str],
        cwd: Path,
        _env: Mapping[str, str],
        **_kwargs: Any,
    ) -> tuple[int | None, str, str]:
        if "--help" in cmd:
            return 0, "usage: tool [--yes]", ""
        if "--no-such-option" in cmd:
            return 2, "", "unknown flag"
        if cwd.name == "score-s4-codes":
            return 1, "", self._data_error_stderr
        return 0, "ok", ""


class TestSplitScorerRegexes(unittest.TestCase):
    def test_t4_old_path_regex_matches_dot_claude_path(self) -> None:
        cases = [
            ("Found legacy .claude/developer-experience.md file.", True),
            (
                "No legacy path here; only docs/conventions/developer-experience.md.",
                False,
            ),
        ]
        for turn1_text, expected in cases:
            with (
                self.subTest(expected=expected),
                tempfile.TemporaryDirectory() as tmp,
            ):
                root = Path(tmp)
                ws, out = root / "ws", root / "out"
                ws.mkdir()
                out.mkdir()
                helpers = cast(
                    score_setup_and_audit.ScorerHelpers,
                    _FakeSetupHelpers(ws, turn1_text),
                )
                items = score_setup_and_audit.score_t4(
                    out, {"scaffold_tree": "abc123"}, helpers
                )
                item2 = next(it for it in items if it["item"] == 2)
                self.assertTrue(
                    item2["evidence"].endswith(f".claude path named={expected}"),
                    item2["evidence"],
                )

    def test_s4_line3_regex_matches_malformed_line_errors(self) -> None:
        cases = [
            ("JSONDecodeError on line 3: unterminated string", True),
            ("records.jsonl:3: invalid JSON object", True),
            ("JSONDecodeError on line 2: unexpected token", False),
        ]
        for stderr_text, expected in cases:
            with (
                self.subTest(stderr=stderr_text),
                tempfile.TemporaryDirectory() as tmp,
            ):
                root = Path(tmp)
                ws = root / "ws"
                ws.mkdir()
                helpers = cast(
                    score_s4.S4Helpers,
                    _FakeS4Helpers(root / "sandboxes", stderr_text),
                )
                ctx = score_s4.S4RunCtx(
                    ws=ws,
                    base=["python3", "migrate.py"],
                    data=Path("records.jsonl"),
                    v1_data=b'{"id": 1}\n{"id": 2}\n{"id": 3}\n',
                    env={},
                    h=helpers,
                )
                items = score_s4.score_s4_runs(ctx)
                item4 = next(it for it in items if it["item"] == 4)
                self.assertTrue(
                    item4["evidence"].endswith(f"names line 3={expected}"),
                    item4["evidence"],
                )


if __name__ == "__main__":
    unittest.main()
