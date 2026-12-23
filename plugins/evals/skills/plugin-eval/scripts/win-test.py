#!/usr/bin/env python3
"""win-test - decide whether a proposed skill edit beats the unchanged skill.

    win-test --a <A.json> --a2 <A2.json> [--edit <B.json>]
             [--health <summary.md>]... [--validity <run-validity output>]...
             [--margin M] [--max-cost-usd C]

A and A2 are two `claude plugin eval` results of the unchanged skill (an A/A
pair); B is the result of the same suite with the edit applied. Case scores and
the paired 95% normal interval come from noise-report.py, loaded from this
script's directory. Each gate below stops the run with one `gate:` line naming
it and its numbers; with no --edit, passing every baseline gate prints
`proceed:`, and with --edit, passing every gate prints `win:`.

    partial     a result did not finish
    models      two results ran on different models or judges, or a result
                does not name them. Another Claude Code version stops nothing:
                win-test prints one note, since it can change a score too
    validity    a --validity file's last line is not `verdict: VALID`
    cost        A's list-price estimate is above --max-cost-usd (default 5),
                so a later pass of the same suite would not fit under it
    cases       fewer than 3 cases scored in every result, after leaving out
                each case a --health file reads `skill loaded: no` or
                `skill loaded: unknown` (summarize.mjs health lines); a case
                read `skill loaded: failed` stays in, since the validity gate
                judges a failed load
    headroom    A's with-arm mean is 0.95 or higher
    aa-noise    the A/A with-arm change (A2 minus A) has an interval that
                excludes 0
    aa-drop     a case's with-arm score fell by a third or more from A to A2
    edit-drop   a case's with-arm score fell by a third or more from A to B
    margin      the edit's with-arm change (B minus A) has an interval whose
                lower end is below --margin (default 0.05) or not above the
                A/A change's upper end

Exit codes:

    0  proceed (no --edit) or win (--edit)
    1  a gate stopped the run
    2  usage error, or a file is missing or unreadable
"""

from __future__ import annotations

import argparse
import importlib.util
import re
import sys
from pathlib import Path
from typing import Any

MIN_PYTHON = (3, 8)

HEALTH_LINE = re.compile(r"^- (.+?): skill loaded: (yes|no|failed|unknown)\b")
VALID_LINE = re.compile(r"^verdict: VALID\b")


def load_noise_report():
    path = Path(__file__).resolve().with_name("noise-report.py")
    spec = importlib.util.spec_from_file_location("noise_report", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


NR = load_noise_report()


def cell(name):
    """A case name as summarize.mjs's cell() prints it in a health line."""
    text = re.sub(r"[\r\n]+", " ", str(name))
    return text.replace("|", "\\|").replace("@", "@\u200b")


def read_text(path):
    try:
        with Path(path).open(encoding="utf-8") as handle:
            return handle.read()
    except OSError as error:
        raise SystemExit(f"error: cannot read {path} ({error})") from None


def excluded_cells(paths):
    """{printed case name: reason} for each case a health file reads no or unknown.

    A case read yes or failed stays in."""
    out = {}
    for path in paths:
        for line in read_text(path).splitlines():
            match = HEALTH_LINE.match(line)
            if match and match.group(2) in ("no", "unknown"):
                out.setdefault(match.group(1), f"skill loaded: {match.group(2)}")
    return out


def is_valid(path):
    lines = [line.strip() for line in read_text(path).splitlines() if line.strip()]
    return bool(lines) and bool(VALID_LINE.match(lines[-1]))


def change(rows, base, names):
    """(mean, low, high, per-case deltas) of with-arm rows minus base, paired by name."""
    deltas = [rows[name]["with"] - base[name]["with"] for name in names]
    if len({round(d, 9) for d in deltas}) == 1:
        return deltas[0], deltas[0], deltas[0], deltas
    m, lo, hi = NR.normal_interval(deltas, -1.0, 1.0)
    return m, lo, hi, deltas


def drops(rows, base, names):
    return [n for n in names if base[n]["with"] - rows[n]["with"] >= NR.DROP - 1e-9]


def interval(label, m, lo, hi, n):
    return (
        f"{label}, paired over {n} cases: {m:+.2f}, 95% interval {lo:+.2f} to {hi:+.2f}"
    )


def _check_preflight(
    results: dict[str, dict[str, Any]], validity: list[str], max_cost: float
) -> tuple[str, str] | None:
    for label, doc in results.items():
        if doc.get("partial") is True:
            return (
                "partial",
                f"pass {label} did not finish ({doc.get('partialReason')})",
            )
    for label, doc in results.items():
        reason = label != "a" and NR.MODEL_ID.other_models(results["a"], doc)
        if reason:
            return "models", f"passes a and {label}: {reason}"
    invalid = [path for path in validity if not is_valid(path)]
    if invalid:
        return "validity", f"run-validity is not VALID for {', '.join(invalid)}"
    cost = results["a"].get("costUsd")
    if NR.is_number(cost) and cost > max_cost:
        return (
            "cost",
            f"pass a cost {cost:.2f} USD, above the {max_cost:.2f} USD a pass may spend",
        )
    return None


def _check_edit_pass(
    a: dict[str, dict[str, float]],
    b: dict[str, dict[str, float]],
    names: list[str],
    hi: float,
    margin: float,
) -> tuple[str | None, list[str]]:
    lines: list[str] = []
    bm, blo, bhi, _ = change(b, a, names)
    lines.append(interval("edit with-arm change (b minus a)", bm, blo, bhi, len(names)))
    fell = drops(b, a, names)
    if fell:
        detail = "; ".join(
            f"case {n} fell from {a[n]['with']:.2f} to {b[n]['with']:.2f}" for n in fell
        )
        lines.append(f"gate: edit-drop: {detail}")
        return "edit-drop", lines
    if blo < margin - 1e-9 or blo <= hi + 1e-9:
        detail = (
            f"the edit's lower end {blo:+.2f} must be at or above {margin:+.2f} and above the a/a"
            f" upper end {hi:+.2f}"
        )
        lines.append(f"gate: margin: {detail}")
        return "margin", lines
    lines.append(
        f"win: the edit's lower end {blo:+.2f} is at or above {margin:+.2f} and above the a/a"
        f" upper end {hi:+.2f}"
    )
    return None, lines


def decide(results, health, validity, margin, max_cost):
    """(gate name or None, lines). results maps a, a2 and optionally b to documents."""
    lines = []

    def stop(gate, detail):
        lines.append(f"gate: {gate}: {detail}")
        return gate, lines

    preflight = _check_preflight(results, validity, max_cost)
    if preflight is not None:
        return stop(*preflight)
    lines.extend(NR.MODEL_ID.version_note(*results.values()))
    out = excluded_cells(health)
    rows = {label: NR.case_rows(doc)[0] for label, doc in results.items()}
    names = sorted(
        (n for n in rows["a"] if all(n in r for r in rows.values())), key=str
    )
    lines.extend(
        f"excluded: case {name} ({out[cell(name)]})"
        for name in names
        if cell(name) in out
    )
    names = [n for n in names if cell(n) not in out]
    if len(names) < NR.MIN_CASES:
        return stop(
            "cases",
            f"{len(names)} cases scored in every pass after exclusions; {NR.MIN_CASES} or more are needed",
        )
    a, a2 = rows["a"], rows["a2"]
    base_mean = NR.mean([a[n]["with"] for n in names])
    lines.append(f"a with-arm mean: {base_mean:.2f} over {len(names)} cases")
    if base_mean >= NR.CEILING - 1e-9:
        return stop(
            "headroom",
            f"pass a with-arm mean {base_mean:.2f} is at or above {NR.CEILING:.2f}",
        )
    m, lo, hi, _ = change(a2, a, names)
    lines.append(interval("a/a with-arm change (a2 minus a)", m, lo, hi, len(names)))
    if lo > 0 or hi < 0:
        return stop("aa-noise", f"the a/a interval {lo:+.2f} to {hi:+.2f} excludes 0")
    fell = drops(a2, a, names)
    if fell:
        return stop(
            "aa-drop",
            "; ".join(
                f"case {n} fell from {a[n]['with']:.2f} to {a2[n]['with']:.2f}"
                for n in fell
            ),
        )
    if "b" not in rows:
        lines.append(
            f"proceed: the baseline passes every gate (a/a upper end {hi:+.2f})"
        )
        return None, lines
    gate, edit_lines = _check_edit_pass(a, rows["b"], names, hi, margin)
    lines.extend(edit_lines)
    return gate, lines


def load(path):
    doc = NR.load_result(path)
    if doc is None:
        raise SystemExit(2)
    return doc


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: win-test needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="win-test",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--a", required=True, help="result of the unchanged skill")
    parser.add_argument(
        "--a2", required=True, help="second result of the unchanged skill"
    )
    parser.add_argument("--edit", help="result with the proposed edit applied")
    parser.add_argument(
        "--health", action="append", default=[], help="a summarize.mjs summary"
    )
    parser.add_argument(
        "--validity", action="append", default=[], help="a run-validity output"
    )
    parser.add_argument("--margin", type=float, default=0.05, help="superiority margin")
    parser.add_argument(
        "--max-cost-usd", type=float, default=5.0, help="per-pass ceiling"
    )
    args = parser.parse_args(argv)
    try:
        results = {"a": load(args.a), "a2": load(args.a2)}
        if args.edit:
            results["b"] = load(args.edit)
        gate, lines = decide(
            results, args.health, args.validity, args.margin, args.max_cost_usd
        )
    except SystemExit as error:
        if isinstance(error.code, str):
            sys.stderr.write(error.code + "\n")
        return 2
    for line in lines:
        print(line)
    return 1 if gate else 0


if __name__ == "__main__":
    sys.exit(main())
