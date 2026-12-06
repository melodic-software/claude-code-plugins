"""Unified diff parsing, net-change equivalence, and base-merge carry checks."""

from __future__ import annotations

import importlib
import re
import sys
from collections.abc import Collection
from dataclasses import dataclass
from types import ModuleType
from typing import Any


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


def same_net_change(decided: Any, current: Any, diffs: Any = None) -> bool:
    """Whether two compare answers (base...head) show the same net change of
    the pull request: the same filenames, each with the same status,
    previous_filename and patch. A list of 300 files or more (the compare
    API's cap), a file with no patch, a filename listed twice, or an answer
    with no file list is not the same (merge-holds.mjs `sameNetChange`). The
    compare API reports no file mode, so a change that only flips a file's
    mode reads as the same: a known residual a merge can carry. `diffs`, the
    two compares' diff texts read when either listing caps (`needs_diff`),
    decide in their place, file modes included, at any file count."""

    def net(files: Any, capped: bool) -> dict[str, tuple[Any, ...]] | None:
        if not _p().is_json_array(files) or (
            capped and len(files) >= _p().COMPARE_FILES
        ):
            return None
        by_name: dict[str, tuple[Any, ...]] = {}
        for f in files:
            f = _p().json_object(f)
            name, patch = f.get("filename"), f.get("patch")
            if (
                not isinstance(name, str)
                or not isinstance(patch, str)
                or name in by_name
            ):
                return None
            by_name[name] = (
                f.get("status"),
                f.get("previous_filename"),
                patch,
                f.get("modes"),
            )
        return by_name

    if _p().is_json_array(diffs) and len(diffs) == 2:
        parsed = [_p().diff_files(text) for text in diffs]
        if not _p().diff_covers(decided, parsed[0]) or not _p().diff_covers(
            current, parsed[1]
        ):
            return False
        then, now = (net(files, False) for files in parsed)
    else:
        then = net(_p().json_object(decided).get("files"), True)
        now = net(_p().json_object(current).get("files"), True)
    return then is not None and now is not None and then == now


def diff_covers(compare: Any, files: Any) -> bool:
    """Whether diff files `files` name at least as many files as the compare
    answer lists, and every listed file with its previous_filename
    (merge-holds.mjs `diffCovers`)."""
    listed = _p().json_object(compare).get("files")
    if (
        not _p().is_json_array(files)
        or not _p().is_json_array(listed)
        or len(files) < len(listed)
    ):
        return False
    by_name = {f.get("filename"): f for f in files}
    return all(
        (name := _p().json_object(f).get("filename")) in by_name
        and _p().json_object(f).get("previous_filename")
        == by_name[name].get("previous_filename")
        for f in listed
    )


# https://docs.github.com/en/rest/commits/commits#compare-two-commits
COMPARE_FILES = 300


def needs_diff(compare: Any) -> bool:
    """Whether a compare answer's file list stops short of what
    `same_net_change` needs: at the 300-file cap, or with a file the listing
    gives no patch (merge-holds.mjs `needsDiff`)."""
    files = _p().json_object(compare).get("files")
    return _p().is_json_array(files) and (
        len(files) >= _p().COMPARE_FILES
        or any(not isinstance(_p().json_object(f).get("patch"), str) for f in files)
    )


_DIFF_HEADER = re.compile(
    r"(old mode|new mode|new file mode|deleted file mode|rename from|rename to"
    r"|copy from|copy to|similarity index|dissimilarity index|index|---|\+\+\+"
    r"|Binary files|GIT binary patch)(?: (.*))?"
)


def _apply_diff_side(key: str, value: str | None, sides: dict[str, str]) -> bool:
    path = value.removesuffix("\t") if value and " " in value else value
    prefix = "a/" if key == "---" else "b/"
    if path != "/dev/null" and not (path or "").startswith(prefix):
        return False
    if path and path != "/dev/null":
        sides["old" if key == "---" else "new"] = path[2:]
    return True


def _apply_diff_header(
    line: str, file: dict[str, Any], sides: dict[str, str]
) -> str | None:
    """Apply one unified-diff header line; return 'ok', 'binary', or None on error."""
    found = _p()._DIFF_HEADER.fullmatch(line)
    if found is None:
        return None
    key, value = found[1], found[2]
    if key.endswith("mode"):
        file["modes"].append(line)
    if key == "new file mode":
        file["status"] = "added"
    elif key == "deleted file mode":
        file["status"] = "removed"
    elif key.startswith(("rename ", "copy ")):
        if not value or value.startswith('"'):
            return None
        file["status"] = "renamed" if key.startswith("rename") else "copied"
        sides["from" if key.endswith("from") else "to"] = value
    elif key in ("---", "+++"):
        if not _apply_diff_side(key, value, sides):
            return None
    elif key in ("Binary files", "GIT binary patch"):
        return "binary"
    return "ok"


def _parse_diff_section(names: str, rest: list[str]) -> dict[str, Any] | None:
    file: dict[str, Any] = {"status": "modified", "modes": []}
    sides: dict[str, str] = {}
    binary = False
    at = 0
    while at < len(rest) and not rest[at].startswith("@@"):
        outcome = _apply_diff_header(rest[at], file, sides)
        at += 1
        if outcome is None:
            return None
        if outcome == "binary":
            binary = True
            break
    half = (len(names) - 5) // 2
    same = names[2 : 2 + half]
    symmetric = (
        same if names == f"a/{same} b/{same}" and not same.startswith('"') else None
    )
    filename = next(
        (
            n
            for n in (sides.get("to"), sides.get("new"), sides.get("old"), symmetric)
            if n is not None
        ),
        None,
    )
    if filename is None:
        return None
    file["filename"] = filename
    if "from" in sides:
        file["previous_filename"] = sides["from"]
    hunks = [] if binary else rest[at:]
    if not binary:
        file["patch"] = "\n".join(hunks)
    if not hunks and file["status"] == "modified" and file["modes"]:
        file["status"] = "changed"
    return file


def diff_files(text: Any) -> list[dict[str, Any]] | None:
    """The files of a unified diff as the compare API's
    application/vnd.github.diff media type answers it, in the shape of the
    compare's file list: {filename, status, previous_filename, patch, modes}
    per `diff --git` section, `patch` its hunks (empty for a rename or mode
    change alone, absent for a binary file, whose change the text does not
    show) and `modes` its mode lines, which the listing does not report. None for
    anything else: text before the first section, a header line it does not
    know, a quoted path (git quotes unusual names), or a section it cannot
    name (merge-holds.mjs `diffFiles`)."""
    if not isinstance(text, str):
        return None
    lines = text.split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    sections: list[list[str]] = []
    for line in lines:
        if line.startswith("diff --git "):
            sections.append([line[len("diff --git ") :]])
        elif sections:
            sections[-1].append(line)
        else:
            return None
    files: list[dict[str, Any]] = []
    for names, *rest in sections:
        parsed = _parse_diff_section(names, rest)
        if parsed is None:
            return None
        files.append(parsed)
    return files


def _listed_commits(compare: Any) -> list[Any] | None:
    """A compare answer's commits, or None when the list is not read whole
    (shorter than total_commits, the compare API's 250) (merge-holds.mjs
    `listedCommits`)."""
    compare = _p().json_object(compare)
    commits, total = compare.get("commits"), compare.get("total_commits")
    if (
        not _p().is_json_array(commits)
        or type(total) is not int
        or total != len(commits)
    ):
        return None
    return commits


def _new_commits(then: Any, now: Any) -> list[Any] | None:
    """The commits a compare answer `now` (base...H') lists beyond `then`
    (base...H), or None when either list is not read whole (merge-holds.mjs
    `newCommits`)."""
    before, after = _p()._listed_commits(then), _p()._listed_commits(now)
    if before is None or after is None:
        return None
    old = {_p().json_object(c).get("sha") for c in before}
    return [c for c in after if _p().json_object(c).get("sha") not in old]


def _parent_shas(commit: Any) -> list[Any] | None:
    parents = _p().json_object(commit).get("parents")
    if not _p().is_json_array(parents):
        return None
    return [_p().json_object(p).get("sha") for p in parents]


def merged_parents(then: Any, now: Any) -> list[str]:
    """The parents other than the first of each commit `now` lists beyond
    `then`, the ones a base merge must take from the base; a parent that is
    not a 40-hex sha is left out (merge-holds.mjs `mergedParents`)."""
    found: list[str] = []
    for commit in _p()._new_commits(then, now) or ():
        for sha in (_p()._parent_shas(commit) or [])[1:]:
            if isinstance(sha, str) and _p().SHA_RE.fullmatch(sha) and sha not in found:
                found.append(sha)
    return found


def base_merges_only(
    then: Any, now: Any, start: str, in_base: Collection[str] = frozenset()
) -> bool:
    """Whether every commit a compare answer `now` (base...H') lists beyond
    `then` (base...H) is a merge whose every parent but the first is in
    `in_base` (the parents the base holds, read by `base_parents`), with
    `start` (H) among `now`'s commits, so H' descends from H by merges of the
    base alone. A non-merge commit, a merge of another branch, a force push
    that drops H, or a list not read whole carries nothing
    (merge-holds.mjs `baseMergesOnly`)."""
    added = _p()._new_commits(then, now)
    if added is None:
        return False
    if not any(
        _p().json_object(c).get("sha") == start
        for c in _p().json_object(now)["commits"]
    ):
        return False
    for commit in added:
        parents = _p()._parent_shas(commit)
        if parents is None or len(parents) < 2:
            return False
        if not all(sha in in_base for sha in parents[1:]):
            return False
    return True


@dataclass(frozen=True)
class _BaseMergeCarryRequest:
    then: Any
    now: Any
    start: str
    in_base: Collection[str] = frozenset()
    diffs: Any = None
    changed: Any = None


def base_merge_carry(*args: Any, **kwargs: Any) -> bool:
    """The one base-merge carry (merge-holds.mjs `baseMergeCarry`): whether
    what was decided at head `start` covers the head `now` was read at, from
    the compares base...start (`then`) and base...head (`now`) against the
    base's tip commit and the merged parents the base holds (`in_base`, from
    `base_parents`): every commit since is a merge of the base
    (`base_merges_only`) and the net change is the same over every file
    (`same_net_change`, with `diffs` when a listing caps), so a merge that
    writes any change of its own carries nothing."""
    req = _BaseMergeCarryRequest(*args, **kwargs)
    head = (
        _p().diff_files(req.diffs[1])
        if _p().is_json_array(req.diffs) and len(req.diffs) == 2
        else None
    )
    whole = req.diffs is None or (
        head is not None and type(req.changed) is int and len(head) == req.changed
    )
    return (
        whole
        and _p().base_merges_only(req.then, req.now, req.start, req.in_base)
        and _p().same_net_change(req.then, req.now, req.diffs)
    )


def exact_base_carry(
    merges: Any, based: Any, trees: Any = None, diffs: Any = None
) -> bool:
    """Whether the merges brought exactly the base's changes (the owner's
    decision of 2026-10-28, part b; merge-holds.mjs `exactBaseCarry`):
    `merges` is the compare H...H', what the merges brought into the approved
    head, and `based` the compare M...M' between the merge bases of H and of
    H' with the base's tip. H' must be ahead of H and M' of (or at) M, each
    commit list read whole, and the two file lists the same file for file
    (`same_net_change`, on the two ranges' `diffs` when a listing caps, the
    files of the merges' diff then checked for modes). A file the merges
    changed beyond the base, or a base change they dropped, carries nothing.
    This assumes GitHub omits no file from a compare's list of fewer than 300
    files; nothing here reads a second listing to check that. The compare API
    reports no file mode, so `trees` ([H' tree, M' tree], recursive git/trees
    answers) decide it (`_same_modes`)."""

    def forward(compare: Any, statuses: tuple[str, ...]) -> bool:
        compare = _p().json_object(compare)
        behind = compare.get("behind_by")
        return (
            compare.get("status") in statuses
            and type(behind) is int
            and behind == 0
            and _p()._listed_commits(compare) is not None
        )

    return (
        forward(merges, ("ahead",))
        and forward(based, ("ahead", "identical"))
        and _p().same_net_change(merges, based, diffs)
        and _p()._same_modes(
            merges if diffs is None else {"files": _p().diff_files(diffs[0])}, trees
        )
    )


def _same_modes(merges: Any, trees: Any) -> bool:
    """Whether each file the compare `merges` lists has one mode at both
    trees of `trees` (two recursive git/trees answers, read whole: `truncated`
    false): present in both at one mode, or, for a removed file and a renamed
    file's old path, in neither (merge-holds.mjs `sameModes`)."""

    def modes(tree: Any) -> dict[str, str] | None:
        tree = _p().json_object(tree)
        entries = tree.get("tree")
        if tree.get("truncated") is not False or not _p().is_json_array(entries):
            return None
        found: dict[str, str] = {}
        for entry in entries:
            entry = _p().json_object(entry)
            path, mode = entry.get("path"), entry.get("mode")
            if (
                isinstance(path, str)
                and isinstance(mode, str)
                and entry.get("type") != "tree"
            ):
                found[path] = mode
        return found

    files = _p().json_object(merges).get("files")
    if (
        not _p().is_json_array(trees)
        or len(trees) != 2
        or not _p().is_json_array(files)
    ):
        return False
    head, base = modes(trees[0]), modes(trees[1])
    if head is None or base is None:
        return False
    for f in files:
        f = _p().json_object(f)
        name, status, previous = (
            f.get("filename"),
            f.get("status"),
            f.get("previous_filename"),
        )
        gone = ([name] if status == "removed" else []) + (
            [previous] if isinstance(previous, str) else []
        )
        kept = [] if status == "removed" else [name]
        if any(p in head or p in base for p in gone):
            return False
        if any(p not in head or head[p] != base.get(p) for p in kept):
            return False
    return True


__all__ = (
    "same_net_change",
    "diff_covers",
    "COMPARE_FILES",
    "needs_diff",
    "_DIFF_HEADER",
    "diff_files",
    "_listed_commits",
    "_new_commits",
    "_parent_shas",
    "merged_parents",
    "base_merges_only",
    "base_merge_carry",
    "exact_base_carry",
    "_same_modes",
)
