#!/usr/bin/env python3
"""noise-report - put noise lines beside a `claude plugin eval` result.

    noise-report <aggregate-result.json> [--threshold T]
                 [--interval-method normal|wilson|jeffreys] [--grader-agreement]
                 [--baseline <before.json> [--margin M]]

Reads one result file and prints, one finding per line:

    not comparable    a case left out: a run errored, skipped its paid graders,
                      has no score, or the result omits the case's delta
    score check       a run whose reported score disagrees with its graders
    <arm>-arm mean    the mean case score with a 95% normal interval
    cost              the suite's list-price estimate, beside the scores
    near ceiling      the without-arm mean is 0.95 or higher
    delta             with minus without, paired over cases, 95% normal interval
    verdict           n too small to call | within noise | the interval excludes 0
    pass count        cases at or above --threshold (default 1.0) per arm, with
                      the --interval-method interval (default normal)
    judge agreement   with --grader-agreement: per llm grader, how often its
                      judge votes agreed, read from votes the result holds

With --baseline, the same file is compared to an earlier result of the suite,
paired by case name:

    compare           a case absent or not comparable in either result
    <arm>-arm change  this minus baseline, paired over cases, 95% normal interval
    case drop         a case whose with-arm score fell by a third or more
    compare verdict   n too small to call | non-inferior at margin M (the
                      with-arm interval's lower end is at or above -M) | not
                      shown non-inferior at margin M (default 0.05)

A partial result prints one line and nothing else. Score intervals are always
normal; --interval-method changes only the pass-count interval. The reasons are
in plugins/evals/skills/methodology/reference/local-decisions.md, "Interval
method".

Exit codes:

    0  the report printed
    2  usage error, or the result file is missing, unreadable, or not JSON
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import math
import pathlib
import sys
from types import ModuleType

MIN_PYTHON = (3, 8)

Z95 = 1.959963984540054
MIN_CASES = 3
CEILING = 0.95
DROP = 1.0 / 3.0
ARMS = ("with", "without")

CASE_GRADER_DEFS = "graders"
RUN_SCORE = "score"
RUN_GRADERS = "graders"
GRADER_NAME = "name"
GRADER_TYPE = "type"
GRADER_PASSED = "passed"
GRADER_WEIGHT = "weight"
GRADER_SCORED = "scored"
GRADER_VOTES = ("judgeVotes", "votes", "judge_votes")
VOTE_VERDICT = ("passed", "pass", "verdict", "vote")


def load_model_id() -> ModuleType:
    path = pathlib.Path(__file__).resolve().with_name("model_id.py")
    spec = importlib.util.spec_from_file_location("model_id", path)
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


MODEL_ID = load_model_id()


def mean(values):
    return sum(values) / len(values)


def is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def definitions(case):
    defs = case.get(CASE_GRADER_DEFS)
    if not isinstance(defs, list):
        return {}
    return {d.get(GRADER_NAME): d for d in defs if isinstance(d, dict)}


def grader_weight(grader, defs):
    weight = grader.get(GRADER_WEIGHT)
    if not is_number(weight):
        weight = defs.get(grader.get(GRADER_NAME), {}).get(GRADER_WEIGHT)
    return float(weight) if is_number(weight) and weight > 0 else 1.0


def recomputed_score(run, defs):
    graders = run.get(RUN_GRADERS)
    graders = (
        [g for g in graders if isinstance(g, dict)] if isinstance(graders, list) else []
    )
    scored = [g for g in graders if g.get(GRADER_SCORED) is not False]
    total = sum(grader_weight(g, defs) for g in scored)
    if not total:
        return None
    return (
        sum(grader_weight(g, defs) for g in scored if g.get(GRADER_PASSED) is True)
        / total
    )


def run_score(run, defs, where, notes):
    reported = run.get(RUN_SCORE)
    computed = recomputed_score(run, defs)
    if not is_number(reported):
        return computed
    if computed is not None and abs(reported - computed) > 1e-6:
        notes.append(
            f"score check: {where} reports {reported:.2f}, its graders give {computed:.2f}; the reported score is used"
        )
    return float(reported)


def arm_runs(case, arm):
    arms = case.get("arms")
    runs = arms.get(arm) if isinstance(arms, dict) else None
    return (
        [run for run in runs if isinstance(run, dict)] if isinstance(runs, list) else []
    )


def incomparable(case):
    for arm in ARMS:
        for index, run in enumerate(arm_runs(case, arm), 1):
            if run.get("error") is not None:
                return f"{arm}-arm run {index} ended with an error"
            if run.get("skippedPaidGraders") is True:
                return f"{arm}-arm run {index} skipped its paid graders"
    aggregates = case.get("aggregates")
    if (
        arm_runs(case, "without")
        and isinstance(aggregates, dict)
        and "score" in aggregates
        and "delta" not in aggregates
    ):
        return "the result omits its delta"
    return None


def case_score(case, arm, notes):
    defs = definitions(case)
    scores = [
        run_score(run, defs, f"case {case.get('name')}, {arm}-arm run {index}", notes)
        for index, run in enumerate(arm_runs(case, arm), 1)
    ]
    if not scores or None in scores:
        return None
    return mean(scores)


def normal_interval(values, low, high):
    m = mean(values)
    sd = math.sqrt(sum((v - m) ** 2 for v in values) / (len(values) - 1))
    half = Z95 * sd / math.sqrt(len(values))
    return m, max(low, m - half), min(high, m + half)


def beta_cf(a, b, x):
    tiny = 1e-300
    c, d = 1.0, 1.0 - (a + b) * x / (a + 1.0)
    d = 1.0 / (d if abs(d) > tiny else tiny)
    h = d
    for m in range(1, 300):
        for numerator in (
            m * (b - m) * x / ((a + 2 * m - 1) * (a + 2 * m)),
            -(a + m) * (a + b + m) * x / ((a + 2 * m) * (a + 2 * m + 1)),
        ):
            d = 1.0 + numerator * d
            d = 1.0 / (d if abs(d) > tiny else tiny)
            c = 1.0 + numerator / c
            c = c if abs(c) > tiny else tiny
            h *= d * c
        if abs(d * c - 1.0) < 1e-12:
            break
    return h


def beta_cdf(x, a, b):
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0
    front = math.exp(
        math.lgamma(a + b)
        - math.lgamma(a)
        - math.lgamma(b)
        + a * math.log(x)
        + b * math.log(1.0 - x)
    )
    if x < (a + 1.0) / (a + b + 2.0):
        return front * beta_cf(a, b, x) / a
    return 1.0 - front * beta_cf(b, a, 1.0 - x) / b


def beta_quantile(q, a, b):
    lo, hi = 0.0, 1.0
    for _ in range(100):
        mid = (lo + hi) / 2.0
        if beta_cdf(mid, a, b) < q:
            lo = mid
        else:
            hi = mid
    return (lo + hi) / 2.0


def proportion_interval(k, n, method):
    p = k / n
    if method == "wilson":
        z2 = Z95 * Z95
        denom = 1.0 + z2 / n
        center = (p + z2 / (2 * n)) / denom
        half = Z95 * math.sqrt(p * (1 - p) / n + z2 / (4 * n * n)) / denom
        return max(0.0, center - half), min(1.0, center + half)
    if method == "jeffreys":
        lo = 0.0 if k == 0 else beta_quantile(0.025, k + 0.5, n - k + 0.5)
        hi = 1.0 if k == n else beta_quantile(0.975, k + 0.5, n - k + 0.5)
        return lo, hi
    half = Z95 * math.sqrt(p * (1 - p) / n)
    return max(0.0, p - half), min(1.0, p + half)


def pass_count_line(arm, scores, threshold, method):
    k = sum(1 for s in scores if s >= threshold - 1e-9)
    lo, hi = proportion_interval(k, len(scores), method)
    return (
        f"{arm}-arm pass count at threshold {threshold:.2f}: {k} of {len(scores)}, "
        f"95% interval {lo:.2f} to {hi:.2f} ({method})"
    )


def arm_line(arm, scores):
    if len(scores) < 2:
        return f"{arm}-arm mean: {mean(scores):.2f} ({len(scores)} case; an interval needs 2 or more)"
    m, lo, hi = normal_interval(scores, 0.0, 1.0)
    return f"{arm}-arm mean: {m:.2f}, 95% interval {lo:.2f} to {hi:.2f} (normal, {len(scores)} cases)"


def paired_delta(deltas):
    n = len(deltas)
    lines = []
    if n >= 2:
        m, lo, hi = normal_interval(deltas, -1.0, 1.0)
        lines.append(
            f"delta (with minus without), paired over {n} cases: {m:+.2f}, 95% interval {lo:+.2f} to {hi:+.2f}"
        )
    if n < MIN_CASES:
        lines.append(
            f"verdict: n too small to call (comparable cases: {n}; {MIN_CASES} or more are needed)"
        )
    elif len({round(d, 9) for d in deltas}) == 1:
        lines.append(
            f"verdict: n too small to call (every per-case delta is {deltas[0]:+.2f}, so the interval has zero width)"
        )
    elif lo <= 0 <= hi:
        lines.append("verdict: within noise (the interval contains 0)")
    else:
        lines.append(
            f"verdict: the interval excludes 0, so the difference is larger than the noise at {n} cases"
        )
    return lines


def vote_value(vote):
    if isinstance(vote, dict):
        vote = next((vote[key] for key in VOTE_VERDICT if key in vote), None)
    if isinstance(vote, bool):
        return vote
    if isinstance(vote, str) and vote.strip().upper() in ("PASS", "FAIL"):
        return vote.strip().upper() == "PASS"
    return None


def run_votes(grader):
    for key in GRADER_VOTES:
        raw = grader.get(key)
        if isinstance(raw, list) and raw:
            votes = [vote_value(vote) for vote in raw]
            return None if None in votes else votes
    return None


def agreement(cases):
    tallies, judged = {}, False
    for case in cases:
        defs = definitions(case)
        for arm in ARMS:
            for run in arm_runs(case, arm):
                for grader in run.get(RUN_GRADERS) or []:
                    if not isinstance(grader, dict):
                        continue
                    name = grader.get(GRADER_NAME)
                    kind = defs.get(name, {}).get(GRADER_TYPE, grader.get(GRADER_TYPE))
                    votes = run_votes(grader)
                    if kind != "llm" and not (kind is None and votes):
                        continue
                    judged = True
                    if votes:
                        tallies.setdefault((case.get("name"), name), []).append(votes)
    if not judged:
        return ["no llm grader in this result, so there is no judge agreement to read"]
    if not tallies:
        return ["the result file holds no judge votes, so agreement cannot be read"]
    lines = []
    for (case_name, name), runs in tallies.items():
        unanimous = sum(1 for votes in runs if len(set(votes)) == 1)
        matching = sum(
            sum(1 for vote in votes if vote == (2 * sum(votes) >= len(votes)))
            for votes in runs
        )
        total_votes = sum(len(v) for v in runs)
        lines.append(
            f"judge agreement: case {case_name}, grader {name}: unanimous in {unanimous} of {len(runs)} runs"
            f" ({matching} of {total_votes} votes match their run's majority)"
        )
    return lines


def load_result(path):
    try:
        with pathlib.Path(path).open(encoding="utf-8") as handle:
            result = json.load(handle)
    except (OSError, ValueError) as error:
        sys.stderr.write(f"error: cannot read {path} ({error})\n")
        return None
    if not isinstance(result, dict):
        sys.stderr.write(f"error: {path} is not a result document\n")
        return None
    return result


def compare_setup(result: object, baseline: object) -> list[str]:
    """One line in place of a comparison when the two results ran on other models."""
    reason = MODEL_ID.other_models(result, baseline)
    return [f"compare verdict: not comparable: {reason}"] if reason else []


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: noise-report needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="noise-report",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("result", help="path to aggregate-result.json")
    parser.add_argument(
        "--threshold", type=float, default=1.0, help="case pass threshold (default 1.0)"
    )
    parser.add_argument(
        "--interval-method",
        default="normal",
        help="interval on the pass count: normal (default), wilson or jeffreys;"
        " any other value falls back to normal",
    )
    parser.add_argument(
        "--baseline",
        help="an earlier aggregate-result.json (the before version) to compare this"
        " result against, paired by case name",
    )
    parser.add_argument(
        "--margin",
        type=float,
        default=0.05,
        help="non-inferiority margin for --baseline (default 0.05)",
    )
    parser.add_argument(
        "--grader-agreement",
        action="store_true",
        help="report judge-vote agreement per llm grader",
    )
    args = parser.parse_args(argv)
    result = load_result(args.result)
    if result is None:
        return 2
    if result.get("partial") is True:
        print(
            "partial result ({}): the suite did not finish, so no noise line is computed;"
            " keep this result out of any trend".format(result.get("partialReason"))
        )
        return 0
    method = args.interval_method
    lines = []
    if method not in ("normal", "wilson", "jeffreys"):
        lines.append(
            f"interval method {method!r} is not normal, wilson or jeffreys; using normal"
        )
        method = "normal"
    lines += report(result, args.threshold, method)
    if args.grader_agreement:
        cases = result.get("cases")
        lines += agreement(
            [c for c in cases if isinstance(c, dict)] if isinstance(cases, list) else []
        )
    if args.baseline is not None:
        baseline = load_result(args.baseline)
        if baseline is None:
            return 2
        if baseline.get("partial") is True:
            lines.append(
                "partial baseline ({}): it did not finish, so no comparison is computed".format(
                    baseline.get("partialReason")
                )
            )
        else:
            lines += compare_setup(result, baseline) or [
                *MODEL_ID.version_note(result, baseline),
                *compare(result, baseline, args.margin),
            ]
    for line in lines:
        print(line)
    return 0


def case_rows(result):
    cases = result.get("cases")
    cases = [c for c in cases if isinstance(c, dict)] if isinstance(cases, list) else []
    lines, notes, rows = [], [], {}
    two_arm = any(arm_runs(case, "without") for case in cases)
    for case in cases:
        reason = incomparable(case)
        if reason is None and two_arm and not arm_runs(case, "without"):
            reason = "no without-arm runs for this case"
        row = {arm: case_score(case, arm, notes) for arm in ARMS}
        if reason is None and row["with"] is None:
            reason = "a with-arm run has no score to read"
        if reason is None and arm_runs(case, "without") and row["without"] is None:
            reason = "a without-arm run has no score to read"
        if reason is not None:
            lines.append(
                "not comparable: case {} ({})".format(case.get("name"), reason)
            )
            continue
        rows[case.get("name")] = row
    return rows, lines + notes


def report(result, threshold, method):
    rows, lines = case_rows(result)
    rows = list(rows.values())
    scores = {arm: [row[arm] for row in rows if row[arm] is not None] for arm in ARMS}
    if not scores["with"]:
        lines.append("no comparable case in this result, so there is nothing to report")
        return lines
    for arm in ARMS:
        if scores[arm]:
            lines.append(arm_line(arm, scores[arm]))
    if is_number(result.get("costUsd")):
        lines.append(
            "cost: {:.2f} USD for the whole suite (list-price estimate)".format(
                result["costUsd"]
            )
        )
    if scores["without"]:
        baseline = mean(scores["without"])
        if baseline >= CEILING:
            lines.append(
                f"near ceiling: without-arm mean {baseline:.2f} is at or above {CEILING:.2f};"
                " the baseline leaves no headroom"
            )
        pairs = [row for row in rows if row["without"] is not None]
        lines.extend(paired_delta([row["with"] - row["without"] for row in pairs]))
    else:
        lines.append("no without-arm runs in this result, so there is no delta to read")
    for arm in ARMS:
        if scores[arm]:
            lines.append(pass_count_line(arm, scores[arm], threshold, method))
    return lines


def change_line(arm, pairs):
    m, lo, hi = normal_interval([after - before for before, after in pairs], -1.0, 1.0)
    line = (
        f"{arm}-arm change (this minus baseline), paired over {len(pairs)} cases: {m:+.2f},"
        f" 95% interval {lo:+.2f} to {hi:+.2f}"
    )
    return line, lo


def compare(result, baseline, margin):
    rows, _ = case_rows(result)
    base, _ = case_rows(baseline)
    lines = []
    for name in sorted(set(rows) ^ set(base), key=str):
        where = "the baseline" if name in rows else "this result"
        lines.append(
            f"compare: case {name} left out (absent or not comparable in {where})"
        )
    names = [name for name in rows if name in base]
    if len(names) < MIN_CASES:
        lines.append(
            f"compare verdict: n too small to call (cases scored in both results: {len(names)};"
            f" {MIN_CASES} or more are needed)"
        )
        return lines
    low = None
    for arm in ARMS:
        pairs = [
            (base[name][arm], rows[name][arm])
            for name in names
            if base[name][arm] is not None and rows[name][arm] is not None
        ]
        if len(pairs) >= 2:
            line, lo = change_line(arm, pairs)
            lines.append(line)
            if arm == "with":
                low = lo
    drops = [
        name for name in names if base[name]["with"] - rows[name]["with"] >= DROP - 1e-9
    ]
    lines.extend(
        f"case drop: case {name} with-arm fell from {base[name]['with']:.2f} to {rows[name]['with']:.2f}, a third or more;"
        " name its cause and prove it before shipping"
        for name in drops
    )
    if low >= -margin - 1e-9:
        verdict = f"non-inferior at margin {margin:.2f} (the interval's lower end {low:+.2f} is at or above {-margin:+.2f})"
    else:
        verdict = f"not shown non-inferior at margin {margin:.2f} (the interval's lower end {low:+.2f} is below {-margin:+.2f})"
    if drops:
        verdict += f", and {len(drops)} case(s) dropped by a third or more"
    lines.append("compare verdict: " + verdict)
    return lines


if __name__ == "__main__":
    sys.exit(main())
