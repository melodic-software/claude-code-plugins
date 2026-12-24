from __future__ import annotations

import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import away_schedule

DEFAULTS = {
    "away_night_start": "21:00",
    "away_report_by_workday": "09:00",
    "away_report_by_day_off": "10:00",
    "away_days_off": "Sat,Sun",
}


def test_report_by_night():
    assert away_schedule.next_report_by(
        datetime(2026, 11, 18, 23, 0, tzinfo=timezone.utc), DEFAULTS
    ) == datetime(2026, 11, 19, 9, 0, tzinfo=timezone.utc), (
        "Wednesday 23:00 is inside the night window, so the report is due Thursday 09:00"
    )
    assert away_schedule.next_report_by(
        datetime(2026, 11, 18, 2, 0, tzinfo=timezone.utc), DEFAULTS
    ) == datetime(2026, 11, 18, 9, 0, tzinfo=timezone.utc), (
        "Wednesday 02:00 is still inside the window that began Tuesday 21:00"
    )
    assert away_schedule.next_report_by(
        datetime(2026, 11, 18, 21, 0, tzinfo=timezone.utc), DEFAULTS
    ) == datetime(2026, 11, 19, 9, 0, tzinfo=timezone.utc), (
        "the window opens at night_start itself"
    )


def test_report_by_day_off():
    assert away_schedule.next_report_by(
        datetime(2026, 11, 20, 22, 30, tzinfo=timezone.utc), DEFAULTS
    ) == datetime(2026, 11, 21, 10, 0, tzinfo=timezone.utc), (
        "Friday night: Saturday is a day off, so the report is due at the day-off time"
    )
    assert away_schedule.next_report_by(
        datetime(2026, 11, 22, 23, 0, tzinfo=timezone.utc), DEFAULTS
    ) == datetime(2026, 11, 23, 9, 0, tzinfo=timezone.utc), (
        "Sunday night: Monday is a workday"
    )
    custom = dict(DEFAULTS, away_days_off="Thu")
    assert away_schedule.next_report_by(
        datetime(2026, 11, 18, 23, 0, tzinfo=timezone.utc), custom
    ) == datetime(2026, 11, 19, 10, 0, tzinfo=timezone.utc), (
        "a configured day off moves Thursday to the day-off time"
    )


@pytest.mark.skipif(not hasattr(time, "tzset"), reason="needs time.tzset")
def test_local_report_by_crosses_dst_change(monkeypatch: pytest.MonkeyPatch):
    monkeypatch.setenv("TZ", "America/New_York")
    time.tzset()
    try:
        now = datetime(2026, 11, 1, 3, 0, tzinfo=timezone.utc)
        due = away_schedule.local_report_by(DEFAULTS, now)
        assert due is not None
        assert due.isoformat() == "2026-11-01T10:00:00-05:00", (
            "the Sunday deadline keeps its 10:00 local time after the DST change"
        )
    finally:
        monkeypatch.undo()
        time.tzset()


def test_report_by_daytime_until_back():
    assert (
        away_schedule.next_report_by(
            datetime(2026, 11, 18, 14, 0, tzinfo=timezone.utc), DEFAULTS
        )
        is None
    ), "14:00 is outside the window"
    assert (
        away_schedule.next_report_by(
            datetime(2026, 11, 18, 9, 0, tzinfo=timezone.utc), DEFAULTS
        )
        is None
    ), "the window closes at report-by"
