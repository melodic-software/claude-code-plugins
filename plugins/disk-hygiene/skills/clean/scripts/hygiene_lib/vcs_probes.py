from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path, PurePosixPath
from typing import Any

from hygiene_lib.constants import (
    GIT_METADATA_NAME,
    GIT_SHA_RE,
    GITHUB_REMOTE_RE,
    SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
    SUBPROCESS_TIMEOUT_SHORT_SECONDS,
    VCS_NAMES,
    HygieneError,
)
from hygiene_lib.platform_fs import has_linkish_component, is_within
from hygiene_lib.platform_probes import SYSTEM_PROBES, PlatformProbes


def _worktree_toplevel(git: str, directory: Path) -> Path | None:
    run = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [git, "-C", str(directory), "rev-parse", "--show-toplevel"],
        capture_output=True,
        text=True,
        timeout=SUBPROCESS_TIMEOUT_SHORT_SECONDS,
        check=False,
    )
    if run.returncode == 0 and run.stdout.strip():
        return Path(run.stdout.strip()).resolve()
    return None


def discover_enclosing_git(
    target: Path, probes: PlatformProbes = SYSTEM_PROBES
) -> tuple[list[Path], list[str]]:
    marker_root = next(
        (
            ancestor
            for ancestor in (target, *target.parents)
            if probes.is_linkish(ancestor / GIT_METADATA_NAME)
            or (ancestor / GIT_METADATA_NAME).exists()
        ),
        None,
    )
    git = shutil.which("git")
    if not git:
        if marker_root is not None:
            return [marker_root.resolve()], ["git-not-found"]
        return [], []
    toplevel = _worktree_toplevel(git, target)
    if toplevel is not None:
        return [toplevel], []
    if marker_root is not None:
        return [marker_root.resolve()], [f"{marker_root}: git-state-unverified"]
    return [], []


def _repo_pathspecs(repo: Path, target: Path, truncated: list[str]) -> list[str]:
    try:
        base = target.relative_to(repo).as_posix()
    except ValueError:
        base = "."
    pathspecs = [base]
    for relative_truncated in truncated:
        try:
            exclude = (target / relative_truncated).relative_to(repo).as_posix()
        except ValueError:
            continue
        pathspecs.append(f":(exclude){exclude}")
    return pathspecs


def _mark_tracked_entries(
    stdout: bytes, repo: Path, target: Path, by_path: dict[str, dict[str, Any]]
) -> None:
    for raw in stdout.split(b"\0"):
        if not raw:
            continue
        tracked = repo / os.fsdecode(raw)
        try:
            relative = tracked.relative_to(target).as_posix()
        except ValueError:
            continue
        entry = by_path.get(relative)
        if entry is not None:
            entry["protected_reasons"] = sorted(
                set(entry["protected_reasons"] + ["vcs-tracked"])
            )


def annotate_tracked(
    entries: list[dict[str, Any]],
    target: Path,
    repositories: list[Path],
    truncated: list[str],
    errors: list[str],
) -> None:
    if not repositories:
        return
    git = shutil.which("git")
    if not git:
        errors.append("git-not-found")
        return
    by_path = {entry["path"]: entry for entry in entries}
    for repo in repositories:
        pathspecs = _repo_pathspecs(repo, target, truncated)
        try:
            run = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
                [
                    git,
                    "-C",
                    str(repo),
                    "ls-files",
                    "-z",
                    "--cached",
                    "--recurse-submodules",
                    "--",
                    *pathspecs,
                ],
                capture_output=True,
                timeout=SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
                check=False,
            )
        except (OSError, subprocess.SubprocessError) as exc:
            errors.append(f"{repo}: {exc}")
            continue
        if run.returncode != 0:
            errors.append(f"{repo}: git ls-files failed")
            continue
        _mark_tracked_entries(run.stdout, repo, target, by_path)


def marker_exists(path: Path, errors: list[str]) -> bool:
    try:
        path.lstat()
        return True
    except FileNotFoundError:
        return False
    except OSError as exc:
        errors.append(f"{path}: marker state unverified: {exc}")
        return False


def _scan_descendant_repositories(
    directory: Path,
    known_mounts: set[Path],
    marker_roots: set[Path],
    errors: list[str],
    probes: PlatformProbes,
) -> None:
    try:
        with os.scandir(directory) as iterator:
            children = list(iterator)
    except OSError as exc:
        errors.append(f"{directory}: {exc}")
        return
    names = {entry.name.casefold() for entry in children}
    if names & VCS_NAMES:
        if GIT_METADATA_NAME not in names:
            errors.append(
                f"{directory}: non-Git VCS state is not independently verified"
            )
        marker_roots.add(directory)
        return
    for entry in children:
        path = Path(entry.path)
        mounted, current_mount_error = probes.mount_state(path, known_mounts)
        if current_mount_error:
            errors.append(current_mount_error)
            return
        if (
            entry.is_dir(follow_symlinks=False)
            and not probes.is_linkish(path)
            and not mounted
        ):
            _scan_descendant_repositories(
                path, known_mounts, marker_roots, errors, probes
            )


def discover_current_repositories(
    _target: Path, candidate: Path, probes: PlatformProbes = SYSTEM_PROBES
) -> tuple[list[Path], list[str]]:
    marker_roots: set[Path] = set()
    errors: list[str] = []
    current = candidate if candidate.is_dir() else candidate.parent
    while True:
        if marker_exists(current / GIT_METADATA_NAME, errors):
            marker_roots.add(current)
        if any(marker_exists(current / name, errors) for name in (".hg", ".svn")):
            errors.append(f"{current}: non-Git VCS state is not independently verified")
        if current.parent == current:
            break
        current = current.parent

    known_mounts, mount_error = probes.linux_mount_points()
    if mount_error:
        errors.append(mount_error)
    if candidate.is_dir() and not probes.is_linkish(candidate):
        _scan_descendant_repositories(
            candidate, known_mounts, marker_roots, errors, probes
        )

    git = shutil.which("git")
    if not git:
        return sorted(marker_roots), (["git-not-found"] if marker_roots else errors)

    toplevel = _worktree_toplevel(
        git, candidate.parent if candidate.is_file() else candidate
    )
    if toplevel is not None:
        marker_roots.add(toplevel)
    elif marker_roots:
        errors.append("git-worktree-state-unverified")
    return sorted(marker_roots), errors


def tracked_blocker(
    candidate: Path, target: Path, probes: PlatformProbes = SYSTEM_PROBES
) -> str | None:
    repositories, errors = discover_current_repositories(target, candidate, probes)
    if errors:
        return "vcs-state-unverified"
    if not repositories:
        return None
    git = shutil.which("git")
    if not git:
        return "git-not-found"
    for repo in repositories:
        if is_within(candidate, repo):
            relative = candidate.relative_to(repo).as_posix()
            pathspec = relative + "/" if candidate.is_dir() else relative
        elif is_within(repo, candidate):
            pathspec = "."
        else:
            continue
        run = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            [git, "-C", str(repo), "ls-files", "-z", "--cached", "--", pathspec],
            capture_output=True,
            timeout=SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
            check=False,
        )
        if run.returncode != 0:
            return "vcs-state-unverified"
        if run.stdout:
            return "vcs-tracked-content"
    return None


def run_git(repo: Path, *arguments: str) -> subprocess.CompletedProcess[str]:
    git = shutil.which("git")
    if not git:
        raise HygieneError("git-not-found")
    environment = os.environ.copy()
    environment["GIT_OPTIONAL_LOCKS"] = "0"
    return subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [git, "-C", str(repo), *arguments],
        capture_output=True,
        text=True,
        timeout=SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
        check=False,
        env=environment,
    )


def github_remote_repository(url: str) -> tuple[str, str] | None:
    match = GITHUB_REMOTE_RE.fullmatch(url.strip())
    if match is None:
        return None
    repository = match.group("repo")
    if repository.casefold().endswith(".git"):
        repository = repository[:-4]
    if not repository:
        return None
    return match.group("owner"), repository


def verify_github_remote_head(
    repo: Path, remote: str, sha: str
) -> tuple[bool, dict[str, str]]:
    remote_url = run_git(repo, "config", "--get", f"remote.{remote}.url")
    if remote_url.returncode != 0 or not remote_url.stdout.strip():
        return False, {"sha": sha, "error": "remote-url-unverified"}
    coordinates = github_remote_repository(remote_url.stdout.strip())
    if coordinates is None:
        return False, {"sha": sha, "error": "remote-provider-unsupported"}
    gh = shutil.which("gh")
    if not gh:
        return False, {"sha": sha, "error": "gh-not-found"}
    owner, repository = coordinates
    try:
        checked = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            [
                gh,
                "api",
                "--method",
                "GET",
                f"repos/{owner}/{repository}/commits/{sha}",
                "--jq",
                ".sha",
            ],
            capture_output=True,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        return False, {"sha": sha, "error": f"provider-query-failed: {exc}"}
    confirmed = (
        checked.returncode == 0 and checked.stdout.strip().casefold() == sha.casefold()
    )
    detail = {
        "sha": sha,
        "remote": remote,
        "repository": f"{owner}/{repository}",
    }
    if not confirmed:
        detail["error"] = "remote-head-unconfirmed"
    return confirmed, detail


def local_head_shas(repo: Path) -> tuple[list[dict[str, str]], str | None]:
    branches = run_git(
        repo, "for-each-ref", "--format=%(refname:short)%09%(objectname)", "refs/heads"
    )
    if branches.returncode != 0:
        return [], "local-heads-unverified"
    heads: list[dict[str, str]] = []
    for line in branches.stdout.splitlines():
        try:
            name, sha = line.split("\t", 1)
        except ValueError:
            return [], "local-heads-unverified"
        if not GIT_SHA_RE.fullmatch(sha):
            return [], "local-heads-unverified"
        heads.append({"name": name, "sha": sha.casefold()})
    symbolic = run_git(repo, "symbolic-ref", "-q", "HEAD")
    if symbolic.returncode not in {0, 1}:
        return [], "local-heads-unverified"
    if symbolic.returncode == 1:
        detached = run_git(repo, "rev-parse", "--verify", "HEAD^{commit}")
        sha = detached.stdout.strip()
        if detached.returncode != 0 or not GIT_SHA_RE.fullmatch(sha):
            return [], "local-heads-unverified"
        heads.append({"name": "HEAD", "sha": sha.casefold()})
    unique = {(item["name"], item["sha"]): item for item in heads}
    return sorted(unique.values(), key=lambda item: (item["name"], item["sha"])), None


def stash_shas(repo: Path) -> tuple[list[str], str | None]:
    stashes = run_git(repo, "stash", "list", "--format=%H")
    if stashes.returncode != 0:
        return [], "stashes-unverified"
    result = [value.casefold() for value in stashes.stdout.splitlines() if value]
    if not all(GIT_SHA_RE.fullmatch(value) for value in result):
        return [], "stashes-unverified"
    return result, None


def verify_stash_copy(
    source_candidate: Path,
    copy_value: str,
    approved_paths: list[Path],
    source_common_dir: Path,
) -> tuple[Path | None, set[str], str | None]:
    copy_input = Path(copy_value).expanduser().absolute()
    if has_linkish_component(copy_input):
        return None, set(), "stash-copy-link-or-reparse"
    try:
        copy = copy_input.resolve(strict=True)
    except OSError:
        return None, set(), "stash-copy-unreadable"
    if (
        not copy.is_dir()
        or is_within(copy, source_candidate)
        or any(is_within(copy, approved) for approved in approved_paths)
    ):
        return None, set(), "stash-copy-not-independent"
    top = run_git(copy, "rev-parse", "--show-toplevel")
    if top.returncode != 0 or not top.stdout.strip():
        return None, set(), "stash-copy-not-a-worktree"
    try:
        top_path = Path(top.stdout.strip()).resolve(strict=True)
    except OSError:
        return None, set(), "stash-copy-unreadable"
    if top_path != copy:
        return None, set(), "stash-copy-root-mismatch"
    common = run_git(copy, "rev-parse", "--path-format=absolute", "--git-common-dir")
    if common.returncode != 0 or not common.stdout.strip():
        return None, set(), "stash-copy-unreadable"
    try:
        copy_common = Path(common.stdout.strip()).resolve(strict=True)
    except OSError:
        return None, set(), "stash-copy-unreadable"
    if (
        copy_common == source_common_dir
        or is_within(copy_common, source_common_dir)
        or is_within(source_common_dir, copy_common)
        or is_within(copy_common, source_candidate)
    ):
        return None, set(), "stash-copy-not-independent"
    stashes, error = stash_shas(copy)
    return copy, set(stashes), error


def checkout_repository_paths(current_paths: set[str], target: Path) -> set[Path]:
    repositories: set[Path] = set()
    for relative in current_paths:
        pure = PurePosixPath(relative)
        if pure.name.casefold() != GIT_METADATA_NAME:
            continue
        repository_relative = pure.parent
        if str(repository_relative) == ".":
            continue
        repositories.add(
            target.joinpath(*repository_relative.parts).resolve(strict=False)
        )
    return repositories
