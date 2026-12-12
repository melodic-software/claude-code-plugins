"""Lane floor anchor artifact reading, advancement, writing, and settle coverage."""

from __future__ import annotations

import importlib
import io
import json
import sys
import zipfile
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from datetime import UTC, datetime
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import (
    _SENDER_READS,
    ANCHOR_ARTIFACT,
    ANCHOR_EVENTS,
    ANCHOR_FILE,
    ANCHOR_LISTING_PAGES,
    ANCHOR_READ_LIMIT,
    ANCHOR_VERSION,
    AutoMerge,
)
from babysit_postmerge_models import (
    Anchor,
    PostMergeReadError,
    PostMergeVerdict,
    _login_key,
    _positive_id,
    _split_repo,
    _time,
)
from babysit_util import json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


def _anchor_key(repo: str, branch: str, identity: str) -> dict[str, Any]:
    return {
        "version": ANCHOR_VERSION,
        "repo": repo,
        "branch": branch,
        "identity": _login_key(identity),
        "laneMergesOnly": True,
    }


def _anchor_from(raw: bytes, key: Mapping[str, Any]) -> Anchor | None:
    try:
        with zipfile.ZipFile(io.BytesIO(raw)) as archive:
            data = json_object(json.loads(archive.read(ANCHOR_FILE).decode("utf-8")))
        passed = json_array(data.get("passed"))
        if any(data.get(k) != v for k, v in key.items()) or not all(
            map(_positive_id, passed)
        ):
            return None
        return Anchor(_time(data.get("anchor")), frozenset(passed))
    except Exception:
        return None


_anchor_cache: dict[tuple[str, str, str], Anchor | None] = {}
_SCAN_CONTINUE = object()
_SCAN_BUDGET_HIT = object()


@dataclass
class _AnchorScan:
    repo: str
    branch: str
    identity: str
    now: datetime
    actions_env: dict[str, str] | None
    ctx: Any
    reads: int = 0

    def used(self) -> int:
        return self.reads + self.ctx.compare_reads + (self.ctx.branch_tip is not None)


def _anchor_item_eligible(item: dict[str, Any], now: datetime) -> int | None:
    run_id = json_object(item.get("workflow_run")).get("id")
    if not (
        item.get("name") == ANCHOR_ARTIFACT
        and item.get("expired") is False
        and _positive_id(item.get("id"))
        and _positive_id(run_id)
        and _time(item.get("expires_at")) > now
    ):
        return None
    return run_id


def _scan_anchor_page(scan: _AnchorScan, page: int) -> tuple[Any, bool]:
    pm = _pm()
    if scan.used() >= ANCHOR_READ_LIMIT:
        return _SCAN_BUDGET_HIT, True
    scan.reads += 1
    listing = json_object(
        pm._read(
            [
                "api",
                f"repos/{scan.repo}/actions/artifacts?name={ANCHOR_ARTIFACT}"
                f"&per_page=100&page={page}",
            ],
            "anchor artifacts",
            scan.actions_env,
        )
    )
    items = list(map(json_object, json_array(listing.get("artifacts"))))
    for item in sorted(items, key=lambda a: -int(a.get("id") or 0)):
        run_id = _anchor_item_eligible(item, scan.now)
        if run_id is None:
            continue
        if scan.used() + 1 + _SENDER_READS + 1 > ANCHOR_READ_LIMIT:
            return _SCAN_BUDGET_HIT, True
        scan.reads += 1
        record = json_object(
            pm._read(
                ["api", f"repos/{scan.repo}/actions/runs/{run_id}"],
                f"run {run_id}",
                scan.actions_env,
            )
        )
        if not scan.ctx._lane_sender(record, ANCHOR_EVENTS):
            continue
        scan.reads += 1
        proc = pm.gh_capture(
            ["api", f"repos/{scan.repo}/actions/artifacts/{item['id']}/zip"],
            binary=True,
            env_overrides=scan.actions_env,
        )
        anchor = (
            _anchor_from(
                proc.stdout, _anchor_key(scan.repo, scan.branch, scan.identity)
            )
            if proc.returncode == 0
            else None
        )
        return anchor, True
    return _SCAN_CONTINUE, len(items) < 100


def read_anchor(
    repo: str, identity: str, *, branch: str | None = None, now: datetime | None = None
) -> Anchor | None:
    """The newest unexpired ANCHOR_ARTIFACT whose uploading run passes
    `_lane_sender` for dispatch-post-merge-runs's events, keyed to this repository,
    branch (default: the default branch) and identity, read once per process.
    At most ANCHOR_LISTING_PAGES listing pages and ANCHOR_READ_LIMIT REST
    reads; a read past them, a failed read, a refused or expired artifact and
    a key mismatch are all None, so the caller keeps the policy floor.
    The Actions reads (listing, run record, download) use
    `policy.ACTIONS_TOKEN_ENV`'s token when set: in pr-merge's gate steps
    GH_TOKEN is the lane token, which holds no Actions permission."""
    pm = _pm()
    now = now or pm.datetime.now(UTC)
    token = pm.os.environ.get(pm.policy.ACTIONS_TOKEN_ENV)
    actions_env = {"GH_TOKEN": token} if token else None
    cache = pm._anchor_cache
    reads = 0
    try:
        owner, name = _split_repo(repo)
        if branch is None:
            reads += 1
            branch = pm._default_branch(owner, name)
        cached = (repo, branch, _login_key(identity))
        if cached in cache:
            return cache[cached]
        ctx = pm._Context(owner, name, _login_key(identity), branch=branch, now=now)
        scan = _AnchorScan(
            repo=repo,
            branch=branch,
            identity=identity,
            now=now,
            actions_env=actions_env,
            ctx=ctx,
            reads=reads,
        )
        for page in range(1, ANCHOR_LISTING_PAGES + 1):
            result, done = _scan_anchor_page(scan, page)
            if result is _SCAN_BUDGET_HIT:
                return None
            if result is not _SCAN_CONTINUE:
                cache[cached] = result
                return result
            if done:
                break
        cache[cached] = None
    except (PostMergeReadError, RuntimeError, ValueError, OSError) as exc:
        print(f"post-merge anchor not used: {exc}", file=sys.stderr)
    return None


def lane_floor(
    repo: str, identity: str, floor: datetime, *, branch: str | None = None
) -> tuple[datetime, Anchor | None]:
    """The lane check's floor: the later of the policy `floor` and an accepted
    anchor (`read_anchor`), and that anchor."""
    anchor = _pm().read_anchor(repo, identity, branch=branch)
    return (max(floor, anchor.at) if anchor else floor), anchor


def advance_anchor(verdict: PostMergeVerdict, previous: Anchor | None) -> Anchor | None:
    """The anchor after a lane check from the policy floor or `previous`.

    A merge passes when it merged at or before the previous anchor (it was
    passed then), when this check judged it final from its runs
    (`MergeState.settleable`, or for a settled merge
    `MergeState.final_by_runs`), or when the previous anchor carried it as
    such. A settled marker alone never passes a merge: that marker is a
    comment the identity writes. A settled merge whose runs could not be read
    within the check's caps, or do not show it final, holds the anchor. The
    anchor moves to the
    newest `mergedAt` at which every merge from the floor on passed; a tie
    moves it only when every merge at that second passed, so the at-or-before
    rule never covers an unpassed one. It carries the passed merges after
    it, so a merge settled since does not hold it. An unreadable verdict, a
    failure, or a merge with no time leaves `previous` as it was."""
    if not verdict.readable or verdict.failures:
        return previous
    at = previous.at if previous else None
    carried = previous.passed if previous else frozenset()
    seconds: dict[datetime, list[bool]] = {}
    numbers: dict[datetime, list[int]] = {}
    for state in verdict.merges:
        if not state.merge.merged_at:
            return previous
        when = _time(state.merge.merged_at)
        passed = (
            (at is not None and when <= at)
            or (state.final_by_runs if state.settled else state.settleable)
            or state.merge.number in carried
        )
        seconds.setdefault(when, []).append(passed)
        if passed:
            numbers.setdefault(when, []).append(state.merge.number)
    new = at
    for when in sorted(seconds):
        if not all(seconds[when]):
            break
        new = when if new is None else max(new, when)
    if new is None:
        return None
    return Anchor(
        new,
        frozenset(n for when, ns in numbers.items() if when > new for n in ns),
    )


def anchor_needs(anchor: Anchor | None) -> Callable[[AutoMerge], bool]:
    def needs(merge: AutoMerge) -> bool:
        if anchor is None:
            return True
        if merge.number in anchor.passed:
            return False
        try:
            return _time(merge.merged_at) > anchor.at
        except PostMergeReadError:
            return True

    return needs


def write_anchor(
    path: str, anchor: Anchor, repo: str, branch: str, identity: str
) -> bool:
    return _pm()._replace_json(
        path,
        {
            **_anchor_key(repo, branch, identity),
            "anchor": anchor.at.astimezone(UTC).isoformat(),
            "passed": sorted(anchor.passed),
        },
    )


def anchor_covered(repo: str, identity: str, report: Mapping[str, Any]) -> list[Any]:
    anchor = _pm().read_anchor(repo, identity)
    if anchor is None:
        return []
    merged = {
        m.get("number"): m.get("mergedAt")
        for m in map(json_object, json_array(report.get("autoMerges")))
    }

    def covered(number: Any) -> bool:
        try:
            at = merged.get(number)
            return number in anchor.passed or (bool(at) and _time(at) <= anchor.at)
        except PostMergeReadError:
            return False

    return [
        e
        for e in json_array(report.get("settle"))
        if covered(json_object(e).get("number"))
    ]


__all__ = [
    "_anchor_cache",
    "_anchor_from",
    "_anchor_key",
    "advance_anchor",
    "anchor_covered",
    "anchor_needs",
    "lane_floor",
    "read_anchor",
    "write_anchor",
]
