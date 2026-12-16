"""Lane dispatch, rerun, alert record verification, and lane-record persistence mixin for _Context."""

from __future__ import annotations

import importlib
import sys
from datetime import UTC, datetime
from types import ModuleType
from typing import Any

from babysit_postmerge_constants import (
    _FULL_SHA,
    LANE_ALERT_ARTIFACT,
    LANE_ALERT_EVENTS,
    LANE_DISPATCH_ACTOR,
    LANE_DISPATCH_ARTIFACT,
    LANE_DISPATCH_EVENTS,
    LANE_DISPATCH_WORKFLOW,
    LANE_RECORDS_VERSION,
    LANE_RERUN_ARTIFACT,
    LANE_RERUN_EVENTS,
)
from babysit_postmerge_models import PostMergeReadError, Run, _time
from babysit_util import json_array, json_object


def _pm() -> ModuleType:
    return sys.modules.get("babysit_postmerge") or importlib.import_module(
        "babysit_postmerge"
    )


class _ContextLaneMixin:
    def lane_dispatched(self, run: Run) -> bool:
        """Whether the merge workflow sent this github-actions[bot] dispatch:
        its `pr-merge-dispatched-<id>` artifact was uploaded by a run of
        `LANE_DISPATCH_WORKFLOW` in this repository on the branch."""
        return run.actor == LANE_DISPATCH_ACTOR and self._lane_record(
            run, f"{LANE_DISPATCH_ARTIFACT}{run.id}", LANE_DISPATCH_EVENTS, reread=True
        )

    def lane_unlisted(self, run: Run) -> bool:
        """Whether this github-actions[bot] dispatch's record listing read
        empty twice: a listing can answer without the artifacts it holds, so
        that cannot tell a run the lane sent from one it did not."""
        return (
            not self.lane_dispatched(run)
            and f"{LANE_DISPATCH_ARTIFACT}{run.id}" in self.lane_empty
        )

    def lane_rerun(self, run: Run) -> bool:
        """Whether `LANE_DISPATCH_WORKFLOW` started attempt 2 of this lane-dispatched run:
        its dispatch-post-merge-runs job uploads `pr-merge-rerun-<id>-attempt-2`
        only after its own `rerun-failed-jobs` call made that attempt."""
        return self.lane_dispatched(run) and self._lane_record(
            run, f"{LANE_RERUN_ARTIFACT}{run.id}-attempt-2", LANE_RERUN_EVENTS
        )

    def _lane_record(
        self, run: Run, artifact: str, events: frozenset[str], *, reread: bool = False
    ) -> bool:
        """Whether a run of the branch's own `LANE_DISPATCH_WORKFLOW` (`_lane_sender`)
        uploaded an artifact named `artifact`, recorded for full run `run`.
        Only steps of a run can upload its artifacts. A record the lane
        records file holds, unexpired, whose sender passes `_lane_sender`
        again, is present with no read. A failed read raises, so the verdict
        is unreadable rather than the record taken as present. With `reread`,
        an empty listing is read once more, and a second empty one is noted
        in `lane_empty`; the record still reads absent."""
        if artifact not in self.lane_cache:
            if self._carried_record(artifact, events):
                self.lane_cache[artifact] = True
                return True
            proof = self._lane_proof(artifact, events, reread=reread)
            if proof is not None:
                self._prove(run, artifact, *proof)
            self.lane_cache[artifact] = proof is not None
        return self.lane_cache[artifact]

    def lane_alerted(self, run_id: int) -> bool:
        """Whether dispatch-post-merge-runs already sent full run `run_id` to
        file-demotion-issues.yml: its `pr-merge-alerted-<id>` artifact was
        uploaded by a run `_lane_sender` accepts. A same-name artifact any
        other run uploaded is no record. A failed read raises."""
        return (
            self._lane_proof(f"{LANE_ALERT_ARTIFACT}{run_id}", LANE_ALERT_EVENTS)
            is not None
        )

    def _lane_proof(
        self, artifact: str, events: frozenset[str], *, reread: bool = False
    ) -> tuple[dict[str, Any], dict[str, Any]] | None:
        """The first artifact named `artifact` whose uploading run passes
        `_lane_sender`, with that run's record; None when no such run uploaded
        one. With `reread`, an empty listing is read once more, and a second
        empty one is noted in `lane_empty`. A failed read raises."""
        pm = _pm()
        repo = f"{self.owner}/{self.name}"
        senders = self._lane_senders(repo, artifact)
        if not senders and reread:
            senders = self._lane_senders(repo, artifact)
            if not senders:
                self.lane_empty.add(artifact)
        for sender, item in senders.items():
            if not isinstance(sender, int):
                continue
            record = json_object(
                pm._read(
                    ["api", f"repos/{repo}/actions/runs/{sender}"],
                    f"run {sender}",
                )
            )
            if self._lane_sender(record, events):
                return item, record
        return None

    def _lane_senders(self, repo: str, artifact: str) -> dict[Any, dict[str, Any]]:
        """The runs that uploaded an artifact named `artifact`: each run's id
        and the artifact it uploaded."""
        listing = _pm()._read(
            ["api", f"repos/{repo}/actions/artifacts?name={artifact}&per_page=100"],
            f"record {artifact}",
        )
        return {
            json_object(a.get("workflow_run")).get("id"): a
            for a in map(json_object, json_array(json_object(listing).get("artifacts")))
            if a.get("name") == artifact
        }

    def _carried_records(self) -> dict[str, dict[str, Any]]:
        """The lane records file's records, read once: none without the
        file, and none, with a warning, for a file of another shape."""
        if self.lane_carried is None:
            self.lane_carried = {}
            if self.lane_records_path:
                self.lane_carried, self.lane_floor = _pm()._read_lane_file(
                    self.lane_records_path, f"{self.owner}/{self.name}"
                )
        return self.lane_carried

    def _carried_record(self, artifact: str, events: frozenset[str]) -> bool:
        """Whether the lane records file holds `artifact` unexpired, sent by
        a run `_lane_sender` accepts. An entry that fails is dropped, and the
        record is read as before."""
        carried = self._carried_records()
        entry = carried.get(artifact)
        if entry is None:
            return False
        if self.now < _time(entry["expires_at"]) and self._lane_sender(
            entry["sender"], events
        ):
            return True
        del carried[artifact]
        self.lane_rejected.add(artifact)
        return False

    def _prove(
        self,
        run: Run,
        artifact: str,
        item: dict[str, Any],
        record: dict[str, Any],
    ) -> None:
        """Keep a record just proved for the lane records file when it is
        final: its uploading run completed and its artifact listed unexpired
        with an expiry."""
        expires = item.get("expires_at")
        try:
            dated = expires is not None and _time(expires) > self.now
        except PostMergeReadError:
            dated = False
        sender = _pm()._sender_fields(record)
        if dated and item.get("expired") is False and sender["status"] == "completed":
            artifact_id = item.get("id")
            if isinstance(artifact_id, int) and not isinstance(artifact_id, bool):
                self.lane_proved[artifact] = {
                    "created_at": run.created_at.astimezone(UTC).isoformat(),
                    "artifact": artifact_id,
                    "expires_at": expires,
                    "sender": sender,
                }

    def save_lane_records(self, floor: datetime) -> None:
        """Write the lane records file back: the records it holds now
        (another check of the run may have written since this one read it),
        those this check read and those it proved, less any whose sender
        failed and any it read in but never asked for that another check
        has since dropped, each unexpired and created at or after the lowest floor any
        check of the run saved under. Best effort: a failure is logged, and
        the file is left as it was."""
        path = self.lane_records_path
        if not path:
            return
        pm = _pm()
        carried = self._carried_records()
        on_disk, disk_floor = pm._read_lane_file(path, f"{self.owner}/{self.name}")
        low = min(f for f in (floor, self.lane_floor, disk_floor) if f is not None)
        held = {
            name: entry
            for name, entry in {**on_disk, **carried}.items()
            if name not in self.lane_rejected
            and (name in on_disk or name in self.lane_cache)
        }
        records = {
            name: entry
            for name, entry in {**held, **self.lane_proved}.items()
            if _time(entry["created_at"]) >= low
            and _time(entry["expires_at"]) > self.now
        }
        payload = {
            "version": LANE_RECORDS_VERSION,
            "repo": f"{self.owner}/{self.name}",
            "floor": low.isoformat(),
            "records": records,
        }
        pm._write_carried(path, payload, "lane records")

    def _lane_sender(self, record: dict[str, Any], events: frozenset[str]) -> bool:
        """Whether workflow run `record` ran this repository's own `LANE_DISPATCH_WORKFLOW`
        from the branch, on an event of the job that writes the record. A fork's
        `pull_request` run carries the base repository as `repository` and its
        own branch name, which can be the branch's, as `head_branch`, so the
        head repository is checked and `head_sha`, the commit whose copy of
        the file ran, must be on the branch's tip as `refs/heads/` names it:
        that also refuses a tag named like the branch, which a bare name
        would resolve to first."""
        repo = f"{self.owner}/{self.name}"
        head_sha = record.get("head_sha")
        return (
            record.get("path") == LANE_DISPATCH_WORKFLOW
            and record.get("event") in events
            and record.get("head_branch") == self.branch
            and json_object(record.get("repository")).get("full_name") == repo
            and json_object(record.get("head_repository")).get("full_name") == repo
            and isinstance(head_sha, str)
            and _FULL_SHA.fullmatch(head_sha) is not None
            and self.contains(head_sha, self._branch_tip())
        )


__all__ = ["_ContextLaneMixin"]
