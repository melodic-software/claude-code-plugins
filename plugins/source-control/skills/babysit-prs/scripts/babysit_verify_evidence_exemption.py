"""Read-floor retry, reader configuration helpers, and verdict exemptions."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from types import ModuleType
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_gh import READ_FLOOR_WAIT_ENV
from babysit_verify_evidence_constants import UNREADABLE
from babysit_verify_evidence_reader import Reader


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def _floor_sleep(seconds: float) -> None:
    _ve().time.sleep(seconds)


def _floor_clock() -> float:
    return _ve().time.time()


def _after_the_read_floor(judge: Callable[[], dict[str, Any]]) -> dict[str, Any]:
    """`judge()`, judged once more by a fresh reader when it refused
    `verify:unreadable` with a read refused below its pool's read floor and
    every such pool's reset falls within `READ_FLOOR_WAIT_ENV`."""
    ve = _ve()
    report = judge()
    refused = ve.read_floor_refusals()
    budget = ve.read_floor_wait_seconds()
    if report.get("refusal") != UNREADABLE or not refused or budget <= 0:
        return report
    pools = ", ".join(sorted(refused))
    resets = [reset for reset in refused.values() if reset is not None]
    if len(resets) < len(refused):
        why = "no reset was read for it"
    else:
        wait = max(0.0, max(resets) + 1 - ve._floor_clock())
        if wait <= budget:
            print(
                f"babysit-verify-evidence: a read was not sent below the {pools} "
                f"read floor; waiting {wait:.0f} s for its reset, then judging again",
                file=sys.stderr,
                flush=True,
            )
            ve._floor_sleep(wait)
            ve.forget_read_floor(refused)
            return judge()
        why = f"its reset is {wait:.0f} s away"
    print(
        f"babysit-verify-evidence: a read was not sent below the {pools} read "
        f"floor and {why}, past the {budget} s {READ_FLOOR_WAIT_ENV}; "
        "the judgment stands",
        file=sys.stderr,
        flush=True,
    )
    return report


def reader_settings(config: merge_policy.PipelineConfig) -> dict[str, Any]:
    """The `Reader` fields `config` sets: the FAIL cap,
    `merge.earlier-fail-supersede`, the agent identity, and the keys
    `verdict_exemption` reads."""
    return {
        "max_fails": config.max_verify_fails,
        "earlier_fail_supersede": config.earlier_fail_supersede,
        "agent_identity": config.agent_identity,
        "baseline_file": config.baseline_file,
        "synced_copy_apps": config.synced_copy_apps,
        "synced_copy_branch": config.synced_copy_branch,
    }


def configured_reader(
    repo: str, branch: str, config: merge_policy.PipelineConfig, **fields: Any
) -> Reader:
    """A `Reader` that judges under `config` (`reader_settings`); `fields`
    sets any other field, and overrides a setting the caller resolved
    itself."""
    ve = _ve()
    return ve.Reader(repo, branch, **(ve.reader_settings(config) | fields))


DEPENDENCY_MANAGER = "dependency-manager"
NATIVE_BASELINE = "native-baseline"
SYNCED_COPY = "synced-copy"
DEPENDENCY_MANAGER_DETAIL = (
    "a dependency manager's pull request, which pr-verify never judges: "
    "no verdict is read"
)


@dataclass(frozen=True)
class Exemption:
    """Why a pull request needs no verifier verdict: its `kind` and the
    `detail` a report shows."""

    kind: str
    detail: str


def verdict_exemption(
    repo: str,
    pr: Mapping[str, Any],
    settings: Reader | merge_policy.PipelineConfig,
) -> Exemption | None:
    """Why the REST pull request `pr` needs no verifier verdict under
    `settings`, or None when it needs one."""
    ve = _ve()
    if ve.dependency_bot(pr.get("user")):
        return Exemption(DEPENDENCY_MANAGER, DEPENDENCY_MANAGER_DETAIL)
    if ve.merge_policy.synced_copy(
        pr, settings.synced_copy_apps, settings.synced_copy_branch
    ):
        return Exemption(
            SYNCED_COPY, ve.synced_copy_detail(str(settings.synced_copy_branch))
        )
    if ve._native_baseline(repo, pr, settings.agent_identity, settings.baseline_file):
        return Exemption(
            NATIVE_BASELINE, ve.baseline_detail(str(settings.baseline_file))
        )
    return None


def baseline_detail(baseline_file: str) -> str:
    return (
        f"changes only {baseline_file} (merge.baseline-file): "
        "no issue link or verdict is read"
    )


def synced_copy_detail(branch: str) -> str:
    return (
        f"a merge.synced-copy App's pull request from {branch}, which the "
        "managed-files guard holds to the standards sync manifest: no verdict "
        "or risk score is read"
    )


def _link_shape(refusal: str | None) -> bool:
    return refusal is not None and (
        _ve().merge_policy.no_issue_here(refusal)
        or refusal.startswith("linked-issues:")
    )


def _native_baseline(
    repo: str, pr: Mapping[str, Any], identity: str | None, baseline_file: str | None
) -> bool:
    mp = _ve().merge_policy
    if pr.get("changed_files") != 1 or not mp.baseline_only(
        pr, identity, baseline_file, [str(baseline_file)]
    ):
        return False
    try:
        files, complete = mp.changed_files(repo, pr)
    except Exception:
        return False
    paths = [p for f in files for p in (f.path, f.previous_path) if p]
    return complete and mp.baseline_only(pr, identity, baseline_file, paths)


__all__ = [
    "DEPENDENCY_MANAGER",
    "DEPENDENCY_MANAGER_DETAIL",
    "Exemption",
    "NATIVE_BASELINE",
    "SYNCED_COPY",
    "_after_the_read_floor",
    "_floor_clock",
    "_floor_sleep",
    "_link_shape",
    "_native_baseline",
    "baseline_detail",
    "configured_reader",
    "reader_settings",
    "synced_copy_detail",
    "verdict_exemption",
]
