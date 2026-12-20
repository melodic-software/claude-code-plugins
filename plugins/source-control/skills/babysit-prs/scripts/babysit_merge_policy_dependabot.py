"""Dependabot registry lookup, CI status, and eligibility evaluation."""

from __future__ import annotations

import importlib
import json
import sys
import urllib.request
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from types import ModuleType
from typing import Any
from urllib.parse import quote

from babysit_merge_policy_eligibility import Eligibility


def _p() -> ModuleType:
    return sys.modules.get("babysit_merge_policy") or importlib.import_module(
        "babysit_merge_policy"
    )


def _registry_json(url: str, accept: str) -> Any:
    """A package registry's JSON at `url` for the provenance gate; raises on
    any HTTP failure, a timeout or a body that is not JSON."""
    request = urllib.request.Request(
        url, headers={"Accept": accept, "User-Agent": "babysit-prs"}
    )
    with urllib.request.urlopen(
        request, timeout=_p().dependabot.PROVENANCE_TIMEOUT
    ) as response:
        return json.loads(response.read())


def _commit_files(owner: str, name: str) -> Callable[[str], list[str] | None]:
    cache: dict[str, list[str] | None] = {}

    def files(sha: str) -> list[str] | None:
        if sha not in cache:
            cache[sha] = read(sha)
        return cache[sha]

    def read(sha: str) -> list[str] | None:
        if not _p().SHA_RE.fullmatch(sha):
            return None
        status, payload = _p()._get(f"repos/{owner}/{name}/commits/{sha}")
        listing = _p().json_object(payload).get("files")
        if (
            status != 200
            or not _p().is_json_array(listing)
            or len(listing) >= _p().COMMIT_FILES_LIMIT
        ):
            return None
        return [str(_p().json_object(f).get("filename") or "") for f in listing]

    return files


def _ci_status(owner: str, name: str, head: str) -> str:
    """`success`, `pending`, or the conclusion of a finished gate run on
    `head` that did not succeed; `unreadable` when the runs cannot be read.
    The gate's runs are CI Status's, else `ci-status`'s on a head tested
    before the rename.
    `filter=latest` keeps the latest run of each check suite, so a re-triggered
    workflow leaves an older run beside a newer one: the runs that started last
    decide, and any failure among them decides, as it does among all runs when
    one has no readable start time. Only GitHub Actions' runs are read."""

    def read(check: str) -> tuple[int, list[dict[str, Any]]]:
        status, payload = _p()._get(
            f"repos/{owner}/{name}/commits/{head}/check-runs"
            f"?check_name={quote(check)}&app_id={_p().ACTIONS_APP_ID}&filter=latest&per_page=100"
        )
        return status, [
            _p().json_object(r)
            for r in _p().json_array(_p().json_object(payload).get("check_runs"))
        ]

    status, runs = read(_p().GATE_CHECK)
    if status == 200 and not runs:
        status, runs = read(_p().GATE_ALIAS)
    if status != 200 or not _p().SHA_RE.fullmatch(head):
        return "unreadable"
    try:
        started = [_p()._time(r.get("started_at")) for r in runs]
    except _p().PolicyReadError:
        started = []
    if started:
        runs = [r for r, s in zip(runs, started, strict=True) if s == max(started)]
    if not runs or any(r.get("status") != "completed" for r in runs):
        return "pending"
    failed = [
        str(r.get("conclusion")) for r in runs if r.get("conclusion") != "success"
    ]
    return failed[0] if failed else "success"


@dataclass(frozen=True)
class _DependabotOptions:
    pr: Mapping[str, Any]
    agent_identity: str | None
    hold_majors: bool = True
    main_sha: str | None = None
    branch: str | None = None


def _dependabot_precheck(
    owner: str,
    name: str,
    number: int,
    pr: Mapping[str, Any],
) -> tuple[list[dict[str, Any]] | None, str | None, Eligibility | None]:
    data = _p()._graphql(_p().ELIGIBILITY, f"#{number}", o=owner, r=name, n=number)
    node = _p().json_object(_p().json_object(data.get("repository")).get("pullRequest"))
    if not node:
        return None, None, _p().Eligibility(False, "pull-request-unreadable")
    if _p()._is_fork(node, owner):
        return None, None, _p().Eligibility(False, "fork")
    author = _p().json_object(node.get("author"))
    if author.get("__typename") != "Bot" or not _p().dependabot.is_dependabot(
        author.get("login")
    ):
        return None, None, _p().Eligibility(False, "not-dependabot-authored")
    commits = _p().pull_request_commits_once(
        f"{owner}/{name}",
        number,
        _p().json_object(pr.get("head")).get("sha"),
        lambda: _p()._paginated(
            f"repos/{owner}/{name}/pulls/{number}/commits?per_page=100",
            f"#{number} commits",
        ),
    )
    total = pr.get("commits")
    if not isinstance(total, int) or isinstance(total, bool) or total != len(commits):
        return (
            None,
            None,
            _p().Eligibility(False, f"commits-listed:{len(commits)}-of:{total}"),
        )
    head = str(_p().json_object(pr.get("head")).get("sha") or "")
    ci = _p()._ci_status(owner, name, head)
    if ci == "unreadable":
        return None, None, _p().Eligibility(False, "ci-status:unreadable")
    return commits, ci, None


def _dependabot_majors(tier: Any) -> list[str]:
    disagree = "sources-disagree" in tier.reasons
    return [
        u.name
        if u.major
        else f"{u.name}(unreadable)"
        if u.major is None
        else f"{u.name}(disagree)"
        for u in tier.updates
        if u.major is not False or disagree
    ] or ([] if tier.updates else ["updates(unreadable)"])


def _dependabot_review_and_gates(
    repo: str,
    number: int,
    opts: _DependabotOptions,
    state: tuple[list[dict[str, Any]], str, Any],
) -> Eligibility:
    owner, name = _p()._split_repo(repo)
    commits, ci, tier = state
    head = str(_p().json_object(opts.pr.get("head")).get("sha") or "")
    lane_commits = None
    if tier.tier != _p().dependabot.AUTO:
        comments = _p()._paginated(
            f"repos/{owner}/{name}/issues/{number}/comments?per_page=100",
            f"#{number} comments",
        )
        run, why = _p().dependabot.merge_verdict(
            comments, str(opts.agent_identity), head
        )
        if run is None:
            return _p().Eligibility(
                False, f"dependabot-review:{tier.reason};{why}", dependabot=tier
            )
        tier = _p().replace(tier, approved=run)
        lane_commits = opts.agent_identity
    refusal = _p().dependabot.commits_refusal(
        commits, lane_commits
    ) or _p()._dependabot_pushes(owner, name, number, opts.pr, commits, lane_commits)
    if refusal:
        return _p().Eligibility(False, refusal, "C2", dependabot=tier)
    if ci != "success":
        return _p().Eligibility(False, f"ci-status:{ci}", "C2", dependabot=tier)
    blockers = _p()._human_blockers(owner, name, number, str(opts.agent_identity or ""))
    if blockers:
        return _p().Eligibility(
            False,
            f"human-blocking-comment:{','.join(blockers)}",
            "C2",
            dependabot=tier,
        )
    return _p().Eligibility(True, None, "C2", dependabot=tier)


def dependabot_eligibility(repo: str, number: int, **kwargs: Any) -> Eligibility:
    """Whether the pr-merge lane may merge a Dependabot pull request: not a
    fork, opened by Dependabot's App; tier `auto` (`babysit_dependabot.classify`),
    or tier `review` with the lanes App's `verdict=merge` round marker at the
    current head (`merge_verdict`) and, under `hold_majors`
    (`merge.dependabot.majors: hold`), no major or unreadable update, where a diff beyond the manifests, lock
    files and `uses:` repins Dependabot manages, or a lanes App commit, also
    makes the tier `review`;
    every commit Dependabot's (plus, after a review, the lanes App's
    `[dependabot skip]` fixes) and every push Dependabot's (or that commit's
    pusher's), never demoted, always refused; a green `ci-status` on
    the head; and no human blocking comment. A running `ci-status` waits. The
    rung and its cap still bind it. No closing issue and no denied-path rule: `ci-status` is the gate. The
    hold labels are the gate's, as for every pull
    request. `.github/dependabot.yml` and the Dependabot policy bind at the
    base and at the default branch head `main_sha` (`_dependabot_main_sha`
    of `branch` when None), each by the rule that only tightens."""
    opts = _DependabotOptions(**kwargs)
    owner, name = _p()._split_repo(repo)
    try:
        main_sha = opts.main_sha or _p()._dependabot_main_sha(repo, opts.branch)
        commits, ci, rejected = _dependabot_precheck(owner, name, number, opts.pr)
        if rejected is not None:
            return rejected
        assert commits is not None and ci is not None
        title = str(opts.pr.get("title") or "")
        body = str(opts.pr.get("body") or "")
        head_ref = str(_p().json_object(opts.pr.get("head")).get("ref") or "")
        tier = _p().dependabot.classify(
            title, body, head_ref, ci, _p().dependabot.ClassifyContext(commits=commits)
        )
        files = _p()._commit_files(owner, name)
        refusal = _p().dependabot.commits_refusal(commits, opts.agent_identity)
        if refusal:
            return _p().Eligibility(False, refusal, "C2", dependabot=tier)
        content, refusal, paths = _p()._dependabot_content(
            owner, name, number, opts.pr, commits, files, main_sha, opts.agent_identity
        )
        if refusal:
            return _p().Eligibility(False, refusal, "C2", dependabot=tier)
        policies = _p()._dependabot_policies(owner, name, opts.pr, main_sha)
        tier = _p().dependabot.classify(
            title,
            body,
            head_ref,
            ci,
            _p().dependabot.ClassifyContext(
                commits=commits,
                own=tuple(_p().dependabot.own_globs(p) for p in policies),
            ),
        )
        listed = _p()._review_only(repo, opts.pr, tier.updates, paths, policies)
        lane_fix = _p().dependabot.commits_refusal(commits)
        added = tuple(r for r in (lane_fix, content, *listed) if r)
        if not added and tier.tier == _p().dependabot.AUTO:
            added = _p().dependabot.provenance_reasons(
                tier.updates, tier.ecosystem, _p()._registry_json
            )
        if added:
            tier = _p().replace(
                tier, tier=_p().dependabot.REVIEW, reasons=(*tier.reasons, *added)
            )
        majors = _dependabot_majors(tier)
        if opts.hold_majors and majors:
            return _p().Eligibility(
                False,
                f"{_p().MAJOR_HELD}:{','.join(majors)}",
                "C2",
                dependabot=tier,
            )
        return _dependabot_review_and_gates(repo, number, opts, (commits, ci, tier))
    except _p().PolicyReadError as exc:
        return _p().Eligibility(False, f"unreadable: {exc}")


__all__ = (
    "_registry_json",
    "_commit_files",
    "_ci_status",
    "dependabot_eligibility",
)
