#!/usr/bin/env python3
"""Unit tests for recalibrate-judge.py offline kappa and sensitivity/specificity."""

from __future__ import annotations

import contextlib
import hashlib
import importlib.util
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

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


def _write_promotion_fixtures(
    tmp: Path,
) -> tuple[Path, Path, Path, Path, Path, bytes]:
    cat_a = tmp / "before.json"
    cat_b = tmp / "after.json"
    rubric = tmp / "rubric.md"
    rubric_lf = tmp / "rubric-lf.md"
    holdout = tmp / "holdout.json"
    cat_a.write_text(json.dumps(_catalog("active", "judge-v1")), encoding="utf-8")
    cat_b.write_text(json.dumps(_catalog("active", "judge-v2")), encoding="utf-8")
    rubric.write_bytes(b"line one\r\nline two\r\n")
    lf_bytes = b"line one\nline two\n"
    rubric_lf.write_bytes(lf_bytes)
    holdout.write_text(
        json.dumps(
            {
                "modelSnapshot": "judge-v2",
                "pairs": _make_pairs(tp=19, fp=1, tn=19, fn=1),
            }
        ),
        encoding="utf-8",
    )
    return cat_a, cat_b, rubric, rubric_lf, holdout, lf_bytes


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

        imperfect_raw = _make_pairs(tp=19, fp=0, tn=0, fn=1)
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "imperfect_single.jsonl"
            path.write_text(
                "\n".join(json.dumps(r) for r in imperfect_raw), encoding="utf-8"
            )
            imp_pairs, _ = MOD.load_holdout_pairs(path)
        imp_metrics = MOD.compute_metrics(MOD.compute_confusion(imp_pairs))
        self.assertAlmostEqual(imp_metrics["kappa"], 0.0, places=5)
        imp_blocked, _ = MOD.evaluate_gate(imp_metrics, MOD.GateThresholds())
        self.assertFalse(imp_blocked)
        imp_waived, imp_reasons = MOD.evaluate_gate(
            imp_metrics, MOD.GateThresholds(allow_single_class=True)
        )
        self.assertTrue(imp_waived, imp_reasons)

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
        before_extra["profiles"].append(
            {
                "workType": "coding",
                "capabilityTier": "high",
                "workload": "coding",
                "candidates": ["codegen-v2"],
            }
        )
        after_extra = _catalog("active", "judge-v1")
        after_extra["models"].append({"id": "codegen-v2", "status": "active"})
        after_extra["profiles"].append(
            {
                "workType": "coding",
                "capabilityTier": "high",
                "workload": "coding",
                "candidates": ["codegen-v2"],
            }
        )
        unfiltered_unrelated = MOD.detect_catalog_promotion(
            before_extra, after_extra, MOD.CatalogFilter()
        )
        self.assertFalse(unfiltered_unrelated["promotionDetected"])
        self.assertEqual(unfiltered_unrelated["promotedModels"], [])

        all_workloads_diff = MOD.detect_catalog_promotion(
            before_extra, after_extra, MOD.CatalogFilter(all_workloads=True)
        )
        self.assertTrue(all_workloads_diff["promotionDetected"])
        self.assertEqual(all_workloads_diff["promotedModels"], ["codegen-v2"])

        filtered_unrelated = MOD.detect_catalog_promotion(
            before_extra, after_extra, MOD.CatalogFilter(work_type="review")
        )
        self.assertFalse(filtered_unrelated["promotionDetected"])
        self.assertEqual(filtered_unrelated["promotedModels"], [])

        profileless_before = {
            "schemaVersion": 1,
            "models": [{"id": "judge-v2", "status": "preview"}],
        }
        profileless_after = {
            "schemaVersion": 1,
            "models": [{"id": "judge-v2", "status": "active"}],
        }
        profileless_diff = MOD.detect_catalog_promotion(
            profileless_before, profileless_after, MOD.CatalogFilter()
        )
        self.assertTrue(profileless_diff["promotionDetected"])
        self.assertEqual(profileless_diff["promotedModels"], ["judge-v2"])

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
                json.dumps(
                    {
                        "modelSnapshot": "judge-v2",
                        "pairs": _make_pairs(tp=19, fp=1, tn=19, fn=1),
                    }
                ),
                encoding="utf-8",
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

    def test_cli_crlf_and_lf_rubric_hash_match_lf_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            cat_a, cat_b, rubric, rubric_lf, holdout, lf_bytes = (
                _write_promotion_fixtures(Path(tmp_str))
            )
            digest_lf = f"sha256:{hashlib.sha256(lf_bytes).hexdigest()}"
            cases = (
                (
                    "detect-only",
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_b),
                        "--rubric",
                        str(rubric),
                        "--detect-only",
                        "--json",
                    ],
                ),
                (
                    "unchanged",
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_a),
                        "--rubric",
                        str(rubric),
                        "--json",
                    ],
                ),
                (
                    "gated",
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
                    ],
                ),
                (
                    "lf-rubric",
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_b),
                        "--rubric",
                        str(rubric_lf),
                        "--detect-only",
                        "--json",
                    ],
                ),
            )
            for label, argv in cases:
                with self.subTest(label=label):
                    code, stdout, stderr = _run_cli(argv)
                    self.assertEqual(code, 0, stderr)
                    self.assertEqual(
                        json.loads(stdout)["recalibration_metadata"]["rubricHash"],
                        digest_lf,
                    )

    def test_cli_unchanged_catalog_and_same_model_noop(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            cat_a, _, rubric, _, _, _ = _write_promotion_fixtures(Path(tmp_str))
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

            code_same, out_same, _ = _run_cli(
                [
                    "--before-model",
                    "judge-v1",
                    "--after-model",
                    "judge-v1",
                    "--json",
                ]
            )
            self.assertEqual(code_same, 0)
            self.assertFalse(
                json.loads(out_same)["recalibration_metadata"]["promotionDetected"]
            )

    def test_cli_missing_catalog_pair_returns_exit_2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            cat_a, _, _, _, _, _ = _write_promotion_fixtures(Path(tmp_str))
            code, _, _ = _run_cli(["--before-catalog", str(cat_a)])
            self.assertEqual(code, 2)

    def test_cli_text_output_formats_report(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            cat_a, cat_b, _, _, holdout, _ = _write_promotion_fixtures(Path(tmp_str))
            code, stdout, _ = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(holdout),
                ]
            )
            self.assertEqual(code, 0)
            self.assertIn("recalibrate-judge: PASS", stdout)
            self.assertIn("metrics: kappa=", stdout)

    def test_cli_python_floor_rejects_old_interpreter(self) -> None:
        stderr = io.StringIO()
        with (
            mock.patch.object(MOD.sys, "version_info", (3, 8, 0)),
            contextlib.redirect_stderr(stderr),
        ):
            code = MOD.main([])
        self.assertEqual(code, 2)
        self.assertIn("3.9", stderr.getvalue())

    def test_unverified_holdout_records_unverified_snapshot_and_rejects_conflicting_flag(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            cat_a, cat_b, _, _, _, _ = _write_promotion_fixtures(tmp)
            bare_holdout = tmp / "bare.json"
            bare_holdout.write_text(
                json.dumps(_make_pairs(tp=19, fp=1, tn=19, fn=1)), encoding="utf-8"
            )
            code, stdout, stderr = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(bare_holdout),
                    "--json",
                ]
            )
            self.assertEqual(code, 1, stderr)
            payload = json.loads(stdout)
            self.assertFalse(payload["passed"])
            self.assertTrue(
                any("unverified" in r for r in payload["reasons"]), payload["reasons"]
            )
            meta = payload["recalibration_metadata"]
            self.assertEqual(meta["modelSnapshot"], "unverified")
            self.assertFalse(meta["modelVerified"])

            attested_code, attested_out, attested_err = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(bare_holdout),
                    "--model-snapshot",
                    "judge-v2",
                    "--json",
                ]
            )
            self.assertEqual(attested_code, 0, attested_err)
            attested_meta = json.loads(attested_out)["recalibration_metadata"]
            self.assertEqual(attested_meta["modelSnapshot"], "judge-v2")
            self.assertTrue(attested_meta["modelVerified"])

            bad_code, _, bad_err = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(bare_holdout),
                    "--model-snapshot",
                    "judge-v1",
                    "--json",
                ]
            )
            self.assertEqual(bad_code, 2)
            self.assertIn("does not match candidate model", bad_err)

            mixed_pairs = _make_pairs(tp=19, fp=1, tn=19, fn=1)
            mixed_pairs[0] = {**mixed_pairs[0], "modelSnapshot": "judge-v2"}
            mixed_file = tmp / "mixed.json"
            mixed_file.write_text(json.dumps(mixed_pairs), encoding="utf-8")
            mixed_code, _, mixed_err = _run_cli(
                [
                    "--before-catalog",
                    str(cat_a),
                    "--after-catalog",
                    str(cat_b),
                    "--holdout",
                    str(mixed_file),
                    "--json",
                ]
            )
            self.assertEqual(mixed_code, 2)
            self.assertIn("partial holdout modelSnapshot attribution", mixed_err)

    def test_multi_model_promotion_gates_each_model_independently(self) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            before_cat = tmp / "before.json"
            after_cat = tmp / "after.json"
            before_cat.write_text(
                json.dumps(
                    {
                        "schemaVersion": 1,
                        "models": [
                            {"id": "judge-a", "status": "preview"},
                            {"id": "judge-b", "status": "preview"},
                        ],
                        "profiles": [
                            {
                                "workType": "review",
                                "capabilityTier": "high",
                                "workload": "judge",
                                "candidates": ["judge-a", "judge-b"],
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            after_cat.write_text(
                json.dumps(
                    {
                        "schemaVersion": 1,
                        "models": [
                            {"id": "judge-a", "status": "active"},
                            {"id": "judge-b", "status": "active"},
                        ],
                        "profiles": [
                            {
                                "workType": "review",
                                "capabilityTier": "high",
                                "workload": "judge",
                                "candidates": ["judge-a", "judge-b"],
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            only_a = tmp / "only-a.json"
            only_a.write_text(
                json.dumps(
                    {
                        "modelSnapshot": "judge-a",
                        "pairs": _make_pairs(tp=20, fp=0, tn=20, fn=0),
                    }
                ),
                encoding="utf-8",
            )
            miss_code, _, miss_err = _run_cli(
                [
                    "--before-catalog",
                    str(before_cat),
                    "--after-catalog",
                    str(after_cat),
                    "--holdout",
                    str(only_a),
                    "--json",
                ]
            )
            self.assertEqual(miss_code, 2)
            self.assertIn("judge-b", miss_err)

            masked = tmp / "masked.json"
            pairs_a = [
                {**row, "modelSnapshot": "judge-a"}
                for row in _make_pairs(tp=50, fp=0, tn=50, fn=0)
            ]
            pairs_b = [
                {**row, "modelSnapshot": "judge-b"}
                for row in _make_pairs(tp=0, fp=1, tn=0, fn=1)
            ]
            masked.write_text(json.dumps(pairs_a + pairs_b), encoding="utf-8")
            fail_code, fail_out, fail_err = _run_cli(
                [
                    "--before-catalog",
                    str(before_cat),
                    "--after-catalog",
                    str(after_cat),
                    "--holdout",
                    str(masked),
                    "--json",
                ]
            )
            self.assertEqual(fail_code, 1, fail_err)
            payload = json.loads(fail_out)
            self.assertFalse(payload["passed"])
            self.assertTrue(payload["per_model_metrics"]["judge-a"]["passed"])
            self.assertFalse(payload["per_model_metrics"]["judge-b"]["passed"])

            good_b = [
                {**row, "modelSnapshot": "judge-b"}
                for row in _make_pairs(tp=19, fp=1, tn=19, fn=1)
            ]
            both_good = tmp / "both-good.json"
            both_good.write_text(json.dumps(pairs_a + good_b), encoding="utf-8")
            ok_code, ok_out, ok_err = _run_cli(
                [
                    "--before-catalog",
                    str(before_cat),
                    "--after-catalog",
                    str(after_cat),
                    "--holdout",
                    str(both_good),
                    "--json",
                ]
            )
            self.assertEqual(ok_code, 0, ok_err)
            ok_payload = json.loads(ok_out)
            self.assertTrue(ok_payload["passed"])
            self.assertTrue(ok_payload["recalibration_metadata"]["modelVerified"])

    def test_effort_recording_env_first_holdout_fallback_and_unset_default(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            cat_a, cat_b, _, _, holdout, _ = _write_promotion_fixtures(tmp)
            holdout_with_effort = tmp / "holdout-effort.json"
            holdout_with_effort.write_text(
                json.dumps(
                    {
                        "modelSnapshot": "judge-v2",
                        "effort": "medium",
                        "pairs": _make_pairs(tp=19, fp=1, tn=19, fn=1),
                    }
                ),
                encoding="utf-8",
            )

            clean_env = {
                k: v for k, v in os.environ.items() if k != "CLAUDE_CODE_EFFORT_LEVEL"
            }
            with mock.patch.dict(os.environ, clean_env, clear=True):
                code, out_default, err = _run_cli(
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_b),
                        "--holdout",
                        str(holdout),
                        "--json",
                    ]
                )
                self.assertEqual(code, 0, err)
                self.assertEqual(
                    json.loads(out_default)["recalibration_metadata"]["effort"],
                    "unset",
                )

                code_text, text_out, _ = _run_cli(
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
                self.assertIn("effort=unset", text_out)

                code_h, out_h, err_h = _run_cli(
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_b),
                        "--holdout",
                        str(holdout_with_effort),
                        "--json",
                    ]
                )
                self.assertEqual(code_h, 0, err_h)
                self.assertEqual(
                    json.loads(out_h)["recalibration_metadata"]["effort"], "medium"
                )

                for mode_argv, want_code in (
                    (
                        [
                            "--before-catalog",
                            str(cat_a),
                            "--after-catalog",
                            str(cat_b),
                            "--detect-only",
                            "--json",
                        ],
                        0,
                    ),
                    (
                        [
                            "--before-catalog",
                            str(cat_a),
                            "--after-catalog",
                            str(cat_a),
                            "--json",
                        ],
                        0,
                    ),
                    (
                        [
                            "--before-catalog",
                            str(cat_a),
                            "--after-catalog",
                            str(cat_b),
                            "--json",
                        ],
                        1,
                    ),
                ):
                    mc, mout, merr = _run_cli(mode_argv)
                    self.assertEqual(mc, want_code, merr)
                    self.assertEqual(
                        json.loads(mout)["recalibration_metadata"]["effort"], "unset"
                    )

            with mock.patch.dict(
                os.environ,
                {**clean_env, "CLAUDE_CODE_EFFORT_LEVEL": "high"},
                clear=True,
            ):
                code_env, out_env, err_env = _run_cli(
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_b),
                        "--holdout",
                        str(holdout_with_effort),
                        "--json",
                    ]
                )
                self.assertEqual(code_env, 0, err_env)
                self.assertEqual(
                    json.loads(out_env)["recalibration_metadata"]["effort"], "high"
                )

                code_det, out_det, err_det = _run_cli(
                    [
                        "--before-catalog",
                        str(cat_a),
                        "--after-catalog",
                        str(cat_b),
                        "--detect-only",
                        "--json",
                    ]
                )
                self.assertEqual(code_det, 0, err_det)
                self.assertEqual(
                    json.loads(out_det)["recalibration_metadata"]["effort"], "high"
                )


if __name__ == "__main__":
    unittest.main()
