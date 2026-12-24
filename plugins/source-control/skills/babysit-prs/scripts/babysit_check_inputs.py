from __future__ import annotations

import posixpath
import re
from collections.abc import Iterable, Sequence
from pathlib import Path
from typing import Any

import babysit_merge_policy as merge_policy
from babysit_util import CommandOptions, run_command

SHA_RE = re.compile(r"[0-9a-f]{40}")
BRANCH_RE = re.compile(r"[A-Za-z0-9._/-]+")
FETCH_TIMEOUT_SECONDS = 60.0
REGISTRY = "scripts/plugin-bundles.txt"
REGISTRY_DIR = "scripts/plugin-bundles.d"
LEGACY_REGISTRY = "scripts/shared-copies.txt"
PARTS = "scripts/plugin-bundle-parts.txt"
LEGACY_PARTS = "scripts/shared-copy-parts.txt"
REGISTRIES = (REGISTRY, LEGACY_REGISTRY)
PART_REGISTRIES = (PARTS, LEGACY_PARTS)
SCOPED_INPUTS = frozenset({REGISTRY, LEGACY_REGISTRY, PARTS, LEGACY_PARTS})


def _is_scoped_input(path: str) -> bool:
    if path in SCOPED_INPUTS:
        return True
    prefix = f"{REGISTRY_DIR}/"
    return (
        path.startswith(prefix)
        and path.endswith(".txt")
        and "/" not in path[len(prefix) :]
    )


def _registry_paths_at(root: Path, rev: str) -> tuple[str, ...]:
    paths: list[str] = list(REGISTRIES)
    tree_out = _git(root, "ls-tree", "-r", "--name-only", rev, "--", REGISTRY_DIR) or ""
    prefix = f"{REGISTRY_DIR}/"
    paths.extend(
        entry
        for entry in sorted(tree_out.splitlines())
        if entry.startswith(prefix)
        and entry.endswith(".txt")
        and "/" not in entry[len(prefix) :]
    )
    return tuple(paths)


def _git(root: Path, *args: str) -> str | None:
    return merge_policy._git(root, *args)


def _rows(text: str) -> set[tuple[str, str]]:
    rows: set[tuple[str, str]] = set()
    for line in text.splitlines():
        fields = line.split("#", 1)[0].split()
        if len(fields) == 2:
            rows.add((fields[0], fields[1]))
    return rows


def _diff_names(
    root: Path, old: str, new: str, pathspecs: Iterable[str]
) -> list[str] | None:
    out = _git(
        root, "diff", "--name-only", "--no-renames", "-z", old, new, "--",
        *pathspecs,
    )  # fmt: skip
    return None if out is None else sorted(p for p in out.split("\0") if p)


def _full_history_clone(roots: Iterable[Path], tip_ref: str) -> tuple[Path, str] | None:
    for checkout in roots:
        root = merge_policy._full_history_root(checkout)
        if root is None:
            continue
        tip = (
            _git(root, "rev-parse", "--verify", "--quiet", f"{tip_ref}^{{commit}}")
            or ""
        ).strip()
        if SHA_RE.fullmatch(tip):
            return root, tip
    return None


def _has_commit(root: Path, sha: str) -> bool:
    return _git(root, "cat-file", "-e", f"{sha}^{{commit}}") is not None


def _fetch_commit(root: Path, sha: str) -> bool:
    try:
        proc = run_command(
            [
                "git",
                "-C",
                str(root),
                "fetch",
                "--quiet",
                "--no-tags",
                "--no-write-fetch-head",
                "--no-recurse-submodules",
                "origin",
                sha,
            ],
            CommandOptions(
                allowed_executables=("git",),
                check=False,
                timeout_seconds=FETCH_TIMEOUT_SECONDS,
            ),
        )
    except (RuntimeError, ValueError, OSError):
        return False
    return proc.returncode == 0 and _has_commit(root, sha)


def _matches_at(root: Path, rev: str, path: str, pathspecs: Sequence[str]) -> bool:
    empty = (_git(root, "hash-object", "-t", "tree", "/dev/null") or "").strip()
    if not empty:
        return False
    names = _diff_names(root, empty, rev, pathspecs)
    return names is not None and path in names


def _blob(root: Path, rev: str, path: str) -> str:
    return _git(root, "cat-file", "blob", f"{rev}:{path}") or ""


def _pairs_at(root: Path, rev: str) -> set[tuple[str, str]]:
    pairs: set[tuple[str, str]] = set()
    for reg in _registry_paths_at(root, rev):
        pairs |= _rows(_blob(root, rev, reg))
    parts: set[tuple[str, str]] = set()
    for part_file in PART_REGISTRIES:
        parts |= _rows(_blob(root, rev, part_file))
    return pairs | {
        (part, posixpath.join(posixpath.dirname(copy), posixpath.basename(part)))
        for canonical, copy in pairs
        for owner, part in parts
        if owner == canonical
    }


def _carried_sources(
    root: Path, base: str, head: str, tip: str, touched: set[str]
) -> list[str] | None:
    added = (
        _pairs_at(root, head) - _pairs_at(root, base)
        if any(_is_scoped_input(p) for p in touched)
        else set()
    )
    carried = {src for src, _ in added} | {
        src for src, copy in _pairs_at(root, tip) if {src, copy} & touched
    }
    return _diff_names(root, base, tip, carried) if carried else []


def _resolve_merge_base(
    head: str, branch: str, roots: Iterable[Path] | None
) -> tuple[Path, str, str] | dict[str, Any]:
    if not SHA_RE.fullmatch(head) or not BRANCH_RE.fullmatch(branch):
        return {"state": "unknown", "reason": "the head or base is not a plain name"}
    found = _full_history_clone(
        merge_policy._history_checkouts() if roots is None else roots,
        f"refs/remotes/origin/{branch}",
    )
    if found is None:
        return {
            "state": "unknown",
            "reason": f"no full-history clone of origin/{branch}",
        }
    root, tip = found
    if not _has_commit(root, head) and not _fetch_commit(root, head):
        return {"state": "unknown", "reason": f"head {head} could not be fetched"}
    base = (_git(root, "merge-base", head, tip) or "").strip()
    if not SHA_RE.fullmatch(base):
        return {"state": "unknown", "reason": "no merge base with the base tip"}
    return root, base, tip


def changed_since_merge_base(
    paths: Sequence[str],
    head: str,
    branch: str,
    roots: Iterable[Path] | None = None,
    *,
    extra: Sequence[str] = (),
) -> dict[str, Any]:
    if not paths and not extra:
        return {"state": "off"}
    resolved = _resolve_merge_base(head, branch, roots)
    if isinstance(resolved, dict):
        return resolved
    root, base, tip = resolved

    def listed(pathspecs: Sequence[str]) -> list[str] | None:
        return _diff_names(root, base, tip, pathspecs) if pathspecs else []

    changed = listed(paths)
    if changed is None:
        return {"state": "unknown", "reason": "the base's changes could not be listed"}
    report: dict[str, Any] = {"mergeBase": base, "baseTip": tip}
    head_changed = listed(extra)
    if head_changed is None:
        report["headInputsError"] = (
            "the default branch head's check-inputs could not be listed"
        )
    else:
        changed = [*changed, *(p for p in head_changed if p not in changed)]
    scoped = [p for p in changed if _is_scoped_input(p)]
    tip_registries = _registry_paths_at(root, tip)
    registry = any(
        lists and any(_matches_at(root, tip, reg, lists) for reg in tip_registries)
        for lists in (paths, () if head_changed is None else extra)
    )
    touched: set[str] = set()
    if scoped or registry:
        own = _diff_names(root, base, head, ())
        if own is None:
            return {
                "state": "unknown",
                "reason": "the head's changes could not be listed",
            }
        touched = set(own)
    if scoped:
        registered = {path for pair in _pairs_at(root, tip) for path in pair}
        touched_scoped_or_registered = (touched & registered) or any(
            _is_scoped_input(p) for p in touched
        )
        skipped = [] if touched_scoped_or_registered else scoped
        changed = [p for p in changed if p not in skipped]
        report["notApplicable"] = skipped
    if registry:
        sources = _carried_sources(root, base, head, tip, touched)
        if sources is None:
            return {
                "state": "unknown",
                "reason": "the base's changes could not be listed",
            }
        if sources:
            report["regenerate"] = sources
            changed = sorted({*changed, *sources})
    report["changed"] = changed
    return {"state": "stale" if changed else "current", **report}
