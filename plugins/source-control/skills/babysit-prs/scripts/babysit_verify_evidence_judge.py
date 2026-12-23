"""Evidence judgment, late-pass lookup, and artifact scanning mixin for Reader."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import UTC, datetime, timedelta
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, json_object
from babysit_verify_evidence_constants import (
    EARLIER_FAIL,
    FAIL,
    FAIL_PREFIX_RE,
    LATE_PASS_PREFIX,
    MISSING,
    PASSES,
    REPEATED_FAIL,
    SPEC_CHANGED,
    STANDING,
    SUPERSEDE_PREFIX,
    TOO_OLD,
    TOO_OLD_DAYS,
    UNREADABLE,
    UNTRUSTED_SPEC,
    named_issues,
    verdict_name,
)
from babysit_verify_evidence_models import (
    COUNTED,
    FOREIGN,
    UNREAD,
    Evidence,
    Verdict,
    _heads,
    _is_artifact_id,
    _listed_entry,
    _UnreadableError,
    head_ref_digest,
)
from babysit_verify_evidence_pass_check import _PassRefusalRequest


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass
class _ScanState:
    number: int
    head: str
    head_ref: str
    commits: set[str]
    verdicts: list[Verdict] = field(default_factory=list)
    passes: list[tuple[int, str, Any]] = field(default_factory=list)
    other_passes: dict[str, list[tuple[int, str, Any]]] = field(default_factory=dict)
    fail_artifacts: dict[str, list[tuple[int, str, Any]]] = field(default_factory=dict)
    ignored: int = 0
    unreadable: str | None = None
    unread_pass: str | None = None
    failed_by_pr: dict[int, set[str]] = field(default_factory=dict)
    unread_prs: dict[int, list[Any]] = field(default_factory=dict)
    failed_by_issue: dict[int, set[tuple[int, str]]] = field(default_factory=dict)
    unread_issues: dict[int, set[int]] = field(default_factory=dict)
    fail_times: dict[tuple[int, str], list[Any]] = field(default_factory=dict)


class _ReaderJudgeMixin:
    _elsewhere: Callable[[_ScanState], tuple[dict[Any, Any], set[str]]]
    _pass_refusal: Callable[[_PassRefusalRequest], str | None]
    _passes_follow: Callable[[list[int], list[tuple[int, str, Any]]], bool]

    def evidence(
        self,
        number: int,
        head: str,
        pr: dict[str, Any] | None = None,
        *,
        provisional: bool = False,
    ) -> Evidence:
        """The judgment at `head`, on a listing begun at most
        `listing_max_age` before it. A `provisional` one takes the listing at
        hand at any age and reads late passes on a saved-listing `MISSING`."""
        ve = _ve()
        judged = self._judge(number, head, pr, any_age=provisional)
        if not provisional:
            return judged
        if (
            judged.refusal is not None
            and judged.refusal not in STANDING
            and self._fetched_at is not None
            and not ve._recent(self._fetched_at, self.listing_max_age)
        ):
            judged = self._judge(number, head, pr, any_age=False)
        if judged.refusal == MISSING and self._saved:
            return self._late_pass(number, head, pr, judged)
        return judged

    def _late_pass(
        self, number: int, head: str, pr: dict[str, Any] | None, missing: Evidence
    ) -> Evidence:
        """The provisional judgment at `head` with any pass uploaded since the
        run's saved listing was read, else `missing`."""
        ve = _ve()
        held = {a.get("id") for a in self._artifacts or ()}
        transient = self._page_transient
        deadline = ve._listing_deadline()
        found: list[dict[str, Any]] = []
        try:
            for verdict in PASSES:
                name = f"pr-verify-{number}-{head}-{verdict}"
                read = self._api_object(
                    f"repos/{self.repo}/actions/artifacts"
                    f"?name={name}&per_page={ve.LISTING_PAGE_SIZE}",
                    deadline,
                )
                if not isinstance(read, tuple):
                    return missing
                items = read[0].get("artifacts")
                if (
                    not is_json_array(items)
                    or read[0].get("total_count") != len(items)
                    or not all(map(_listed_entry, items))
                ):
                    return missing
                found += [
                    a
                    for a in items
                    if a.get("name") == name
                    and a["expired"] is False
                    and a["id"] not in held
                ]
        finally:
            self._page_transient = transient
        if not found:
            return missing
        listing = self._artifacts or []
        self._artifacts = [*found, *listing]
        try:
            late = self._judge(number, head, pr, any_age=True)
        finally:
            self._artifacts = listing
        print(
            f"{LATE_PASS_PREFIX} "
            + json.dumps(
                {"pr": number, "found": len(found), "allowed": late.refusal is None}
            ),
            file=sys.stderr,
        )
        return late if late.refusal is None else missing

    def _judge(
        self, number: int, head: str, pr: dict[str, Any] | None, *, any_age: bool
    ) -> Evidence:
        pm = _ve().postmerge
        self._any_age = any_age
        try:
            return self._evidence(number, head, pr)
        except (_UnreadableError, pm.PostMergeReadError) as exc:
            return Evidence(UNREADABLE, head, (), 0, str(exc))
        finally:
            self._any_age = False

    def _scan_pass_item(
        self, scan: _ScanState, item: dict[str, Any], name: str, match: Any, run_id: int
    ) -> None:
        pr_n, sha, verdict = int(match[1]), match[2], match[3]
        if pr_n != scan.number:
            return
        if sha != scan.head:
            scan.other_passes.setdefault(sha, []).append((run_id, name, item.get("id")))
            return
        state = self._run_state(run_id)
        if state == COUNTED:
            scan.verdicts.append(Verdict(sha, verdict, run_id))
            scan.passes.append((run_id, name, item.get("id")))
        else:
            scan.unread_pass = scan.unread_pass or (
                f"run of {name}" if state == UNREAD else None
            )
            scan.ignored += 1

    def _fail_matches_head_ref(
        self,
        scan: _ScanState,
        item: dict[str, Any],
        name: str,
        match: Any,
        run_id: int,
    ) -> bool:
        if match[4] is not None:
            return bool(scan.head_ref and head_ref_digest(scan.head_ref) == match[4])
        try:
            recorded = self._head_ref(run_id, name, item.get("id"), scan.head_ref)
        except _UnreadableError:
            scan.unreadable = scan.unreadable or f"record of {name}"
            return False
        return bool(scan.head_ref and recorded == scan.head_ref)

    def _scan_fail_item(
        self, scan: _ScanState, item: dict[str, Any], name: str, match: Any, run_id: int
    ) -> None:
        pr_n, sha, verdict = int(match[1]), match[2], match[3]
        tied = pr_n == scan.number or sha in scan.commits
        state = self._run_state(run_id, shared=True)
        if state == FOREIGN:
            scan.ignored += 1
            return
        if state == UNREAD:
            scan.unread_prs.setdefault(pr_n, []).append(item.get("created_at"))
            for issue in named_issues(match):
                scan.unread_issues.setdefault(issue, set()).add(pr_n)
            if tied:
                scan.unreadable = scan.unreadable or f"run of {name}"
            else:
                scan.ignored += 1
            return
        scan.failed_by_pr.setdefault(pr_n, set()).add(sha)
        scan.fail_times.setdefault((pr_n, sha), []).append(item.get("created_at"))
        self._fail_runs.setdefault((pr_n, sha), []).append(run_id)
        for issue in named_issues(match):
            scan.failed_by_issue.setdefault(issue, set()).add((pr_n, sha))
        if not tied and not self._fail_matches_head_ref(
            scan, item, name, match, run_id
        ):
            return
        if not tied and self._finished(pr_n):
            return
        if self._draft_judged(sha, run_id):
            scan.ignored += 1
            return
        scan.verdicts.append(Verdict(sha, verdict, run_id))
        scan.fail_artifacts.setdefault(sha, []).append((run_id, name, item.get("id")))

    def _scan_artifacts(self, scan: _ScanState) -> None:
        self._fail_runs = {}
        artifacts = self._verdict_artifacts(
            scan.number, scan.head, scan.head_ref, scan.commits
        )
        for item in map(json_object, artifacts):
            if item.get("expired") is not False:
                continue
            name = str(item.get("name") or "")
            match = verdict_name(name)
            if not match:
                if (off := FAIL_PREFIX_RE.match(name)) is not None:
                    digits = off[1].lstrip("0")
                    hold, unread = self._off_grammar(
                        item,
                        name,
                        digits == str(scan.number) or off[2] in scan.commits,
                    )
                    scan.unreadable = scan.unreadable or hold
                    if unread and len(digits) <= 10:
                        scan.unread_prs.setdefault(int(digits or "0"), []).append(
                            item.get("created_at")
                        )
                continue
            run_id = json_object(item.get("workflow_run")).get("id")
            if not _is_artifact_id(run_id):
                scan.ignored += 1
                continue
            if match[3] in PASSES:
                self._scan_pass_item(scan, item, name, match, run_id)
            else:
                self._scan_fail_item(scan, item, name, match, run_id)

    def _sha_superseded(self, scan: _ScanState, sha: str) -> bool:
        at = (
            scan.passes
            if sha == scan.head
            else [
                p
                for p in scan.other_passes.get(sha, [])
                if self._run_state(p[0]) == COUNTED
            ]
        )
        return self._superseded(scan.number, sha, scan.fail_artifacts, at)

    def _earlier_fail_stands(
        self, scan: _ScanState, fails: list[Verdict], failed: set[str]
    ) -> bool:
        mp = _ve().merge_policy
        if not fails:
            return False
        if not self._passes_follow([v.run_id for v in fails], scan.passes):
            return True
        if self.earlier_fail_supersede != mp.SAME_CHANGE_CARRIES:
            return False
        return not self._change_differs(
            scan.head,
            failed,
            lambda sha: (
                self._wider_pass(scan.number, sha, scan.fail_artifacts, scan.passes)
                or self._sha_superseded(scan, sha)
                or self._superseded(
                    scan.number,
                    sha,
                    scan.fail_artifacts,
                    scan.passes,
                    judged_at=scan.head,
                )
                or self._body_fixed(scan.number, sha, scan.fail_artifacts, scan.passes)
                or self._spec_amended(
                    scan.number, sha, scan.fail_artifacts, scan.passes
                )
            ),
        )

    def _decide_evidence(
        self,
        scan: _ScanState,
        pr: dict[str, Any],
        created: datetime,
        too_old: bool,
    ) -> tuple[str | None, str | None, bool]:
        fails = [v for v in scan.verdicts if v.verdict == "fail"]
        failed = {v.sha for v in fails}
        head_superseded = scan.head in failed and self._sha_superseded(scan, scan.head)
        if scan.head in failed and not head_superseded:
            if len(failed) >= self.max_fails:
                return (
                    REPEATED_FAIL,
                    f"fails at {len(failed)} heads ({_heads(failed)}), the cap is {self.max_fails}",
                    False,
                )
            heads = failed | self._elsewhere(scan)[1]
            if len(heads) >= self.max_fails:
                capped = (
                    f"fails at {len(heads)} heads of this and other "
                    f"pull requests for its issues ({_heads(heads)}), "
                    f"the cap is {self.max_fails}"
                )
                return REPEATED_FAIL, capped, False
            return FAIL, scan.unreadable, False
        if self._earlier_fail_stands(scan, fails, failed):
            return EARLIER_FAIL, scan.unreadable, head_superseded
        if scan.unreadable:
            return UNREADABLE, scan.unreadable, head_superseded
        if scan.passes:
            live = self._elsewhere(scan)[0]
            refusals = {
                self._pass_refusal(
                    _PassRefusalRequest(
                        run_id=run_id,
                        name=name,
                        number=scan.number,
                        head=scan.head,
                        live=live,
                        pr=pr,
                        artifact_id=artifact,
                    )
                )
                for run_id, name, artifact in self._newest(scan.passes)
            }
            refusal = next(
                (r for r in (SPEC_CHANGED, UNTRUSTED_SPEC) if r in refusals),
                None,
            )
            return refusal, scan.unreadable, head_superseded
        if scan.unread_pass:
            return UNREADABLE, scan.unread_pass, head_superseded
        if too_old:
            return TOO_OLD, f"created {created.isoformat()}", head_superseded
        return MISSING, scan.unreadable, head_superseded

    def _evidence(self, number: int, head: str, pr: dict[str, Any] | None) -> Evidence:
        ve = _ve()
        if pr is None:
            try:
                pr = ve.merge_policy.pull_request(self.repo, number)
            except ve.merge_policy.PolicyReadError as exc:
                raise _UnreadableError(str(exc)) from exc
        pr = json_object(pr)
        created = ve.postmerge._time(pr.get("created_at"))
        now = self.now or datetime.now(UTC)
        too_old = now - created > timedelta(days=TOO_OLD_DAYS)
        head_ref = str(json_object(pr.get("head")).get("ref") or "")
        commits = self._commits(number, head) | {head}
        scan = _ScanState(number=number, head=head, head_ref=head_ref, commits=commits)
        self._head_passes[number] = scan.passes
        self._scan_artifacts(scan)
        self.fail_artifacts[number] = scan.fail_artifacts
        refusal, detail, head_superseded = self._decide_evidence(
            scan, pr, created, too_old
        )
        failed = {v.sha for v in scan.verdicts if v.verdict == "fail"}
        cleared = sorted(failed - {head})
        if cleared and refusal not in (FAIL, REPEATED_FAIL, EARLIER_FAIL):
            print(
                f"{SUPERSEDE_PREFIX} "
                + json.dumps(
                    {
                        "pr": number,
                        "head": head,
                        "failedHeads": cleared,
                        "at": (self.now or datetime.now(UTC)).isoformat(),
                        "mode": self.earlier_fail_supersede,
                    }
                ),
                file=sys.stderr,
            )
        return Evidence(
            refusal, head, tuple(scan.verdicts), scan.ignored, detail, head_superseded
        )

    def _off_grammar(
        self, item: dict[str, Any], name: str, tied: bool
    ) -> tuple[str | None, bool]:
        """Why a FAIL-shaped name no reader takes holds, and whether its run
        cannot be read."""
        run_id = json_object(item.get("workflow_run")).get("id")
        if not _is_artifact_id(run_id):
            return None, False
        state = self._run_state(run_id, shared=True)
        if state == FOREIGN:
            return None, False
        if state == UNREAD and not tied:
            return None, True
        return f"off-grammar FAIL name {name}", state == UNREAD


__all__ = ["_ReaderJudgeMixin"]
