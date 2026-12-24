# test-scope: plugins/session-flow/skills/running-retro/scripts/arm_observer.py
# test-scope: plugins/session-flow/skills/running-retro/scripts/observer.py
from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import arm_observer

NOW = 1_800_000_000.0


class CatchUpUnreadableFiles(unittest.TestCase):
    def test_invalid_utf8_in_a_status_or_ledger_stops_no_catch_up(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for age, sid in ((0, "current"), (1000, "ledgered"), (2000, "damaged")):
                path = root / f"{sid}.jsonl"
                path.write_text("{}\n", encoding="utf-8")
                os.utime(path, (NOW - age, NOW - age))
            (root / "status-damaged.json").write_bytes(b"\xff{}")
            (root / "20260101T000000Z-running-retro-x.md").write_bytes(
                b"---\nsession_id: ledgered\n---\n\xff\n"
            )
            picked = arm_observer.catch_up_candidates(
                arm_observer.CatchUpRequest(
                    transcript=root / "current.jsonl",
                    session_id="current",
                    work_dir=root,
                    ledger_dir=root,
                    idle_seconds=900.0,
                    now=NOW,
                )
            )
            self.assertEqual(["damaged"], [path.stem for path in picked])


if __name__ == "__main__":
    unittest.main()
