# GENERATED from lib/spawn_noise.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
from __future__ import annotations

import math
import statistics
import subprocess
import sys
import time

NOOP_SPAWN = {
    "win32": ["cmd", "/c", "exit"],
    "posix": ["/bin/sh", "-c", "exit 0"],
}
SPAWN_SAMPLES = 7
SLOW_SPAWN_FLOOR_MS = 500.0
BIMODAL_SPREAD_RATIO = 3.0
SPAWN_TIMEOUT_S = 20


def summarize_spawn_samples(
    durations_ms: list[float], timeouts: int, concurrent_processes: int | None
) -> dict:
    result: dict = {
        "samples": len(durations_ms),
        "timeouts": timeouts,
        "concurrent_processes_at_sample": concurrent_processes,
        "state_label": "as-sampled",
        "findings": [],
    }
    if not durations_ms:
        result["findings"].append("no-spawn-samples-captured")
        return result
    low, high = min(durations_ms), max(durations_ms)
    result["min_ms"] = round(low, 1)
    result["median_ms"] = round(statistics.median(durations_ms), 1)
    result["max_ms"] = round(high, 1)
    ratio = round(high / low, 2) if low > 0 else None
    result["spread_ratio"] = ratio
    if low > SLOW_SPAWN_FLOOR_MS:
        result["findings"].append("slow-spawn-floor")
    if (
        ratio is not None
        and ratio >= BIMODAL_SPREAD_RATIO
        and high >= SLOW_SPAWN_FLOOR_MS
    ):
        result["findings"].append("bimodal-spawn-latency")
    if timeouts:
        result["findings"].append("spawn-probe-timed-out")
    result["note"] = (
        "The floor moves with load, so compare these numbers only against another capture "
        "carrying a similar concurrent_processes_at_sample. A bimodal spread across identical "
        "no-op spawns IS the contention diagnosis."
    )
    return result


def spawn_probe(
    samples: int = SPAWN_SAMPLES, timeout_s: float = SPAWN_TIMEOUT_S, load_probe=None
) -> dict:
    command = NOOP_SPAWN["win32" if sys.platform == "win32" else "posix"]
    durations: list[float] = []
    timeouts = 0
    for _ in range(samples):
        started = time.perf_counter()
        try:
            subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; fixed NOOP_SPAWN probe command
                command, capture_output=True, timeout=timeout_s
            )
        except subprocess.TimeoutExpired:
            timeouts += 1
            durations.append(timeout_s * 1000.0)
            continue
        except OSError:
            break
        durations.append((time.perf_counter() - started) * 1000.0)
    load = load_probe() if load_probe else None
    summary = summarize_spawn_samples(durations, timeouts, load)
    summary["command"] = " ".join(command)
    return summary


def is_measurable(summary: dict) -> tuple[bool, str]:
    findings = summary.get("findings", [])
    if "no-spawn-samples-captured" in findings:
        return (
            False,
            "no spawn samples were captured, so the host was never characterized",
        )
    if "spawn-probe-timed-out" in findings:
        return False, (
            f"{summary.get('timeouts')} of {summary.get('samples')} no-op spawns hit the probe "
            f"timeout, so the tail is unbounded and max_ms is a censored ceiling rather than a "
            f"measurement"
        )
    if "bimodal-spawn-latency" in findings:
        return False, (
            f"spawn cost spread {summary.get('spread_ratio')}x across identical no-op spawns "
            f"(min {summary.get('min_ms')} ms, max {summary.get('max_ms')} ms), with the slow mode "
            f"above the {SLOW_SPAWN_FLOOR_MS} ms floor: the bimodal contention signature"
        )
    if "slow-spawn-floor" in findings:
        return False, (
            f"even the fastest no-op spawn cost {summary.get('min_ms')} ms, above the "
            f"{SLOW_SPAWN_FLOOR_MS} ms floor: the host is contended before any work starts"
        )
    return True, (
        f"spawn cost spread {summary.get('spread_ratio')}x with a {summary.get('min_ms')} ms "
        "floor: within the measurable band"
    )


def percentile_floor(percentile: float) -> int:
    if not 0.0 < percentile < 1.0:
        raise ValueError(f"percentile must be in (0, 1), got {percentile!r}")
    return math.ceil(1.0 / (1.0 - percentile))
