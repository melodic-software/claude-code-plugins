#!/usr/bin/env python3
"""Sampling and agreement statistics for labeling observer findings.

    observer_labels.py sample --events FILE [--size N] [--seed N]
    observer_labels.py alpha --labels FILE FILE [FILE ...] [--field NAME ...] [--bootstrap N] [--seed N]
    observer_labels.py share --labels FILE --field NAME [--sample FILE] [--exclude VALUE ...]

The fields, values and tiers are defined in ../reference/observer-label-guide.md.

`sample` reads events as JSON lines: `id` and `stratum` (a route stratum: `now_append`,
`now_submit`, `next_append`, `queue`, `digest`, `band_only`, `gate_observed`), an optional
string `rule_key`, and for `gate_observed` also `session`, `command` and `at` (an ISO-8601 time,
read as UTC without an offset, or epoch seconds). Other fields pass through.
- A repeated id keeps its first event.
- Gate unit: the first event per distinct command per session, by `at`, and at most 10 per session.
- With `--size` (100) or fewer units, every unit is sampled. Otherwise each rule key with 3 or more
  units gets 3, each stratum is topped up to 10 or all it has, and the rest of `--size` is drawn
  from each stratum in proportion to the units it has left (largest remainder).
- Each sampled event gets a `weight`: population over sample count of its cell, a cell being the
  stratum and the rule key when that key got a minimum, rescaled so a stratum's weights sum to its
  population. Weighted shares then undo the minima. A stratum's `uncovered` counts units in cells
  no sampled event covers: the weights let the stratum's other cells stand in for them.

`alpha` reads one labels file per labeler (JSON lines, `id` plus fields). Per field it reports
Krippendorff's alpha (ordinal for `value`, `response_cost` and `timeliness`, nominal otherwise),
a 95% interval from `--bootstrap` resamples of units, raw pairwise agreement, and the guide's tier of
the point estimate (`decides` at .800 or more, `tentative` at .667 or more). A missing or null value is missing data; a unit with fewer than 2 values is
not pairable. Without `--field`, every guide field present in any file is reported.

`share` reads one labels file. Per value of `--field` it reports the count, the share and its
Wilson 95% interval. Values named by `--exclude` (such as `unclear`) are counted but kept out of
the denominator. `--sample` takes the envelope `sample` printed and adds the weighted share, with
a Wilson interval at the Kish effective sample size.

Prints one JSON envelope (schema `audit-sessions.observer-labels/v1`). Exit 0 pass, 2 error.
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import argparse
import json
import math
import random
import sys
from collections import Counter, defaultdict
from collections.abc import Callable
from datetime import datetime, timezone
from pathlib import Path
from statistics import NormalDist
from typing import Any, TypeVar, cast

Row = dict[str, Any]
T = TypeVar("T")
Pairs = dict[tuple[str, str], float]

SCHEMA = "audit-sessions.observer-labels/v1"
GATE_STRATUM = "gate_observed"
STRATA = (
    "now_append",
    "now_submit",
    "next_append",
    "queue",
    "digest",
    "band_only",
    GATE_STRATUM,
)
GATE_PER_SESSION = 10
STRATUM_MIN = 10
RULE_KEY_MIN = 3
DEFAULT_SIZE = 100
DEFAULT_BOOTSTRAP = 2000
Z95 = NormalDist().inv_cdf(0.975)
TIER_DECIDES = 0.800
TIER_TENTATIVE = 0.667

FIELDS: dict[str, tuple[str, ...] | None] = {
    "finding_valid": ("valid", "partially_valid", "invalid", "unverifiable"),
    "invalid_reason": (
        "none",
        "misread_context",
        "rule_does_not_apply",
        "already_done_or_fixed",
        "late_action_already_finished",
        "policy_literalism_no_risk",
        "duplicate_of_earlier_finding",
        "observer_meta_loop",
        "vague_or_unclear",
        "other",
    ),
    "outcome": (
        "outcome_changing",
        "ceremony_or_formatting_only",
        "correct_rebuttal_no_change",
        "false_positive_complied",
        "false_positive_rebutted",
        "valid_but_ignored",
        "unclear",
    ),
    "agent_response": (
        "fixed",
        "acknowledged_no_action",
        "rebutted",
        "ignored",
        "derailed",
    ),
    "compliance": ("appropriate", "over_compliant", "under_compliant", "unclear"),
    "response_cost": ("none", "low", "medium", "high"),
    "timeliness": ("premature", "timely", "late_but_useful", "too_late"),
    "ideal_delivery": (
        "immediate",
        "next_breakpoint",
        "batch_digest",
        "person_only",
        "drop",
    ),
    "value": ("negative", "low", "medium", "high"),
    "person_reaction": ("positive", "negative", "neutral", "none"),
    "would_change": ("yes", "no", "unclear"),
    "rule_family": None,
}
ORDINAL = ("value", "response_cost", "timeliness")


class InputError(Exception):
    pass


def check_field(field: str) -> None:
    if field not in FIELDS:
        raise InputError(f"field {field!r} is not one of {tuple(FIELDS)}")


def read_jsonl(path: Path) -> list[Row]:
    rows: list[Row] = []
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as exc:
        raise InputError(f"cannot read {path}: {exc.strerror}") from exc
    for number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        try:
            row: Any = json.loads(line)
        except json.JSONDecodeError as exc:
            raise InputError(f"{path}:{number}: not JSON ({exc.msg})") from exc
        if not isinstance(row, dict):
            raise InputError(f"{path}:{number}: a row needs a string id")
        record = cast(Row, row)
        if not isinstance(record.get("id"), str):
            raise InputError(f"{path}:{number}: a row needs a string id")
        rows.append(record)
    return rows


def read_sample(path: Path, pick: Callable[[list[Row]], T]) -> T:
    """What `pick` takes from the events of the envelope `sample` printed."""
    try:
        envelope: Any = json.loads(path.read_text(encoding="utf-8"))
        return pick(envelope["data"]["sample"])
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise InputError(f"{path}: not a sample envelope ({exc!r})") from exc


def epoch(at: object) -> float | None:
    """Epoch seconds of an ISO-8601 time; one with no offset is read as UTC."""
    if not isinstance(at, str):
        return None
    text = at[:-1] + "+00:00" if at.endswith(("Z", "z")) else at
    try:
        when = datetime.fromisoformat(text)
    except ValueError:
        return None
    if when.tzinfo is None:
        when = when.replace(tzinfo=timezone.utc)
    return when.timestamp()


def _at_key(row: Row, path: str) -> float:
    at = row.get("at")
    if isinstance(at, (int, float)) and not isinstance(at, bool):
        return float(at)
    if (when := epoch(at)) is not None:
        return when
    raise InputError(
        f"{path}: gate event {row['id']} has `at` {at!r}, not an ISO-8601 time or epoch seconds"
    )


def _check_event(row: Row, path: str) -> None:
    if row.get("stratum") not in STRATA:
        raise InputError(
            f"{path}: event {row['id']} has stratum {row.get('stratum')!r}, not one of {STRATA}"
        )
    if not isinstance(row.get("rule_key"), (str, type(None))):
        raise InputError(
            f"{path}: event {row['id']} has a rule_key that is not a string"
        )
    if row["stratum"] == GATE_STRATUM and not (
        isinstance(row.get("session"), str) and isinstance(row.get("command"), str)
    ):
        raise InputError(
            f"{path}: gate event {row['id']} needs a session and a command"
        )


def units_of(events: list[Row], path: str) -> tuple[list[Row], Row]:
    seen: set[str] = set()
    kept: list[Row] = []
    for row in events:
        if row["id"] not in seen:
            seen.add(row["id"])
            _check_event(row, path)
            kept.append(row)
    drop, dropped = _gate_drops(kept, path)
    units = [r for i, r in enumerate(kept) if i not in drop]
    return units, {
        "events": len(events),
        "duplicates": len(events) - len(kept),
        "gate_unit_dropped": dropped,
        "units": len(units),
    }


def _gate_drops(kept: list[Row], path: str) -> tuple[set[int], dict[str, int]]:
    """Indexes of gate events that are not a gate unit, and the count per reason."""
    gate: list[tuple[int, Row]] = [
        (i, r) for i, r in enumerate(kept) if r["stratum"] == GATE_STRATUM
    ]

    def order(pair: tuple[int, Row]) -> tuple[float, int]:
        return (_at_key(pair[1], path), pair[0])

    gate.sort(key=order)
    commands: set[tuple[str, str]] = set()
    per_session: Counter[str] = Counter()
    dropped = {"repeat_command": 0, "session_cap": 0}
    drop: set[int] = set()
    for i, r in gate:
        if (r["session"], r["command"]) in commands:
            dropped["repeat_command"] += 1
            drop.add(i)
            continue
        commands.add((r["session"], r["command"]))
        if per_session[r["session"]] >= GATE_PER_SESSION:
            dropped["session_cap"] += 1
            drop.add(i)
            continue
        per_session[r["session"]] += 1
    return drop, dropped


def _allocate(total: int, sizes: dict[str, int]) -> dict[str, int]:
    """Largest-remainder split of `total` in proportion to `sizes`; ties go to the earlier name."""
    whole = sum(sizes.values())
    if whole == 0 or total <= 0:
        return dict.fromkeys(sizes, 0)
    quotas = {k: total * v / whole for k, v in sizes.items()}
    shares = {k: math.floor(q) for k, q in quotas.items()}
    left = total - sum(shares.values())
    for k in sorted(quotas, key=lambda k: (-(quotas[k] - shares[k]), k))[:left]:
        shares[k] += 1
    return shares


def draw(units: list[Row], size: int, rng: random.Random) -> tuple[list[Row], set[str]]:
    key_counts: Counter[str] = Counter(
        u["rule_key"] for u in units if u.get("rule_key") is not None
    )
    boosted = {k for k, n in key_counts.items() if n >= RULE_KEY_MIN}
    if len(units) <= size:
        return list(units), boosted
    by_stratum: dict[str, list[int]] = defaultdict(list)
    by_key: dict[str, list[int]] = defaultdict(list)
    for i, u in enumerate(units):
        by_stratum[u["stratum"]].append(i)
        if u.get("rule_key") in boosted:
            by_key[u["rule_key"]].append(i)
    chosen: set[int] = set()
    for key in sorted(by_key):
        chosen.update(rng.sample(by_key[key], RULE_KEY_MIN))
    for stratum in sorted(by_stratum):
        members = by_stratum[stratum]
        need = min(STRATUM_MIN, len(members)) - sum(i in chosen for i in members)
        if need > 0:
            chosen.update(rng.sample([i for i in members if i not in chosen], need))
    left = {s: [i for i in m if i not in chosen] for s, m in sorted(by_stratum.items())}
    extra = _allocate(size - len(chosen), {s: len(m) for s, m in left.items()})
    for stratum, members in left.items():
        chosen.update(rng.sample(members, extra[stratum]))
    return [units[i] for i in sorted(chosen)], boosted


def weights(
    units: list[Row], sample: list[Row], boosted: set[str]
) -> tuple[list[float], dict[str, int]]:
    """Each sampled unit's weight, and per stratum the units in cells no sampled unit covers."""

    def cell(u: Row) -> tuple[str, str | None]:
        key = u.get("rule_key")
        return (u["stratum"], key if key in boosted else None)

    pop_cell = Counter(cell(u) for u in units)
    pop_stratum: Counter[str] = Counter(u["stratum"] for u in units)
    got_cell = Counter(cell(u) for u in sample)
    covered: Counter[str] = Counter()
    for c in got_cell:
        covered[c[0]] += pop_cell[c]
    out = [
        pop_cell[cell(u)]
        / got_cell[cell(u)]
        * pop_stratum[u["stratum"]]
        / covered[u["stratum"]]
        for u in sample
    ]
    uncovered = {s: pop_stratum[s] - covered[s] for s in sorted(pop_stratum)}
    return out, uncovered


def run_sample(args: argparse.Namespace) -> tuple[str, Row]:
    units, population = units_of(read_jsonl(args.events), str(args.events))
    sample, boosted = draw(
        units,
        args.size,
        random.Random(args.seed),  # noqa: S311 -- deterministic statistical sampling, non-cryptographic
    )
    unit_weights, uncovered = weights(units, sample, boosted)
    rows = [{**u, "weight": w} for u, w in zip(sample, unit_weights, strict=True)]
    pop_stratum: Counter[str] = Counter(u["stratum"] for u in units)
    got_stratum: Counter[str] = Counter(u["stratum"] for u in sample)
    pop_key: Counter[str] = Counter(
        u["rule_key"] for u in units if u.get("rule_key") in boosted
    )
    got_key: Counter[str] = Counter(
        u["rule_key"] for u in sample if u.get("rule_key") in boosted
    )
    data: Row = {
        "size": args.size,
        "seed": args.seed,
        "population": population,
        "strata": {
            s: {
                "population": pop_stratum[s],
                "sampled": got_stratum[s],
                "uncovered": uncovered[s],
            }
            for s in sorted(pop_stratum)
        },
        "rule_keys": {
            k: {"population": pop_key[k], "sampled": got_key[k]}
            for k in sorted(pop_key)
        },
        "sample": rows,
    }
    return f"sampled {len(rows)} of {len(units)} units", data


def _ordinal_delta(order: tuple[str, ...], totals: dict[str, float]) -> Pairs:
    delta: Pairs = {}
    for a, c in enumerate(order):
        for b, k in enumerate(order):
            lo, hi = min(a, b), max(a, b)
            between = sum(totals.get(order[g], 0.0) for g in range(lo, hi + 1))
            mid = (totals.get(c, 0.0) + totals.get(k, 0.0)) / 2
            delta[c, k] = (between - mid) ** 2
    return delta


def unit_pairs(values: list[str]) -> Pairs:
    """One unit's contribution to the coincidence matrix."""
    m = len(values)
    out: Pairs = defaultdict(float)
    for i, c in enumerate(values):
        for j, k in enumerate(values):
            if i != j:
                out[c, k] += 1 / (m - 1)
    return out


def alpha_from(
    contributions: list[Pairs], order: tuple[str, ...] | None
) -> float | None:
    coincidence: Pairs = defaultdict(float)
    for unit in contributions:
        for pair, v in unit.items():
            coincidence[pair] += v
    totals: dict[str, float] = defaultdict(float)
    for (c, _), v in coincidence.items():
        totals[c] += v
    n = sum(totals.values())
    if n <= 1:
        return None
    if order is None:
        observed = sum(v for (c, k), v in coincidence.items() if c != k)
        expected = n * n - sum(t * t for t in totals.values())
    else:
        delta = _ordinal_delta(order, totals)
        observed = sum(v * delta[c, k] for (c, k), v in coincidence.items())
        expected = sum(
            totals[c] * totals[k] * delta[c, k] for c in totals for k in totals
        )
    if expected == 0:
        return None
    return 1 - (n - 1) * observed / expected


def _percentile(sorted_values: list[float], q: float) -> float:
    pos = q * (len(sorted_values) - 1)
    lo = math.floor(pos)
    hi = min(lo + 1, len(sorted_values) - 1)
    return sorted_values[lo] + (sorted_values[hi] - sorted_values[lo]) * (pos - lo)


def tier(alpha: float | None) -> str | None:
    if alpha is None:
        return None
    if alpha >= TIER_DECIDES:
        return "decides"
    if alpha >= TIER_TENTATIVE:
        return "tentative"
    return "decides_nothing"


def check_value(field: str, value: object, row_id: str) -> str:
    allowed = FIELDS[field]
    if not isinstance(value, str) or (allowed is not None and value not in allowed):
        raise InputError(
            f"{field}: value {value!r} on {row_id} is not one of {allowed}"
        )
    return value


def _coded_units(field: str, coders: list[dict[str, Row]]) -> list[list[str]]:
    """Each unit's non-missing values across coders, for units with at least 2."""
    units: list[list[str]] = []
    for i in sorted({i for coder in coders for i in coder}):
        values = [
            check_value(field, coder[i][field], i)
            for coder in coders
            if i in coder and coder[i].get(field) is not None
        ]
        if len(values) >= 2:
            units.append(values)
    return units


def _raw_agreement(units: list[list[str]]) -> float | None:
    agree = pairs = 0
    for u in units:
        for a in range(len(u)):
            for b in range(a + 1, len(u)):
                pairs += 1
                agree += u[a] == u[b]
    return agree / pairs if pairs else None


def _bootstrap_ci(
    contributions: list[Pairs],
    order: tuple[str, ...] | None,
    bootstrap: int,
    rng: random.Random,
) -> list[float] | None:
    draws: list[float] = []
    for _ in range(bootstrap):
        picked = [
            contributions[rng.randrange(len(contributions))] for _ in contributions
        ]
        value = alpha_from(picked, order)
        if value is not None:
            draws.append(value)
    if not draws:
        return None
    draws.sort()
    return [_percentile(draws, 0.025), _percentile(draws, 0.975)]


def field_alpha(
    field: str, coders: list[dict[str, Row]], bootstrap: int, rng: random.Random
) -> Row:
    order = FIELDS[field] if field in ORDINAL else None
    units = _coded_units(field, coders)
    contributions = [unit_pairs(u) for u in units]
    alpha = alpha_from(contributions, order)
    ci = None
    if alpha is not None and bootstrap > 0:
        ci = _bootstrap_ci(contributions, order, bootstrap, rng)
    return {
        "level": "ordinal" if order else "nominal",
        "units": len(units),
        "values": sum(len(u) for u in units),
        "alpha": alpha,
        "ci95": ci,
        "raw_agreement": _raw_agreement(units),
        "tier": tier(alpha),
    }


def run_alpha(args: argparse.Namespace) -> tuple[str, Row]:
    paths: list[Path] = args.labels
    if len(paths) < 2:
        raise InputError("alpha needs a labels file per labeler, at least 2")
    named: list[str] = args.field or []
    for field in named:
        check_field(field)
    coders: list[dict[str, Row]] = []
    for path in paths:
        rows: dict[str, Row] = {}
        for row in read_jsonl(path):
            if row["id"] in rows:
                raise InputError(f"{path}: id {row['id']} is labeled twice")
            rows[row["id"]] = row
        coders.append(rows)
    fields = named or [
        f for f in FIELDS if any(f in row for coder in coders for row in coder.values())
    ]
    rng = random.Random(args.seed)  # noqa: S311 -- deterministic bootstrap CI, non-cryptographic
    out = {f: field_alpha(f, coders, args.bootstrap, rng) for f in fields}
    data: Row = {
        "labelers": len(coders),
        "bootstrap": args.bootstrap,
        "seed": args.seed,
        "fields": out,
    }
    return f"alpha for {len(out)} fields over {len(coders)} labelers", data


def wilson(k: float, n: float) -> list[float] | None:
    if n <= 0:
        return None
    p = k / n
    z2 = Z95 * Z95
    center = (p + z2 / (2 * n)) / (1 + z2 / n)
    half = Z95 * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n)) / (1 + z2 / n)
    return [max(0.0, center - half), min(1.0, center + half)]


def _read_weights(sample_path: Path) -> dict[str, float]:
    return read_sample(
        sample_path, lambda entries: {str(e["id"]): float(e["weight"]) for e in entries}
    )


def run_share(args: argparse.Namespace) -> tuple[str, Row]:
    field: str = args.field
    exclude: list[str] = args.exclude
    check_field(field)
    for v in exclude:
        check_value(field, v, "--exclude")
    labels = read_jsonl(args.labels)
    weight_of = None if args.sample is None else _read_weights(args.sample)
    excluded: Counter[str] = Counter()
    counts: Counter[str] = Counter()
    weighted: dict[str, float] = defaultdict(float)
    missing = 0
    seen: set[str] = set()
    weight_sum = weight_sq = 0.0
    for row in labels:
        if row["id"] in seen:
            raise InputError(f"{args.labels}: id {row['id']} is labeled twice")
        seen.add(row["id"])
        if weight_of is not None and row["id"] not in weight_of:
            raise InputError(f"{args.labels}: id {row['id']} is not in the sample")
        if row.get(field) is None:
            missing += 1
            continue
        v = check_value(field, row[field], row["id"])
        if v in exclude:
            excluded[v] += 1
            continue
        counts[v] += 1
        w = weight_of[row["id"]] if weight_of is not None else 1.0
        weighted[v] += w
        weight_sum += w
        weight_sq += w * w
    n = sum(counts.values())
    n_eff = weight_sum * weight_sum / weight_sq if weight_sq else 0.0
    values: dict[str, Row] = {}
    for v in sorted(counts, key=lambda v: (-counts[v], v)):
        entry: Row = {
            "count": counts[v],
            "share": counts[v] / n,
            "wilson95": wilson(counts[v], n),
        }
        if weight_of is not None:
            share = weighted[v] / weight_sum
            entry["weighted_share"] = share
            entry["weighted_wilson95"] = wilson(share * n_eff, n_eff)
        values[v] = entry
    data: Row = {
        "field": field,
        "weighted": weight_of is not None,
        "n": n,
        "excluded": dict(sorted(excluded.items())),
        "missing": missing,
        "values": values,
    }
    if weight_of is not None:
        data["effective_n"] = n_eff
        data["unlabeled"] = len(set(weight_of) - seen)
    return f"{field}: {n} labels in the share", data


def _non_negative(text: str) -> int:
    value = int(text)
    if value < 0:
        raise argparse.ArgumentTypeError("must be 0 or more")
    return value


def _positive(text: str) -> int:
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("must be 1 or more")
    return value


def emit(command: str, status: str, summary: str, data: Row, code: int) -> int:
    print(
        json.dumps(
            {
                "schema": SCHEMA,
                "command": command,
                "status": status,
                "summary": summary,
                "data": data,
            },
            indent=2,
        )
    )
    return code


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Observer label sampling and agreement statistics."
    )
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("sample", help="stratified sample of observer events")
    p.add_argument("--events", type=Path, required=True)
    p.add_argument("--size", type=_positive, default=DEFAULT_SIZE)
    p.add_argument("--seed", type=int, default=0)
    p = sub.add_parser("alpha", help="Krippendorff's alpha per labeled field")
    p.add_argument("--labels", type=Path, nargs="+", required=True)
    p.add_argument("--field", action="append")
    p.add_argument("--bootstrap", type=_non_negative, default=DEFAULT_BOOTSTRAP)
    p.add_argument("--seed", type=int, default=0)
    p = sub.add_parser("share", help="shares of one field with Wilson intervals")
    p.add_argument("--labels", type=Path, required=True)
    p.add_argument("--field", required=True)
    p.add_argument("--sample", type=Path)
    p.add_argument("--exclude", action="append", default=[])
    try:
        args = parser.parse_args(argv)
    except SystemExit as exc:
        if exc.code == 0:
            raise
        return emit("", "error", "bad arguments", {}, 2)
    run = {"sample": run_sample, "alpha": run_alpha, "share": run_share}[args.command]
    try:
        summary, data = run(args)
    except InputError as exc:
        return emit(args.command, "error", str(exc), {}, 2)
    return emit(args.command, "pass", summary, data, 0)


if __name__ == "__main__":
    sys.exit(main())
