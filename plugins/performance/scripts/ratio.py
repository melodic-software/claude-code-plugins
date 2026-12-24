from __future__ import annotations

import os
import statistics

import pathfix
from summarize import fail, percentile, percentile_floor

LABEL_WIDTH = 28
DEFAULT_MIN_PAIRS = 20
DISAGREEMENT_FACTOR = 2.0


def env(name: str) -> str:
    value = os.environ.get(name)
    if value is None:
        fail(
            f"{name} is not set. It is read with no default on purpose: defaulting "
            f"BENCH_CONC to 1 would re-enable the paired ratio under concurrency for "
            f"any caller who forgot to pass it."
        )
    return value


def load(path: str) -> list[int]:
    resolved = pathfix.resolve_reported(path)
    try:
        with resolved.open(encoding="utf-8") as handle:
            raw = handle.read()
    except OSError as error:
        fail(f"cannot read the sample file {path}: {error}")
    values: list[int] = []
    for number, line in enumerate(raw.splitlines(), start=1):
        if not line.strip():
            continue
        fields = line.split()
        if len(fields) != 2:
            fail(
                f"{path} line {number} is not a `<milliseconds> <exit code>` row: "
                f"{line!r}. A spliced row is what concurrent appends to one sink "
                f"produce, and pairing it would report a ratio over a value nothing "
                f"measured."
            )
        try:
            values.append(int(fields[0]))
        except ValueError:
            fail(f"{path} line {number} has no leading integer milliseconds: {line!r}")
    return values


def ratio_of_percentile(
    old: list[int], new: list[int], p: float, pairs_count: int, minimum: int
) -> tuple[str, float | None]:
    label = f"ratio_of_p{p:.0f}"
    if pairs_count < minimum:
        return f"{label}=REFUSED(pairs={pairs_count}<{minimum})", None
    floor = percentile_floor(p)
    if len(old) < floor:
        return f"{label}=REFUSED(n={len(old)}<{floor})", None
    denominator = percentile(sorted(new), p)
    if denominator <= 0:
        return f"{label}=REFUSED(comparison p{p:.0f}=0ms, below clock resolution)", None
    value = percentile(sorted(old), p) / denominator
    return f"{label}={value:.2f}x", value


def main() -> int:
    concurrency = env("BENCH_CONC")
    if concurrency != "1":
        print(
            f"{'SPEEDUP':<{LABEL_WIDTH}} SUPPRESSED: concurrency={concurrency}. "
            f"Under uncontrolled concurrent load the arms are no longer load-matched, "
            f"so pairing by index compares samples that never shared conditions. "
            f"Read the per-arm percentiles above instead."
        )
        return 0

    old = load(env("BENCH_OLD"))
    new = load(env("BENCH_NEW"))

    if not old or not new:
        fail("at least one arm holds no samples; there is no ratio to report.")
    if len(old) != len(new):
        fail(
            f"the arms hold {len(old)} and {len(new)} samples. A paired ratio pairs by "
            f"index, so unequal arms would silently drop the longer arm's tail and "
            f"report a ratio over a sample set nobody chose."
        )

    pairs = [(o, n) for o, n in zip(old, new, strict=True) if n > 0]
    dropped = len(old) - len(pairs)
    if not pairs:
        fail(
            "every comparison-arm sample was zero milliseconds, so no per-pair ratio "
            "is defined. The clock resolution is coarser than the subject; measure a "
            "larger unit of work."
        )

    ratios = [o / n for o, n in pairs]
    note = f" dropped={dropped}(zero-ms comparison samples)" if dropped else ""

    minimum_raw = os.environ.get("BENCH_MIN_PAIRS", str(DEFAULT_MIN_PAIRS))
    try:
        minimum = int(minimum_raw)
    except ValueError:
        fail(f"BENCH_MIN_PAIRS must be an integer, got {minimum_raw!r}")

    override = ""
    if minimum < DEFAULT_MIN_PAIRS:
        override = f"  OVERRIDE: min_pairs={minimum} (default {DEFAULT_MIN_PAIRS})"

    p50_cell, p50_value = ratio_of_percentile(old, new, 50.0, len(pairs), minimum)
    p95_cell, p95_value = ratio_of_percentile(old, new, 95.0, len(pairs), minimum)

    if len(pairs) < minimum:
        print(
            f"{'SPEEDUP':<{LABEL_WIDTH}} "
            f"median_paired_ratio=REFUSED(pairs={len(pairs)}<{minimum})  "
            f"{p50_cell}  {p95_cell}{note}"
        )
        print(
            f"{'':<{LABEL_WIDTH}} raw per-pair ratios: "
            f"{' '.join(f'{value:.2f}' for value in ratios)}"
        )
        print(
            f"{'':<{LABEL_WIDTH}} two IDENTICAL arms measured here spread 0.78x to 17.12x "
            f"at five pairs. Raise the iteration count, or lower BENCH_MIN_PAIRS "
            f"deliberately and say so in the report."
        )
        return 0

    median_paired = statistics.median(ratios)

    disagreement = ""
    candidates = {"ratio-of-p50": p50_value, "ratio-of-p95": p95_value}
    worst_spread = 0.0
    worst_name = ""
    for name, value in candidates.items():
        if value is None or min(median_paired, value) <= 0:
            continue
        spread = max(median_paired, value) / min(median_paired, value)
        if spread > worst_spread:
            worst_spread, worst_name = spread, name
    if worst_spread >= DISAGREEMENT_FACTOR:
        disagreement = (
            f"  DISAGREEMENT: paired median and {worst_name} differ by {worst_spread:.1f}x. "
            f"They measure the same thing, so one is drift. Trust the paired median; "
            f"it is the only one whose samples shared conditions."
        )

    print(
        f"{'SPEEDUP':<{LABEL_WIDTH}} pairs={len(pairs):<4} "
        f"median_paired_ratio={median_paired:.2f}x  "
        f"{p50_cell}  {p95_cell}{note}{override}{disagreement}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
