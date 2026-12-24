#!/usr/bin/env python3
"""Compare two arms of the long-task set, paired by (task, rep), with a stated noise margin.

    compare.py <arm-a dir> <arm-b dir> [--min-effect METRIC=VALUE ...] [--json]
               [--grade-metric NAME ...] [--allow-load-mismatch]

For each metric, every (task, rep) present with status ok in both arms is one
pair. Token, cost and time metrics compare the log ratio B/A and print it back
as a ratio; counts compare the raw difference B - A. Each line gives the mean,
the 95% normal interval (the same normal_interval /evals:plugin-eval's
noise-report.py uses), and its half-width as the noise margin, then a verdict.
--grade-metric NAME adds grade.NAME, a numeric field of check.py's grade (a
list counts its items), compared as B - A:

    n too small to call   fewer than 3 pairs, or every pair has the same value
    within noise          the interval contains no change
    differs               the interval excludes no change; with --min-effect,
                          also whether the change clears the pre-written effect

Runs that are capped, timed out, or missing from either arm are listed and
left out of the metrics. Pass rate is a guard, printed per arm with a Wilson
interval, plus the discordant pairs; it counts a capped or timed-out run as a
failed attempt. When the runs did not all load the same set (the `loaded`
fields and claude_code_version), a WARNING lists what varies.

Exit codes: 0 the report printed, 1 one model name ran on more than one model,
or load mismatch (unless --allow-load-mismatch), 2 usage error or unreadable
input.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import math
import sys
from pathlib import Path
from types import ModuleType
from typing import Any, cast

Json = dict[str, Any]
Key = tuple[str, int]
Pair = tuple[Key, Json, Json]

MIN_PYTHON = (3, 12)
NOISE_REPORT = (
    Path(__file__).resolve().parents[1]
    / "skills"
    / "plugin-eval"
    / "scripts"
    / "noise-report.py"
)
RATIO_METRICS = (
    "output_tokens",
    "input_tokens",
    "cost_usd_list",
    "latency_s",
)
COUNT_METRICS = (
    "thinking_tokens",
    "lead_wait_count",
    "lead_wait_ms",
    "tool_calls",
    "subagents_started",
)
GRADE_PREFIX = "grade."


def _noise_report() -> ModuleType:
    spec = importlib.util.spec_from_file_location("noise_report", str(NOISE_REPORT))
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load {NOISE_REPORT}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


NR = _noise_report()


def _interval(values: list[float]) -> tuple[float, float, float]:
    m, lo, hi = NR.normal_interval(values, -math.inf, math.inf)
    return float(m), float(lo), float(hi)


def _proportion(k: int, n: int) -> tuple[float, float]:
    lo, hi = NR.proportion_interval(k, n, "wilson")
    return float(lo), float(hi)


def load_rows(arm_dir: str | Path) -> dict[Key, Json]:
    path = Path(arm_dir) / "results.jsonl"
    if not path.is_file():
        raise ValueError(f"{arm_dir} has no results.jsonl")
    rows: dict[Key, Json] = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.strip():
            row = cast(Json, json.loads(line))
            try:
                key = (str(row["prompt_id"]), int(row["rep"]))
            except (KeyError, TypeError) as exc:
                raise ValueError(
                    f"{path} line {number} is not a row with prompt_id and rep"
                ) from exc
            rows[key] = row
    return rows


def metric_value(row: Json, metric: str) -> float | None:
    if metric in ("input_tokens", "output_tokens"):
        value = cast(Json, row.get("usage") or {}).get(metric)
    elif metric.startswith(GRADE_PREFIX):
        value = cast(Json, row.get("grade") or {}).get(metric[len(GRADE_PREFIX) :])
        if isinstance(value, list):
            value = len(cast("list[Any]", value))
    else:
        value = row.get(metric)
    return float(cast(float, value)) if NR.is_number(value) else None


def passed(row: Json) -> bool:
    return cast(Json, row.get("grade") or {}).get("pass") == 1


def attempts(a_rows: dict[Key, Json], b_rows: dict[Key, Json]) -> list[Pair]:
    """Pairs both arms ran to an agent outcome. A capped or timed-out run is an attempt that
    the pass rate counts; only a harness error or a missing row leaves the pair out."""
    return [
        (key, a_rows[key], b_rows[key])
        for key in sorted(set(a_rows) & set(b_rows))
        if "error" not in (a_rows[key].get("status"), b_rows[key].get("status"))
    ]


def pairs(
    a_rows: dict[Key, Json], b_rows: dict[Key, Json]
) -> tuple[list[Pair], list[tuple[Key, str]]]:
    paired: list[Pair] = []
    excluded: list[tuple[Key, str]] = []
    for key in sorted(set(a_rows) | set(b_rows)):
        a, b = a_rows.get(key), b_rows.get(key)
        if a is None or b is None:
            excluded.append((key, "missing in arm %s" % ("A" if a is None else "B")))
        elif a.get("status") != "ok" or b.get("status") != "ok":
            excluded.append(
                (key, "status A={} B={}".format(a.get("status"), b.get("status")))
            )
        else:
            paired.append((key, a, b))
    return paired, excluded


def _values(paired: list[Pair], metric: str, ratio: bool) -> list[float]:
    """Per-pair effects, leaving out pairs with no usable value (absent, or 0 on a ratio)."""
    values: list[float] = []
    for _, a, b in paired:
        va, vb = metric_value(a, metric), metric_value(b, metric)
        if va is None or vb is None or (ratio and (va <= 0 or vb <= 0)):
            continue
        if ratio:
            values.append(math.log(vb / va))
        else:
            values.append(vb - va)
    return values


def compare_metric(
    paired: list[Pair], metric: str, min_effect: float | None = None
) -> Json:
    ratio = metric in RATIO_METRICS
    values = _values(paired, metric, ratio)
    out: Json = {
        "metric": metric,
        "scale": "ratio B/A" if ratio else "difference B-A",
        "n": len(values),
        "dropped": len(paired) - len(values),
    }
    if len(values) < 2:
        out["verdict"] = "n too small to call"
        if values:
            out["mean"] = math.exp(values[0]) if ratio else values[0]
        return out
    m, lo, hi = _interval(values)
    out["noise_margin"] = round((hi - lo) / 2, 6)
    if ratio:
        out.update(
            mean=round(math.exp(m), 4),
            low=round(math.exp(lo), 4),
            high=round(math.exp(hi), 4),
        )
        out["noise_margin_note"] = "log-ratio half-width; x{:.3f} either way".format(
            math.exp(out["noise_margin"])
        )
    else:
        out.update(mean=round(m, 4), low=round(lo, 4), high=round(hi, 4))
    if len(values) < int(NR.MIN_CASES) or len({round(v, 9) for v in values}) == 1:
        out["verdict"] = "n too small to call"
    elif lo <= 0 <= hi:
        out["verdict"] = "within noise"
    else:
        out["verdict"] = "differs"
        if min_effect is not None:
            effect = abs(math.exp(m) - 1) if ratio else abs(m)
            out["clears_min_effect"] = effect >= min_effect
            out["min_effect"] = min_effect
    return out


def pass_rates(paired: list[Pair]) -> Json:
    out: Json = {}
    n = len(paired)
    for side, index in (("A", 1), ("B", 2)):
        k = sum(1 for p in paired if passed(cast(Json, p[index])))
        if n:
            lo, hi = _proportion(k, n)
            out[side] = {"passed": k, "n": n, "low": round(lo, 4), "high": round(hi, 4)}
    out["discordant_pairs"] = sum(1 for _, a, b in paired if passed(a) != passed(b))
    out["noise_note"] = (
        f"pass-rate noise is about +/-{round(100 / math.sqrt(n))} points at {n} pairs (1/sqrt(n))"
        if n
        else "no pairs"
    )
    return out


LOAD_FIELDS = (
    "instructions",
    "plugins",
    "plugin_errors",
    "skills",
    "agents",
    "mcp_servers",
    "tools",
    "permission_mode",
    "setting_sources",
)


def _load_items(row: Json, field: str, value: Any) -> Any:
    if not isinstance(value, list):
        return value
    items: list[str] = []
    for item in cast("list[Any]", value):
        if field == "instructions" and isinstance(item, dict):
            entry = cast(Json, item)
            path = str(entry.get("file", ""))
            _, marker, rest = path.rpartition("/{}/".format(row.get("prompt_id")))
            items.append(
                "{}:{}".format(entry.get("memory_type"), rest if marker else path)
            )
        else:
            items.append(
                item if isinstance(item, str) else json.dumps(item, sort_keys=True)
            )
    return sorted(items)


def load_signature(row: Json) -> Json:
    """What a run loaded, with the per-run workspace path taken out of instruction files."""
    loaded = cast(Json, row.get("loaded") or {})
    signature: Json = {
        field: _load_items(row, field, loaded.get(field)) for field in LOAD_FIELDS
    }
    signature["claude_code_version"] = row.get("claude_code_version")
    return signature


def load_mismatch(a_rows: dict[Key, Json], b_rows: dict[Key, Json]) -> Json | None:
    """None when every run of both arms loaded the same set; else the differing fields."""
    groups: dict[str, list[str]] = {}
    for side, rows in (("A", a_rows), ("B", b_rows)):
        for (task, rep), row in sorted(rows.items()):
            text = json.dumps(load_signature(row), sort_keys=True)
            groups.setdefault(text, []).append(f"{side} {task} r{rep}")
    if len(groups) < 2:
        return None
    values = [cast(Json, json.loads(text)) for text in groups]
    fields: Json = {}
    for field in (*LOAD_FIELDS, "claude_code_version"):
        seen = [v.get(field) for v in values]
        if all(x == seen[0] for x in seen):
            continue
        if all(isinstance(x, list) for x in seen):
            sets = [set(cast("list[str]", x)) for x in seen]
            union: set[str] = sets[0].union(*sets[1:])
            common: set[str] = sets[0].intersection(*sets[1:])
            fields[field] = sorted(union - common)
        else:
            fields[field] = sorted({json.dumps(x) for x in seen})
    return {"fields": fields, "runs_per_set": list(groups.values())}


def models_by_name(*arms: dict[Key, Json]) -> dict[str, list[str]]:
    """Every exact model that answered for each model name the arm files give. Left out:
    rows recorded before `model_requested` existed, which cannot tell the name, and runs
    that ended before a model answered."""
    found: dict[str, set[str]] = {}
    for row in (row for rows in arms for row in rows.values()):
        name, answered = row.get("model_requested"), row.get("model")
        if name and answered:
            found.setdefault(name, set()).update(answered.split(" then "))
    return {name: NR.MODEL_ID.distinct(sorted(ids)) for name, ids in found.items()}


def report(
    a_dir: str | Path,
    b_dir: str | Path,
    min_effects: dict[str, float],
    grade_metrics: tuple[str, ...] = (),
) -> Json:
    a_rows, b_rows = load_rows(a_dir), load_rows(b_dir)
    paired, excluded = pairs(a_rows, b_rows)
    tried = attempts(a_rows, b_rows)
    empty: Json = {}
    arm_a = next(iter(a_rows.values()), empty).get("arm", str(a_dir))
    arm_b = next(iter(b_rows.values()), empty).get("arm", str(b_dir))
    return {
        "arm_a": arm_a,
        "arm_b": arm_b,
        "models": models_by_name(a_rows, b_rows),
        "pairs": len(paired),
        "excluded": [
            {"prompt_id": k[0], "rep": k[1], "reason": r} for k, r in excluded
        ],
        "metrics": [
            compare_metric(paired, m, min_effects.get(m))
            for m in RATIO_METRICS
            + COUNT_METRICS
            + tuple(GRADE_PREFIX + g for g in grade_metrics)
        ],
        "pass_rate": pass_rates(tried),
        "load_mismatch": load_mismatch(a_rows, b_rows),
    }


def _metric_line(row: Json) -> str:
    if "low" in row:
        margin = row.get("noise_margin_note") or row["noise_margin"]
        text = (
            f"{row['metric']} ({row['scale']}, n={row['n']}): {row['mean']}, "
            f"95% interval {row['low']} to {row['high']}, "
            f"noise margin {margin}: {row['verdict']}"
        )
    else:
        text = (
            f"{row['metric']} ({row['scale']}, n={row['n']}): "
            f"{row.get('mean', '-')}: {row['verdict']}"
        )
    if row.get("dropped"):
        reason = "no value or 0" if row["scale"].startswith("ratio") else "no value"
        text += f" ({row['dropped']} pairs dropped: {reason})"
    if "clears_min_effect" in row:
        text += " ({} min effect {})".format(
            "clears" if row["clears_min_effect"] else "below",
            row["min_effect"],
        )
    return text


def render(result: Json) -> str:
    lines = [f"{result['arm_a']} (A) vs {result['arm_b']} (B): {result['pairs']} pairs"]
    for name, models in cast("dict[str, list[str]]", result["models"]).items():
        lines.append(f"model {name}: {' and '.join(models)}")
    lines += [
        f"excluded {r['prompt_id']} rep {r['rep']}: {r['reason']}"
        for r in result["excluded"]
    ]
    lines += [_metric_line(row) for row in result["metrics"]]
    rates = cast(Json, result["pass_rate"])
    for side in ("A", "B"):
        if side in rates:
            r = rates[side]
            lines.append(
                f"pass rate {side}: {r['passed']} of {r['n']} attempts, "
                f"95% interval {r['low']:.2f} to {r['high']:.2f} (wilson)"
            )
    lines.append(
        f"discordant pass pairs: {rates['discordant_pairs']}; {rates['noise_note']}"
    )
    mismatch = cast("Json | None", result.get("load_mismatch"))
    if mismatch:
        lines.append(
            "WARNING load mismatch: the runs did not all load the same set, so a difference"
            " above can come from that rather than the arms"
        )
        for field, varying in cast(Json, mismatch["fields"]).items():
            lines.append("  {} varies: {}".format(field, ", ".join(map(str, varying))))
        for index, runs in enumerate(cast("list[list[str]]", mismatch["runs_per_set"])):
            lines.append(f"  set {index + 1}: {', '.join(runs)}")
    return "\n".join(lines)


def parse_effects(
    items: list[str] | None, grade_metrics: tuple[str, ...] = ()
) -> dict[str, float]:
    effects: dict[str, float] = {}
    graded = tuple(GRADE_PREFIX + g for g in grade_metrics)
    for item in items or []:
        name, _, value = item.partition("=")
        if name not in RATIO_METRICS + COUNT_METRICS + graded or not value:
            raise ValueError(
                f"--min-effect wants METRIC=VALUE with a known metric, got {item!r}"
            )
        effects[name] = float(value)
    return effects


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n\n")[0])
    parser.add_argument("arm_a")
    parser.add_argument("arm_b")
    parser.add_argument(
        "--min-effect",
        action="append",
        help="METRIC=VALUE (ratio metrics: fraction, e.g. 0.15)",
    )
    parser.add_argument("--json", action="store_true")
    parser.add_argument(
        "--grade-metric",
        action="append",
        default=[],
        help="NAME of a numeric check.py grade field to compare as B - A",
    )
    parser.add_argument(
        "--allow-load-mismatch",
        action="store_true",
        help="exit 0 even when the runs did not all load the same set",
    )
    args = parser.parse_args(argv)
    if sys.version_info < MIN_PYTHON:
        print(
            f"compare: Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later is required",
            file=sys.stderr,
        )
        return 2
    grades = tuple(cast("list[str]", args.grade_metric))
    bad = [g for g in grades if not g or g.startswith(GRADE_PREFIX)]
    if bad:
        print(
            f"compare: --grade-metric takes the bare grade field name, got {bad[0]!r}",
            file=sys.stderr,
        )
        return 2
    try:
        result = report(
            str(args.arm_a),
            str(args.arm_b),
            parse_effects(cast("list[str] | None", args.min_effect), grades),
            grades,
        )
    except (ValueError, OSError) as exc:
        print(f"compare: {exc}", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2) if args.json else render(result))
    mixed = [name for name, models in result["models"].items() if len(models) > 1]
    if mixed:
        print(
            f"compare: not comparable: {', '.join(mixed)} ran on more than one model",
            file=sys.stderr,
        )
        return 1
    if result["load_mismatch"] and not args.allow_load_mismatch:
        print(
            "compare: load mismatch between runs; rerun on one setup or pass"
            " --allow-load-mismatch",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
