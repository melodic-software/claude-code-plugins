from __future__ import annotations

import math
import os
import sys
from collections import Counter
from fractions import Fraction
from typing import NoReturn

import pathfix

DEFAULT_PERCENTILES = "50,95"

OUTLIER_SHIFT = 0.10


def fail(message: str) -> NoReturn:
    print(f"HARNESS FAIL: {message}", file=sys.stderr)
    raise SystemExit(2)


def env(name: str) -> str:
    value = os.environ.get(name)
    if value is None:
        fail(
            f"{name} is not set. This script reads its inputs from the environment "
            f"with no defaults, because a default would silently summarize the wrong "
            f"file or label the wrong arm."
        )
    return value


def listed_percentiles() -> list[float]:
    raw = os.environ.get("BENCH_PERCENTILES", DEFAULT_PERCENTILES)
    listed = []
    for entry in raw.split(","):
        try:
            p = float(entry)
        except ValueError:
            p = math.nan
        if not 0.0 < p < 100.0:
            fail(
                f"BENCH_PERCENTILES entry {entry!r} is not a number in the open "
                f"interval (0, 100); the list was {raw!r}."
            )
        listed.append(p)
    return listed


def percentile_floor(p: float) -> int:
    return math.ceil(100 / (100 - Fraction(str(p))))


def percentile(ordered: list[int], p: float) -> float:
    k = (len(ordered) - 1) * p / 100.0
    lower, upper = math.floor(k), math.ceil(k)
    if lower == upper:
        return float(ordered[lower])
    return ordered[lower] + (ordered[upper] - ordered[lower]) * (k - lower)


def nearest_rank(ordered: list[int], p: float) -> int:
    return ordered[max(math.ceil(p / 100.0 * len(ordered)) - 1, 0)]


def load(path: str) -> tuple[list[int], list[int]]:
    resolved = pathfix.resolve_reported(path)
    try:
        with resolved.open(encoding="utf-8") as handle:
            raw = handle.read()
    except OSError as error:
        fail(f"cannot read the sample file {path}: {error}")
    milliseconds: list[int] = []
    codes: list[int] = []
    for number, line in enumerate(raw.splitlines(), start=1):
        if not line.strip():
            continue
        fields = line.split()
        if len(fields) != 2:
            fail(
                f"{path} line {number} is not a `<milliseconds> <exit code>` row: "
                f"{line!r}. A spliced row is what concurrent appends to one sink "
                f"produce, and summarizing it would report a value nothing measured."
            )
        try:
            milliseconds.append(int(fields[0]))
            codes.append(int(fields[1]))
        except ValueError:
            fail(f"{path} line {number} holds a non-integer field: {line!r}")
    return milliseconds, codes


def main() -> int:
    label = env("BENCH_LABEL")
    concurrency = env("BENCH_CONC")
    path = env("BENCH_TIMES")
    listed = listed_percentiles()

    milliseconds, codes = load(path)
    if not milliseconds:
        fail(
            f"{path} holds no samples. There is no percentile, mean or minimum to "
            f"report from an empty set, and printing zeroes would read as a result."
        )

    ordered = sorted(milliseconds)
    count = len(ordered)

    cells = []
    refused = False
    for p in listed:
        floor = percentile_floor(p)
        if count < floor:
            refused = True
            cells.append(f"p{p:g}=REFUSED(n={count}<{floor})")
        else:
            cells.append(
                f"p{p:g}={percentile(ordered, p):.0f}ms"
                f"(nearest-rank={nearest_rank(ordered, p)}ms)"
            )

    print(
        f"{label:<28} conc={concurrency:<3} n={count:<4} "
        f"{' '.join(cells)} "
        f"min={ordered[0]}ms max={ordered[-1]}ms rc={dict(Counter(codes))}"
    )
    outlier = False
    highest = max(listed)
    if count >= percentile_floor(highest):
        full = percentile(ordered, highest)
        without_max = percentile(ordered[:-1], highest)
        if abs(full - without_max) > OUTLIER_SHIFT * full:
            outlier = True
            print(
                f"{'':<28} OUTLIER: one sample moves p{highest:g} "
                f"(p{highest:g}={full:.0f}ms, "
                f"without max sample {without_max:.0f}ms); "
                f"report the raw samples, not p{highest:g}"
            )
    if refused or outlier:
        print(f"{'':<28} raw samples (ms): {' '.join(str(value) for value in ordered)}")
    if refused:
        print(
            f"{'':<28} a percentile p needs 1/(1-p) samples to be expressible; "
            f"below that the printed value is the maximum wearing a percentile's name."
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
