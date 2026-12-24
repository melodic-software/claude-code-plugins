#!/usr/bin/env python3

from __future__ import annotations

import argparse
import contextlib
import json
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path

import babysit_lease as leases
from babysit_gh import parse_repo_number
from babysit_state import resolve_state_dir, state_lock
from babysit_util import CommandOptions, configure_stdio, run_command

WORKTREE_RE = re.compile(r"^(?P<owner>.+?)__(?P<repo>.+?)__pr-(?P<number>\d+)$")
ALLOWED_EXECUTABLES = ("git", "gh")
UNRECOGNIZED_REASON = "directory name does not match <owner>__<repo>__pr-<number>"
NOT_A_WORKTREE_MARKERS = ("not a git repository", "invalid gitfile format")
C_LOCALE_ENV = {"LC_ALL": "C", "LANGUAGE": ""}


@dataclass
class Worktree:
    path: Path
    owner: str
    repo: str
    number: int

    @property
    def full_repo(self) -> str:
        return f"{self.owner}/{self.repo}"

    @property
    def key(self) -> str:
        return f"{self.full_repo}#{self.number}"


@dataclass
class UnrecognizedWorktree:
    path: Path
    reason: str


def run(
    argv: list[str],
    *,
    check: bool = True,
    env_overrides: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    return run_command(
        argv,
        CommandOptions(
            allowed_executables=ALLOWED_EXECUTABLES,
            check=check,
            env_overrides=env_overrides,
        ),
    )


def resolve_root(value: str | None) -> Path:
    if value is None or not str(value).strip():
        raise ValueError("--root is required and must not be empty")
    path = Path(str(value)).expanduser()
    resolved = path.resolve()
    if resolved.parent == resolved:
        raise ValueError(f"--root must not be a filesystem root: {value}")
    return path


def repo_path(worktree_path: Path) -> Path:
    proc = run(["git", "-C", str(worktree_path), "rev-parse", "--git-common-dir"])
    common = Path(proc.stdout.strip())
    if not common.is_absolute():
        common = worktree_path / common
    common = common.resolve()
    return common.parent if common.name == ".git" else common


def iter_worktrees(root: Path) -> list[Worktree | UnrecognizedWorktree]:
    if not root.exists():
        return []
    found: list[Worktree | UnrecognizedWorktree] = []
    for child in sorted(root.iterdir()):
        if not child.is_dir():
            continue
        match = WORKTREE_RE.match(child.name)
        if not match:
            found.append(UnrecognizedWorktree(path=child, reason=UNRECOGNIZED_REASON))
            continue
        found.append(
            Worktree(
                path=child,
                owner=match.group("owner"),
                repo=match.group("repo"),
                number=int(match.group("number")),
            )
        )
    return found


def git_status(path: Path) -> list[str]:
    proc = run(["git", "-C", str(path), "status", "--short", "--branch"])
    return [line for line in proc.stdout.splitlines() if line.strip()]


def is_dirty(status: list[str]) -> bool:
    return any(not line.startswith("## ") for line in status)


def worktree_toplevel(path: Path) -> Path | None:
    try:
        proc = run(
            ["git", "-C", str(path), "rev-parse", "--show-toplevel"],
            env_overrides=C_LOCALE_ENV,
        )
    except RuntimeError as exc:
        if is_missing_repo_error(exc):
            return None
        raise
    text = proc.stdout.strip()
    return Path(text).resolve() if text else None


def is_orphaned_entry(path: Path) -> bool:
    toplevel = worktree_toplevel(path)
    return toplevel is None or toplevel != path.resolve()


def is_missing_repo_error(exc: Exception) -> bool:
    text = str(exc).lower()
    return any(marker in text for marker in NOT_A_WORKTREE_MARKERS)


def attempt_directory_removal(path: Path) -> bool:
    if not path.exists():
        return True
    with contextlib.suppress(OSError):
        shutil.rmtree(path)
    return not path.exists()


def remove_empty_orphan_directory(path: Path, root: Path) -> bool:
    if not path.exists():
        return True
    resolved = path.resolve()
    if root.resolve() not in resolved.parents:
        return False
    pointer: Path | None = None
    saved: bytes | None = None
    removed = False
    try:
        children = list(path.iterdir())
        candidate = children[0] if len(children) == 1 else None
        if candidate is not None and candidate.name == ".git" and candidate.is_file():
            pointer = candidate
            saved = pointer.read_bytes()
            pointer.unlink()
            children = list(path.iterdir())
        if not children:
            path.rmdir()
            removed = True
    except OSError:
        pass
    finally:
        if not removed and pointer is not None and saved is not None:
            try:
                if not pointer.exists():
                    pointer.write_bytes(saved)
            except OSError:
                pass
    return not path.exists()


def registered_repo_from_gitdir_pointer(path: Path) -> Path | None:
    pointer = path / ".git"
    try:
        if not pointer.is_file():
            return None
        text = pointer.read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return None
    prefix = "gitdir:"
    if not text.lower().startswith(prefix):
        return None
    recorded = Path(text[len(prefix) :].strip())
    if not recorded.is_absolute():
        recorded = (path / recorded).resolve()
    for parent in recorded.parents:
        if parent.name == "worktrees":
            common = parent.parent
            return common.parent if common.name == ".git" else common
    return None


def prune_repo_worktree_records(repo: Path, worktree_path: Path) -> str:
    if worktree_path.exists():
        return "skipped"
    try:
        run(
            [
                "git",
                "-C",
                str(repo),
                "worktree",
                "remove",
                str(worktree_path.resolve()),
            ],
            check=False,
        )
        listed = run(["git", "-C", str(repo), "worktree", "list", "--porcelain"])
    except (RuntimeError, OSError):
        return "failed"
    target = worktree_path.resolve()
    for line in listed.stdout.splitlines():
        if not line.startswith("worktree "):
            continue
        recorded = Path(line[len("worktree ") :].strip())
        if recorded.resolve() == target:
            return "failed"
    return "pruned"


def pr_state(worktree: Worktree) -> dict[str, str]:
    proc = run(
        [
            "gh",
            "pr",
            "view",
            str(worktree.number),
            "--repo",
            worktree.full_repo,
            "--json",
            "state,headRefOid,headRefName,url",
        ]
    )
    data = json.loads(proc.stdout)
    state = str(data.get("state") or "").upper()
    if state not in {"OPEN", "CLOSED", "MERGED"}:
        raise RuntimeError(
            f"unexpected PR state {state or 'MISSING'} for {worktree.key}"
        )
    return {
        "state": state,
        "headRefOid": str(data.get("headRefOid") or ""),
        "headRefName": str(data.get("headRefName") or ""),
        "url": str(data.get("url") or ""),
    }


def remove_worktree(worktree: Worktree, root: Path) -> dict[str, object]:
    main_repo = repo_path(worktree.path)
    if not main_repo.exists():
        raise RuntimeError(f"main repo missing for {worktree.key}: {main_repo}")
    resolved = worktree.path.resolve()
    if root.resolve() not in resolved.parents:
        raise RuntimeError(
            f"refusing to remove worktree outside babysit root: {resolved}"
        )
    run(["git", "-C", str(main_repo), "worktree", "remove", str(worktree.path)])
    removed = attempt_directory_removal(worktree.path)
    return {"residual_directory": not removed}


def drop_orphaned_worktree(
    worktree: Worktree, lease_path: Path, root: Path, *, preserve_lease: bool
) -> dict[str, object]:
    info: dict[str, object] = {"lease_dropped": False}
    if not preserve_lease and lease_path.exists():
        lease_path.unlink(missing_ok=True)
        info["lease_dropped"] = True
    registered_repo = registered_repo_from_gitdir_pointer(worktree.path)
    removed = remove_empty_orphan_directory(worktree.path, root)
    info["directory_removed"] = removed
    info["registration_pruned"] = orphan_registration_state(
        registered_repo, worktree.path, directory_removed=removed
    )
    return info


def orphan_registration_state(
    registered_repo: Path | None, worktree_path: Path, *, directory_removed: bool
) -> str:
    if not directory_removed:
        return "skipped"
    if registered_repo is None:
        return "unresolved"
    return prune_repo_worktree_records(registered_repo, worktree_path)


def active_worker_lease(lease_path: Path) -> dict[str, object] | None:
    current = leases.load_lease(lease_path)
    if not current or leases.lease_expiry(current) <= datetime.now(UTC):
        return None
    return current


def _handle_orphaned_worktree(
    worktree: Worktree,
    lease_path: Path,
    root: Path,
    active_lease: dict[str, object] | None,
    apply: bool,
) -> dict[str, object]:
    row: dict[str, object] = {"action": "drop_orphan"}
    if not apply:
        row["dropped"] = False
        return row
    orphan_info = drop_orphaned_worktree(
        worktree, lease_path, root, preserve_lease=active_lease is not None
    )
    row.update(orphan_info)
    registration = orphan_info["registration_pruned"]
    row["dropped"] = bool(orphan_info["directory_removed"])
    if not row["dropped"]:
        row["residual_directory"] = True
        print(
            "WARNING: orphaned worktree directory is not empty and was left in place "
            f"for {worktree.key} (inspect and clear it by hand): {worktree.path}",
            file=sys.stderr,
        )
    elif registration != "pruned":
        row["stale_registration"] = True
        print(
            f"WARNING: removed the orphaned directory for {worktree.key}, but its "
            f"owning repository's worktree record was not cleared ({registration})"
            " -- a replacement worktree at that path can still fail as 'missing "
            "but already registered'. Run `git worktree prune` in the checkout for "
            f"{worktree.full_repo}: {worktree.path}",
            file=sys.stderr,
        )
    return row


def _process_worktree(
    worktree: Worktree, root: Path, state_dir: Path, args: argparse.Namespace
) -> tuple[dict[str, object], int]:
    row: dict[str, object] = {"key": worktree.key, "path": str(worktree.path)}
    try:
        lease_path = leases.lease_path(state_dir, "worker", worktree.key)
        with state_lock(lease_path):
            active_lease = active_worker_lease(lease_path)
            if args.lease_token and not active_lease:
                raise RuntimeError(
                    f"no unexpired worker lease exists for {worktree.key}"
                )
            if active_lease and active_lease.get("token") != args.lease_token:
                row["action"] = "keep_leased"
                row["lease_run_id"] = active_lease.get("run_id") or ""
                row["lease_expires_at"] = active_lease.get("expires_at") or ""
                return row, 0
            if is_orphaned_entry(worktree.path):
                row.update(
                    _handle_orphaned_worktree(
                        worktree, lease_path, root, active_lease, args.apply
                    )
                )
                return row, 0
            status = git_status(worktree.path)
            row["status"] = status
            if is_dirty(status):
                row["action"] = "keep_dirty"
                return row, 0
            state = pr_state(worktree)
            row.update(state)
            eligible = state["state"] in {"CLOSED", "MERGED"} or (
                state["state"] == "OPEN" and args.prune_open_clean
            )
            row["action"] = "remove" if eligible else "keep_open"
            if eligible and args.apply:
                removal_info = remove_worktree(worktree, root)
                row["removed"] = True
                row.update(removal_info)
                if removal_info.get("residual_directory"):
                    print(
                        "WARNING: worktree directory survived removal "
                        f"for {worktree.key} (likely a file lock): "
                        f"{worktree.path}",
                        file=sys.stderr,
                    )
            else:
                row["removed"] = False
    except Exception as exc:
        row["action"] = "error"
        row["error"] = str(exc)
        return row, 1
    return row, 0


def main() -> int:
    configure_stdio()
    parser = argparse.ArgumentParser(
        description="Prune babysit-prs Git worktrees.", allow_abbrev=False
    )
    parser.add_argument(
        "--root",
        required=True,
        help="babysit-prs worktree root (required; no default or environment fallback)",
    )
    parser.add_argument("--pr", help="limit cleanup to one owner/repo#number")
    parser.add_argument(
        "--state-dir",
        required=True,
        help=(
            "Durable state directory for worker leases. Required: state-dir "
            "resolution is flag-only, with no environment fallback."
        ),
    )
    parser.add_argument(
        "--lease-token",
        help="worker token authorizing cleanup of the matching --pr worktree",
    )
    parser.add_argument(
        "--apply", action="store_true", help="remove eligible clean worktrees"
    )
    parser.add_argument(
        "--prune-open-clean",
        action="store_true",
        help="also remove clean worktrees for open PRs after worker tasks finish",
    )
    args = parser.parse_args()

    if args.lease_token and not args.pr:
        parser.error("--lease-token requires --pr")
    if args.prune_open_clean and not args.pr:
        parser.error("--prune-open-clean requires --pr")
    if args.prune_open_clean and not args.lease_token:
        parser.error("--prune-open-clean requires --lease-token")

    try:
        root = resolve_root(args.root)
        state_dir = resolve_state_dir(args.state_dir)
        target_key = ""
        if args.pr:
            repo, number = parse_repo_number(args.pr)
            target_key = f"{repo}#{number}"
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

    rows: list[dict[str, object]] = []
    exit_code = 0
    for entry in iter_worktrees(root):
        if isinstance(entry, UnrecognizedWorktree):
            rows.append(
                {
                    "path": str(entry.path),
                    "action": "unrecognized",
                    "reason": entry.reason,
                    "removed": False,
                }
            )
            continue
        if target_key and entry.key.casefold() != target_key:
            continue
        row, code = _process_worktree(entry, root, state_dir, args)
        exit_code = max(exit_code, code)
        rows.append(row)

    print(
        json.dumps(
            {
                "root": str(root),
                "target_pr": target_key,
                "apply": args.apply,
                "worktrees": rows,
            },
            indent=2,
        )
    )
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
