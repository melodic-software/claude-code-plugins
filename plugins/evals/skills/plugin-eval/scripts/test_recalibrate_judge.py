#!/usr/bin/env python3
"""Unit tests for recalibrate-judge.py offline kappa and sensitivity/specificity."""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

SCRIPT = Path(__file__).resolve().with_name("recalibrate-judge.py")


def _load_module() -> Any:
    spec = importlib.util.spec_from_file_location("recalibrate_judge", SCRIPT)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules["recalibrate_judge"] = mod
    spec.loader.exec_module(mod)
    return mod


MOD = _load_module()


def _make_pairs(
    tp: int, fp: int, tn: int, fn: int, abstain: int = 0
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    idx = 0
    for count, human, judge in (
        (tp, True, True),
        (fp, False, True),
        (tn, False, False),
        (fn, True, False),
    ):
        for _ in range(count):
            idx += 1
            rows.append(
                {
                    "case_id": f"case-{idx}",
                    "human": human,
                    "judge": judge,
                    "assertion": f"assertion-{idx}",
                }
            )
    for _ in range(abstain):
        idx += 1
        rows.append(
            {
                "case_id": f"case-{idx}",
                "human": True,
                "judge": "abstain",
                "assertion": f"assertion-{idx}",
            }
        )
    return rows


def _catalog(status: str, primary: str) -> dict[str, Any]:
    return {
        "schemaVersion": 1,
        "models": [
            {
                "id": primary,
                "provider": "anthropic",
                "capabilityTier": "high",
                "status": status,
                "supportsWorkloads": ["eval", "review"],
            }
        ],
        "profiles": [
            {
                "workType": "review",
                "capabilityTier": "high",
                "workload": "judge",
                "candidates": [primary, "fallback-model"],
            }
        ],
    }


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    stdout = io.StringIO()
    stderr = io.StringIO()
    with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
        code = int(MOD.main(argv))
    return code, stdout.getvalue(), stderr.getvalue()


class RecalibrateJudgeTests(unittest.TestCase):
    def test_confusion_kappa_sensitivity_specificity_wikipedia_vector(self) -> None:
        # Standard vector: tp=20, fp=5, fn=10, tn=15 => n=50
        # po = 35/50 = 0.70, pe = 0.30 + 0.20 = 0.50, kappa = 0.40
        # sensitivity = 20 / 30 = 0.666667; specificity = 15 / 20 = 0.75
        raw = _make_pairs(tp=20, fp=5, tn=15, fn=10, abstain=2)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "holdout.json"
            path.write_text(json.dumps(raw), encoding="utf-8")
            pairs, _ = MOD.load_holdout_pairs(path)
        counts = MOD.compute_confusion(pairs)
        metrics = MOD.compute_metrics(counts)
        self.assertEqual(counts.scored, 50)
        self.assertEqual(counts.abstentions, 2)
        self.assertAlmostEqual(metrics["agreement"], 0.70, places=5)
        self.assertAlmostEqual(metrics["kappa"], 0.40, places=5)
        self.assertAlmostEqual(metrics["sensitivity"], 20 / 30, places=5)
        self.assertAlmostEqual(metrics["specificity"], 0.75, places=5)
        self.assertIsNotNone(metrics["wilson_95_ci"]["sensitivity"])
        self.assertIsNotNone(metrics["wilson_95_ci"]["specificity"])

    def test_degenerate_single_class_returns_none_kappa_and_fails_closed(self) -> None:
        raw = _make_pairs(tp=10, fp=0, tn=0, fn=0)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "single.jsonl"
            path.write_text("\n".join(json.dumps(r) for r in raw), encoding="utf-8")
            pairs, _ = MOD.load_holdout_pairs(path)
        metrics = MOD.compute_metrics(MOD.compute_confusion(pairs))
        self.assertIsNone(metrics["kappa"])
        self.assertIsNone(metrics["specificity"])
        passed, reasons = MOD.evaluate_gate(metrics, MOD.GateThresholds())
        self.assertFalse(passed)
        self.assertTrue(any("kappa=NA" in reason for reason in reasons))

        waived, waived_reasons = MOD.evaluate_gate(
            metrics, MOD.GateThresholds(allow_single_class=True)
        )
        self.assertTrue(waived, waived_reasons)

    def test_gate_passes_high_agreement_and_balanced_accuracy(self) -> None:
        raw = _make_pairs(tp=19, fp=1, tn=19, fn=1)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "strong.json"
            path.write_text(json.dumps({"pairs": raw}), encoding="utf-8")
            pairs, _ = MOD.load_holdout_pairs(path)
        metrics = MOD.compute_metrics(MOD.compute_confusion(pairs))
        self.assertAlmostEqual(metrics["agreement"], 0.95, places=5)
        self.assertAlmostEqual(metrics["kappa"], 0.90, places=5)
        self.assertAlmostEqual(metrics["sensitivity"], 0.95, places=5)
        self.assertAlmostEqual(metrics["specificity"], 0.95, places=5)
        passed, reasons = MOD.evaluate_gate(metrics, MOD.GateThresholds())
        self.assertTrue(passed, reasons)

    def test_gate_blocks_low_sensitivity_despite_high_agreement(self) -> None:
        # Skewed classes: 91 TN, 1 TP, 1 FP, 2 FN => agreement = 92/95 = 0.968,
        # sensitivity = 1/3 = 0.333 (fails 0.85 sensitivity gate).
        raw = _make_pairs(tp=1, fp=1, tn=91, fn=2)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "skewed.json"
            path.write_text(json.dumps(raw), encoding="utf-8")
            pairs, _ = MOD.load_holdout_pairs(path)
        metrics = MOD.compute_metrics(MOD.compute_confusion(pairs))
        passed, reasons = MOD.evaluate_gate(metrics, MOD.GateThresholds())
        self.assertFalse(passed)
        self.assertTrue(any("sensitivity=" in r for r in reasons))

    def test_catalog_diff_detects_promotion_and_respects_filter(self) -> None:
        before = _catalog("preview", "judge-v1")
        after = _catalog("active", "judge-v2")
        diff = MOD.detect_catalog_promotion(before, after, MOD.CatalogFilter())
        self.assertTrue(diff["promotionDetected"])
        self.assertEqual(diff["promotedModels"], ["judge-v2"])
        self.assertEqual(len(diff["profilePromotions"]), 1)

        filtered_out = MOD.detect_catalog_promotion(
            before, after, MOD.CatalogFilter(work_type="security")
        )
        self.assertEqual(filtered_out["profilePromotions"], [])

    def test_cli_end_to_end_promotion_with_metadata_and_baseline_delta(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            before_cat = tmp / "before.json"
            after_cat = tmp / "after.json"
            rubric = tmp / "rubric.md"
            holdout = tmp / "holdout.json"
            baseline = tmp / "baseline.json"
            before_cat.write_text(
                json.dumps(_catalog("active", "judge-v1")), encoding="utf-8"
            )
            after_cat.write_text(
                json.dumps(_catalog("active", "judge-v2")), encoding="utf-8"
            )
            rubric.write_text(
                "Verify observable behavior without guessing.\n", encoding="utf-8"
            )
            holdout.write_text(
                json.dumps(_make_pairs(tp=19, fp=1, tn=19, fn=1)), encoding="utf-8"
            )
            baseline.write_text(
                json.dumps(_make_pairs(tp=18, fp=2, tn=18, fn=2)), encoding="utf-8"
            )

            code, stdout, stderr = _run_cli(
                [
                    "--before-catalog",
                    str(before_cat),
                    "--after-catalog",
                    str(after_cat),
                    "--holdout",
                    str(holdout),
                    "--baseline-holdout",
                    str(baseline),
                    "--rubric",
                    str(rubric),
                    "--json",
                ]
            )
            self.assertEqual(code, 0, stderr)
            out = json.loads(stdout)
            self.assertTrue(out["passed"])
            meta = out["recalibration_metadata"]
            self.assertEqual(meta["modelSnapshot"], "judge-v2")
            self.assertTrue(meta["rubricHash"].startswith("sha256:"))
            self.assertTrue(meta["promotionDetected"])
            self.assertAlmostEqual(out["baseline_delta"]["kappa"], 0.10, places=5)

    def test_cli_blocks_promotion_when_holdout_missing(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            before_cat = tmp / "before.json"
            after_cat = tmp / "after.json"
            before_cat.write_text(
                json.dumps(_catalog("active", "judge-v1")), encoding="utf-8"
            )
            after_cat.write_text(
                json.dumps(_catalog("active", "judge-v2")), encoding="utf-8"
            )

            code, stdout, stderr = _run_cli(
                [
                    "--before-catalog",
                    str(before_cat),
                    "--after-catalog",
                    str(after_cat),
                    "--json",
                ]
            )
            self.assertEqual(code, 1, stderr)
            out = json.loads(stdout)
            self.assertFalse(out["passed"])
            self.assertEqual(
                out["recalibration_metadata"]["promotedModels"], ["judge-v2"]
            )


if __name__ == "__main__":
    unittest.main()
