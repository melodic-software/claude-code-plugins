"""VCS checkout evidence validation, verification, and protection adjustment."""

from __future__ import annotations

from collections.abc import Iterable
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    GIT_METADATA_NAME,
    SCHEMA_VERSION,
    VCS_EVIDENCE_GATE_NAMES,
    HygieneError,
)
from hygiene_lib.platform_fs import (
    IO_AND_SUBPROCESS_ERRORS,
    is_within,
    windows_escaping_path,
)
from hygiene_lib.protection import has_placed_protected_name
from hygiene_lib.vcs_probes import (
    checkout_repository_paths,
    local_head_shas,
    stash_shas,
    verify_stash_copy,
)


def failed_vcs_evidence(blocker: str, **extra: str) -> dict[str, Any]:
    return {
        "status": "failed",
        "gates": {name: {"status": "failed"} for name in VCS_EVIDENCE_GATE_NAMES},
        "blockers": [blocker],
        **extra,
    }


def _validate_vcs_repository_item(
    item: Any,
    approved: list[str],
    approved_paths: list[PurePosixPath],
    seen: set[str],
) -> tuple[str, dict[str, Any]]:
    required = {"path", "remote", "stash_copies"}
    if not isinstance(item, dict) or set(item) not in (
        required,
        required | {"accept_unpublished", "reason"},
    ):
        raise HygieneError(
            "each VCS evidence repository must contain exactly "
            "path/remote/stash_copies, plus accept_unpublished/reason together"
        )
    relative = item["path"]
    pure = PurePosixPath(relative) if isinstance(relative, str) else None
    is_valid_path = (
        pure is not None
        and bool(relative)
        and relative not in {".", "/"}
        and not pure.is_absolute()
        and ".." not in pure.parts
        and not windows_escaping_path(relative)
        and any(path == pure or path in pure.parents for path in approved_paths)
    )
    if not is_valid_path:
        raise HygieneError(
            f"VCS evidence repository is outside approved paths: {relative}"
        )
    if relative in seen:
        raise HygieneError(f"duplicate VCS evidence repository: {relative}")
    remote = item["remote"]
    if remote is not None and (
        not isinstance(remote, str)
        or not remote
        or remote.startswith("-")
        or any(character.isspace() for character in remote)
    ):
        raise HygieneError(
            f"VCS evidence remote must be null or a literal name: {relative}"
        )
    copies = item["stash_copies"]
    valid_copies = (
        isinstance(copies, list)
        and all(
            isinstance(value, str) and value and Path(value).expanduser().is_absolute()
            for value in copies
        )
        and len(set(copies)) == len(copies)
    )
    if not valid_copies:
        raise HygieneError(f"stash_copies must be unique absolute paths: {relative}")
    entry: dict[str, Any] = {
        "path": relative,
        "remote": remote,
        "stash_copies": copies,
    }
    if "accept_unpublished" in item:
        if item["accept_unpublished"] is not True:
            raise HygieneError(f"accept_unpublished must be true: {relative}")
        reason = item["reason"]
        if not isinstance(reason, str) or not reason.strip():
            raise HygieneError(
                f"accept_unpublished needs a non-empty reason: {relative}"
            )
        if relative not in approved:
            raise HygieneError(
                f"accept_unpublished must name an exact approved path: {relative}"
            )
        entry |= {"accept_unpublished": True, "reason": reason}
    return relative, entry


def validate_vcs_evidence(
    payload: dict[str, Any], approved: list[str]
) -> dict[str, dict[str, Any]]:
    """Validate proof-source locations; live commands establish every fact."""
    if set(payload) != {"version", "repositories"}:
        raise HygieneError("VCS evidence must contain exactly version/repositories")
    if payload.get("version") != SCHEMA_VERSION:
        raise HygieneError("VCS evidence version must be 1")
    repositories = payload.get("repositories")
    if not isinstance(repositories, list) or not repositories:
        raise HygieneError("VCS evidence repositories must be a non-empty array")
    approved_paths = [PurePosixPath(value) for value in approved]
    normalized: dict[str, dict[str, Any]] = {}
    for item in repositories:
        relative, entry = _validate_vcs_repository_item(
            item, approved, approved_paths, set(normalized)
        )
        normalized[relative] = entry
    return normalized


def _gate_status(passed: bool, accepted: bool) -> str:
    if not passed:
        return "failed"
    return "accepted-unpublished" if accepted else "passed"


def _verify_repo_heads(
    repo: Path,
    relative: str,
    config: dict[str, Any],
    accepted: bool,
) -> tuple[bool, bool, list[dict[str, Any]], set[str]]:
    heads, head_error = local_head_shas(repo)
    if head_error:
        return False, False, [], {"vcs-evidence-local-heads-unverified"}
    if heads and accepted:
        details = [
            {
                "repository_path": relative,
                "local_head": head["name"],
                "sha": head["sha"],
                "status": "accepted-unpublished",
            }
            for head in heads
        ]
        return True, True, details, set()
    if heads and config["remote"] is None:
        return False, False, [], {"vcs-evidence-remote-not-declared"}
    passed = True
    details = []
    blockers: set[str] = set()
    for head in heads:
        confirmed, detail = engine.verify_github_remote_head(
            repo, config["remote"], head["sha"]
        )
        detail["repository_path"] = relative
        detail["local_head"] = head["name"]
        details.append(detail)
        if not confirmed:
            passed = False
            blockers.add("vcs-evidence-remote-head-unconfirmed")
    return passed, False, details, blockers


def _verify_repo_stashes(
    repo: Path,
    relative: str,
    config: dict[str, Any],
    candidate: Path,
    approved_and_common: tuple[list[Path], Path],
) -> tuple[bool, list[dict[str, Any]], set[str]]:
    approved_paths, common_path = approved_and_common
    stashes, stash_error = stash_shas(repo)
    if stash_error:
        return False, [], {"vcs-evidence-stashes-unverified"}
    passed = True
    blockers: set[str] = set()
    copy_stashes: dict[str, set[str]] = {}
    for copy_value in config["stash_copies"]:
        try:
            copy, copy_values, copy_error = verify_stash_copy(
                candidate, copy_value, approved_paths, common_path
            )
        except (*IO_AND_SUBPROCESS_ERRORS, HygieneError):
            copy, copy_values, copy_error = None, set(), "stash-copy-unverified"
        if copy_error or copy is None:
            passed = False
            blockers.add("vcs-evidence-stash-copy-unverified")
            continue
        copy_stashes[str(copy)] = copy_values
    details: list[dict[str, Any]] = []
    for sha in stashes:
        duplicated_at = sorted(
            path for path, values in copy_stashes.items() if sha in values
        )
        details.append(
            {
                "repository_path": relative,
                "sha": sha,
                "duplicated_at": duplicated_at,
            }
        )
        if not duplicated_at:
            passed = False
            blockers.add("vcs-evidence-stash-not-duplicated")
    return passed, details, blockers


def _verify_repo_boundary(repo: Path, candidate: Path) -> Path | None:
    top = engine.run_git(repo, "rev-parse", "--show-toplevel")
    common = engine.run_git(
        repo, "rev-parse", "--path-format=absolute", "--git-common-dir"
    )
    try:
        top_path = Path(top.stdout.strip()).resolve(strict=True)
        common_path = Path(common.stdout.strip()).resolve(strict=True)
    except OSError:
        return None
    if (
        top.returncode != 0
        or common.returncode != 0
        or top_path != repo
        or not is_within(common_path, candidate)
    ):
        return None
    return common_path


def verify_vcs_checkout_evidence(
    target: Path,
    candidate: Path,
    current_paths: set[str],
    configurations: dict[str, dict[str, Any]],
    approved: list[str],
) -> dict[str, Any]:
    """Verify the complete live evidence bundle before relaxing Git blockers."""
    gates: dict[str, dict[str, Any]] = {
        name: {"status": "failed"} for name in VCS_EVIDENCE_GATE_NAMES
    }
    gates["exact-path-operator-approval"] = {
        "status": "passed",
        "source": "handoff-paths",
        "path": candidate.relative_to(target).as_posix(),
    }
    blockers: set[str] = set()
    live_repositories = checkout_repository_paths(current_paths, target)
    configured_repositories = {
        target.joinpath(*PurePosixPath(relative).parts).resolve(strict=False)
        for relative in configurations
    }
    if (
        not live_repositories
        or live_repositories != configured_repositories
        or any(not is_within(repo, candidate) for repo in live_repositories)
    ):
        blockers.add("vcs-evidence-repository-set-mismatch")

    status_details: list[dict[str, Any]] = []
    head_details: list[dict[str, Any]] = []
    stash_details: list[dict[str, Any]] = []
    status_passed = heads_passed = stashes_passed = not blockers
    status_accepted = heads_accepted = False
    approved_paths = [
        target.joinpath(*PurePosixPath(value).parts).resolve(strict=False)
        for value in approved
    ]
    for repo in sorted(live_repositories & configured_repositories):
        relative = repo.relative_to(target).as_posix()
        config = configurations[relative]
        repository_detail: dict[str, Any] = {"repository": relative}
        common_path = _verify_repo_boundary(repo, candidate)
        if common_path is None:
            blockers.add("vcs-evidence-git-boundary-unverified")
            status_passed = heads_passed = stashes_passed = False
            repository_detail["status"] = "git-boundary-unverified"
            status_details.append(repository_detail)
            continue

        status = engine.run_git(
            repo,
            "status",
            "--porcelain=v1",
            "--untracked-files=all",
            "--ignored=matching",
            "--ignore-submodules=none",
        )
        accepted = "accept_unpublished" in config
        if status.returncode == 0 and not status.stdout:
            repository_detail["status"] = "clean"
        elif accepted and status.returncode == 0:
            repository_detail["status"] = "accepted-unpublished"
            status_accepted = True
        else:
            repository_detail["status"] = "not-clean-or-unverified"
            status_passed = False
            blockers.add("vcs-evidence-status-not-clean")
        status_details.append(repository_detail)

        repo_heads_ok, repo_heads_acc, repo_head_rows, repo_head_blockers = (
            _verify_repo_heads(repo, relative, config, accepted)
        )
        heads_passed = heads_passed and repo_heads_ok
        heads_accepted = heads_accepted or repo_heads_acc
        head_details.extend(repo_head_rows)
        blockers.update(repo_head_blockers)

        repo_stashes_ok, repo_stash_rows, repo_stash_blockers = _verify_repo_stashes(
            repo, relative, config, candidate, (approved_paths, common_path)
        )
        stashes_passed = stashes_passed and repo_stashes_ok
        stash_details.extend(repo_stash_rows)
        blockers.update(repo_stash_blockers)

    gates["git-status-porcelain-empty"] = {
        "status": _gate_status(status_passed, status_accepted),
        "repositories": status_details,
    }
    gates["all-local-heads-on-remote"] = {
        "status": _gate_status(heads_passed, heads_accepted),
        "heads": head_details,
    }
    gates["all-stashes-duplicated"] = {
        "status": "passed" if stashes_passed else "failed",
        "stashes": stash_details,
    }
    verified = not blockers and all(
        gates[name]["status"] in {"passed", "accepted-unpublished"}
        for name in VCS_EVIDENCE_GATE_NAMES
    )
    result: dict[str, Any] = {
        "status": "verified" if verified else "failed",
        "gates": gates,
        "blockers": sorted(blockers),
        "repositories": sorted(
            repo.relative_to(target).as_posix() for repo in live_repositories
        ),
    }
    acknowledgements = [
        {"repository": relative, "reason": config["reason"]}
        for relative, config in sorted(configurations.items())
        if "accept_unpublished" in config
    ]
    if acknowledgements:
        result["accept_unpublished"] = acknowledgements
    return result


def evidence_adjusted_protections(
    protections: Iterable[str],
    path: Path,
    target: Path,
    repository_paths: Iterable[Path],
    exact_names: Iterable[str],
) -> list[str]:
    """Relax only Git-marker protections, never another protected-name class."""
    adjusted = set(protections)
    metadata_roots = [repo / GIT_METADATA_NAME for repo in repository_paths]
    if not any(is_within(path, metadata) for metadata in metadata_roots):
        return sorted(adjusted)
    adjusted.discard("vcs-metadata")
    current = path
    non_git_protected_name = False
    while is_within(current, target):
        if current.name.casefold() != GIT_METADATA_NAME and has_placed_protected_name(
            current, exact_names, target
        ):
            non_git_protected_name = True
            break
        if current == target:
            break
        current = current.parent
    if not non_git_protected_name:
        adjusted.discard("baseline-protected-name")
    return sorted(adjusted)
