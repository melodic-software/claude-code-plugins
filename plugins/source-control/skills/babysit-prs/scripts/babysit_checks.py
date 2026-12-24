#!/usr/bin/env python3
from __future__ import annotations

import functools
import hashlib
import json
import shutil
import subprocess
from pathlib import Path
from typing import Any

from babysit_util import (
    DEFAULT_COMMAND_TIMEOUT_SECONDS,
    is_json_array,
    is_json_object,
    json_array,
    parse_timestamp,
)

GATE_CHECK = "CI Status"
CHECK_ROLLUP_RULE = Path(__file__).resolve().parents[3] / "lib" / "check-rollup.jq"
BUCKET_CATEGORY = {
    "pass": "success",
    "skipping": "success",
    "fail": "failing",
    "cancel": "failing",
    "pending": "pending",
}


@functools.cache
def jq_path() -> str | None:
    return shutil.which("jq")


ROLLUP_MEMO: dict[str, tuple[tuple[int, str], ...]] = {}
ROLLUP_MEMO_LIMIT = 1024


def rollup_buckets(row_lists: list[list[dict[str, str]]]) -> list[dict[int, str]]:
    keys = [json.dumps(rows) for rows in row_lists]
    sizes = {key: len(rows) for key, rows in zip(keys, row_lists, strict=True)}
    found = {key: ROLLUP_MEMO[key] for key in keys if key in ROLLUP_MEMO}
    found["[]"] = ()
    todo = list(dict.fromkeys(key for key in keys if key not in found))
    if todo:
        jq = jq_path()
        if jq is None:
            raise RuntimeError(
                "jq not found on PATH: babysit classifies status checks with jq "
                f"({CHECK_ROLLUP_RULE.name}); install jq"
            )
        try:
            proc = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
                [jq, "-c", "-f", str(CHECK_ROLLUP_RULE)],
                input="\n".join(todo),
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=DEFAULT_COMMAND_TIMEOUT_SECONDS,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as exc:
            raise RuntimeError(f"jq check rollup rule did not run: {exc}") from exc
        if proc.returncode != 0:
            raise RuntimeError(
                f"jq check rollup rule failed (exit {proc.returncode}): {proc.stderr.strip()}"
            )
        try:
            answers = [
                tuple((int(w["i"]), str(w["bucket"])) for w in json.loads(line))
                for line in proc.stdout.splitlines()
            ]
        except (ValueError, TypeError, KeyError) as exc:
            raise RuntimeError(
                f"jq check rollup rule answered unreadably: {exc}"
            ) from exc
        if len(answers) != len(todo) or not all(
            0 <= i < sizes[key] and bucket in BUCKET_CATEGORY
            for key, answer in zip(todo, answers, strict=True)
            for i, bucket in answer
        ):
            raise RuntimeError(
                f"jq check rollup rule answered out of range: {proc.stdout[:200]}"
            )
        found.update(zip(todo, answers, strict=True))
        if len(ROLLUP_MEMO) + len(todo) > ROLLUP_MEMO_LIMIT:
            ROLLUP_MEMO.clear()
        ROLLUP_MEMO.update(zip(todo, answers, strict=True))
    return [dict(found[key]) for key in keys]


def normalize_check(check: dict[str, Any]) -> dict[str, Any]:
    typename = str(check.get("__typename") or "Unknown")
    name = str(
        check.get("name")
        or check.get("context")
        or check.get("workflowName")
        or "check"
    )
    status = str(check.get("status") or "").upper()
    conclusion = str(check.get("conclusion") or "").upper()
    context_state = str(check.get("state") or "").upper()

    if typename == "StatusContext":
        effective_state = context_state
    elif typename == "CheckRun":
        effective_state = conclusion or status
    else:
        effective_state = context_state or conclusion or status

    # statusCheckRollup gives a CheckRun `startedAt` (no `createdAt`) and a StatusContext `createdAt`:
    # https://docs.github.com/en/graphql/reference/checks#checkrun
    created_at = str(check.get("startedAt") or check.get("createdAt") or "")
    workflow_name = str(check.get("workflowName") or "")
    event = str(check.get("event") or "")
    check_id = str(check.get("databaseId") or "")

    return {
        "name": name,
        "id": check_id,
        "type": typename,
        "effective_state": effective_state,
        "status": status,
        "conclusion": conclusion,
        "state": context_state,
        "details_url": str(check.get("detailsUrl") or ""),
        "target_url": str(check.get("targetUrl") or ""),
        "workflow_name": workflow_name,
        "event": event,
        "created_at": created_at,
    }


def _rollup_row(check: dict[str, Any], normalized: dict[str, Any]) -> dict[str, str]:
    conclusion = normalized["conclusion"]
    # "Providing conclusion will automatically set the status parameter to completed":
    # https://docs.github.com/en/rest/checks/runs#create-a-check-run
    status = normalized["status"] or ("COMPLETED" if conclusion else "")
    return {
        "kind": "status" if normalized["type"] == "StatusContext" else "run",
        "name": normalized["name"],
        "workflow": normalized["workflow_name"],
        "event": normalized["event"],
        "app": str(check.get("app") or ""),
        "id": normalized["id"],
        "status": status,
        "conclusion": conclusion,
        "state": normalized["state"],
        "started_at": str(check.get("startedAt") or ""),
        "completed_at": str(check.get("completedAt") or ""),
        "created_at": normalized["created_at"],
    }


def summarized_state(checks: list[dict[str, Any]]) -> str:
    categories = {check["category"] for check in checks}
    for category in ("failing", "pending", "success"):
        if category in categories:
            return category
    return "absent"


_IDENTITY_FIELDS = ("type", "name", "workflow_name")


def check_identity(check: dict[str, Any]) -> dict[str, str]:
    return dict(zip(_IDENTITY_FIELDS, check_identity_key(check), strict=True))


RERUN_ID_LENGTH = 32


def check_rerun_id(identity: dict[str, Any]) -> str:
    triple = json.dumps(list(check_identity_key(identity)))
    return hashlib.sha256(triple.encode("utf-8")).hexdigest()[:RERUN_ID_LENGTH]


def check_identity_key(identity: dict[str, Any]) -> tuple[str, str, str]:
    kind, name, workflow = (str(identity.get(key) or "") for key in _IDENTITY_FIELDS)
    return kind, name, workflow


def persisted_check_identity_keys(value: Any, field: str) -> set[tuple[str, str, str]]:
    if not is_json_array(value):
        raise ValueError(f"persisted {field} must be an array")
    identities: set[tuple[str, str, str]] = set()
    for index, raw_identity in enumerate(value):
        if not is_json_object(raw_identity):
            raise ValueError(f"persisted {field}[{index}] must be an object")
        if not all(isinstance(raw_identity.get(key), str) for key in _IDENTITY_FIELDS):
            raise ValueError(
                f"persisted {field}[{index}] must contain string type, name, and workflow_name"
            )
        identity = check_identity_key(raw_identity)
        if not identity[0] or not identity[1]:
            raise ValueError(
                f"persisted {field}[{index}] must contain non-empty type and name"
            )
        identities.add(identity)
    return identities


def classify_checks(status_rollup: Any) -> dict[str, Any]:
    [classified] = classify_many([status_rollup])
    return classified


def classify_many(status_rollups: list[Any]) -> list[dict[str, Any]]:
    raw = [
        [check for check in json_array(rollup) if is_json_object(check)]
        for rollup in status_rollups
    ]
    normalized = [[normalize_check(check) for check in checks] for checks in raw]
    buckets = rollup_buckets(
        [
            [_rollup_row(*pair) for pair in zip(*pairs, strict=True)]
            for pairs in zip(raw, normalized, strict=True)
        ]
    )
    return [
        _classified(
            [
                {**checks[i], "category": BUCKET_CATEGORY[bucket]}
                for i, bucket in sorted(winners.items())
            ]
        )
        for checks, winners in zip(normalized, buckets, strict=True)
    ]


def _classified(checks: list[dict[str, Any]]) -> dict[str, Any]:
    failing_checks = [check for check in checks if check["category"] == "failing"]
    pending_checks = [check for check in checks if check["category"] == "pending"]

    return {
        "total": len(checks),
        "success": sum(check["category"] == "success" for check in checks),
        "failing": [check["name"] for check in failing_checks],
        "pending": [check["name"] for check in pending_checks],
        "failing_identities": [
            {**check_identity(check), "rerun_id": check_rerun_id(check)}
            for check in failing_checks
        ],
        "pending_identities": [check_identity(check) for check in pending_checks],
        "checks": checks,
    }


APPROVAL_HELD = "awaiting_approval"
APPROVAL_HELD_STATES = frozenset({"ACTION_REQUIRED"})


def classify_approval_held_checks(checks: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return [
        {
            "name": str(check.get("name") or ""),
            "type": str(check.get("type") or ""),
            "workflow_name": str(check.get("workflow_name") or ""),
            "class": APPROVAL_HELD,
            "details_url": str(check.get("details_url") or ""),
        }
        for check in checks
        if check.get("effective_state") in APPROVAL_HELD_STATES
    ]


def only_draft_refusal_fails(checks: list[dict[str, Any]], *, is_draft: bool) -> bool:
    unpassed = [check for check in checks if check["category"] != "success"]
    return is_draft and [
        (check["type"], check["name"], check["effective_state"]) for check in unpassed
    ] == [("CheckRun", GATE_CHECK, "FAILURE")]


STUCK_ORPHANED_STATUS = "orphaned_status"
STUCK_QUEUED = "stuck_queued"
STUCK_NEVER_SETTLING = "never_settling"


def _check_age_seconds(check: dict[str, Any], observed: Any) -> float | None:
    if observed is None:
        return None
    created = parse_timestamp(check.get("created_at"))
    if created is None:
        return None
    return (observed - created).total_seconds()


def classify_stuck_checks(
    checks: list[dict[str, Any]],
    generated_at: str,
    *,
    merge_state: str,
    age_threshold_seconds: float,
) -> list[dict[str, Any]]:
    if merge_state != "UNSTABLE":
        return []
    observed = parse_timestamp(generated_at)
    stuck: list[dict[str, Any]] = []
    for check in checks:
        if check.get("category") != "pending":
            continue
        age = _check_age_seconds(check, observed)
        aged_out = age is not None and age >= age_threshold_seconds
        if check.get("type") == "StatusContext" and not check.get("target_url"):
            stuck_class = STUCK_ORPHANED_STATUS
        elif (
            check.get("type") == "CheckRun"
            and check.get("effective_state") == "QUEUED"
            and aged_out
        ):
            stuck_class = STUCK_QUEUED
        elif aged_out:
            stuck_class = STUCK_NEVER_SETTLING
        else:
            continue
        stuck.append(
            {
                "name": str(check.get("name") or ""),
                "type": str(check.get("type") or ""),
                "class": stuck_class,
                "target_url": str(check.get("target_url") or ""),
                "details_url": str(check.get("details_url") or ""),
                "age_seconds": age,
            }
        )
    return stuck
