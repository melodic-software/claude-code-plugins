from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple, cast

if TYPE_CHECKING:
    from collections.abc import Iterator

FIELD_SEPARATOR = "\x1f"
UNKNOWN_PHASE = 9
REMOTE_OPERATION = "delete-remote-branches"
ALLOWED_KINDS = {
    "delete-merged-local-branches": {"merged-local-branch"},
    "cleanup-worktrees": {
        "merged-worktree",
        "prunable-worktree",
        "missing-worktree",
        "reclaimable-worktree",
    },
    REMOTE_OPERATION: {"unmerged-remote-branch"},
}
OPERATIONS_IN_ORDER = list(ALLOWED_KINDS)
KINDS_NO_OPERATION_ALLOWS = {"merged-remote-branch"}
INDEXED_KINDS = KINDS_NO_OPERATION_ALLOWS.union(*ALLOWED_KINDS.values())
REMOTE_BRANCH_CLASSES = {"never-pr", "closed-unmerged"}

HEAD_OID = re.compile(r"headRefOid[ \t]+([0-9a-fA-F]{7,40})")
FULL_OID = re.compile(r"[0-9a-f]{40}([0-9a-f]{24})?")
REMOTE_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")
GITHUB_REPO = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
NOT_IN_REF_NAME = re.compile(r"[\x00-\x20\x7f~^:?*\[\\]")
CONTROL_OR_SPACE = re.compile(r"[\x00-\x20\x7f]")

WRONG_SCHEMA = "action plan schema_version must be 1"


class PlanError(Exception):
    pass


class Finding(NamedTuple):
    kind: str
    oid: str
    evidence: str


class AuditedPlan(NamedTuple):
    canonicals: set[str]
    findings: dict[tuple[str, str], Finding]


class RemoteBranch(NamedTuple):
    canonical: str
    branch: str
    remote: str
    branch_class: str
    remote_key: str
    github_repo: str
    expected_oid: str


def text(record: dict[str, Any], key: str) -> str:
    return str(record.get(key) or "")


def dicts(values: Any) -> Iterator[dict[str, Any]]:
    records = cast("list[object]", values or [])
    return (
        cast("dict[str, Any]", record) for record in records if isinstance(record, dict)
    )


def load_plan(path: str) -> dict[str, Any]:
    try:
        plan = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        message = f"invalid action plan JSON: {error}"
        raise PlanError(message) from error
    if not isinstance(plan, dict):
        raise PlanError(WRONG_SCHEMA)
    plan = cast("dict[str, Any]", plan)
    if plan.get("schema_version") != 1:
        raise PlanError(WRONG_SCHEMA)
    if plan.get("generated_by") != "repo-fleet-hygiene/audit":
        message = "action plan must set generated_by to repo-fleet-hygiene/audit"
        raise PlanError(message)
    if plan.get("mode") != "read-only":
        message = "action plan mode must be read-only"
        raise PlanError(message)
    if not isinstance(plan.get("actions"), list):
        message = "action plan missing actions list"
        raise PlanError(message)
    return plan


def index_audit(plan: dict[str, Any]) -> AuditedPlan:
    audited = AuditedPlan(set(), {})
    for repository in dicts(plan.get("repositories")):
        canonical = text(repository, "canonical")
        if repository.get("audited") is True and canonical:
            audited.canonicals.add(canonical)
        for block in dicts(repository.get("targets")):
            key = (canonical, text(block, "target"))
            for finding in dicts(block.get("findings")):
                kind, evidence = text(finding, "kind"), text(finding, "evidence")
                if kind not in INDEXED_KINDS:
                    continue
                found = HEAD_OID.search(evidence)
                oid = found.group(1).lower() if found else ""
                if key not in audited.findings or (
                    oid and not audited.findings[key].oid
                ):
                    audited.findings[key] = Finding(kind, oid, evidence)
    return audited


def execution_order(action: dict[str, Any]) -> tuple[int, str]:
    operation = str(action.get("operation", ""))
    phase = (
        OPERATIONS_IN_ORDER.index(operation)
        if operation in ALLOWED_KINDS
        else UNKNOWN_PHASE
    )
    return phase, str(action.get("canonical", ""))


def is_valid_branch(branch: str) -> bool:
    return (
        bool(branch)
        and not NOT_IN_REF_NAME.search(branch)
        and ".." not in branch
        and "@{" not in branch
        and "//" not in branch
        and branch != "@"
        and not branch.startswith(("/", "-"))
        and not branch.endswith(("/", "."))
        and not any(
            part.startswith(".") or part.endswith(".lock") for part in branch.split("/")
        )
    )


def find_remote_problem(
    row: RemoteBranch, target: str, canonical: str, evidence: str
) -> str:
    checks = (
        (row.canonical == canonical, "canonical does not match its action"),
        (REMOTE_NAME.fullmatch(row.remote), "remote is not a plain remote name"),
        (
            row.branch and target == f"{canonical} :: {row.remote}/{row.branch}",
            "target is not canonical :: remote/branch",
        ),
        (is_valid_branch(row.branch), "branch is not a valid ref name"),
        (
            row.branch_class in REMOTE_BRANCH_CLASSES,
            "class is not never-pr or closed-unmerged",
        ),
        (
            row.remote_key and not CONTROL_OR_SPACE.search(row.remote_key),
            "remote_key is missing",
        ),
        (
            GITHUB_REPO.fullmatch(row.github_repo),
            "github_repo is not owner/repository",
        ),
        (
            FULL_OID.fullmatch(row.expected_oid),
            "expected_oid is not a full lowercase object id",
        ),
        (
            f"refs/heads/{row.branch} at {row.expected_oid}" in evidence,
            "expected_oid does not match the audit finding evidence",
        ),
        (
            f"class {row.branch_class}:" in evidence,
            "class does not match the audit finding evidence",
        ),
    )
    return next((problem for passed, problem in checks if not passed), "")


def read_remote_branch(
    action: dict[str, Any], target: str, canonical: str, evidence: str
) -> RemoteBranch:
    rows = [
        row
        for row in dicts(action.get("remote_branches"))
        if text(row, "target") == target
    ]
    if len(rows) != 1:
        message = (
            f"remote branch target needs exactly one remote_branches row: {target}"
        )
        raise PlanError(message)
    row = RemoteBranch(
        canonical=text(rows[0], "canonical"),
        branch=text(rows[0], "branch"),
        remote=text(rows[0], "remote"),
        branch_class=text(rows[0], "class"),
        remote_key=text(rows[0], "remote_key"),
        github_repo=text(rows[0], "github_repo"),
        expected_oid=text(rows[0], "expected_oid"),
    )
    problem = find_remote_problem(row, target, canonical, evidence)
    if problem:
        message = f"remote branch row for {target} rejected: {problem}"
        raise PlanError(message)
    return row


def list_operations(
    action: dict[str, Any], audited: AuditedPlan
) -> Iterator[tuple[str, ...]]:
    operation, canonical = text(action, "operation"), text(action, "canonical")
    if not canonical or canonical not in audited.canonicals:
        message = f"action canonical is not an audited repository in the plan: {canonical or '(empty)'}"
        raise PlanError(message)
    if operation not in ALLOWED_KINDS:
        message = f"unsupported action operation: {operation or '(empty)'}"
        raise PlanError(message)
    targets: object = action.get("targets")
    if not isinstance(targets, list) or not targets:
        message = "action missing targets list"
        raise PlanError(message)
    for target in map(str, cast("list[object]", targets)):
        finding = audited.findings.get((canonical, target))
        if finding is None:
            message = (
                f"action target has no matching actionable audit finding: {target}"
            )
            raise PlanError(message)
        kind, oid, evidence = finding
        if kind not in ALLOWED_KINDS[operation]:
            message = f"finding kind {kind} is not valid for operation {operation}"
            raise PlanError(message)
        if operation == REMOTE_OPERATION:
            row = read_remote_branch(action, target, canonical, evidence)
            branch, oid = row.branch, row.expected_oid
            remote_fields = (
                row.remote,
                row.branch_class,
                row.remote_key,
                row.github_repo,
            )
        else:
            branch = target.partition(" :: ")[2].strip()
            remote_fields = ("", "", "", "")
        yield (operation, canonical, branch, oid, kind, target, *remote_fields)


def flatten(field: str) -> str:
    return (
        field.replace(FIELD_SEPARATOR, " ")
        .replace("\t", " ")
        .replace("\n", " ")
        .replace("\r", "")
    )


def main(path: str) -> int:
    try:
        plan = load_plan(path)
        audited = index_audit(plan)
        for action in sorted(dicts(plan["actions"]), key=execution_order):
            for fields in list_operations(action, audited):
                print(FIELD_SEPARATOR.join(map(flatten, fields)))
    except PlanError as error:
        print(f"Error: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
