"""Approval carry, auto-dismissal checks, base-tip tracking, and compare helpers."""

from __future__ import annotations

import contextlib
import os
import tempfile
from collections.abc import Callable, Collection, Iterator, Sequence
from dataclasses import dataclass, field
from typing import Any

import babysit_merge_holds_cli as _cli
import babysit_merge_policy_diff as _diff
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_types as _types
from babysit_util import CommandOptions, is_json_array, json_array, json_object
from diff_risk import Floor


def ungated_since(
    merges: Any,
    hold_paths: Sequence[str] | None,
    *,
    floor: Floor,
    diff: Any = None,
) -> bool:
    """Whether the compare start...H' `merges` touches no hold path and no
    file a hold path loads (merge-holds.mjs `ungatedSince`)."""
    return bool(
        _cli.merge_holds_eval(
            "ungated-since",
            {
                "merges": merges,
                "holdPaths": None if hold_paths is None else list(hold_paths),
                "diff": diff,
                "floor": list(floor.all),
            },
        )
    )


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
    (merge-holds.mjs `approvalCarry`)."""
    req = _ApprovalCarryRequest(*args, **kwargs)
    return bool(
        _cli.merge_holds_eval(
            "approval-carry",
            {
                "then": req.then,
                "now": req.now,
                "start": req.start,
                "inBase": list(req.in_base),
                "merges": req.merges,
                "based": req.based,
                "dismissal": req.dismissal,
                "trees": req.trees,
                "holdPaths": None if req.hold_paths is None else list(req.hold_paths),
                "diffs": req.diffs if is_json_array(req.diffs) else None,
                "mergeDiffs": (
                    req.merge_diffs if is_json_array(req.merge_diffs) else None
                ),
                "floor": list(req.floor.all),
            },
        )
    )


def auto_dismissed(events: Any) -> dict[str, str]:
    """The reviews GitHub dismissed as stale from the issue timeline `events`
    (merge-holds.mjs `autoDismissed`)."""
    return dict(_cli.merge_holds_eval("auto-dismissed", {"events": events}))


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
        for sha in _diff.merged_parents(then, now)
        if json_object(compare(f"{sha}...{tip}")).get("status")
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
    if not _gh.is_owner_repo_pair(owner, name):
        return None
    head, tag = f"refs/heads/{base}", f"refs/tags/{base}"
    try:
        proc = _gh.run_command(
            [
                "git",
                "-c",
                "credential.helper=",
                "ls-remote",
                f"https://github.com/{owner}/{name}",
                head,
                tag,
            ],
            CommandOptions(
                allowed_executables=("git",),
                timeout_seconds=_gh.gh_timeout_seconds(),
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
    return shas[0] if len(shas) == 1 and _types.SHA_RE.fullmatch(shas[0]) else None


def base_tip(owner: str, name: str, base: str) -> str:
    """The tip commit of the base branch `base`, read once by its full ref so
    no tag or other ref of the same name stands in for it; PolicyReadError
    when it does not read as a commit SHA (merge-holds.mjs `baseTip`)."""
    sha = listed_tip(owner, name, base)
    if sha is None:
        status, answer = _gh._get(f"repos/{owner}/{name}/git/ref/heads/{base}")
        sha = json_object(json_object(answer).get("object")).get("sha")
        if (
            status != 200
            or not isinstance(sha, str)
            or not _types.SHA_RE.fullmatch(sha)
        ):
            raise _types.PolicyReadError(f"the base branch {base} did not resolve")
    if _BASE_TIPS is not None:
        _BASE_TIPS[f"{owner}/{name}@{base}"] = sha
    return sha


MAIN_TIP_ENV = "MAIN_TIP_SHA"


def passed_main_tip(owner: str, name: str) -> str | None:
    """main's tip as the merge workflow step resolved it with `git ls-remote`
    (`MAIN_TIP_ENV`), for that run's own repository only, else None."""
    sha = os.environ.get(MAIN_TIP_ENV, "")
    own = (
        os.environ.get("GITHUB_REPOSITORY", "").casefold()
        == f"{owner}/{name}".casefold()
    )
    return sha if own and _types.SHA_RE.fullmatch(sha) else None


def carry_base_tip(owner: str, name: str, base: str) -> str:
    """`base_tip` for an approval or decision carry, whose older tip only
    refuses more: main's is the step's (`passed_main_tip`) when it has one.
    Inside `base_tips_remembered` a tip already read answers first, and the
    passed tip is remembered, so one judgment sees one tip."""
    key = f"{owner}/{name}@{base}"
    known = (_BASE_TIPS or {}).get(key)
    if known:
        return known
    passed = base == "main" and passed_main_tip(owner, name)
    if not passed:
        return base_tip(owner, name, base)
    if _BASE_TIPS is not None:
        _BASE_TIPS[key] = passed
    return passed


_BASE_TIPS: dict[str, str] | None = None


@contextlib.contextmanager
def base_tips_remembered() -> Iterator[None]:
    """Within the block, `remembered_base_tip` answers a tip `base_tip`
    already read: one judgment's reads of a branch see one tip."""
    global _BASE_TIPS
    outer = _BASE_TIPS
    _BASE_TIPS = {}
    try:
        yield
    finally:
        _BASE_TIPS = outer


def remembered_base_tip(owner: str, name: str, base: str) -> str:
    """`base`'s tip as read inside `base_tips_remembered`, else `base_tip`."""
    known = (_BASE_TIPS or {}).get(f"{owner}/{name}@{base}")
    return known or base_tip(owner, name, base)


def _compare(owner: str, name: str, spec: str) -> Any:
    """The compare of `spec` (`<base>...<head>`); PolicyReadError when it does
    not read."""
    status, answer = _gh._get(f"repos/{owner}/{name}/compare/{spec}")
    if status != 200:
        raise _types.PolicyReadError(f"compare {spec} is unreadable")
    return answer


def _whole_commits(owner: str, name: str, spec: str, compare: Any) -> Any:
    """The unpaged `compare` of `spec`, or, when its commit list stops short of
    total_commits (it lists at most 250), the compare with every commit read in
    pages of 100, ending at a short page; PolicyReadError when a page does not
    read (merge-holds.mjs `wholeCommits`)."""
    answer = json_object(compare)
    listed, total = answer.get("commits"), answer.get("total_commits")
    if not is_json_array(listed) or type(total) is not int or len(listed) >= total:
        return compare
    whole = json_object(_compare(owner, name, f"{spec}?per_page=100&page=1"))
    commits = list(json_array(whole.get("commits")))
    page = 2
    while len(commits) < total and len(commits) == (page - 1) * 100:
        more = json_object(_compare(owner, name, f"{spec}?per_page=100&page={page}"))
        commits.extend(json_array(more.get("commits")))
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
    if not any(_diff.needs_diff(c) for c in compares):
        return None
    texts: list[str] = []
    for spec in specs:
        endpoint = f"repos/{owner}/{name}/compare/{spec}"
        try:
            proc = _gh.gh_capture(
                ["api", endpoint, "-H", "Accept: application/vnd.github.diff"],
                binary=True,
            )
            if proc.returncode != 0:
                raise _types.PolicyReadError(f"the diff of {spec} is unreadable")
            texts.append(proc.stdout.decode("utf-8"))
        except (RuntimeError, ValueError, OSError) as exc:
            raise _types.PolicyReadError(f"the diff of {spec}: {exc}") from exc
    return texts


__all__ = (
    "MAIN_TIP_ENV",
    "_BASE_TIPS",
    "_cap_diffs",
    "_compare",
    "_whole_commits",
    "approval_carry",
    "auto_dismissed",
    "base_parents",
    "base_tip",
    "base_tips_remembered",
    "carry_base_tip",
    "listed_tip",
    "passed_main_tip",
    "remembered_base_tip",
    "ungated_since",
)
