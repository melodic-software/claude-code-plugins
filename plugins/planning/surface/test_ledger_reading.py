from __future__ import annotations

import unittest
from typing import Any

import exporters

EXPORTERS: Any = exporters


class TestLedgerReading(unittest.TestCase):
    def test_a_fence_closes_only_on_its_own_character_at_least_as_long(self):
        ledger = (
            "````markdown\n```\n## Open-question register\n~~~~\n````\n"
            "## Open-question register\n\n- Q1 | open | round 1 | Which? |\n"
        )
        heads, rows = EXPORTERS.scan_register(ledger.splitlines())
        self.assertEqual((heads, [i for i, _ in rows]), ([5], [7]))

    def test_a_part_of_a_part_joins_the_first_decision_and_a_loop_keeps_each_line(self):
        ledger = (
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | First? | accepted: one\n"
            "- Q2 | answered | round 1 | Second? (part of Q1) | accepted: two\n"
            "- Q3 | answered | round 1 | Third? (part of Q2) | accepted: three\n"
            "- Q4 | answered | round 1 | Fourth? (part of Q5) | accepted: four\n"
            "- Q5 | answered | round 1 | Fifth? (part of Q4) | accepted: five\n"
        )
        recap, _ = EXPORTERS.confirmation_recap(None, 20000, ledger)
        for line in (
            "First: one; Second: two; Third: three (Q1)",
            "Fourth: four (Q4)",
            "Fifth: five (Q5)",
        ):
            self.assertIn(line, recap)


if __name__ == "__main__":
    unittest.main()
