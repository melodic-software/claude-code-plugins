#!/usr/bin/env python3
"""Unit tests for recalibrate-judge.py offline kappa and sensitivity/specificity."""

from __future__ import annotations

import contextlib
import hashlib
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
        """Standard vector: tp=20, fp=5, fn=10, tn=15 => n=50, po=0.70, pe=0.50, kappa=0.40, sensitivity=20/30, specificity=0.75."""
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
        """Skewed classes: agreement=92/95 (0.968), sensitivity=1/3 (below 0.85)."""
        raw = _make_pairs(tp=1, fp=1, tn=91, fn=2)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "skewed.json"
            path.write_text(json.dumps(raw), encoding="utf-8")
            pairs, _ = MOD.load_holdout_pairs(path)
        metrics = MOD.compute_metrics(MOD.compute_confusion(pairs))
        passed, reasons = MOD.evaluate_gate(
            metrics, MOD.GateThresholds(min_kappa=0.0, min_specificity=0.0)
        )
        self.assertFalse(passed)
        self.assertEqual(len(reasons), 1)
        self.assertTrue(reasons[0].startswith("sensitivity="))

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
        self.assertFalse(filtered_out["promotionDetected"])
        self.assertEqual(filtered_out["promotedModels"], [])

        before_extra = _catalog("active", "judge-v1")
        before_extra["models"].append({"id": "codegen-v2", "status": "preview"})
        after_extra = _catalog("active", "judge-v1")
        after_extra["models"].append({"id": "codegen-v2", "status": "active"})
        filtered_unrelated = MOD.detect_catalog_promotion(
            before_extra, after_extra, MOD.CatalogFilter(work_type="review")
        )
        self.assertFalse(filtered_unrelated["promotionDetected"])
        self.assertEqual(filtered_unrelated["promotedModels"], [])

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

    def test_cli_rejects_mismatched_holdout_model_identity(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            holdout = tmp / "holdout.json"
            holdout.write_text(
                json.dumps(
                    {
                        "modelSnapshot": "old-judge",
                        "pairs": _make_pairs(tp=19, fp=1, tn=19, fn=1),
                    }
                ),
                encoding="utf-8",
            )
            code, _, stderr = _run_cli(
                [
                    "--before-model",
                    "old-judge",
                    "--after-model",
                    "new-judge",
                    "--holdout",
                    str(holdout),
                    "--json",
                ]
            )
            self.assertEqual(code, 2, stderr)
            self.assertIn("does not match", stderr)

    def test_cli_branches_and_consistent_crlf_rubric_hash(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            cat_a = tmp / "before.json"
            cat_b = tmp / "after.json"
            rubric = tmp / "rubric.md"
            holdout = tmp / "holdout.json"
            cat_a.write_text(
                json.dumps(_catalog("active", "judge-v1")), encoding="utf-8"
            )
            cat_b.write_text(
                json.dumps(_catalog("active", "judge-v2")), encoding="utf-8"
            )
            rubric.write_bytes(b"line one\r\nline two\r\n")
            holdout.write_text(
                json.dumps(
                    {
                        "modelSnapshot": "judge-v2",
                        "pairs": _make_pairs(tp=19, fp=1, tn=19, fn=1),
                    }
                ),
                encoding="utf-8",
            )

            code_det, out_det, _ = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--rubric",
                    str(rubric),
                    "--detect-only",
                    "--json",
                ]
            )
            self.assertEqual(code_det, 0)

            code_unchanged, out_unchanged, _ = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_a),
                    "--rubric",
                    str(rubric),
                    "--json",
                ]
            )
            self.assertEqual(code_unchanged, 0)
            unchanged = json.loads(out_unchanged)
            self.assertTrue(unchanged["passed"])
            self.assertFalse(unchanged["recalibration_metadata"]["promotionDetected"])

            code_gated, out_gated, _ = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(holdout),
                    "--rubric",
                    str(rubric),
                    "--json",
                ]
            )
            self.assertEqual(code_gated, 0)
            expected_hash = json.loads(out_gated)["recalibration_metadata"][
                "rubricHash"
            ]
            rubric_lf = tmp / "rubric-lf.md"
            lf_bytes = b"line one\nline two\n"
            rubric_lf.write_bytes(lf_bytes)
            code_lf, out_lf, _ = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--rubric",
                    str(rubric_lf),
                    "--detect-only",
                    "--json",
                ]
            )
            self.assertEqual(code_lf, 0)
            lf_hash = json.loads(out_lf)["recalibration_metadata"]["rubricHash"]
            digest_lf = f"sha256:{hashlib.sha256(lf_bytes).hexdigest()}"
            self.assertEqual(expected_hash, digest_lf)
            self.assertEqual(lf_hash, digest_lf)
            self.assertEqual(
                json.loads(out_det)["recalibration_metadata"]["rubricHash"],
                expected_hash,
            )
            self.assertEqual(
                unchanged["recalibration_metadata"]["rubricHash"], expected_hash
            )

            code_same_model, out_same_model, _ = _run_cli(
                [
                    "--before-model",
                    "judge-v1",
                    "--after-model",
                    "judge-v1",
                    "--json",
                ]
            )
            self.assertEqual(code_same_model, 0)
            self.assertFalse(
                json.loads(out_same_model)["recalibration_metadata"][
                    "promotionDetected"
                ]
            )

            code_mismatch, _, _ = _run_cli(["--before-catalog", str(cat_a)])
            self.assertEqual(code_mismatch, 2)

            code_text, out_text, _ = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(holdout),
                ]
            )
            self.assertEqual(code_text, 0)
            self.assertIn("recalibrate-judge: PASS", out_text)
            self.assertIn("metrics: kappa=", out_text)


if __name__ == "__main__":
    unittest.main()
