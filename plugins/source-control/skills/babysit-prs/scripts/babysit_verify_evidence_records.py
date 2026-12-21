"""Run-origin, verdict-record, head-ref, and draft-judgment mixin for Reader."""

from __future__ import annotations

import importlib
import io
import json
import sys
import tempfile
import zipfile
from collections.abc import Mapping
from datetime import datetime
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_gh import READ_FLOOR_REFUSAL
from babysit_util import is_json_array, is_json_object, json_array, json_object
from babysit_verify_evidence_constants import (
    CHECKS_WORKFLOW,
    DRAFT_STEP,
    WORKFLOW_PATH,
)
from babysit_verify_evidence_models import (
    CARRIED_ON_BRANCH,
    CARRIED_RECORD_SECTION,
    CARRIED_RUN_SECTION,
    COUNTED,
    DRAFT_JUDGMENT_SECTION,
    FOREIGN,
    ORIGIN,
    RECORD_SECTION,
    RUN_SECTION,
    UNREAD,
    UNREAD_RECORD_SECTION,
    _is_artifact_id,
    _is_id,
    _run_fields,
    _UnreadableError,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


class _ReaderRecordsMixin:
    def _contains(
        self,
        sha: str,
        *,
        shared: bool = False,
        unread: Mapping[str, _UnreadableError] | None = None,
    ) -> bool:
        """Whether the branch holds `sha`, read under the Actions token (a
        contents read). A yes stays true while the branch only moves forward
        (main's ruleset forbids force pushes), so the run shares it; a no is
        read again by each gate process."""
        rc = _ve().run_cache
        if sha not in self._on_branch:
            key = f"{self.repo}|{sha}...{self.branch}"
            if rc.get("on-branch", key, None) is True:
                self._on_branch[sha] = True
                return True
            if shared and rc.get(CARRIED_ON_BRANCH, key, None) is True:
                return True
            if unread and sha in unread:
                raise unread[sha]
            compare = json_object(
                self._actions(
                    ["api", f"repos/{self.repo}/compare/{sha}...{self.branch}"],
                    f"compare {sha[:12]}...{self.branch}",
                )
            )
            self._on_branch[sha] = compare.get("status") in ("ahead", "identical")
            if self._on_branch[sha]:
                rc.put("on-branch", key, True)
        return self._on_branch[sha]

    def _carried_run_record(
        self, key: str, run_id: int, unread: dict[str, _UnreadableError]
    ) -> dict[str, Any] | None:
        carried = _ve().run_cache.get(CARRIED_RUN_SECTION, key, None)
        if not is_json_object(carried):
            return None
        try:
            if self._origin(carried, run_id, shared=True):
                return carried
        except _UnreadableError as exc:
            unread[str(carried.get("head_sha"))] = exc
        return None

    def _run_state(self, run_id: int, *, shared: bool = False) -> str:
        """The run's standing. A FAIL's run (`shared`) may be judged on a
        record another gate process of the run read, however long ago, or
        on one an earlier run carried in when it shows origin."""
        rc = _ve().run_cache
        if run_id in self._runs and (shared or run_id not in self._shared_runs):
            return self._runs[run_id]
        key = f"{self.repo}|{run_id}"
        record = rc.get(RUN_SECTION, key, None) if shared else None
        cached = is_json_object(record)
        origin: bool | None = None
        unread: dict[str, _UnreadableError] = {}
        if shared and not cached:
            carried = self._carried_run_record(key, run_id, unread)
            if carried is not None:
                record, cached, origin = carried, True, True
        try:
            if not cached:
                record = json_object(
                    self._actions(
                        ["api", f"repos/{self.repo}/actions/runs/{run_id}"],
                        f"run {run_id}",
                    )
                )
            if origin is None:
                origin = self._origin(record, run_id, shared=shared, unread=unread)
        except _UnreadableError:
            self._shared_runs.discard(run_id)
            self._runs[run_id] = UNREAD
            return UNREAD
        if cached or shared:
            self._shared_runs.add(run_id)
        else:
            self._shared_runs.discard(run_id)
        if not cached:
            self._started[run_id] = record.get("run_started_at")
            self._updated[run_id] = record.get("updated_at")
            self._created[run_id] = record.get("created_at")
            self._pass_runs[run_id] = _run_fields(record)
            rc.put(RUN_SECTION, key, self._pass_runs[run_id])
        done = (
            record.get("status") == "completed"
            and record.get("conclusion") == "success"
        )
        self._runs[run_id] = FOREIGN if not origin else COUNTED if done else ORIGIN
        return self._runs[run_id]

    def _origin(
        self,
        record: dict[str, Any],
        run_id: int,
        *,
        shared: bool,
        unread: Mapping[str, _UnreadableError] | None = None,
    ) -> bool:
        """Whether `record` names a run of the verifier on the branch of this
        repository whose head the branch holds (`_contains`, with `unread`)."""
        head = record.get("head_sha")
        return (
            _is_id(record.get("id"), run_id)
            and record.get("path") == WORKFLOW_PATH
            and record.get("event") == "workflow_run"
            and record.get("head_branch") == self.branch
            and json_object(record.get("repository")).get("full_name") == self.repo
            and json_object(record.get("head_repository")).get("full_name") == self.repo
            and isinstance(head, str)
            and _ve().merge_policy.SHA_RE.fullmatch(head) is not None
            and self._contains(head, shared=shared, unread=unread)
        )

    def _cached_head_ref(
        self, key: str, artifact_id: int, head_ref: str
    ) -> tuple[bool, Any]:
        ve = _ve()
        rc = ve.run_cache
        dated = rc.get_dated(RECORD_SECTION, key, None)
        if dated is not None and is_json_object(dated[0]):
            return True, dated[0].get("head_ref")
        if artifact_id in self._legacy_refs:
            return True, self._legacy_refs[artifact_id]
        if self._mapped is None:
            self._mapped = ve.load_head_refs(self.head_refs_path, self.repo)
        if artifact_id in self._mapped:
            return True, self._mapped[artifact_id]
        carried = rc.get(CARRIED_RECORD_SECTION, key, None)
        if head_ref and is_json_object(carried) and carried.get("head_ref") == head_ref:
            return True, head_ref
        failed = rc.get(UNREAD_RECORD_SECTION, key, None)
        if isinstance(failed, str):
            raise _UnreadableError(failed)
        return False, None

    def _head_ref(self, run_id: int, name: str, artifact_id: Any, head_ref: str) -> Any:
        """The head ref an untied FAIL's verdict.json records, shared by the
        run's gate processes under the artifact's id."""
        rc = _ve().run_cache
        shared = _is_artifact_id(artifact_id)
        key = f"{self.repo}|{artifact_id}"
        if shared:
            found, cached_ref = self._cached_head_ref(key, artifact_id, head_ref)
            if found:
                return cached_ref
        try:
            record = self._record(run_id, name, artifact_id)
        except _UnreadableError as exc:
            if shared and READ_FLOOR_REFUSAL not in str(exc):
                rc.put(UNREAD_RECORD_SECTION, key, str(exc))
            raise
        if shared:
            rc.put(RECORD_SECTION, key, {"head_ref": record.get("head_ref")})
        return record.get("head_ref")

    def _record(
        self, run_id: int, name: str, artifact_id: Any = None
    ) -> dict[str, Any]:
        """The artifact's verdict.json, downloaded once: by the listed
        artifact's id when it has one, one request, else by run and name."""
        pm = _ve().postmerge
        key = (run_id, name)
        if key not in self._records:
            unread = f"artifact {name} of run {run_id}"
            try:
                if _is_artifact_id(artifact_id):
                    proc = pm.gh_capture(
                        [
                            "api",
                            f"repos/{self.repo}/actions/artifacts/{artifact_id}/zip",
                        ],
                        env_overrides=self._env(),
                        binary=True,
                    )
                    if proc.returncode != 0:
                        raise _UnreadableError(
                            f"{unread}: {(proc.stderr or '').strip()}"
                        )
                    with zipfile.ZipFile(io.BytesIO(proc.stdout)) as archive:
                        raw = archive.read("verdict.json")
                else:
                    with tempfile.TemporaryDirectory() as tmp:
                        proc = pm.gh_capture(
                            [
                                "run",
                                "download",
                                str(run_id),
                                "-R",
                                self.repo,
                                "-n",
                                name,
                                "-D",
                                tmp,
                            ],
                            env_overrides=self._env(),
                        )
                        path = Path(tmp) / "verdict.json"
                        if proc.returncode != 0 or not path.is_file():
                            raise _UnreadableError(
                                f"{unread}: {(proc.stderr or '').strip()}"
                            )
                        raw = path.read_bytes()
                record = json.loads(raw.decode("utf-8"))
            except _UnreadableError:
                raise
            except Exception as exc:
                raise _UnreadableError(f"artifact {name}: {exc}") from exc
            if not is_json_object(record):
                raise _UnreadableError(f"artifact {name}: not an object")
            self._records[key] = record
        return self._records[key]

    def _fresh_created(self, run_id: int) -> datetime | None:
        """When the run was created, from the record this process reads from
        GitHub, never from the run cache."""
        pm = _ve().postmerge
        if run_id not in self._created:
            record = json_object(
                self._actions(
                    ["api", f"repos/{self.repo}/actions/runs/{run_id}"],
                    f"run {run_id}",
                )
            )
            if not _is_id(record.get("id"), run_id):
                return None
            self._created[run_id] = record.get("created_at")
        try:
            return pm._time(self._created[run_id])
        except pm.PostMergeReadError:
            return None

    def _draft_judged(self, sha: str, run_id: int) -> bool:
        """Whether the FAIL verifier run `run_id` left at `sha` judged a
        checks run that started while the pull request was a draft."""
        rc = _ve().run_cache
        key = (sha, run_id)
        if key not in self._draft_judgments:
            shared_key = f"{self.repo}|{sha}|{run_id}"
            judged = rc.get(DRAFT_JUDGMENT_SECTION, shared_key, None)
            if judged is not False:
                try:
                    judged = self._judged_a_draft(sha, run_id)
                except _UnreadableError:
                    judged = False
                else:
                    if not judged:
                        rc.put(DRAFT_JUDGMENT_SECTION, shared_key, False)
            self._draft_judgments[key] = judged
        return self._draft_judgments[key]

    def _judged_a_draft(self, sha: str, run_id: int) -> bool:
        pm = _ve().postmerge
        listed = json_object(
            self._actions(
                [
                    "api",
                    f"repos/{self.repo}/actions/workflows/{CHECKS_WORKFLOW}/runs"
                    f"?head_sha={sha}&event=pull_request&per_page=100",
                ],
                f"checks runs at {sha[:12]}",
            )
        )
        runs = listed.get("workflow_runs")
        if not is_json_array(runs) or listed.get("total_count") != len(runs):
            raise _UnreadableError(
                f"the checks runs at {sha[:12]} could not be listed whole"
            )
        created = self._fresh_created(run_id)
        if created is None:
            raise _UnreadableError(f"run {run_id}'s creation time could not be read")
        try:
            before = [
                checks.get("id")
                for checks in map(json_object, runs)
                if pm._time(checks.get("created_at")) < created
            ]
        except pm.PostMergeReadError as exc:
            raise _UnreadableError(
                f"a checks run at {sha[:12]} has no readable creation time"
            ) from exc
        return bool(before) and all(self._draft_run(i) for i in before)

    def _draft_run(self, run_id: Any) -> bool:
        """Whether checks run `run_id`'s latest gate job lists DRAFT_STEP
        as `success` (a draft's run) or `skipped` (not)."""
        if type(run_id) is not int:
            raise _UnreadableError(f"a checks run lists the id {run_id!r}")
        if run_id not in self._draft_runs:
            listed = json_object(
                self._actions(
                    [
                        "api",
                        f"repos/{self.repo}/actions/runs/{run_id}/jobs"
                        "?filter=latest&per_page=100",
                    ],
                    f"jobs of run {run_id}",
                )
            )
            jobs = listed.get("jobs")
            if not is_json_array(jobs) or listed.get("total_count") != len(jobs):
                raise _UnreadableError(
                    f"the jobs of run {run_id} could not be read whole"
                )
            ci = _ve().merge_policy.gate_entries(list(map(json_object, jobs)))
            listed_steps = json_array(ci[0].get("steps")) if len(ci) == 1 else []
            steps = [
                step
                for step in map(json_object, listed_steps)
                if step.get("name") == DRAFT_STEP
            ]
            conclusion = steps[0].get("conclusion") if len(steps) == 1 else None
            if conclusion not in ("success", "skipped"):
                raise _UnreadableError(
                    f"run {run_id}'s draft state: ci-status lists no conclusion "
                    f"for {DRAFT_STEP}"
                )
            self._draft_runs[run_id] = conclusion == "success"
        return self._draft_runs[run_id]


__all__ = ["_ReaderRecordsMixin"]
