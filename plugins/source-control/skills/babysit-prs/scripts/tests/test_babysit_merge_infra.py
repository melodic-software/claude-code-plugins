"""Which reads of main the merge gate's main-red match makes for a queue removal."""

from __future__ import annotations

import pathlib
import sys
import unittest
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge as merge
import babysit_merge_infra as infra

REMOVED_AT = "2026-11-19T07:51:30Z"
ENTRY_RUN = {
    "id": 9,
    "head_sha": "a" * 40,
    "workflow_id": 7,
    "created_at": "2026-11-19T07:43:48Z",
    "updated_at": REMOVED_AT,
}
MAIN_RUN = {
    "id": 20,
    "run_attempt": 1,
    "status": "completed",
    "conclusion": "failure",
    "created_at": "2026-11-19T07:30:00Z",
}


class MainRedReads(unittest.TestCase):
    def excused(
        self, entry_jobs: list[dict[str, Any]]
    ) -> tuple[list[dict[str, Any]], mock.Mock, mock.Mock]:
        with (
            mock.patch.object(merge, "_merge_group_failures", return_value=[ENTRY_RUN]),
            mock.patch.object(merge, "_entry_jobs", return_value=entry_jobs),
            mock.patch.object(
                merge, "_verdict_read", return_value={"workflow_runs": [MAIN_RUN]}
            ) as runs,
            mock.patch.object(
                merge,
                "_attempt_jobs",
                return_value=[
                    {"id": 1, "name": "Test Bash", "conclusion": "failure"},
                    {"id": 2, "name": "Test Python", "conclusion": "failure"},
                ],
            ) as jobs,
            mock.patch.object(merge, "_annotation_lines", return_value=["1 != 2"]),
        ):
            found = infra.infra_removals(
                "owner/repo", "main", 5, [REMOVED_AT], 2, ("main-red",)
            )
        return found, runs, jobs

    def test_two_jobs_red_on_main_list_its_jobs_once(self) -> None:
        lines = [{"text": "1 != 2"}]
        found, _, jobs = self.excused(
            [
                {"name": "Test Bash", "lines": lines},
                {"name": "Test Python", "lines": lines},
            ]
        )
        self.assertEqual(found, [{"at": REMOVED_AT, "causes": ["main-red"]}])
        jobs.assert_called_once()

    def test_a_job_with_no_line_of_its_own_reads_nothing_of_main(self) -> None:
        found, runs, jobs = self.excused(
            [{"name": "Test Bash", "lines": [{"text": "exit 1", "generic": True}]}]
        )
        self.assertEqual(found, [])
        runs.assert_not_called()
        jobs.assert_not_called()


if __name__ == "__main__":
    unittest.main()
