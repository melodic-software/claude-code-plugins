"""Regression filtering, demoting checks, quarantine excuse lookup, and flake finality mixin for _Context."""

from __future__ import annotations

import importlib
import sys
from datetime import datetime, timedelta
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import DEMOTION_FILERS, QUARANTINE_CHANGED
from babysit_postmerge_models import (
    PostMergeReadError,
    Quarantine,
    Run,
    _quarantined_suite,
    _time,
    check_key,
    is_gate_suite,
    quarantine_title,
)
from babysit_util import json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


class _ContextQuarantineMixin:
    def regressions(self, signal: str, run: Run, merged_at: datetime) -> frozenset[str]:
        """The checks failing on red full run `run` that were not failing on
        the newest completed run of the same event before the merge, less the
        test legs whose every failing suite is excused (`demoting`), plus
        any check failing on both whose suite's quarantine has expired
        (`expired`): a persistent failure would otherwise sit in the
        baseline for good. With no such run, every failing check counts, as
        before the baseline existed."""
        attempt = 2 if run.id in self.red_on_rerun else 1
        failing = self.failing_checks(run, attempt)
        baseline = self._baseline(signal, merged_at) if failing else None
        before = {check_key(c) for c in baseline or ()}
        new = (
            failing
            if baseline is None
            else frozenset(c for c in failing if check_key(c) not in before)
        )
        demote = self.demoting(run, attempt, new) if new else new
        return demote | self.expired(run, attempt, failing - new)

    def expired(self, run: Run, attempt: int, checks: frozenset[str]) -> frozenset[str]:
        """The checks among `checks`, failing on `attempt` of `run` and
        already failing before, with a failing suite under an open quarantine
        issue older than `merge.quarantine-days`. A gate suite has no
        quarantine, and a check whose suites cannot be named stays excused as
        a pre-existing failure."""
        named = {
            c: suites
            for c in checks
            if (suites := self.failing_suites(run, attempt, c))
        }
        if not named:
            return frozenset()
        issues = self._quarantine_issues()
        days = self._quarantine_days(run)
        expired: set[str] = set()
        for check, suites in named.items():
            for suite in suites:
                issue = None if is_gate_suite(suite) else issues.get(suite)
                if issue is None:
                    continue
                ends = self._excuse_ends(issue, days)
                if self.now >= ends:
                    expired.add(check)
                else:
                    self.excuse_until(ends)
        return frozenset(expired)

    def demoting(
        self, run: Run, attempt: int, checks: frozenset[str]
    ) -> frozenset[str]:
        """The checks among `checks` (failing on `attempt` of `run`) that
        demote: any whose suites cannot be named, and any with a failing
        suite that is a gate suite, is in the merges' affected set (or no set
        can be computed), failed again on a re-run with no excuse
        (`_repeat_excused`), or is outside the set under an
        expired quarantine issue. Each other failing suite, outside the set,
        is recorded in `quarantines`."""
        key = (run.id, attempt, checks)
        if key in self.demoting_cache:
            return self.demoting_cache[key]
        named = {c: self.failing_suites(run, attempt, c) for c in checks}
        demote = {c for c, suites in named.items() if suites is None}
        judged = {c: suites for c, suites in named.items() if suites is not None}
        sighting = f"{run.url}/attempts/{attempt}"
        excused: list[Quarantine] = []
        if judged:
            issues = self._quarantine_issues()
            days = self._quarantine_days(run)
            for check, suites in judged.items():
                for suite in sorted(suites):
                    if (
                        is_gate_suite(suite)
                        or (affected := self.affected(run)) is None
                        or suite in affected
                        or (
                            attempt > 1
                            and not self._repeat_excused(run, attempt, check, suite)
                        )
                    ):
                        demote.add(check)
                        continue
                    issue = issues.get(suite)
                    ends = None if issue is None else self._excuse_ends(issue, days)
                    if ends is not None and self.now >= ends:
                        demote.add(check)
                    else:
                        if ends is not None:
                            self.excuse_until(ends)
                        excused.append(Quarantine(suite, sighting, run.head_sha))
        for q in excused:
            self.quarantines[(q.suite, q.run_url)] = q
        self.demoting_cache[key] = frozenset(demote)
        return self.demoting_cache[key]

    def _repeat_excused(self, run: Run, attempt: int, check: str, suite: str) -> bool:
        """Whether `suite`, failing `check` again on re-run `attempt` of `run`,
        has an excuse: on an earlier attempt of the same commit its leg
        concluded success, or names other failures but not it, so it is
        non-deterministic, or a full run at the
        last green commit failed it on some attempt, so the merges did not
        cause it. An attempt whose suites cannot be named shows neither."""
        for earlier in range(1, attempt):
            names = self.failing_suites(run, earlier, check)
            if check in self.passed_jobs[(run.id, earlier)] or (
                names is not None and suite not in names
            ):
                return True
        green = self._last_green(run)
        return green is not None and any(
            suite in (self.failing_suites(r, n, failing) or ())
            for r in self._full_runs_at(green.head_sha)
            for n in range(1, r.attempt + (r.conclusion != "success"))
            for failing in self.failing_checks(r, n)
        )

    def _excuse_ends(self, issue: dict[str, Any], days: int) -> datetime:
        """When quarantine issue `issue` stops excusing its suite: `days` after
        filing, or now for one changed since filing (`_quarantine_issues`)."""
        if issue.get(QUARANTINE_CHANGED):
            return self.now
        return _time(issue.get("created_at")) + timedelta(days=days)

    def excuse_until(self, ends: datetime) -> None:
        """Note a quarantine excuse that holds until `ends`."""
        if self.excuses_expire_at is None or ends < self.excuses_expire_at:
            self.excuses_expire_at = ends

    def _quarantine_days(self, run: Run) -> int:
        """`merge.quarantine-days` for `run`: the smaller of the value at its
        head and at the last green full run's commit before it (the default
        when there is none), so no merge in the window lengthens its own
        quarantine, and never above `MAX_QUARANTINE_DAYS`."""
        if self.quarantine_days is not None:
            return self.quarantine_days
        if run.id not in self.quarantine_days_cache:
            policy = _pm().policy
            repo = f"{self.owner}/{self.name}"
            green = self._last_green(run)
            self.quarantine_days_cache[run.id] = min(
                policy.read_config_at(repo, run.head_sha).quarantine_days,
                policy.QUARANTINE_DAYS
                if green is None
                else policy.read_config_at(repo, green.head_sha).quarantine_days,
                policy.MAX_QUARANTINE_DAYS,
            )
        return self.quarantine_days_cache[run.id]

    def _quarantine_issues(self) -> dict[str, dict[str, Any]]:
        """Each suite's newest open quarantine issue that a filer opened
        (the agent identity or github-actions[bot]): a quarantine anyone
        else opens counts for nothing. One whose body was edited after filing,
        or whose title is not the one the filer writes for its marker's suite,
        is marked `QUARANTINE_CHANGED`: its suite demotes rather than starts
        over, so an edit cannot extend or move a quarantine."""
        if self.quarantine_issues is None:
            found: dict[str, dict[str, Any]] = {}
            for issue in self._open_records():
                suite = _quarantined_suite(issue.get("body"))
                if suite is None or issue.get("state") != "open":
                    continue
                if suite not in found or str(issue.get("created_at")) > str(
                    found[suite].get("created_at")
                ):
                    found[suite] = issue
            edited = self._edited_issues(
                [
                    i["number"]
                    for i in found.values()
                    if isinstance(i.get("number"), int)
                ]
            )
            self.quarantine_issues = {
                suite: {
                    **issue,
                    QUARANTINE_CHANGED: issue.get("number") in edited
                    or issue.get("title") != quarantine_title(self.branch, suite),
                }
                for suite, issue in found.items()
            }
        return self.quarantine_issues

    def _open_records(self) -> list[dict[str, Any]]:
        """The open issues a filer (the agent identity or github-actions[bot])
        opened, demotion and quarantine records alike, read once per check."""
        if self.open_records is None:
            self.open_records = _pm()._demotion_issues(
                self.owner, self.name, (self.identity, *DEMOTION_FILERS), state="open"
            )
        return self.open_records

    def flake_final(self, run: Run) -> bool:
        """Whether flake `run` can no longer change the merge's verdict: its
        re-run passed (not a newer run superseding it, which holds only within
        the compare budget), `merge.quarantine-days` (`_quarantine_days`) have
        passed since it was created, so any quarantine its attempt 1 started
        has expired, and no open demotion record names it. A failed read
        leaves it not final, so it holds the merge as it did before any of
        these reads ran, rather than making the whole verdict unreadable."""
        if run.id not in self.flaked_on_rerun:
            return False
        pm = _pm()
        try:
            return self.now >= run.created_at + timedelta(
                days=self._quarantine_days(run)
            ) and not any(
                pm._demotes_run(run.url, issue.get("body"))
                for issue in self._open_records()
            )
        except (PostMergeReadError, pm.policy.PolicyReadError):
            return False

    def _edited_issues(self, numbers: list[int]) -> frozenset[int]:
        """The issues among `numbers` whose body was edited after filing, which
        only GraphQL reports. A failed read raises."""
        if not numbers:
            return frozenset()
        fields = " ".join(f"i{n}:issue(number:{n}){{lastEditedAt}}" for n in numbers)
        repository = json_object(
            _pm()
            ._graphql(
                "query PostMergeQuarantineEdits($o:String!,$r:String!){"
                f"repository(owner:$o,name:$r){{{fields}}}}}",
                "quarantine issue edits",
                o=self.owner,
                r=self.name,
            )
            .get("repository")
        )
        return frozenset(
            n
            for n in numbers
            if json_object(repository.get(f"i{n}")).get("lastEditedAt")
        )


__all__ = ["_ContextQuarantineMixin"]
