"""Pass refusal, trusted-list staleness, and merge-queue hold mixin for Reader."""

from __future__ import annotations

import hashlib
import importlib
import sys
from dataclasses import dataclass
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, json_array, json_object
from babysit_verify_evidence_constants import (
    INTENT_PULL_REQUEST,
    QUEUE_READS,
    REFS_MARK,
    SPEC_CHANGED,
    TRUSTED_ACTORS_PATH,
    UNREADABLE,
    UNTRUSTED_SPEC,
)
from babysit_verify_evidence_models import _UnreadableError


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass(frozen=True)
class _PassRefusalRequest:
    run_id: int
    name: str
    number: int
    head: str
    live: dict[Any, Any]
    pr: dict[str, Any] | None = None
    artifact_id: Any = None


class _ReaderPassCheckMixin:
    def _pass_refusal(self, *args: Any, **kwargs: Any) -> str | None:
        """One counted pass at the head against the live closing issues, or,
        for an `intent` `pull-request` verdict, the live title and body."""
        req = _PassRefusalRequest(*args, **kwargs)
        pm = _ve().postmerge
        record = self._record(req.run_id, req.name, req.artifact_id)
        if record.get("pr") != req.number or record.get("head_sha") != req.head:
            raise _UnreadableError(
                f"artifact {req.name} records another pull request or head"
            )
        recorded = record.get("linked_issues")
        if not is_json_array(recorded):
            raise _UnreadableError(f"artifact {req.name} records no linked issues")
        issues = {json_object(i).get("number"): json_object(i) for i in recorded}
        started = pm._time(self._started.get(req.run_id))
        if set(req.live) != set(issues) or any(
            (
                (edited := node.get("lastEditedAt")) is not None
                and pm._time(edited) > started
            )
            or self._spec_comments(
                json_array(json_object(node.get("comments")).get("nodes"))
            )
            != self._recorded_comments(issues[n])
            for n, node in req.live.items()
        ):
            return SPEC_CHANGED
        if req.live and any(n.get(REFS_MARK) for n in req.live.values()) != (
            record.get("spec_kind", "closes") == "refs"
        ):
            return SPEC_CHANGED
        if self._list_changed(record, started):
            return SPEC_CHANGED
        if not issues and record.get("intent") == INTENT_PULL_REQUEST:
            pr = json_object(req.pr)
            text = f"{pr.get('title') or ''}\n\n{pr.get('body') or ''}"
            live_digest = hashlib.sha256(text.encode()).hexdigest()
            return None if record.get("intent_sha256") == live_digest else SPEC_CHANGED
        return None if self._trusted_spec(record, req.pr, req.head) else UNTRUSTED_SPEC

    def _list_changed(self, record: dict[str, Any], started: datetime) -> bool:
        """Whether the trusted list changed since the pass judged it."""
        ve = _ve()
        mp = ve.merge_policy
        tip = self._tip(self.branch)
        owner, _, name = self.repo.partition("/")
        try:
            if not self._list_read:
                standards = mp.opts_in_to_standards(mp.team_yaml_at(owner, name, tip))
                text = (
                    mp.standards_file(standards, mp.STANDARDS_TRUSTED_ACTORS)
                    if standards
                    else None
                )
                if standards and text is None:
                    raise _UnreadableError("the standards trusted-actor list is absent")
                self._list_standards = standards
                self._list_blob = None if text is None else ve.git_blob(text.encode())
                self._list_read = True
            if self._list_blob is None:
                return False
            if "trusted_actors_blob" in record:
                return record["trusted_actors_blob"] != self._list_blob
            if self._list_copy is None:
                self._list_copy = not mp.checkout_lacks(TRUSTED_ACTORS_PATH, tip) and (
                    mp.checkout_file_at(TRUSTED_ACTORS_PATH, tip) is not None
                    or mp._file_at(owner, name, TRUSTED_ACTORS_PATH, tip) is not None
                )
            if self._list_copy:
                return False
            if not self._list_changed_read:
                self._list_changed_at = mp.standards_list_changed_at(
                    self._list_standards
                )
                self._list_changed_read = True
            return self._list_changed_at is not None and started <= ve.postmerge._time(
                self._list_changed_at
            )
        except mp.PolicyReadError as exc:
            raise _UnreadableError(f"trusted-actor list: {exc}") from exc

    def queued_hold(self, number: int) -> str | None:
        """Why a queued entry must leave: no allowing verdict at its live
        head now."""
        ve = _ve()
        try:
            pr = ve.merge_policy.pull_request(self.repo, number)
        except ve.merge_policy.PolicyReadError:
            return UNREADABLE
        if ve.verdict_exemption(self.repo, pr, self) is not None:
            return None
        head = str(json_object(pr.get("head")).get("sha"))
        refusal = self.evidence(number, head, pr).refusal
        if refusal == UNREADABLE and self._queue_reads(pr):
            return QUEUE_READS
        return refusal

    def _queue_reads(self, pr: dict[str, Any]) -> bool:
        """Whether the merge queue's ci-status reads this pull request's
        verdict: the lanes App's, matched by id and type."""
        user = json_object(pr.get("user"))
        try:
            app_id = self._lane_app_id()
        except Exception:
            return False
        return (
            app_id is not None
            and user.get("id") == app_id
            and user.get("type") == "Bot"
        )


__all__ = ["_ReaderPassCheckMixin"]
