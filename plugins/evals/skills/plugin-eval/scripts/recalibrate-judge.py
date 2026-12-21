#!/usr/bin/env python3
"""Offline judge-promotion holdout recalibration and catalog diff gate."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import sys
from collections.abc import Iterable
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any, cast

MIN_PYTHON = (3, 9)
DEFAULT_MIN_KAPPA = 0.60
DEFAULT_MIN_SENSITIVITY = 0.85
DEFAULT_MIN_SPECIFICITY = 0.85
DEFAULT_MIN_AGREEMENT = 0.90
Z_95 = 1.959963984540054

_PROMOTED_STATUSES = frozenset({"active", "recommended", "promoted"})
_TRUTHY = frozenset({"true", "pass", "passed", "yes", "1", "ok"})
_FALSY = frozenset({"false", "fail", "failed", "no", "0"})
_ABSTAIN = frozenset(
    {"", "abstain", "abstained", "unknown", "na", "n/a", "skip", "void"}
)


@dataclass(frozen=True)
class GateThresholds:
    """Acceptance thresholds for promoting a recalibrated judge."""

    min_kappa: float = DEFAULT_MIN_KAPPA
    min_sensitivity: float = DEFAULT_MIN_SENSITIVITY
    min_specificity: float = DEFAULT_MIN_SPECIFICITY
    min_agreement: float = DEFAULT_MIN_AGREEMENT
    allow_single_class: bool = False


@dataclass(frozen=True)
class CatalogFilter:
    """Optional filter narrowing catalog profile promotion checks."""

    work_type: str | None = None
    capability_tier: str | None = None
    workload: str | None = None
    all_workloads: bool = False


@dataclass(frozen=True)
class HoldoutPair:
    """One labeled holdout pair comparing judge output against human oracle."""

    case_id: str
    human: bool | None
    judge: bool | None
    assertion: str
    model_snapshot: str
    rubric_hash: str


@dataclass(frozen=True)
class ConfusionCounts:
    """Binary classification counts plus abstentions from scored holdout pairs."""

    tp: int
    fp: int
    tn: int
    fn: int
    abstentions: int
    total: int

    @property
    def scored(self) -> int:
        return self.tp + self.fp + self.tn + self.fn


def resolve_effort(defaults: dict[str, str] | None = None) -> str:
    """Resolve effective effort level (env-first CLAUDE_CODE_EFFORT_LEVEL, else unset)."""
    env_val = os.environ.get("CLAUDE_CODE_EFFORT_LEVEL", "").strip()
    if env_val:
        return env_val
    if defaults:
        default_effort = defaults.get("effort", "").strip()
        if default_effort:
            return default_effort
    return "unset"


def _sha256_bytes(data: bytes) -> str:
    return f"sha256:{hashlib.sha256(data).hexdigest()}"


def _round_opt(value: float | None) -> float | None:
    return None if value is None else round(value, 6)


def _wilson_ci(successes: int, total: int) -> list[float] | None:
    if total <= 0:
        return None
    p_hat = successes / total
    z2 = Z_95 * Z_95
    denom = 1.0 + z2 / total
    center = (p_hat + z2 / (2.0 * total)) / denom
    half = (
        Z_95 * math.sqrt((p_hat * (1.0 - p_hat) + z2 / (4.0 * total)) / total)
    ) / denom
    return [round(max(0.0, center - half), 6), round(min(1.0, center + half), 6)]


def _parse_label(raw: Any, field: str) -> bool | None:
    if raw is None:
        return None
    if isinstance(raw, bool):
        return raw
    if isinstance(raw, int):
        if raw in (0, 1):
            return bool(raw)
        raise ValueError(f"invalid integer {field} label: {raw}")
    if isinstance(raw, str):
        norm = raw.strip().lower()
        if norm in _ABSTAIN:
            return None
        if norm in _TRUTHY:
            return True
        if norm in _FALSY:
            return False
    raise ValueError(f"invalid {field} label: {raw!r}")


def _first_present(row: dict[str, Any], keys: tuple[str, ...]) -> Any:
    for key in keys:
        if key in row:
            return row[key]
    raise ValueError(f"missing required field ({' / '.join(keys)})")


def _row_to_pair(raw: Any, index: int, defaults: dict[str, str]) -> HoldoutPair:
    if not isinstance(raw, dict):
        raise ValueError(f"pair at index {index} must be an object")
    row = cast(dict[str, Any], raw)
    human_raw = _first_present(row, ("human", "oracle", "ground_truth", "expected"))
    judge_raw = _first_present(row, ("judge", "predicted", "verdict", "passed"))
    case_id = str(row.get("case_id") or row.get("case") or f"pair-{index}")
    assertion = str(row.get("assertion") or row.get("rubric") or "")
    model = str(
        row.get("modelSnapshot")
        or row.get("model_snapshot")
        or row.get("judgeModel")
        or row.get("judge_model")
        or row.get("model")
        or defaults["model"]
    )
    rubric = str(row.get("rubricHash") or row.get("rubric_hash") or defaults["rubric"])
    return HoldoutPair(
        case_id=case_id,
        human=_parse_label(human_raw, "human"),
        judge=_parse_label(judge_raw, "judge"),
        assertion=assertion,
        model_snapshot=model,
        rubric_hash=rubric,
    )


def _extract_raw_rows(text: str, path: Path) -> tuple[list[Any], dict[str, str]]:
    stripped = text.strip()
    if not stripped:
        raise ValueError(f"holdout file is empty: {path}")
    defaults = {"model": "", "rubric": "", "effort": ""}
    if stripped.startswith(("{", "[")):
        try:
            payload = json.loads(stripped)
        except json.JSONDecodeError:
            payload = None
        if isinstance(payload, dict):
            obj = cast(dict[str, Any], payload)
            if "pairs" in obj:
                rows = obj["pairs"]
                if not isinstance(rows, list):
                    raise ValueError(f"'pairs' must be a list in {path}")
                defaults["model"] = str(
                    obj.get("modelSnapshot")
                    or obj.get("model_snapshot")
                    or obj.get("judgeModel")
                    or obj.get("judge_model")
                    or obj.get("model")
                    or ""
                )
                defaults["rubric"] = str(
                    obj.get("rubricHash") or obj.get("rubric_hash") or ""
                )
                defaults["effort"] = str(obj.get("effort") or "").strip()
                return cast(list[Any], rows), defaults
            return [obj], defaults
        if isinstance(payload, list):
            return cast(list[Any], payload), defaults
    return [json.loads(line) for line in text.splitlines() if line.strip()], defaults


def load_holdout_pairs(path: Path) -> tuple[list[HoldoutPair], dict[str, str]]:
    """Load holdout judgment pairs from a JSON object, JSON array, or JSONL file."""
    text = path.read_text(encoding="utf-8")
    rows, defaults = _extract_raw_rows(text, path)
    pairs = [_row_to_pair(row, idx, defaults) for idx, row in enumerate(rows)]
    if not pairs:
        raise ValueError(f"holdout file contains zero pairs: {path}")
    return pairs, defaults


def compute_confusion(pairs: Iterable[HoldoutPair]) -> ConfusionCounts:
    """Tally binary confusion matrix counts and abstentions."""
    tp = fp = tn = fn = abstentions = total = 0
    for pair in pairs:
        total += 1
        if pair.human is None or pair.judge is None:
            abstentions += 1
        elif pair.human and pair.judge:
            tp += 1
        elif not pair.human and pair.judge:
            fp += 1
        elif not pair.human and not pair.judge:
            tn += 1
        else:
            fn += 1
    return ConfusionCounts(
        tp=tp, fp=fp, tn=tn, fn=fn, abstentions=abstentions, total=total
    )


def compute_metrics(counts: ConfusionCounts) -> dict[str, Any]:
    """Calculate agreement, Cohen's kappa, sensitivity, specificity, and 95% CIs."""
    n = counts.scored
    if n == 0:
        return {
            "confusion": asdict(counts) | {"scored": 0},
            "agreement": None,
            "chance_agreement": None,
            "kappa": None,
            "sensitivity": None,
            "specificity": None,
            "precision": None,
            "wilson_95_ci": {
                "agreement": None,
                "sensitivity": None,
                "specificity": None,
            },
        }
    agreement = (counts.tp + counts.tn) / n
    pe = (
        (counts.tp + counts.fp) * (counts.tp + counts.fn)
        + (counts.fn + counts.tn) * (counts.fp + counts.tn)
    ) / (n * n)
    kappa = None if abs(1.0 - pe) <= 1e-12 else (agreement - pe) / (1.0 - pe)
    pos_total = counts.tp + counts.fn
    neg_total = counts.tn + counts.fp
    pred_pos = counts.tp + counts.fp
    sensitivity = counts.tp / pos_total if pos_total > 0 else None
    specificity = counts.tn / neg_total if neg_total > 0 else None
    precision = counts.tp / pred_pos if pred_pos > 0 else None
    return {
        "confusion": asdict(counts) | {"scored": n},
        "agreement": _round_opt(agreement),
        "chance_agreement": _round_opt(pe),
        "kappa": _round_opt(kappa),
        "sensitivity": _round_opt(sensitivity),
        "specificity": _round_opt(specificity),
        "precision": _round_opt(precision),
        "wilson_95_ci": {
            "agreement": _wilson_ci(counts.tp + counts.tn, n),
            "sensitivity": _wilson_ci(counts.tp, pos_total),
            "specificity": _wilson_ci(counts.tn, neg_total),
        },
    }


def _profile_matches(profile: dict[str, Any], flt: CatalogFilter) -> bool:
    if flt.work_type is not None and profile.get("workType") != flt.work_type:
        return False
    if (
        flt.capability_tier is not None
        and profile.get("capabilityTier") != flt.capability_tier
    ):
        return False
    return flt.workload is None or profile.get("workload") == flt.workload


def _profile_key(profile: dict[str, Any]) -> tuple[str, str, str]:
    return (
        str(profile.get("workType") or ""),
        str(profile.get("capabilityTier") or ""),
        str(profile.get("workload") or ""),
    )


def _index_models(catalog: dict[str, Any]) -> dict[str, dict[str, Any]]:
    models = catalog.get("models")
    if not isinstance(models, list):
        return {}
    out: dict[str, dict[str, Any]] = {}
    for entry in cast(list[Any], models):
        if isinstance(entry, dict) and "id" in entry:
            typed_entry = cast(dict[str, Any], entry)
            out[str(typed_entry["id"])] = typed_entry
    return out


def _index_profiles(
    catalog: dict[str, Any], flt: CatalogFilter
) -> dict[tuple[str, str, str], list[str]]:
    profiles = catalog.get("profiles")
    if not isinstance(profiles, list):
        return {}
    out: dict[tuple[str, str, str], list[str]] = {}
    for prof in cast(list[Any], profiles):
        if isinstance(prof, dict):
            typed_prof = cast(dict[str, Any], prof)
            if _profile_matches(typed_prof, flt):
                cands = typed_prof.get("candidates")
                out[_profile_key(typed_prof)] = (
                    [str(c) for c in cast(list[Any], cands)]
                    if isinstance(cands, list)
                    else []
                )
    return out


def detect_catalog_promotion(
    before_catalog: dict[str, Any],
    after_catalog: dict[str, Any],
    flt: CatalogFilter,
) -> dict[str, Any]:
    """Detect promoted judge models and profile primary-candidate changes."""
    before_models = _index_models(before_catalog)
    after_models = _index_models(after_catalog)
    has_explicit_filter = bool(flt.work_type or flt.capability_tier or flt.workload)
    effective_flt = (
        flt
        if has_explicit_filter or flt.all_workloads
        else CatalogFilter(workload="judge")
    )
    before_profs = _index_profiles(before_catalog, effective_flt)
    after_profs = _index_profiles(after_catalog, effective_flt)
    has_profiles = bool(before_catalog.get("profiles") or after_catalog.get("profiles"))
    filter_models = bool(
        has_explicit_filter or (has_profiles and not flt.all_workloads)
    )
    allowed_models = {
        cand
        for cands in (*before_profs.values(), *after_profs.values())
        for cand in cands
    }
    model_promotions: list[dict[str, str]] = []
    promoted_ids: list[str] = []

    for model_id, after_entry in sorted(after_models.items()):
        if filter_models and model_id not in allowed_models:
            continue
        after_status = str(after_entry.get("status") or "").lower()
        before_status = str(before_models.get(model_id, {}).get("status") or "").lower()
        if after_status in _PROMOTED_STATUSES and before_status != after_status:
            model_promotions.append(
                {
                    "id": model_id,
                    "beforeStatus": before_status or "absent",
                    "afterStatus": after_status,
                }
            )
            promoted_ids.append(model_id)

    profile_promotions: list[dict[str, Any]] = []

    for key in sorted(set(before_profs) | set(after_profs)):
        b_cands = before_profs.get(key, [])
        a_cands = after_profs.get(key, [])
        b_primary = b_cands[0] if b_cands else None
        a_primary = a_cands[0] if a_cands else None
        if b_primary != a_primary and a_primary is not None:
            profile_promotions.append(
                {
                    "workType": key[0],
                    "capabilityTier": key[1],
                    "workload": key[2],
                    "beforePrimary": b_primary,
                    "afterPrimary": a_primary,
                }
            )
            if a_primary not in promoted_ids:
                promoted_ids.append(a_primary)

    return {
        "promotionDetected": bool(model_promotions or profile_promotions),
        "promotedModels": promoted_ids,
        "modelPromotions": model_promotions,
        "profilePromotions": profile_promotions,
    }


def _check_threshold(
    name: str,
    observed: float | None,
    minimum: float,
    missing_reason: str,
    failures: list[str],
) -> None:
    if observed is None:
        failures.append(missing_reason)
    elif observed < minimum:
        failures.append(f"{name}={observed:.4f} < {minimum:.4f}")


def evaluate_gate(
    metrics: dict[str, Any], thresholds: GateThresholds
) -> tuple[bool, list[str]]:
    """Evaluate metrics against promotion thresholds, failing closed if degenerate."""
    counts = metrics["confusion"]
    if counts["scored"] == 0:
        return False, ["no scored holdout pairs (all abstained or empty)"]
    failures: list[str] = []
    single_class_human = (
        counts["tp"] + counts["fn"] == 0 or counts["tn"] + counts["fp"] == 0
    )
    if metrics["kappa"] is None:
        if not thresholds.allow_single_class:
            failures.append(
                "kappa=NA (degenerate single-class marginal; "
                "pass --allow-single-class to waive)"
            )
    elif (
        not (thresholds.allow_single_class and single_class_human)
        and metrics["kappa"] < thresholds.min_kappa
    ):
        failures.append(f"kappa={metrics['kappa']:.4f} < {thresholds.min_kappa:.4f}")

    _check_threshold(
        "agreement",
        metrics["agreement"],
        thresholds.min_agreement,
        "agreement=NA",
        failures,
    )
    if not (thresholds.allow_single_class and metrics["sensitivity"] is None):
        _check_threshold(
            "sensitivity",
            metrics["sensitivity"],
            thresholds.min_sensitivity,
            "sensitivity=NA (zero positive human examples in holdout)",
            failures,
        )
    if not (thresholds.allow_single_class and metrics["specificity"] is None):
        _check_threshold(
            "specificity",
            metrics["specificity"],
            thresholds.min_specificity,
            "specificity=NA (zero negative human examples in holdout)",
            failures,
        )
    return not failures, failures


def _static_rubric_hash(rubric_path: Path | None, explicit_hash: str | None) -> str:
    if explicit_hash:
        return explicit_hash
    if rubric_path is not None:
        normalized = rubric_path.read_text(encoding="utf-8").replace("\r\n", "\n")
        return _sha256_bytes(normalized.encode("utf-8"))
    return ""


def compute_rubric_hash(
    rubric_path: Path | None,
    pairs: list[HoldoutPair],
    defaults: dict[str, str],
    explicit_hash: str | None,
) -> str:
    """Resolve deterministic SHA-256 rubricHash from override, file, or pairs."""
    static = _static_rubric_hash(rubric_path, explicit_hash)
    if static:
        return static
    if defaults.get("rubric"):
        return defaults["rubric"]
    pair_hashes = {p.rubric_hash for p in pairs if p.rubric_hash}
    if len(pair_hashes) == 1:
        return next(iter(pair_hashes))
    assertions = sorted({p.assertion for p in pairs if p.assertion})
    return _sha256_bytes(json.dumps(assertions, separators=(",", ":")).encode("utf-8"))


def _candidate_models(
    after_model: str | None, catalog_diff: dict[str, Any] | None
) -> list[str]:
    if catalog_diff and catalog_diff.get("promotionDetected"):
        return list(catalog_diff.get("promotedModels") or ())
    return [after_model] if after_model else []


def validate_holdout_models(
    explicit_snapshot: str | None,
    after_model: str | None,
    catalog_diff: dict[str, Any] | None,
    pairs: list[HoldoutPair],
    defaults: dict[str, str],
) -> None:
    """Reject holdouts whose declared model identity mismatches promoted candidate(s)."""
    default_model = defaults.get("model", "")
    declared = {m for m in (default_model, *(p.model_snapshot for p in pairs)) if m}
    candidates = _candidate_models(after_model, catalog_diff)
    cand_set = set(candidates)
    if cand_set and {bool(p.model_snapshot or default_model) for p in pairs} == {
        True,
        False,
    }:
        raise ValueError(
            "partial holdout modelSnapshot attribution: every pair must declare modelSnapshot"
        )

    if explicit_snapshot:
        if len(cand_set) > 1:
            raise ValueError(
                f"--model-snapshot cannot attest multi-model promotion {sorted(cand_set)}"
            )
        if cand_set and explicit_snapshot not in cand_set:
            raise ValueError(
                f"--model-snapshot {explicit_snapshot} does not match candidate model(s) {sorted(cand_set)}"
            )
        if declared and declared != {explicit_snapshot}:
            raise ValueError(
                "holdout model identity "
                f"{sorted(declared)} does not match --model-snapshot {explicit_snapshot}"
            )

    if len(cand_set) > 1:
        pair_models = {p.model_snapshot or default_model for p in pairs}
        if "" in pair_models:
            raise ValueError(
                "multi-model promotion requires every holdout pair to declare its modelSnapshot"
            )
        if not pair_models.issubset(cand_set):
            raise ValueError(
                "holdout model identity "
                f"{sorted(pair_models)} does not match candidate model(s) {sorted(cand_set)}"
            )
        missing = sorted(cand_set - pair_models)
        if missing:
            raise ValueError(f"missing holdout pairs for promoted model(s): {missing}")
    elif declared and cand_set and not declared.issubset(cand_set):
        raise ValueError(
            "holdout model identity "
            f"{sorted(declared)} does not match candidate model(s) {sorted(cand_set)}"
        )


def resolve_holdout_model_snapshot(
    explicit_snapshot: str | None,
    pairs: list[HoldoutPair],
    defaults: dict[str, str],
) -> tuple[str, bool]:
    """Return holdout modelSnapshot and whether every pair resolved to a model."""
    default_model = defaults.get("model", "")
    resolved = [
        p.model_snapshot or default_model or (explicit_snapshot or "") for p in pairs
    ]
    if not resolved or "" in resolved:
        return "unverified", False
    if explicit_snapshot:
        return explicit_snapshot, True
    return ",".join(sorted(set(resolved))), True


def resolve_model_snapshot(
    explicit_snapshot: str | None,
    after_model: str | None,
    catalog_diff: dict[str, Any] | None,
    pairs: list[HoldoutPair],
    defaults: dict[str, str],
) -> str:
    """Resolve modelSnapshot from flags, catalog promotion, or holdout pairs."""
    if explicit_snapshot:
        return explicit_snapshot
    if after_model:
        return after_model
    if catalog_diff and catalog_diff.get("promotedModels"):
        return ",".join(catalog_diff["promotedModels"])
    if defaults.get("model"):
        return defaults["model"]
    pair_models = sorted({p.model_snapshot for p in pairs if p.model_snapshot})
    return ",".join(pair_models) if pair_models else "unspecified"


def _compute_baseline_delta(
    current: dict[str, Any], baseline: dict[str, Any]
) -> dict[str, float | None]:
    deltas: dict[str, float | None] = {}
    for key in ("agreement", "kappa", "sensitivity", "specificity"):
        cur = current.get(key)
        base = baseline.get(key)
        deltas[key] = None if cur is None or base is None else round(cur - base, 6)
    return deltas


def _format_metric(value: float | None, ci: list[float] | None = None) -> str:
    if value is None:
        return "NA"
    suffix = "" if ci is None else f" (95% CI {ci[0]:.3f}..{ci[1]:.3f})"
    return f"{value:.4f}{suffix}"


def _format_text(report: dict[str, Any]) -> str:
    meta = report["recalibration_metadata"]
    lines = [
        f"recalibrate-judge: {'PASS' if report['passed'] else 'FAIL'}",
        f"modelSnapshot={meta['modelSnapshot']} rubricHash={meta['rubricHash']} effort={meta['effort']}",
        f"promotionDetected={meta['promotionDetected']} "
        f"promotedModels={','.join(meta['promotedModels']) or 'none'}",
    ]
    if report.get("metrics"):
        m = report["metrics"]
        c = m["confusion"]
        ci = m["wilson_95_ci"]
        lines.append(
            f"confusion: tp={c['tp']} fp={c['fp']} tn={c['tn']} fn={c['fn']} "
            f"scored={c['scored']} abstentions={c['abstentions']}"
        )
        lines.append(
            "metrics: "
            f"kappa={_format_metric(m['kappa'])} "
            f"sensitivity={_format_metric(m['sensitivity'], ci['sensitivity'])} "
            f"specificity={_format_metric(m['specificity'], ci['specificity'])} "
            f"agreement={_format_metric(m['agreement'], ci['agreement'])}"
        )
    if report.get("reasons"):
        lines.append(f"reasons: {'; '.join(report['reasons'])}")
    return "\n".join(lines)


def _validate_unit_float(raw: str) -> float:
    val = float(raw)
    if not math.isfinite(val) or not (0.0 <= val <= 1.0):
        raise argparse.ArgumentTypeError(
            f"must be a finite number in [0.0, 1.0], got {raw}"
        )
    return val


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="recalibrate-judge",
        description=(
            "Deterministic offline holdout recalibration for judge-model promotions."
        ),
    )
    parser.add_argument(
        "--holdout",
        type=Path,
        help="JSON or JSONL file of {human, judge} holdout pairs",
    )
    parser.add_argument(
        "--baseline-holdout",
        type=Path,
        help="Optional prior-judge holdout pairs for delta reporting",
    )
    parser.add_argument(
        "--before-catalog",
        type=Path,
        help="Baseline standards model-routing catalog.json",
    )
    parser.add_argument(
        "--after-catalog",
        type=Path,
        help="Candidate standards model-routing catalog.json",
    )
    parser.add_argument(
        "--before-model",
        help="Explicit prior judge model ID (alternative to catalog diff)",
    )
    parser.add_argument(
        "--after-model", help="Explicit candidate promoted judge model ID"
    )
    parser.add_argument(
        "--work-type", help="Filter catalog profiles by workType (e.g. review)"
    )
    parser.add_argument(
        "--capability-tier", help="Filter catalog profiles by capabilityTier"
    )
    parser.add_argument("--workload", help="Filter catalog profiles by workload")
    parser.add_argument(
        "--all-workloads",
        action="store_true",
        help="Check all workloads instead of defaulting unfiltered diffs to workload=judge",
    )
    parser.add_argument(
        "--rubric", type=Path, help="Rubric file hashed for rubricHash drift metadata"
    )
    parser.add_argument("--rubric-hash", help="Explicit rubricHash override")
    parser.add_argument("--model-snapshot", help="Explicit modelSnapshot override")
    parser.add_argument(
        "--min-kappa", type=_validate_unit_float, default=DEFAULT_MIN_KAPPA
    )
    parser.add_argument(
        "--min-sensitivity", type=_validate_unit_float, default=DEFAULT_MIN_SENSITIVITY
    )
    parser.add_argument(
        "--min-specificity", type=_validate_unit_float, default=DEFAULT_MIN_SPECIFICITY
    )
    parser.add_argument(
        "--min-agreement", type=_validate_unit_float, default=DEFAULT_MIN_AGREEMENT
    )
    parser.add_argument(
        "--allow-single-class",
        action="store_true",
        help="Waive NA metrics on single-class splits",
    )
    parser.add_argument(
        "--detect-only",
        action="store_true",
        help="Only inspect catalog/model promotion without failing for missing holdout",
    )
    parser.add_argument(
        "--json", action="store_true", help="Emit structured JSON report"
    )
    return parser


def _load_json_object(path: Path) -> dict[str, Any]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError(f"expected JSON object in {path}")
    return cast(dict[str, Any], data)


def _resolve_promotion(
    args: argparse.Namespace,
) -> tuple[dict[str, Any] | None, str | None, str | None]:
    has_before = args.before_catalog is not None
    has_after = args.after_catalog is not None
    if has_before != has_after:
        raise ValueError("--before-catalog and --after-catalog must be passed together")
    if (has_before or has_after) and (args.before_model or args.after_model):
        raise ValueError(
            "cannot combine --before-catalog/--after-catalog with --before-model/--after-model"
        )
    catalog_diff: dict[str, Any] | None = None
    before_hash = after_hash = None
    if has_before and has_after:
        before_bytes = args.before_catalog.read_bytes()
        after_bytes = args.after_catalog.read_bytes()
        before_hash = _sha256_bytes(before_bytes)
        after_hash = _sha256_bytes(after_bytes)
        flt = CatalogFilter(
            work_type=args.work_type,
            capability_tier=args.capability_tier,
            workload=args.workload,
            all_workloads=args.all_workloads,
        )
        catalog_diff = detect_catalog_promotion(
            _load_json_object(args.before_catalog),
            _load_json_object(args.after_catalog),
            flt,
        )
    elif args.before_model and args.after_model:
        changed = args.before_model != args.after_model
        catalog_diff = {
            "promotionDetected": changed,
            "promotedModels": [args.after_model] if changed else [],
            "modelPromotions": (
                [
                    {
                        "id": args.after_model,
                        "beforeStatus": "explicit",
                        "afterStatus": "promoted",
                    }
                ]
                if changed
                else []
            ),
            "profilePromotions": [],
        }
    elif args.after_model:
        catalog_diff = {
            "promotionDetected": True,
            "promotedModels": [args.after_model],
            "modelPromotions": [
                {
                    "id": args.after_model,
                    "beforeStatus": "explicit",
                    "afterStatus": "promoted",
                }
            ],
            "profilePromotions": [],
        }
    return catalog_diff, before_hash, after_hash


def _evaluate_by_model(
    pairs: list[HoldoutPair],
    defaults: dict[str, str],
    candidates: list[str],
    thresholds: GateThresholds,
) -> dict[str, dict[str, Any]]:
    default_model = defaults.get("model", "")
    grouped: dict[str, list[HoldoutPair]] = {cid: [] for cid in candidates}
    for pair in pairs:
        grouped[pair.model_snapshot or default_model].append(pair)
    out: dict[str, dict[str, Any]] = {}
    for cid in candidates:
        m_metrics = compute_metrics(compute_confusion(grouped[cid]))
        m_passed, m_reasons = evaluate_gate(m_metrics, thresholds)
        out[cid] = {"passed": m_passed, "reasons": m_reasons, "metrics": m_metrics}
    return out


def _run_holdout(
    args: argparse.Namespace,
    catalog_diff: dict[str, Any] | None,
    hashes: tuple[str | None, str | None],
) -> tuple[int, dict[str, Any]]:
    pairs, defaults = load_holdout_pairs(args.holdout)
    validate_holdout_models(
        args.model_snapshot, args.after_model, catalog_diff, pairs, defaults
    )
    metrics = compute_metrics(compute_confusion(pairs))
    thresholds = GateThresholds(
        min_kappa=args.min_kappa,
        min_sensitivity=args.min_sensitivity,
        min_specificity=args.min_specificity,
        min_agreement=args.min_agreement,
        allow_single_class=args.allow_single_class,
    )
    candidates = sorted(set(_candidate_models(args.after_model, catalog_diff)))
    per_model_metrics: dict[str, dict[str, Any]] | None = None
    if len(candidates) > 1:
        per_model_metrics = _evaluate_by_model(pairs, defaults, candidates, thresholds)
        passed = all(entry["passed"] for entry in per_model_metrics.values())
        reasons = [
            f"{cid}: {reason}"
            for cid, entry in per_model_metrics.items()
            for reason in entry["reasons"]
        ]
    else:
        passed, reasons = evaluate_gate(metrics, thresholds)
    baseline_delta = None
    if args.baseline_holdout is not None:
        base_pairs, _ = load_holdout_pairs(args.baseline_holdout)
        baseline_delta = _compute_baseline_delta(
            metrics, compute_metrics(compute_confusion(base_pairs))
        )
    promoted = bool(catalog_diff and catalog_diff.get("promotionDetected"))
    snapshot, model_verified = resolve_holdout_model_snapshot(
        args.model_snapshot, pairs, defaults
    )
    if promoted and not model_verified:
        passed = False
        reasons = [
            *reasons,
            "holdout model identity unverified "
            "(declare modelSnapshot in holdout or pass --model-snapshot)",
        ]
    meta = {
        "modelSnapshot": snapshot,
        "modelVerified": model_verified,
        "effort": resolve_effort(defaults),
        "rubricHash": compute_rubric_hash(
            args.rubric, pairs, defaults, args.rubric_hash
        ),
        "promotionDetected": promoted,
        "promotedModels": list(catalog_diff["promotedModels"]) if catalog_diff else [],
        "catalogBeforeHash": hashes[0],
        "catalogAfterHash": hashes[1],
    }
    report: dict[str, Any] = {
        "passed": passed,
        "reasons": reasons,
        "thresholds": asdict(thresholds),
        "metrics": metrics,
        "per_model_metrics": per_model_metrics,
        "baseline_delta": baseline_delta,
        "catalog_diff": catalog_diff,
        "recalibration_metadata": meta,
    }
    return (0 if passed else 1), report


def main(argv: list[str] | None = None) -> int:
    if sys.version_info < MIN_PYTHON:
        print(
            f"recalibrate-judge: error: Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer is required",
            file=sys.stderr,
        )
        return 2
    parser = _build_parser()
    args = parser.parse_args(argv)
    try:
        catalog_diff, before_hash, after_hash = _resolve_promotion(args)
        if args.detect_only:
            promoted = bool(catalog_diff and catalog_diff.get("promotionDetected"))
            meta = {
                "modelSnapshot": resolve_model_snapshot(
                    args.model_snapshot, args.after_model, catalog_diff, [], {}
                ),
                "effort": resolve_effort(),
                "rubricHash": _static_rubric_hash(args.rubric, args.rubric_hash),
                "promotionDetected": promoted,
                "promotedModels": list(catalog_diff["promotedModels"])
                if catalog_diff
                else [],
                "catalogBeforeHash": before_hash,
                "catalogAfterHash": after_hash,
            }
            report: dict[str, Any] = {
                "passed": True,
                "reasons": [],
                "catalog_diff": catalog_diff,
                "recalibration_metadata": meta,
            }
            code = 0
        elif args.holdout is None:
            if catalog_diff and not catalog_diff.get("promotionDetected"):
                report = {
                    "passed": True,
                    "reasons": ["no judge model promotion detected"],
                    "catalog_diff": catalog_diff,
                    "recalibration_metadata": {
                        "modelSnapshot": args.model_snapshot or "unchanged",
                        "effort": resolve_effort(),
                        "rubricHash": _static_rubric_hash(
                            args.rubric, args.rubric_hash
                        ),
                        "promotionDetected": False,
                        "promotedModels": [],
                        "catalogBeforeHash": before_hash,
                        "catalogAfterHash": after_hash,
                    },
                }
                code = 0
            elif catalog_diff and catalog_diff.get("promotionDetected"):
                report = {
                    "passed": False,
                    "reasons": [
                        "judge promotion detected but --holdout pairs were not provided"
                    ],
                    "catalog_diff": catalog_diff,
                    "recalibration_metadata": {
                        "modelSnapshot": resolve_model_snapshot(
                            args.model_snapshot, args.after_model, catalog_diff, [], {}
                        ),
                        "effort": resolve_effort(),
                        "rubricHash": _static_rubric_hash(
                            args.rubric, args.rubric_hash
                        ),
                        "promotionDetected": True,
                        "promotedModels": list(catalog_diff["promotedModels"]),
                        "catalogBeforeHash": before_hash,
                        "catalogAfterHash": after_hash,
                    },
                }
                code = 1
            else:
                parser.error(
                    "--holdout is required unless --detect-only or an unchanged "
                    "--before-catalog/--after-catalog pair is passed"
                )
        else:
            code, report = _run_holdout(args, catalog_diff, (before_hash, after_hash))
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"recalibrate-judge: error: {exc}", file=sys.stderr)
        return 2

    print(json.dumps(report, indent=2) if args.json else _format_text(report))
    return code


if __name__ == "__main__":
    raise SystemExit(main())
