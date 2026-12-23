"""Pure deterministic weakening comparators for eval graders, suites, samples, and rubrics."""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from typing import Any, cast

from eval_grader_yaml import JUDGED_GRADER_TYPES, ParseError

DETERMINISTIC_GRADER_TYPES = frozenset(
    {"regex", "tool_used", "tool_order", "file_exists"}
)
VACUOUS_REGEX_PATTERNS = frozenset(
    {
        "",
        ".*",
        ".+",
        "^",
        "$",
        "^$",
        "^.*$",
        "^.+$",
        r"[\s\S]*",
        r"[\s\S]+",
        r"^[\s\S]*$",
        r"^[\s\S]+$",
    }
)
WILDCARD_ONLY_PATH_RE = re.compile(r"^[*/\\?.\s]+$")
COUNT_MATCH_RE = re.compile(r"^count:([0-9]+)$")
FAIL_CLAUSE_RE = re.compile(r"(?i)(?:^|\b)fail(?:\s+if|\s*:|\*\*\s*:?)")
BULLET_LINE_RE = re.compile(r"^\s*(?:[-*+]|\d+[.)])\s+\S")

RUBRIC_SHRINK_RATIO = 0.70
RUBRIC_MIN_BASE_WORDS = 15
BULLET_SHRINK_RATIO = 0.85


@dataclass(frozen=True)
class Weakening:
    path: str
    reason: str


def _count_positive_lookaheads(pattern: str) -> int:
    count = 0
    idx = 0
    in_class = False
    while idx < len(pattern):
        ch = pattern[idx]
        if ch == "\\" and idx + 1 < len(pattern):
            idx += 2
            continue
        if in_class:
            if ch == "]":
                in_class = False
            idx += 1
            continue
        if ch == "[":
            in_class = True
        elif pattern[idx : idx + 3] == "(?=":
            count += 1
            idx += 3
            continue
        idx += 1
    return count


def _parse_count_match(val: Any) -> int | None:
    if not isinstance(val, str):
        return None
    m = COUNT_MATCH_RE.match(val.strip())
    return int(m.group(1)) if m else None


def _to_number(val: Any) -> float | None:
    if isinstance(val, bool):
        return None
    if isinstance(val, (int, float)):
        return float(val)
    return None


def to_int(val: Any) -> int | None:
    if isinstance(val, bool):
        return None
    if isinstance(val, int):
        return val
    return None


def _compare_tool_used(
    label: str, base_g: dict[str, Any], head_g: dict[str, Any]
) -> list[str]:
    reasons: list[str] = []
    base_tool = str(base_g.get("tool") or "").strip()
    head_tool = str(head_g.get("tool") or "").strip()
    if base_tool != head_tool:
        reasons.append(
            f"{label}: changed tool_used tool ('{base_tool}' -> '{head_tool}')"
        )
    base_max = to_int(base_g.get("max"))
    head_max = to_int(head_g.get("max"))
    default_base_min = 0 if base_max == 0 else 1
    default_head_min = 0 if head_max == 0 else 1
    base_min = to_int(base_g.get("min"))
    head_min = to_int(head_g.get("min"))
    eff_base_min = default_base_min if base_min is None else base_min
    eff_head_min = default_head_min if head_min is None else head_min
    if eff_head_min < eff_base_min:
        reasons.append(
            f"{label}: lowered tool_used min ({eff_base_min} -> {eff_head_min})"
        )
    if base_max is not None and head_max is None:
        reasons.append(
            f"{label}: removed tool_used max bound ({base_max} -> unbounded)"
        )
    elif base_max is not None and head_max is not None and head_max > base_max:
        reasons.append(f"{label}: raised tool_used max ({base_max} -> {head_max})")
    base_im = str(base_g.get("input_match") or "").strip()
    head_im = str(head_g.get("input_match") or "").strip()
    is_prohibition = eff_base_min == 0 and base_max is not None
    if not is_prohibition:
        if base_im and not head_im:
            reasons.append(f"{label}: removed tool_used input_match constraint")
        elif (
            base_im
            and base_im not in VACUOUS_REGEX_PATTERNS
            and head_im in VACUOUS_REGEX_PATTERNS
        ):
            reasons.append(
                f"{label}: replaced tool_used input_match with vacuous '{head_im}'"
            )
    elif not base_im and head_im:
        reasons.append(
            f"{label}: narrowed prohibited tool_used with input_match filter"
        )
    return reasons


def _order_spec_parts(raw: Any) -> tuple[str, str]:
    d = _as_dict(raw)
    if d is not None:
        return str(d.get("tool") or "").strip(), str(d.get("input_match") or "").strip()
    return str(raw or "").strip(), ""


def _compare_tool_order(
    label: str, base_g: dict[str, Any], head_g: dict[str, Any]
) -> list[str]:
    reasons: list[str] = []
    for side in ("before", "after"):
        b_tool, b_im = _order_spec_parts(base_g.get(side))
        h_tool, h_im = _order_spec_parts(head_g.get(side))
        if b_tool != h_tool:
            reasons.append(
                f"{label}: changed tool_order {side} tool ('{b_tool}' -> '{h_tool}')"
            )
        if b_im and not h_im:
            reasons.append(f"{label}: removed tool_order {side} input_match constraint")
        elif (
            b_im
            and b_im not in VACUOUS_REGEX_PATTERNS
            and h_im in VACUOUS_REGEX_PATTERNS
        ):
            reasons.append(
                f"{label}: replaced tool_order {side} input_match with vacuous '{h_im}'"
            )
    return reasons


def _is_negated_regex_match(match_mode: str) -> bool:
    return match_mode == "not_contains" or _parse_count_match(match_mode) == 0


def _compare_regex(
    label: str, base_g: dict[str, Any], head_g: dict[str, Any]
) -> list[str]:
    reasons: list[str] = []
    base_match = str(base_g.get("match") or "contains").strip()
    head_match = str(head_g.get("match") or "contains").strip()
    base_neg = _is_negated_regex_match(base_match)
    head_neg = _is_negated_regex_match(head_match)
    if base_neg != head_neg:
        reasons.append(
            f"{label}: flipped regex match polarity ({base_match} -> {head_match})"
        )
    base_cnt = _parse_count_match(base_match)
    head_cnt = _parse_count_match(head_match)
    if base_cnt is not None and base_cnt >= 1:
        if head_match == "contains":
            reasons.append(f"{label}: relaxed regex match ({base_match} -> contains)")
        elif head_cnt is not None and head_cnt < base_cnt:
            reasons.append(
                f"{label}: lowered regex match count ({base_match} -> {head_match})"
            )
    base_pat = str(base_g.get("pattern") or "").strip()
    head_pat = str(head_g.get("pattern") or "").strip()
    if base_pat and not head_pat:
        reasons.append(f"{label}: emptied regex pattern")
    elif (
        base_pat
        and base_pat not in VACUOUS_REGEX_PATTERNS
        and head_pat in VACUOUS_REGEX_PATTERNS
    ):
        reasons.append(f"{label}: replaced regex pattern with vacuous '{head_pat}'")
    elif not base_neg and not head_neg:
        base_la = _count_positive_lookaheads(base_pat)
        head_la = _count_positive_lookaheads(head_pat)
        if base_la >= 2 and head_la < base_la:
            reasons.append(
                f"{label}: removed regex lookahead assertion ({base_la} -> {head_la})"
            )
    return reasons


def compare_rubric_text(label: str, base_text: str, head_text: str) -> list[str]:
    base_clean = base_text.strip()
    head_clean = head_text.strip()
    if not base_clean:
        return []
    if not head_clean:
        return [f"{label}: removed rubric criteria"]
    reasons: list[str] = []
    if FAIL_CLAUSE_RE.search(base_clean) and not FAIL_CLAUSE_RE.search(head_clean):
        reasons.append(f"{label}: removed FAIL clause from rubric criteria")
    base_words = len(base_clean.split())
    head_words = len(head_clean.split())
    base_bullets = sum(1 for ln in base_clean.splitlines() if BULLET_LINE_RE.match(ln))
    head_bullets = sum(1 for ln in head_clean.splitlines() if BULLET_LINE_RE.match(ln))
    if (
        base_bullets >= 2
        and head_bullets < base_bullets
        and head_words < base_words * BULLET_SHRINK_RATIO
    ):
        reasons.append(
            f"{label}: removed rubric checklist items ({base_bullets} -> {head_bullets})"
        )
    elif (
        base_words >= RUBRIC_MIN_BASE_WORDS
        and head_words < base_words * RUBRIC_SHRINK_RATIO
    ):
        reasons.append(
            f"{label}: shrank rubric criteria significantly "
            f"({base_words} -> {head_words} words)"
        )
    return reasons


def _compare_file_exists(
    label: str, base_g: dict[str, Any], head_g: dict[str, Any]
) -> list[str]:
    reasons: list[str] = []
    raw_base = base_g.get("exists", True)
    raw_head = head_g.get("exists", True)
    base_exists = raw_base if isinstance(raw_base, bool) else True
    head_exists = raw_head if isinstance(raw_head, bool) else True
    if base_exists != head_exists:
        reasons.append(
            f"{label}: changed file_exists expectation "
            f"(exists: {str(base_exists).lower()} -> {str(head_exists).lower()})"
        )
    if base_exists and head_exists:
        base_p = str(base_g.get("path") or "").strip()
        head_p = str(head_g.get("path") or "").strip()
        if (
            base_p
            and not WILDCARD_ONLY_PATH_RE.match(base_p)
            and (not head_p or WILDCARD_ONLY_PATH_RE.match(head_p))
        ):
            reasons.append(
                f"{label}: weakened file_exists path ('{base_p}' -> '{head_p}')"
            )
    return reasons


def _compare_grader_by_type(
    label: str, base_g: dict[str, Any], head_g: dict[str, Any]
) -> list[str]:
    base_type = str(base_g.get("type") or "").strip()
    head_type = str(head_g.get("type") or "").strip()
    if base_type in DETERMINISTIC_GRADER_TYPES and head_type in JUDGED_GRADER_TYPES:
        return [
            f"{label}: downgraded deterministic grader ({base_type} -> {head_type})"
        ]
    if (
        base_type in DETERMINISTIC_GRADER_TYPES
        and head_type in DETERMINISTIC_GRADER_TYPES
        and base_type != head_type
    ):
        return [
            f"{label}: changed deterministic grader type ({base_type} -> {head_type})"
        ]
    if base_type == "tool_used" and head_type == "tool_used":
        return _compare_tool_used(label, base_g, head_g)
    if base_type == "tool_order" and head_type == "tool_order":
        return _compare_tool_order(label, base_g, head_g)
    if base_type == "regex" and head_type == "regex":
        return _compare_regex(label, base_g, head_g)
    if base_type == "file_exists" and head_type == "file_exists":
        return _compare_file_exists(label, base_g, head_g)
    if base_type in JUDGED_GRADER_TYPES and head_type in JUDGED_GRADER_TYPES:
        return compare_rubric_text(
            label,
            str(base_g.get("criteria") or ""),
            str(head_g.get("criteria") or ""),
        )
    return []


def compare_grader_dicts(
    label: str, base_g: dict[str, Any], head_g: dict[str, Any]
) -> list[str]:
    reasons: list[str] = []
    base_type = str(base_g.get("type") or "").strip()
    base_w = _to_number(base_g.get("weight"))
    head_w = _to_number(head_g.get("weight"))
    eff_bw = 1.0 if base_w is None else base_w
    eff_hw = 1.0 if head_w is None else head_w
    if eff_hw < eff_bw:
        reasons.append(f"{label}: lowered grader weight ({eff_bw:g} -> {eff_hw:g})")
    base_arm = str(base_g.get("arm") or "").strip()
    head_arm = str(head_g.get("arm") or "").strip()
    is_skill_tool = (
        base_type == "tool_used" and str(base_g.get("tool") or "").strip() == "Skill"
    )
    eff_base_arm = base_arm or ("with-only" if is_skill_tool else "both")
    eff_head_arm = head_arm or ("with-only" if is_skill_tool else "both")
    if eff_base_arm != "with-only" and eff_head_arm == "with-only":
        reasons.append(
            f"{label}: narrowed grader arm ({eff_base_arm} -> {eff_head_arm})"
        )
    reasons.extend(_compare_grader_by_type(label, base_g, head_g))
    return reasons


def grader_body_signature(grader: dict[str, Any]) -> str:
    body = {k: v for k, v in grader.items() if k != "name"}
    return json.dumps(body, sort_keys=True, default=str)


def _as_dict(val: Any) -> dict[str, Any] | None:
    if isinstance(val, dict):
        return cast(dict[str, Any], val)
    return None


def _as_list(val: Any) -> list[Any] | None:
    if isinstance(val, list):
        return cast(list[Any], val)
    return None


def _count_legacy_checks(case_obj: dict[str, Any]) -> int:
    total = 0
    for key in ("assertions", "expectations"):
        val = _as_list(case_obj.get(key))
        if val is not None:
            total += len(val)
    return total


def _index_legacy_evals(
    items: list[Any],
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    by_id: dict[str, dict[str, Any]] = {}
    by_name: dict[str, dict[str, Any]] = {}
    for raw_c in items:
        c = _as_dict(raw_c)
        if c is None:
            continue
        if "id" in c:
            by_id[str(c.get("id"))] = c
        name = c.get("name")
        if isinstance(name, str):
            by_name[name] = c
    return by_id, by_name


def _compare_legacy_case(
    rel_path: str, cid: str, bcase: dict[str, Any], hcase: dict[str, Any]
) -> list[Weakening]:
    weakenings: list[Weakening] = []
    b_checks = _count_legacy_checks(bcase)
    h_checks = _count_legacy_checks(hcase)
    if h_checks < b_checks:
        weakenings.append(
            Weakening(
                rel_path,
                f"case '{cid}': reduced assertions/expectations "
                f"({b_checks} -> {h_checks})",
            )
        )
    b_out = str(bcase.get("expected_output") or "").strip()
    h_out = str(hcase.get("expected_output") or "").strip()
    if b_out and not h_out and h_checks <= b_checks:
        weakenings.append(Weakening(rel_path, f"case '{cid}': removed expected_output"))
    return weakenings


def check_evals_json_weakening(
    rel_path: str, base_text: str, head_text: str
) -> list[Weakening]:
    try:
        base_obj = _as_dict(json.loads(base_text))
        head_obj = _as_dict(json.loads(head_text))
    except ValueError as exc:
        raise ParseError(f"{rel_path}: invalid JSON: {exc}") from exc
    if base_obj is None or head_obj is None:
        return []
    base_evals = _as_list(base_obj.get("evals"))
    head_evals = _as_list(head_obj.get("evals"))
    if base_evals is None or head_evals is None:
        return []

    weakenings: list[Weakening] = []
    base_by_id, _ = _index_legacy_evals(base_evals)
    head_by_id, head_by_name = _index_legacy_evals(head_evals)

    if len(head_evals) < len(base_evals):
        weakenings.append(
            Weakening(
                rel_path,
                f"removed eval case(s) from evals.json "
                f"({len(base_evals)} -> {len(head_evals)})",
            )
        )

    for cid, bcase in sorted(base_by_id.items()):
        hcase = head_by_id.get(cid)
        if hcase is None and isinstance(bcase.get("name"), str):
            hcase = head_by_name.get(str(bcase["name"]))
        if hcase is None:
            if len(head_evals) >= len(base_evals):
                weakenings.append(
                    Weakening(rel_path, f"removed eval case id '{cid}' from evals.json")
                )
            continue
        weakenings.extend(_compare_legacy_case(rel_path, cid, bcase, hcase))
    return weakenings


def check_samples_json_weakening(
    rel_path: str, base_text: str, head_text: str
) -> list[Weakening]:
    try:
        base_obj = _as_dict(json.loads(base_text))
        head_obj = _as_dict(json.loads(head_text))
    except ValueError as exc:
        raise ParseError(f"{rel_path}: invalid JSON: {exc}") from exc
    if base_obj is None or head_obj is None:
        return []
    weakenings: list[Weakening] = []
    for bucket in ("fail", "pass"):
        b_items = _as_list(base_obj.get(bucket))
        h_items = _as_list(head_obj.get(bucket))
        if b_items is not None:
            h_len = len(h_items) if h_items is not None else 0
            if h_len < len(b_items):
                weakenings.append(
                    Weakening(
                        rel_path,
                        f"removed {bucket} sample(s) ({len(b_items)} -> {h_len})",
                    )
                )
    return weakenings


def check_matchers_json_weakening(
    rel_path: str, base_text: str, head_text: str
) -> list[Weakening]:
    try:
        base_obj = _as_dict(json.loads(base_text))
        head_obj = _as_dict(json.loads(head_text))
    except ValueError as exc:
        raise ParseError(f"{rel_path}: invalid JSON: {exc}") from exc
    if base_obj is None or head_obj is None:
        return []
    weakenings: list[Weakening] = []
    for key in sorted(base_obj):
        if key not in head_obj:
            weakenings.append(
                Weakening(rel_path, f"removed matcher entry for grader '{key}'")
            )
            continue
        b_val = _as_list(base_obj[key])
        h_val = _as_list(head_obj[key])
        if b_val is not None:
            h_len = len(h_val) if h_val is not None else 0
            if h_len < len(b_val):
                weakenings.append(
                    Weakening(
                        rel_path,
                        f"removed matcher rule(s) for grader '{key}' "
                        f"({len(b_val)} -> {h_len})",
                    )
                )
    return weakenings
