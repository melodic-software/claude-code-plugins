"""Pass supersession, same-change diff, and relink verification mixin for Reader."""

from __future__ import annotations

import importlib
import sys
from collections.abc import Callable
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, json_array, json_object
from babysit_verify_evidence_constants import (
    BODY_NOTE,
    NOTES_MAX,
    PASSES,
    RELINK_QUERY,
    verdict_name,
)
from babysit_verify_evidence_models import (
    _issue_numbers,
    _linked_numbers,
    _UnreadableError,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


def _is_own_fail(record: dict[str, Any], number: int, sha: str) -> bool:
    return (
        record.get("pr") == number
        and record.get("head_sha") == sha
        and record.get("verdict") == "fail"
    )


class _ReaderSupersedeMixin:
    def pass_link(self, number: int, head: str) -> dict[str, Any]:
        """What the last judgment of `number` at `head` read for
        merge-holds.mjs, with no read of its own but one."""
        ve = _ve()
        passes = sorted(
            self._head_passes.get(number, []),
            key=lambda p: (
                PASSES.index(match[3]) if (match := verdict_name(p[1])) else 0,
                match is not None and match[4] is not None,
            ),
        )
        record: Any = None
        for wait in (*ve.PASS_RECORD_WAITS, None) if passes else ():
            try:
                record = self._record(*passes[0])
                break
            except _UnreadableError as exc:
                print(f"pass-out: {exc}", file=sys.stderr)
                if (
                    wait is None
                    or not ve._transient(str(exc))
                    or wait > ve.listing_cap()[0]
                ):
                    break
                ve._listing_sleep(wait)
        return {
            "head": head,
            "verdicts": [
                {
                    "name": name,
                    "verdict": match[3] if (match := verdict_name(name)) else None,
                    "runId": run_id,
                    "artifact": artifact,
                    "run": self._pass_runs.get(run_id),
                }
                for run_id, name, artifact in passes
            ],
            "record": record,
            "closing": self._closing_refs.get(number),
        }

    def _created_bounds(self, run_ids: list[int]) -> tuple[datetime, datetime] | None:
        """When the first and the last of `run_ids` were created; None when
        any time cannot be read."""
        created = [self._fresh_created(run_id) for run_id in run_ids]
        known = [at for at in created if at is not None]
        return (min(known), max(known)) if len(known) == len(created) else None

    def _passes_follow(
        self, fail_runs: list[int], passes: list[tuple[int, str, Any]]
    ) -> bool:
        """Every counted pass at the head was judged after every counted
        FAIL: each pass's run was created after each FAIL's run."""
        if not passes:
            return False
        failed = self._created_bounds(fail_runs)
        passed = self._created_bounds([run_id for run_id, _, _ in passes])
        return failed is not None and passed is not None and failed[1] < passed[0]

    def _digest(self, sha: str) -> str | None:
        """`change_digest` of the pull request's own change at `sha`: the
        diff from its merge base with the branch to `sha`."""
        ve = _ve()
        if sha not in self._digests:
            label = f"compare {self.branch}...{sha}"
            try:
                diff = ve.postmerge.gh_capture(
                    [
                        "api",
                        "-H",
                        "Accept: application/vnd.github.diff",
                        f"repos/{self.repo}/compare/{self.branch}...{sha}",
                    ],
                    env_overrides=self._env(),
                )
            except (RuntimeError, ValueError, OSError) as exc:
                raise _UnreadableError(f"{label}: {exc}") from exc
            if diff.returncode == 0:
                self._digests[sha] = ve.change_digest(diff.stdout)
            elif ve.gh_http_status(diff.stderr or "") == 404:
                self._digests[sha] = None
            else:
                raise _UnreadableError(
                    f"{label}: {(diff.stderr or '').strip() or diff.returncode}"
                )
        return self._digests[sha]

    def _change_differs(
        self,
        head: str,
        failed: set[str],
        same_change_clears: Callable[[str], bool] | None = None,
    ) -> bool:
        """The pull request's change at the head differs from its change at
        every FAILed head, or `same_change_clears` clears the head."""
        own = self._digest(head)
        return own is not None and all(
            (other := self._digest(sha)) is not None
            and (
                other != own
                or (same_change_clears is not None and same_change_clears(sha))
            )
            for sha in sorted(failed)
        )

    def _wider_pass(
        self,
        number: int,
        sha: str,
        fail_artifacts: dict[str, list[tuple[int, str, Any]]],
        passes: list[tuple[int, str, Any]],
    ) -> bool:
        """Every counted FAIL at `sha` records `spec_kind` `refs` for pull
        request `number` at `sha`, and every counted pass at the head records
        `spec_kind` `closes` with exactly the linked issues each FAIL records."""
        fails = fail_artifacts.get(sha, [])
        if not passes or not fails:
            return False
        try:
            sliced: set[frozenset[int]] = set()
            for run_id, name, artifact in fails:
                record = self._record(run_id, name, artifact)
                if (
                    not _is_own_fail(record, number, sha)
                    or record.get("spec_kind") != "refs"
                ):
                    return False
                sliced.add(_issue_numbers(record))
            for run_id, name, artifact in passes:
                record = self._record(run_id, name, artifact)
                if (
                    record.get("spec_kind") != "closes"
                    or {_issue_numbers(record)} != sliced
                ):
                    return False
        except _UnreadableError:
            return False
        return True

    def _fail_linked_sets(
        self, number: int, sha: str, fails: list[tuple[int, str, Any]]
    ) -> set[frozenset[int]] | None:
        judged: set[frozenset[int]] = set()
        for run_id, name, artifact in fails:
            record = self._record(run_id, name, artifact)
            if not _is_own_fail(record, number, sha):
                return None
            judged.add(_linked_numbers(record))
        return judged

    def _pass_relink_windows_ok(
        self,
        number: int,
        run_id: int,
        bounds: tuple[datetime, datetime],
        flags: tuple[bool, bool],
    ) -> bool:
        first, last = bounds
        body, merge_only = flags
        since = last if body else first
        ends = [_ve().postmerge._time(self._updated.get(run_id))]
        if merge_only:
            begun = self._fresh_created(run_id)
            if begun is None:
                return False
            ends.append(begun)
        return all(
            self._relinked_by_people(number, since, end, body_edit=body)
            and (
                body
                or not merge_only
                or self._relinked_by_people(number, last, end, body_edit=True)
            )
            for end in ends
        )

    def _superseded(
        self,
        number: int,
        sha: str,
        fail_artifacts: dict[str, list[tuple[int, str, Any]]],
        passes: list[tuple[int, str, Any]],
        *,
        judged_at: str | None = None,
    ) -> bool:
        """The pull request's linked issues or body changed after its FAIL at
        `sha`, by trusted people only, and it passed at `judged_at` since."""
        pm = _ve().postmerge
        judged_at = judged_at or sha
        fails = fail_artifacts.get(sha, [])
        if not passes or not fails:
            return False
        try:
            judged = self._fail_linked_sets(number, sha, fails)
            if judged is None:
                return False
            same: list[bool] = []
            for run_id, name, artifact in passes:
                record = self._record(run_id, name, artifact)
                if record.get("pr") != number or record.get("head_sha") != judged_at:
                    return False
                same.append(_linked_numbers(record) in judged)
            fail_runs = [r for r, _, _ in fails]
            if not self._passes_follow(fail_runs, passes):
                return False
            bounds = self._created_bounds(fail_runs)
            if bounds is None:
                return False
            merge_only = judged_at != sha
            for (run_id, _, _), body in zip(passes, same, strict=True):
                if not self._pass_relink_windows_ok(
                    number, run_id, bounds, (body, merge_only)
                ):
                    return False
        except (_UnreadableError, pm.PostMergeReadError):
            return False
        return True

    def _body_fixed(
        self,
        number: int,
        sha: str,
        fail_artifacts: dict[str, list[tuple[int, str, Any]]],
        passes: list[tuple[int, str, Any]],
    ) -> bool:
        """Every counted FAIL at `sha` asked for a body change alone, and a
        trusted person edited the body before each counted pass."""
        pm = _ve().postmerge
        fails = fail_artifacts.get(sha, [])
        if not passes or not fails:
            return False
        try:
            for run_id, name, artifact in fails:
                record = self._record(run_id, name, artifact)
                notes = record.get("notes")
                if (
                    not _is_own_fail(record, number, sha)
                    or not is_json_array(notes)
                    or not 0 < len(notes) < NOTES_MAX
                    or not all(
                        isinstance(n, str) and n.startswith(BODY_NOTE) for n in notes
                    )
                ):
                    return False
            bounds = self._created_bounds([r for r, _, _ in fails])
            if bounds is None:
                return False
            _, last = bounds
            for run_id, _, _ in passes:
                begun = self._fresh_created(run_id)
                if begun is None or not (
                    self._relinked_by_people(number, last, begun, body_edit=True)
                    and self._relinked_by_people(
                        number, last, pm._time(self._updated.get(run_id))
                    )
                ):
                    return False
        except (_UnreadableError, pm.PostMergeReadError):
            return False
        return True

    def _amended_decision_times(
        self, number: int, issues: frozenset[int]
    ) -> list[datetime]:
        ve = _ve()
        live = self._live_issues.get(number)
        if live is None:
            live = self._live_issues[number] = self._closing_issues(number)
        amended: list[datetime] = []
        for n in issues & set(live):
            nodes = json_array(json_object(live[n].get("comments")).get("nodes"))
            trusted = self._spec_comments(nodes)
            amended += [
                ve.postmerge._time(c.get("createdAt"))
                for c in map(json_object, nodes)
                if (c.get("databaseId"), c.get("updatedAt")) in trusted
                and not ve.merge_policy.decision_gaps(c.get("body"))
            ]
        return amended

    def _spec_amended(
        self,
        number: int,
        sha: str,
        fail_artifacts: dict[str, list[tuple[int, str, Any]]],
        passes: list[tuple[int, str, Any]],
    ) -> bool:
        """Every counted FAIL at `sha` and pass at the head record the same
        linked issues, and a trusted person recorded an owner decision on one
        of them between the last FAIL and each pass."""
        pm = _ve().postmerge
        fails = fail_artifacts.get(sha, [])
        if not passes or not fails:
            return False
        try:
            judged = self._fail_linked_sets(number, sha, fails)
            if judged is None or len(judged) != 1:
                return False
            issues = next(iter(judged))
            bounds = self._created_bounds([r for r, _, _ in fails])
            if bounds is None:
                return False
            _, last = bounds
            amended = self._amended_decision_times(number, issues)
            for run_id, name, artifact in passes:
                record = self._record(run_id, name, artifact)
                if _linked_numbers(record) != issues:
                    return False
                begun = self._fresh_created(run_id)
                if begun is None or not any(last < at <= begun for at in amended):
                    return False
        except (_UnreadableError, pm.PostMergeReadError):
            return False
        return True

    def _relinked_by_people(
        self, number: int, since: datetime, until: datetime, *, body_edit: bool = False
    ) -> bool:
        """At least one body edit or issue connect or disconnect on the pull
        request falls from `since` to `until`, and every one there was a
        trusted person's (`_trusted_actor`)."""
        pm = _ve().postmerge
        if number not in self._relinks:
            try:
                self._relinks[number] = json_object(
                    self._graphql(RELINK_QUERY, number, "relink events").get(
                        "pullRequest"
                    )
                )
            except _UnreadableError:
                self._relinks[number] = {}
        pull = self._relinks[number]
        edits = json_object(pull.get("userContentEdits"))
        events = json_object(pull.get("timelineItems"))
        if not (
            is_json_array(edits.get("nodes"))
            and edits.get("totalCount") == len(edits["nodes"])
            and is_json_array(events.get("nodes"))
            and events.get("filteredCount") == len(events["nodes"])
        ):
            return False
        acts = [
            (node.get("editedAt"), node.get("editor"), True)
            for node in map(json_object, edits["nodes"])
        ] + [
            (node.get("createdAt"), node.get("actor"), False)
            for node in map(json_object, events["nodes"])
        ]
        try:
            inside = [
                (json_object(actor), edit)
                for at, actor, edit in acts
                if since <= pm._time(at) <= until
            ]
            return any(edit or not body_edit for _, edit in inside) and all(
                self._trusted_actor(actor.get("__typename"), actor.get("databaseId"))
                for actor, _ in inside
            )
        except (_UnreadableError, pm.PostMergeReadError):
            return False


__all__ = ["_ReaderSupersedeMixin"]
