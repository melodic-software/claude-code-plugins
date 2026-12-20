"""Approval carry, auto-dismissal checks, base-tip tracking, and compare helpers."""

from __future__ import annotations

import contextlib
import importlib
import os
import sys
import tempfile
from collections.abc import Callable, Collection, Iterator, Sequence
from dataclasses import dataclass, field
from types import ModuleType
from typing import Any

from babysit_util import CommandOptions
from diff_risk import Floor


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


def ungated_since(
    merges: Any,
    hold_paths: Sequence[str] | None,
    *,
    floor: Floor,
    diff: Any = None,
) -> bool:
    """Whether the compare start...H' `merges` touches no hold path and no
    file a hold path loads, old paths of renames included (merge-holds.mjs
    `ungatedSince`): `hold_paths`, the effective `floor` and CARRY_REFUSES.
    H' ahead with nothing behind, its commit list read whole, each file
    named; a listing at the compare API's 300 files is judged on the files of
    its `diff`, which must name every file the listing does."""
    compare = _p().json_object(merges)
    listed = compare.get("files")
    if (
        hold_paths is None
        or compare.get("status") != "ahead"
        or compare.get("behind_by") != 0
        or _p()._listed_commits(compare) is None
        or not _p().is_json_array(listed)
    ):
        return False
    files = _p().diff_files(diff) if len(listed) >= _p().COMPARE_FILES else listed
    if files is not listed and not _p().diff_covers(compare, files):
        return False
    paths: list[str] = []
    for f in files:
        name = _p().json_object(f).get("filename")
        if not isinstance(name, str):
            return False
        paths.append(name)
        previous = _p().json_object(f).get("previous_filename")
        if isinstance(previous, str):
            paths.append(previous)
    globs = (*floor.all, *hold_paths, *_p().CARRY_REFUSES)
    return not any(_p().glob_match(g, p) for g in globs for p in paths)


@dataclass(frozen=True)
class _ApprovalCarryRequest:
    then: Any
    now: Any
    start: str
    in_base: Collection[str]
    merges: Any
    based: Any
    dismissal: str | None = None
    trees: Any = None
    hold_paths: Sequence[str] | None = None
    floor: Floor = field(kw_only=True)
    diffs: Any = field(default=None, kw_only=True)
    merge_diffs: Any = field(default=None, kw_only=True)


def approval_carry(*args: Any, **kwargs: Any) -> bool:
    """Whether an approval of `start` carries to the head `now` was read at
    (merge-holds.mjs `approvalCarry`), by either of two paths: every commit
    since is a merge of the base (`base_merges_only`), and the net change is
    the same (`same_net_change`, with `diffs` when a listing caps) or the
    merges brought exactly the base's changes (`exact_base_carry` over
    `merges`, `based` and `trees`, None when not read); or, the owner's
    decision Q10 of 2026-10-28, `merges` (the compare start...H') touches no
    hold path (`ungated_since`; None `hold_paths` skips this path). An
    approval GitHub dismissed as stale (`auto_dismissed`) passes its
    `dismissal` commit, which must be one of the commits pushed since
    `start`."""
    req = _ApprovalCarryRequest(*args, **kwargs)

    def pushed(commits: Any) -> bool:
        return req.dismissal is None or any(
            _p().json_object(c).get("sha") == req.dismissal for c in commits or ()
        )

    merged = (
        _p().base_merges_only(req.then, req.now, req.start, req.in_base)
        and pushed(_p()._new_commits(req.then, req.now))
        and (
            _p().same_net_change(req.then, req.now, req.diffs)
            or _p().exact_base_carry(req.merges, req.based, req.trees, req.merge_diffs)
        )
    )
    return merged or (
        req.hold_paths is not None
        and _p().ungated_since(
            req.merges,
            req.hold_paths,
            floor=req.floor,
            diff=req.merge_diffs[0] if req.merge_diffs else None,
        )
        and pushed(_p()._listed_commits(_p().json_object(req.merges)))
    )


def _review_key(value: Any) -> str | None:
    """A review id as text, from a string or a safe integer (as JSON may
    give either), else None (merge-holds.mjs `reviewKey`)."""
    if isinstance(value, str):
        return value
    if isinstance(value, float) and value.is_integer():
        value = int(value)
    if isinstance(value, int) and not isinstance(value, bool) and abs(value) < 2**53:
        return str(value)
    return None


def auto_dismissed(events: Any) -> dict[str, str]:
    """The reviews GitHub dismissed as stale, from the pull request's issue
    timeline `events`, as review id (a string) to dismissal commit
    (merge-holds.mjs `autoDismissed`): a review_dismissed event of an
    approval with a null message, by a Bot (the account whose push dismissed
    it), naming a commit SHA. A dismissal whose actor is a User revokes: a
    person's own dismissal, or the stale dismissal a person's push caused.
    That a Bot's deliberate dismissal always carries a message is UNVERIFIED,
    so the null message is a second filter, not the one that tells GitHub's
    dismissal from an App's. A review with any other dismissal event is left
    out."""
    found: dict[str, str] = {}
    revoked: set[str] = set()
    for event in events if _p().is_json_array(events) else ():
        event = _p().json_object(event)
        if event.get("event") != "review_dismissed":
            continue
        d = _p().json_object(event.get("dismissed_review"))
        key = _p()._review_key(d.get("review_id"))
        if key is None:
            continue
        commit = d.get("dismissal_commit_id")
        stale = (
            d.get("state") == "approved"
            and "dismissal_message" in d
            and d["dismissal_message"] is None
            and _p().json_object(event.get("actor")).get("type") == "Bot"
            and isinstance(commit, str)
            and _p().SHA_RE.fullmatch(commit) is not None
        )
        if stale and key not in found:
            found[key] = commit
        else:
            revoked.add(key)
    for key in revoked:
        found.pop(key, None)
    return found


def base_parents(
    compare: Callable[[str], Any], tip: str, then: Any, now: Any
) -> set[str]:
    """The merged parents (`merged_parents`) the base holds, through
    `compare` (a GET of compare/<range> that raises PolicyReadError when
    unreadable) against `tip`, the base branch's tip commit (`base_tip`):
    those whose compare is `ahead` or `identical` (merge-holds.mjs
    `baseParents`)."""
    return {
        sha
        for sha in _p().merged_parents(then, now)
        if _p().json_object(compare(f"{sha}...{tip}")).get("status")
        in ("ahead", "identical")
    }


def listed_tip(owner: str, name: str, base: str) -> str | None:
    """`base`'s tip from one unauthenticated `git ls-remote` of github.com,
    which spends no REST quota, by pr-require-checks.yml's ls-remote rule:
    the SHA only when the listing succeeded, names refs/heads/<base> once as
    40 hex and holds no tag named `base`. None otherwise, and when GH_HOST
    names another host."""
    if os.environ.get("GH_HOST", "github.com").casefold() != "github.com":
        return None
    if not _p().is_owner_repo_pair(owner, name):
        return None
    head, tag = f"refs/heads/{base}", f"refs/tags/{base}"
    try:
        proc = _p().run_command(
            ["git", "-c", "credential.helper=", "ls-remote"]
            + [f"https://github.com/{owner}/{name}", head, tag],
            CommandOptions(
                allowed_executables=("git",),
                timeout_seconds=_p().gh_timeout_seconds(),
                check=False,
                cwd=tempfile.gettempdir(),
                env_overrides={"GIT_TERMINAL_PROMPT": "0"},
            ),
        )
    except (RuntimeError, ValueError, OSError):
        return None
    if proc.returncode != 0:
        return None
    rows = [line.split("\t") for line in proc.stdout.splitlines()]
    if any(row[-1] in (tag, f"{tag}^{{}}") for row in rows):
        return None
    shas = [row[0] for row in rows if len(row) == 2 and row[1] == head]
    return shas[0] if len(shas) == 1 and _p().SHA_RE.fullmatch(shas[0]) else None


def base_tip(owner: str, name: str, base: str) -> str:
    """The tip commit of the base branch `base`, read once by its full ref so
    no tag or other ref of the same name stands in for it; PolicyReadError
    when it does not read as a commit SHA (merge-holds.mjs `baseTip`)."""
    sha = _p().listed_tip(owner, name, base)
    if sha is None:
        status, answer = _p()._get(f"repos/{owner}/{name}/git/ref/heads/{base}")
        sha = _p().json_object(_p().json_object(answer).get("object")).get("sha")
        if status != 200 or not isinstance(sha, str) or not _p().SHA_RE.fullmatch(sha):
            raise _p().PolicyReadError(f"the base branch {base} did not resolve")
    if _p()._BASE_TIPS is not None:
        _p()._BASE_TIPS[f"{owner}/{name}@{base}"] = sha
    return sha


MAIN_TIP_ENV = "MAIN_TIP_SHA"


def passed_main_tip(owner: str, name: str) -> str | None:
    """main's tip as the merge workflow step resolved it with `git ls-remote`
    (`MAIN_TIP_ENV`), for that run's own repository only, else None."""
    sha = os.environ.get(_p().MAIN_TIP_ENV, "")
    own = (
        os.environ.get("GITHUB_REPOSITORY", "").casefold()
        == f"{owner}/{name}".casefold()
    )
    return sha if own and _p().SHA_RE.fullmatch(sha) else None


def carry_base_tip(owner: str, name: str, base: str) -> str:
    """`base_tip` for an approval or decision carry, whose older tip only
    refuses more: main's is the step's (`passed_main_tip`) when it has one.
    Inside `base_tips_remembered` a tip already read answers first, and the
    passed tip is remembered, so one judgment sees one tip."""
    key = f"{owner}/{name}@{base}"
    known = (_p()._BASE_TIPS or {}).get(key)
    if known:
        return known
    passed = base == "main" and _p().passed_main_tip(owner, name)
    if not passed:
        return _p().base_tip(owner, name, base)
    if _p()._BASE_TIPS is not None:
        _p()._BASE_TIPS[key] = passed
    return passed


_BASE_TIPS: dict[str, str] | None = None


@contextlib.contextmanager
def base_tips_remembered() -> Iterator[None]:
    """Within the block, `remembered_base_tip` answers a tip `base_tip`
    already read: one judgment's reads of a branch see one tip."""
    policy = _p()
    outer = policy._BASE_TIPS
    policy._BASE_TIPS = {}
    try:
        yield
    finally:
        policy._BASE_TIPS = outer


def remembered_base_tip(owner: str, name: str, base: str) -> str:
    """`base`'s tip as read inside `base_tips_remembered`, else `base_tip`."""
    known = (_p()._BASE_TIPS or {}).get(f"{owner}/{name}@{base}")
    return known or _p().base_tip(owner, name, base)


def _compare(owner: str, name: str, spec: str) -> Any:
    """The compare of `spec` (`<base>...<head>`); PolicyReadError when it does
    not read."""
    status, answer = _p()._get(f"repos/{owner}/{name}/compare/{spec}")
    if status != 200:
        raise _p().PolicyReadError(f"compare {spec} is unreadable")
    return answer


def _whole_commits(owner: str, name: str, spec: str, compare: Any) -> Any:
    """The unpaged `compare` of `spec`, or, when its commit list stops short of
    total_commits (it lists at most 250), the compare with every commit read in
    pages of 100, ending at a short page; PolicyReadError when a page does not
    read (merge-holds.mjs `wholeCommits`)."""
    answer = _p().json_object(compare)
    listed, total = answer.get("commits"), answer.get("total_commits")
    if not _p().is_json_array(listed) or type(total) is not int or len(listed) >= total:
        return compare
    whole = _p().json_object(_p()._compare(owner, name, f"{spec}?per_page=100&page=1"))
    commits = list(_p().json_array(whole.get("commits")))
    page = 2
    while len(commits) < total and len(commits) == (page - 1) * 100:
        more = _p().json_object(
            _p()._compare(owner, name, f"{spec}?per_page=100&page={page}")
        )
        commits.extend(_p().json_array(more.get("commits")))
        page += 1
    return whole | {"commits": commits}


def _cap_diffs(
    owner: str, name: str, specs: Sequence[str], compares: Sequence[Any]
) -> list[str] | None:
    """The diff texts of the two compares `specs` (`<base>...<head>`) whose
    answers are `compares`, through the application/vnd.github.diff media
    type, which holds every file's patch at any file count
    (docs.github.com/en/rest/commits/commits#compare-two-commits), when
    either listing caps (`needs_diff`), else None; PolicyReadError when one
    does not read (merge-holds.mjs `capDiffs`)."""
    if not any(_p().needs_diff(c) for c in compares):
        return None
    texts: list[str] = []
    for spec in specs:
        endpoint = f"repos/{owner}/{name}/compare/{spec}"
        try:
            proc = _p().gh_capture(
                ["api", endpoint, "-H", "Accept: application/vnd.github.diff"],
                binary=True,
            )
            if proc.returncode != 0:
                raise _p().PolicyReadError(f"the diff of {spec} is unreadable")
            texts.append(proc.stdout.decode("utf-8"))
        except (RuntimeError, ValueError, OSError) as exc:
            raise _p().PolicyReadError(f"the diff of {spec}: {exc}") from exc
    return texts


__all__ = (
    "ungated_since",
    "approval_carry",
    "_review_key",
    "auto_dismissed",
    "base_parents",
    "listed_tip",
    "base_tip",
    "MAIN_TIP_ENV",
    "passed_main_tip",
    "carry_base_tip",
    "_BASE_TIPS",
    "base_tips_remembered",
    "remembered_base_tip",
    "_compare",
    "_whole_commits",
    "_cap_diffs",
)
