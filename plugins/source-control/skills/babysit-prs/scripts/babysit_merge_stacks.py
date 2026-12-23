"""Native stack layer evaluation, drift checks, landing verification, and branch update decision."""

from __future__ import annotations

import importlib
import json
import os
import sys
from collections.abc import Callable
from pathlib import Path
from types import ModuleType
from typing import Any, cast

from babysit_merge_constants import EXPECTED_HEAD_RE
from babysit_util import (
    CommandOptions,
    dig,
    is_json_array,
    is_json_object,
    json_array,
    json_object,
)


def _bm() -> ModuleType:
    return sys.modules.get("babysit_merge") or importlib.import_module("babysit_merge")


def pull_request_stack(repo: str, number: int) -> dict[str, Any] | None:
    """The PR's native stack membership (`stack` on the REST pull), or None.

    Only a native stack lands its lower layers when a layer merges; a PR that
    merely targets another PR's branch has no `stack` object and merges into
    that branch. Raises on a read failure so the caller holds rather than
    guessing which of the two it is.
    """
    data = _bm().gh_json(
        ["api", f"repos/{repo}/pulls/{number}", "--jq", "{stack: .stack}"]
    )
    stack = dig(data, "stack")
    return stack if is_json_object(stack) else None


def branch_update_decision(repo: str, number: int, head_sha: str) -> dict[str, Any]:
    """The shared decision on how this behind branch takes its base.

    Each caller has already decided an update is due, taken a dependency
    manager's head aside and never rewrites a head, so only the stack read
    varies. No usable answer, or a method no caller acts on, is a `hold`.
    """
    bm = _bm()
    try:
        native_stack = "yes" if bm.pull_request_stack(repo, number) else "no"
    except (RuntimeError, json.JSONDecodeError):
        native_stack = "unknown"
    signals = {
        "head_sha": head_sha,
        "setting": "auto",
        "setting_level": "default",
        "behind": "yes",
        "conflict": "unknown",
        "up_to_date_required": "unknown",
        "base_change_needed": "yes",
        "native_stack": native_stack,
        "managed_head": "no",
        "rewrite": "blocked",
        "other_authors": "unknown",
        "dependents": "unknown",
        "base_merged": "unknown",
        "human_review": "unknown",
        "landing": "unknown",
    }
    try:
        platform = "win32" if os.name == "nt" else sys.platform
        bash = bm.merge_policy.resolve_bash(
            os.environ, platform, lambda p: Path(p).is_file()
        )
        if bash is None:
            raise RuntimeError("no usable bash found")
        proc = bm.run_command(
            [
                bash,
                "-c",
                'printf %s "$1" | "$BASH" "$0"',
                str(bm.BRANCH_UPDATE_METHOD),
                json.dumps(signals),
            ],
            CommandOptions(allowed_executables=(bash,), check=False),
        )
        if proc.returncode != 0:
            raise RuntimeError(f"exit {proc.returncode}: {proc.stderr.strip()}")
        decision = json_object(json.loads(proc.stdout))
        if decision.get("method") not in ("none", "merge", "delegate", "hold"):
            raise RuntimeError(f"unexpected method {decision.get('method')!r}")
    except (RuntimeError, ValueError, OSError) as exc:
        return {"method": "hold", "reason": f"no branch update decision ({exc})"}
    return decision


def stack_members(repo: str, stack_number: int) -> list[dict[str, Any]]:
    """The stack's pull requests, bottom to top, as GitHub lists them."""
    data = _bm().gh_json(["api", f"repos/{repo}/stacks/{stack_number}"])
    members = dig(data, "pull_requests")
    if not is_json_array(members) or not all(is_json_object(m) for m in members):
        raise RuntimeError(f"unexpected stack payload for {repo} stack {stack_number}")
    return cast(list[dict[str, Any]], members)


def evaluate_stack_layers(
    repo: str,
    number: int,
    base_ref: str,
    stack: dict[str, Any],
    evaluate_layer: Callable[[int, str], dict[str, Any]],
) -> tuple[list[str], dict[str, Any]]:
    """Run the full gate over every open layer the merge would land below this PR.

    Merging a stack layer through the async API lands every open layer below
    it, so each one must pass the same gate this PR does. The chain is checked
    as well: each open layer must target the head of the open layer below it,
    the lowest the stack's trunk, so an order this code assumed but the API
    did not state can only hold, never release. Every lower layer is pinned to
    the head the stack listing reported, so a push between listing and
    evaluation reads as a moved head.
    """
    trunk = str(dig(stack, "base", "ref") or "")
    stack_number = stack.get("number")
    record: dict[str, Any] = {
        "member": True,
        "number": stack_number,
        "trunk": trunk,
        "landsLowerLayers": True,
        "layers": [],
        "aiReviewHolds": [],
    }
    try:
        members = stack_members(repo, int(stack_number))
    except (RuntimeError, TypeError, ValueError, json.JSONDecodeError) as exc:
        return [f"stack {stack_number!r} could not be read ({exc}) -- held"], record
    numbers = [member.get("number") for member in members]
    if number not in numbers:
        return [f"stack {stack_number!r} does not list this PR -- held"], record
    blockers: list[str] = []
    expected_base = trunk
    for member in members[: numbers.index(number)]:
        layer_number = member.get("number")
        head = json_object(member.get("head"))
        head_ref = str(head.get("ref") or "")
        head_sha = str(head.get("sha") or "")
        label = f"stack layer {repo}#{layer_number}"
        if member.get("merged_at"):
            continue
        if member.get("state") != "open" or not isinstance(layer_number, int):
            blockers.append(f"{label} is closed without merging -- held")
            continue
        if not EXPECTED_HEAD_RE.match(head_sha):
            blockers.append(f"{label} reports no head SHA to pin -- held")
            continue
        layer = evaluate_layer(layer_number, head_sha)
        record["layers"].append(
            {
                "pr": f"{repo}#{layer_number}",
                "number": layer_number,
                "headRefOid": layer.get("headRefOid"),
                "baseRef": layer.get("baseRef"),
                "ready": layer.get("ready"),
                "blockers": layer.get("blockers"),
                "state": layer.get("state"),
                "isDraft": layer.get("isDraft"),
                "headMatches": layer.get("headMatches"),
                "aiReviewChecks": layer.get("aiReviewChecks"),
            }
        )
        blockers.extend(f"{label}: {b}" for b in layer.get("blockers") or [])
        record["aiReviewHolds"].extend(
            f"{label}: {hold}" for hold in layer.get("aiReviewHolds") or []
        )
        if layer.get("baseRef") != expected_base:
            blockers.append(
                f"{label} targets {layer.get('baseRef')!r}, not {expected_base!r} "
                "-- the stack chain is broken; held"
            )
        expected_base = head_ref
    if base_ref != expected_base:
        blockers.append(
            f"this PR targets {base_ref!r}, not the open layer below it "
            f"({expected_base!r}) -- the stack chain is broken; held"
        )
    return blockers, record


def _open_lower_layers(
    repo: str, number: int, stack_number: Any
) -> list[tuple[int, str]]:
    members = stack_members(repo, int(stack_number))
    numbers = [member.get("number") for member in members]
    if number not in numbers:
        raise RuntimeError(f"stack {stack_number!r} no longer lists this PR")
    return [
        (int(member["number"]), str(json_object(member.get("head")).get("sha") or ""))
        for member in members[: numbers.index(number)]
        if not member.get("merged_at") and member.get("state") == "open"
    ]


def _evaluated_layers(result: dict[str, Any]) -> list[tuple[int, str]]:
    return [
        (int(layer["number"]), str(layer.get("headRefOid") or ""))
        for layer in json_array(json_object(result.get("stack")).get("layers"))
        if is_json_object(layer) and isinstance(layer.get("number"), int)
    ]


def stack_drift(repo: str, number: int, result: dict[str, Any]) -> str | None:
    """Why the lower layers no longer match what the gate evaluated, or None.

    The request's `sha` pins only this PR, so the layers below are re-read
    immediately before the request: a push, a new layer, or a closed one since
    evaluation refuses the merge instead of landing an unvetted head.
    """
    try:
        live = _open_lower_layers(
            repo, number, json_object(result["stack"]).get("number")
        )
    except (RuntimeError, KeyError, TypeError, ValueError, json.JSONDecodeError) as exc:
        return f"stack could not be re-read before merging ({exc}) -- held"
    evaluated = _evaluated_layers(result)
    if live != evaluated:
        return (
            f"the stack's open lower layers changed since evaluation (evaluated "
            f"{evaluated}, now {live}) -- held; re-run the gate"
        )
    return None


def verify_stack_landed(repo: str, result: dict[str, Any]) -> dict[str, Any]:
    """Whether every evaluated lower layer merged at the head the gate evaluated.

    `verified` is None when the stack cannot be read back. A layer GitHub
    reports at a different head lands as a mismatch for a human to judge,
    whatever the cause.
    """
    evaluated = _evaluated_layers(result)
    try:
        members = stack_members(repo, int(json_object(result["stack"]).get("number")))
    except (RuntimeError, KeyError, TypeError, ValueError, json.JSONDecodeError) as exc:
        return {
            "verified": None,
            "mismatches": [],
            "message": f"stack unreadable: {exc}",
        }
    by_number = {member.get("number"): member for member in members}
    mismatches = []
    for layer_number, head in evaluated:
        member = json_object(by_number.get(layer_number))
        landed_head = str(json_object(member.get("head")).get("sha") or "")
        if not member.get("merged_at") or landed_head != head:
            mismatches.append(
                {
                    "pr": f"{repo}#{layer_number}",
                    "evaluatedHead": head,
                    "reportedHead": landed_head or None,
                    "merged": bool(member.get("merged_at")),
                }
            )
    return {"verified": not mismatches, "mismatches": mismatches}


def verify_request_landed(
    repo: str, number: int, entry: dict[str, Any]
) -> dict[str, Any]:
    """Whether a recorded request merged every head the gate evaluated: the PR
    at its recorded head and, for a stack, each lower layer at its own."""
    landed = _bm().pull_request_landed(repo, number)
    if landed["merged"] is None:
        return {
            "verified": None,
            "mismatches": [],
            "message": "pull request unreadable",
        }
    head = str(entry.get("head") or "")
    mismatches = []
    if not landed["merged"] or landed["head"] != head:
        mismatches.append(
            {
                "pr": f"{repo}#{number}",
                "evaluatedHead": head,
                "reportedHead": landed["head"],
                "merged": landed["merged"],
            }
        )
    if is_json_object(entry.get("stack")):
        stack = verify_stack_landed(repo, entry)
        if stack["verified"] is None:
            return stack
        mismatches += stack["mismatches"]
    return {"verified": not mismatches, "mismatches": mismatches}


__all__ = [
    "_evaluated_layers",
    "_open_lower_layers",
    "branch_update_decision",
    "evaluate_stack_layers",
    "pull_request_stack",
    "stack_drift",
    "stack_members",
    "verify_request_landed",
    "verify_stack_landed",
]
