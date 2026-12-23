from __future__ import annotations

import json
import subprocess
import sys
import unittest
from pathlib import Path

REPORT = Path(__file__).resolve().parent / "report.py"


def table_rows(over: int, total: int) -> list[str]:
    document = {
        "schema": "code-metrics/v3",
        "skill": "audit-size",
        "measures": [
            {
                "file": f"f{i:04d}.md",
                "language": "other",
                "values": {"lines_non_blank": i},
                "over_reference": ["file_lines"] if i < over else [],
            }
            for i in range(total)
        ],
    }
    result = subprocess.run(  # noqa: S603  # invokes report.py under test with sys.executable
        [sys.executable, str(REPORT), "render"],
        input=json.dumps(document),
        capture_output=True,
        text=True,
        check=True,
    )
    return [line for line in result.stdout.splitlines() if line.startswith("| f0")]


class RenderedRowsTests(unittest.TestCase):
    def test_every_row_over_a_reference_renders_and_then_the_next_20(self) -> None:
        rows = table_rows(over=60, total=400)
        self.assertEqual(len(rows), 80)
        self.assertEqual(sum("| file_lines |" in row for row in rows), 60)

    def test_the_table_never_passes_200_rows(self) -> None:
        rows = table_rows(over=300, total=400)
        self.assertEqual(len(rows), 200)
        self.assertTrue(all("| file_lines |" in row for row in rows))


if __name__ == "__main__":
    unittest.main()
