"""Carried approval lifter evaluation across heads and base merges."""

from __future__ import annotations

from collections.abc import Collection, Mapping, Sequence
from dataclasses import dataclass, field
from datetime import datetime
from typing import Any

from diff_risk import Floor
from babysit_util import is_json_array, json_object, parse_timestamp
import babysit_merge_policy_carry as _carry
import babysit_merge_policy_diff as _diff
import babysit_merge_policy_gh as _gh
import babysit_merge_policy_notices as _notices
import babysit_merge_policy_types as _types


def lifts_of(
    reviews: Sequence[Any],
    humans: Collection[int],
    dismissed: Mapping[str, str] | None = None,
) -> list[tuple[str, str, str | None]]:
    """Each trusted person's standing approval, as (login, sha, dismissal):
    their newest REST review that approves, requests changes or was
    dismissed, when it approves a commit, with dismissal None; or when it is
    an approval GitHub dismissed as stale (`dismissed`, `auto_dismissed`'s
    map), with its dismissal commit, which lifts only through the carry
    (merge-holds.mjs `liftsOf`). Any other dismissed approval does not
    count."""
    dismissed = dismissed or {}
    newest: dict[int, tuple[datetime, dict[str, Any]]] = {}
    for row in reviews:
        row = json_object(row)
        user = json_object(row.get("user"))
        uid, state = user.get("id"), row.get("state")
        if user.get("type") != "User" or type(uid) is not int or uid not in humans:
            continue
        if state not in ("APPROVED", "CHANGES_REQUESTED", "DISMISSED"):
            continue
        at = row.get("submitted_at")
        made = parse_timestamp(row.get("created_at") if at is None else at)
        if made is not None and (uid not in newest or made >= newest[uid][0]):
            newest[uid] = (made, row)
    lifts: list[tuple[str, str, str | None]] = []
    for _, row in newest.values():
        sha = row.get("commit_id")
        review = row.get("id")
        key = _carry._review_key(review)
        restored = (
            dismissed.get(key) if row.get("state") == "DISMISSED" and key else None
        )
        if not isinstance(sha, str) or not _types.SHA_RE.fullmatch(sha):
            continue
        if row.get("state") == "APPROVED" or restored is not None:
            login = str(json_object(row.get("user")).get("login") or "")
            lifts.append((login, sha, restored))
    return lifts


@dataclass(frozen=True)
class _CarriedLiftersRequest:
    repo: str
    pr: Mapping[str, Any]
    reviews: Sequence[Any]
    humans: Collection[int]
    hold_paths: Sequence[str] | None = None
    floor: Floor = field(kw_only=True)


@dataclass
class _CarryReader:
    owner: str
    name: str
    compares: dict[str, Any] = field(default_factory=dict)

    def compare(self, spec: str) -> Any:
        if spec not in self.compares:
            self.compares[spec] = _carry._compare(self.owner, self.name, spec)
        return self.compares[spec]

    def whole(self, spec: str) -> Any:
        return _carry._whole_commits(self.owner, self.name, spec, self.compare(spec))

    def tree(self, commit: str) -> Any:
        status, answer = _gh._get(
            f"repos/{self.owner}/{self.name}/git/trees/{commit}?recursive=1"
        )
        if status != 200:
            raise _types.PolicyReadError(f"the tree of {commit} is unreadable")
        return answer


@dataclass(frozen=True)
class _LiftEvalContext:
    reader: _CarryReader
    sha: str
    tip: str
    changed: Any
    hold_paths: Sequence[str] | None
    floor: Floor


def _read_dismissed_reviews(
    owner: str,
    name: str,
    pr: Mapping[str, Any],
    reviews: Sequence[Any],
    humans: Collection[int],
) -> dict[str, str]:
    has_dismissed = any(
        (user := json_object(json_object(r).get("user"))).get("type") == "User"
        and user.get("id") in humans
        and json_object(r).get("state") == "DISMISSED"
        for r in reviews
    )
    if not has_dismissed:
        return {}
    try:
        return _carry.auto_dismissed(
            _gh._paginated(
                f"repos/{owner}/{name}/issues/{pr.get('number')}/timeline?per_page=100",
                f"#{pr.get('number')} timeline",
            )
        )
    except _types.PolicyReadError:
        return {}


def _exact_carry_inputs(
    ctx: _LiftEvalContext,
    then: Any,
    now: Any,
    lifted: str,
    meta: tuple[Collection[str], Any],
) -> tuple[Any, Any, Any, Any]:
    in_base, diffs = meta
    start, end = (
        json_object(json_object(c).get("merge_base_commit")).get("sha")
        for c in (then, now)
    )
    if (
        _diff.base_merges_only(then, now, lifted, in_base)
        and not _diff.same_net_change(then, now, diffs)
        and all(isinstance(x, str) and _types.SHA_RE.fullmatch(x) for x in (start, end))
    ):
        ranges = [f"{lifted}...{ctx.sha}", f"{start}...{end}"]
        merges, based = ctx.reader.whole(ranges[0]), ctx.reader.whole(ranges[1])
        merge_diffs = _carry._cap_diffs(
            ctx.reader.owner, ctx.reader.name, ranges, [merges, based]
        )
        trees = [ctx.reader.tree(ctx.sha), ctx.reader.tree(str(end))]
        return merges, based, trees, merge_diffs
    return None, None, None, None


def _try_ungated_carry(
    ctx: _LiftEvalContext,
    lifted: str,
    merges: Any,
    merge_diffs: Any,
) -> tuple[Any, Any]:
    if merges is None:
        try:
            merges = ctx.reader.whole(f"{lifted}...{ctx.sha}")
        except _types.PolicyReadError:
            merges = None
    if merge_diffs is None and merges is not None:
        try:
            merge_diffs = _carry._cap_diffs(
                ctx.reader.owner, ctx.reader.name, [f"{lifted}...{ctx.sha}"], [merges]
            )
        except _types.PolicyReadError:
            merge_diffs = None
    return merges, merge_diffs


def _lift_carries(ctx: _LiftEvalContext, lifted: str, dismissal: str | None) -> bool:
    then = ctx.reader.whole(f"{ctx.tip}...{lifted}")
    now = ctx.reader.whole(f"{ctx.tip}...{ctx.sha}")
    diffs = _carry._cap_diffs(
        ctx.reader.owner,
        ctx.reader.name,
        [f"{ctx.tip}...{lifted}", f"{ctx.tip}...{ctx.sha}"],
        [then, now],
    )
    files = json_object(now).get("files")
    listed = _diff.diff_files(diffs[1]) if diffs else files
    if (
        not is_json_array(files)
        or not is_json_array(listed)
        or type(ctx.changed) is not int
        or len(listed) != ctx.changed
    ):
        return False
    in_base = _carry.base_parents(ctx.reader.compare, ctx.tip, then, now)
    merges, based, trees, merge_diffs = _exact_carry_inputs(
        ctx, then, now, lifted, (in_base, diffs)
    )
    if _carry.approval_carry(
        then,
        now,
        lifted,
        in_base,
        merges,
        based,
        dismissal,
        trees,
        floor=ctx.floor,
        diffs=diffs,
        merge_diffs=merge_diffs,
    ):
        return True
    if ctx.hold_paths is None:
        return False
    merges, merge_diffs = _try_ungated_carry(ctx, lifted, merges, merge_diffs)
    return bool(
        _carry.approval_carry(
            then,
            now,
            lifted,
            in_base,
            merges,
            based,
            dismissal,
            trees,
            ctx.hold_paths,
            floor=ctx.floor,
            diffs=diffs,
            merge_diffs=merge_diffs,
        )
    )


def carried_lifters(*args: Any, **kwargs: Any) -> list[str]:
    """The trusted people whose approval (`lifts_of` over the REST `reviews`)
    is of the pull request's head or carries to it over merges of its base
    branch (`approval_carry` against the base's tip, `base_tip`, with
    `base_parents`), sorted (merge-holds.mjs `liftersOf`). An approval GitHub
    dismissed as stale (`auto_dismissed`, from the issue timeline, read only
    when a trusted person's review was dismissed; a timeline that does not
    read restores none) counts only through the carry, which runs only into
    the repository's default branch. When the net change differs, the
    compares H...H' and between the two merge bases, and the trees of H' and
    M', decide (`exact_base_carry`). A fork head, at the call or on the
    re-read, or a read that fails lifts nothing."""
    req = _CarriedLiftersRequest(*args, **kwargs)
    head = json_object(req.pr.get("head"))
    if json_object(head.get("repo")).get("full_name") != req.repo:
        return []
    sha = str(head.get("sha") or "")
    base = json_object(req.pr.get("base")).get("ref")
    if not isinstance(base, str) or not _notices.BASE_BRANCH.fullmatch(base):
        return []
    owner, name = _gh._split_repo(req.repo)
    reader = _CarryReader(owner, name)
    dismissed = _read_dismissed_reviews(owner, name, req.pr, req.reviews, req.humans)
    lifts = lifts_of(req.reviews, req.humans, dismissed)
    lifters: set[str] = set()
    try:
        status, now_pr = _gh._get(f"repos/{owner}/{name}/pulls/{req.pr.get('number')}")
        now_head = json_object(json_object(now_pr).get("head"))
        if (
            status != 200
            or now_head.get("sha") != sha
            or json_object(now_head.get("repo")).get("full_name") != req.repo
        ):
            return []
        carrying = (
            any(s != sha for _, s, _ in lifts) and _gh._default_branch(req.repo) == base
        )
        tip = _carry.carry_base_tip(owner, name, base) if carrying else ""
        ctx = _LiftEvalContext(
            reader,
            sha,
            tip,
            json_object(now_pr).get("changed_files"),
            req.hold_paths,
            req.floor,
        )
        for login, lifted, dismissal in lifts:
            if lifted == sha:
                if dismissal is None:
                    lifters.add(login)
            elif carrying and _lift_carries(ctx, lifted, dismissal):
                lifters.add(login)
    except _types.PolicyReadError:
        return []
    return sorted(lifters)


__all__ = (
    "lifts_of",
    "carried_lifters",
)
