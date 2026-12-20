"""Clock, day-of-week, and local-wall-clock report-by scheduling for away mode."""

from __future__ import annotations

import re
from collections.abc import Mapping
from datetime import date, datetime, timedelta, tzinfo

DAY_NAMES = ("mon", "tue", "wed", "thu", "fri", "sat", "sun")
CLOCK_RE = re.compile(r"([01]?\d|2[0-3]):([0-5]\d)")


class AwayError(Exception):
    """A CLI request this absence cannot carry out; the message is printed for the caller."""


def parse_clock(value: str, key: str = "time") -> timedelta:
    match = CLOCK_RE.fullmatch(value.strip())
    if not match:
        raise AwayError(f"{key} must be HH:MM, got {value!r}")
    return timedelta(hours=int(match[1]), minutes=int(match[2]))


def parse_days(value: str) -> frozenset[int]:
    days: set[int] = set()
    for name in filter(None, (part.strip().lower()[:3] for part in value.split(","))):
        if name not in DAY_NAMES:
            raise AwayError(
                f"away_days_off takes day names such as Sat,Sun, got {value!r}"
            )
        days.add(DAY_NAMES.index(name))
    return frozenset(days)


def _report_by_on(
    day: date,
    settings: Mapping[str, str],
    days_off: frozenset[int],
    tz: tzinfo | None = None,
) -> datetime:
    key = (
        "away_report_by_day_off"
        if day.weekday() in days_off
        else "away_report_by_workday"
    )
    return datetime.combine(day, datetime.min.time(), tzinfo=tz) + parse_clock(
        settings[key], key
    )


def next_report_by(now: datetime, settings: Mapping[str, str]) -> datetime | None:
    tz = now.tzinfo
    days_off = parse_days(settings["away_days_off"])
    due = _report_by_on(now.date(), settings, days_off, tz)
    if due <= now:
        due = _report_by_on(now.date() + timedelta(days=1), settings, days_off, tz)
    opens = datetime.combine(due.date(), datetime.min.time(), tzinfo=tz) + parse_clock(
        settings["away_night_start"]
    )
    if opens >= due:
        opens -= timedelta(days=1)
    return due if opens <= now else None


def local_report_by(
    settings: Mapping[str, str], now: datetime | None = None
) -> datetime | None:
    """Next report deadline as an aware instant in the machine-local zone.

    The schedule runs on naive local wall-clock time, and only the final
    deadline is made aware. ``astimezone()`` then applies the local zone rules
    for the deadline's own date, so a DST change between now and the deadline
    does not move the configured report time by an hour.
    """
    wall = (now or datetime.now().astimezone()).astimezone().replace(tzinfo=None)
    due = next_report_by(wall, settings)
    return due.astimezone() if due else None


def parse_instant(value: str) -> datetime:
    parsed = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    return parsed if parsed.tzinfo else parsed.astimezone()
