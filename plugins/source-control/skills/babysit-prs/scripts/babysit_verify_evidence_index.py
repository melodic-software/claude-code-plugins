"""Index-mode artifact lookup, legacy FAIL loading, findings, and link-refusal mixin."""

from __future__ import annotations

import importlib
import json
import sys
import urllib.parse
from collections.abc import Iterable
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, json_array, json_object
from babysit_verify_evidence_constants import (
    CLOSING_QUERY,
    EMPTY_ETAG_SEED_NAME,
    EMPTY_ETAG_SUFFIX,
    EMPTY_NAMED,
    ETAG_RE,
    FAIL_PREFIX_RE,
    INDEX_PREFIX,
    INDEX_READS_PREFIX,
    LEGACY_FAILS_VERSION,
    LISTING_TOP_UP_PAGES,
    PASSES,
    verdict_name,
)
from babysit_verify_evidence_models import (
    COUNTED,
    FOREIGN,
    ORIGIN,
    RUN_ARTIFACTS_SECTION,
    _is_id,
    _listed_entry,
    _UnreadableError,
    head_ref_digest,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


class _ReaderIndexMixin:
    def index_mode(self) -> bool:
        """Whether judgments read the FAIL index (`_targeted`): only once the
        legacy FAILs file loads, which holds every FAIL uploaded before the
        index existed."""
        return self._legacy() is not None

    def _legacy(self) -> list[dict[str, Any]] | None:
        """The legacy FAILs file's entries, once loaded: listing-shaped
        artifacts, each recording its run's verified origin and its verdict's
        head branch."""
        if self._legacy_loaded:
            return self._legacy_entries
        self._legacy_loaded = True
        if not self.legacy_path:
            return None
        try:
            saved = json_object(
                json.loads(Path(self.legacy_path).read_text(encoding="utf-8"))
            )
        except (OSError, ValueError):
            return None
        entries = saved.get("artifacts")
        if (
            saved.get("version") != LEGACY_FAILS_VERSION
            or saved.get("repo") != self.repo
            or not is_json_array(entries)
        ):
            return None
        for entry in entries:
            run_id = json_object(json_object(entry).get("workflow_run")).get("id")
            if (
                not _listed_entry(entry)
                or entry.get("origin") is not True
                or not isinstance(entry.get("name"), str)
                or not _is_id(run_id, run_id)
                or not (
                    entry.get("head_ref") is None or isinstance(entry["head_ref"], str)
                )
            ):
                return None
        for entry in entries:
            run_id = entry["workflow_run"]["id"]
            self._runs.setdefault(run_id, ORIGIN)
            self._shared_runs.add(run_id)
            if isinstance(entry.get("head_ref"), str):
                self._legacy_refs[entry["id"]] = entry["head_ref"]
        self._legacy_entries = entries
        return entries

    def _live_legacy(self) -> list[dict[str, Any]]:
        """The legacy FAILs whose `expires_at` has not passed."""
        ve = _ve()
        now = self.now or ve._wall_clock()
        return [
            a
            for a in self._legacy() or []
            if a["expires_at"] is None or ve._when(a["expires_at"]) > now
        ]

    def _named_path(self, name: str, page: int) -> str:
        return (
            f"repos/{self.repo}/actions/artifacts"
            f"?name={urllib.parse.quote(name)}&per_page={_ve().LISTING_PAGE_SIZE}&page={page}"
        )

    def _seed_empty_etag(self, deadline: float) -> str | None:
        """The job's empty-name ETag (`EMPTY_ETAG_SUFFIX`): read from the
        file beside `listing_path`, else from one read of
        `EMPTY_ETAG_SEED_NAME` under the Actions token."""
        if self._empty_etag_looked:
            return self._empty_etag
        self._empty_etag_looked = True
        path = self._beside(EMPTY_ETAG_SUFFIX)
        if path is None:
            return None
        try:
            kept = path.read_text(encoding="utf-8").strip()
        except OSError:
            read = self._api_object(self._named_path(EMPTY_ETAG_SEED_NAME, 1), deadline)
            self.index_reads += 1
            kept = ""
            if isinstance(read, tuple) and read[0] == EMPTY_NAMED:
                kept = read[1].get("etag", "")
            self._replace_text(path, kept)
        self._empty_etag = kept if kept and ETAG_RE.fullmatch(kept) else None
        return self._empty_etag

    def _named(self, name: str, deadline: float) -> list[dict[str, Any]]:
        """Every unexpired artifact named exactly `name`, under any run."""
        for _ in range(2):
            found: dict[int, dict[str, Any]] = {}
            totals: set[Any] = set()
            page = 1
            while True:
                read = self._api_object(
                    self._named_path(name, page),
                    deadline,
                    self._seed_empty_etag(deadline) if page == 1 else None,
                )
                self.index_reads += 1
                if not isinstance(read, tuple):
                    raise _UnreadableError(
                        f"the artifacts named {name} could not be read"
                    )
                items, count = read[0].get("artifacts"), read[0].get("total_count")
                if (
                    not is_json_array(items)
                    or type(count) is not int
                    or not all(map(_listed_entry, items))
                    or any(a.get("name") != name for a in items)
                ):
                    raise _UnreadableError(f"the artifacts named {name} are malformed")
                totals.add(count)
                found.update((a["id"], a) for a in items)
                page_size = _ve().LISTING_PAGE_SIZE
                if len(items) < page_size or page * page_size >= count:
                    break
                if page >= LISTING_TOP_UP_PAGES:
                    raise _UnreadableError(
                        f"the artifacts named {name} run past {page} pages"
                    )
                page += 1
            if totals == {len(found)}:
                return [a for a in found.values() if a["expired"] is False]
        raise _UnreadableError(f"the artifacts named {name} do not hold their count")

    def _run_artifacts(self, run_id: int, deadline: float) -> list[dict[str, Any]]:
        """The unexpired artifacts of a run an index artifact names, in one
        read that must hold its `total_count`."""
        rc = _ve().run_cache

        def holds_fail(found: list[dict[str, Any]]) -> bool:
            return any(FAIL_PREFIX_RE.match(str(a.get("name") or "")) for a in found)

        key = f"{self.repo}|{run_id}"
        shared = rc.get_dated(RUN_ARTIFACTS_SECTION, key, rc.MAX_AGE)
        if (
            shared is not None
            and is_json_array(shared[0])
            and all(map(_listed_entry, shared[0]))
            and holds_fail(shared[0])
        ):
            rc.note(shared[1])
            return shared[0]

        def read() -> list[dict[str, Any]]:
            answer = self._api_object(
                f"repos/{self.repo}/actions/runs/{run_id}/artifacts"
                f"?per_page={_ve().LISTING_PAGE_SIZE}",
                deadline,
            )
            self.index_reads += 1
            items = answer[0].get("artifacts") if isinstance(answer, tuple) else None
            if (
                not is_json_array(items)
                or answer[0].get("total_count") != len(items)
                or not all(map(_listed_entry, items))
                or any(
                    json_object(a.get("workflow_run")).get("id") != run_id
                    for a in items
                )
            ):
                raise _UnreadableError(
                    f"the artifacts of run {run_id} could not be read"
                )
            return [a for a in items if a["expired"] is False]

        at = rc.now()
        items = read()
        if not holds_fail(items):
            record = json_object(
                self._actions(
                    ["api", f"repos/{self.repo}/actions/runs/{run_id}"], f"run {run_id}"
                )
            )
            self.index_reads += 1
            if record.get("status") != "completed":
                raise _UnreadableError(
                    f"run {run_id} holds a FAIL index and is still running"
                )
            items = read()
        if holds_fail(items):
            rc.put(RUN_ARTIFACTS_SECTION, key, items, at)
        rc.note(at)
        return items

    def _index_hits(
        self, names: Iterable[str], deadline: float
    ) -> list[dict[str, Any]]:
        """The artifacts, but the index ones, of every run that uploaded an
        artifact named one of `names`."""
        ve = _ve()
        runs: set[int] = set()
        for name in dict.fromkeys(names):
            for item in self._named(name, deadline):
                run_id = json_object(item.get("workflow_run")).get("id")
                if _is_id(run_id, run_id):
                    runs.add(run_id)
        if len(runs) > ve.INDEX_RUNS_CAP:
            raise _UnreadableError(
                f"the FAIL index names {len(runs)} runs, over {ve.INDEX_RUNS_CAP}"
            )
        return [
            a
            for run_id in sorted(runs)
            for a in self._run_artifacts(run_id, deadline)
            if not str(a.get("name") or "").startswith(INDEX_PREFIX)
        ]

    def _passes_named(
        self, number: int, shas: Iterable[str], deadline: float
    ) -> list[dict[str, Any]]:
        """This pull request's passes at each of `shas`, by the exact names
        write-verdict.mjs `artifactName` writes for a pass."""
        return [
            a
            for sha in sorted(set(shas))
            for verdict in PASSES
            for a in self._named(f"pr-verify-{number}-{sha}-{verdict}", deadline)
        ]

    def _targeted(
        self, number: int, head: str, head_ref: str, commits: set[str]
    ) -> list[dict[str, Any]]:
        """Every verdict artifact a judgment of this pull request at `head`
        can count, read by exact name instead of the whole listing."""
        ve = _ve()
        deadline = ve._listing_clock() + ve.listing_cap()[0]
        reads = self.index_reads
        live = self._closing_issues(number)
        self._live_issues[number] = live
        closers = {p for issue in live.values() for p in self._closers(issue)}
        names = [f"{INDEX_PREFIX}pr-{n}" for n in sorted({number, *closers})]
        names += [f"{INDEX_PREFIX}sha-{sha}" for sha in sorted(commits | {head})]
        if head_ref:
            names.append(f"{INDEX_PREFIX}ref-{head_ref_digest(head_ref)}")
        names += [f"{INDEX_PREFIX}issue-{n}" for n in sorted(live) if type(n) is int]
        if len(names) > ve.INDEX_NAMES_CAP:
            return self._listing()
        found = self._indexed(number, head, names, deadline)
        print(
            f"{INDEX_READS_PREFIX} "
            + json.dumps(
                {"pr": number, "names": len(names), "reads": self.index_reads - reads}
            ),
            file=sys.stderr,
        )
        return found

    def _indexed(
        self, number: int, head: str, names: list[str], deadline: float
    ) -> list[dict[str, Any]]:
        """The legacy FAILs and the artifacts the FAIL index leads to from
        `names`, with this pull request's passes at the head and at each
        FAILed head (`_passes_named`)."""
        found = {a["id"]: a for a in self._live_legacy()}
        found.update((a["id"], a) for a in self._index_hits(names, deadline))
        failed = {
            match[2]
            for a in found.values()
            if (match := verdict_name(str(a.get("name") or ""))) is not None
            and int(match[1]) == number
            and match[3] == "fail"
        }
        found.update(
            (a["id"], a) for a in self._passes_named(number, failed | {head}, deadline)
        )
        return list(found.values())

    def own_verdicts(self, number: int, head: str) -> list[dict[str, Any]]:
        """The verdict artifacts naming this pull request or `head`, through
        the FAIL index and the legacy FAILs, with the passes at the head and
        at each FAILed head: babysit_merge_skip.py's key."""
        ve = _ve()
        deadline = ve._listing_clock() + ve.listing_cap()[0]
        try:
            return self._indexed(
                number,
                head,
                [f"{INDEX_PREFIX}pr-{number}", f"{INDEX_PREFIX}sha-{head}"],
                deadline,
            )
        except _UnreadableError as exc:
            raise RuntimeError(str(exc)) from exc

    def _verdict_artifacts(
        self, number: int, head: str, head_ref: str, commits: set[str]
    ) -> list[dict[str, Any]]:
        """What a judgment iterates: the whole listing, or in index mode the
        targeted one."""
        if not self.index_mode():
            return self._listing()
        return self._targeted(number, head, head_ref, commits)

    def fail_findings(self, number: int) -> list[dict[str, Any]]:
        """What each counted FAIL of the pull request the last judgment of it
        counted wrote: head, run, and the verdict file's summary and notes."""
        if number not in self.fail_artifacts:
            self.fail_artifacts[number] = self._own_fails(number)
        found: list[dict[str, Any]] = []
        for sha, artifacts in sorted(self.fail_artifacts[number].items()):
            for run_id, name, artifact_id in artifacts:
                entry: dict[str, Any] = {"head": sha, "run": run_id}
                if self._run_state(run_id, shared=True) not in (ORIGIN, COUNTED):
                    entry["unreadable"] = "run origin not verified"
                    found.append(entry)
                    continue
                try:
                    record = self._record(run_id, name, artifact_id)
                except _UnreadableError as exc:
                    entry["unreadable"] = str(exc)
                else:
                    entry["summary"] = str(record.get("summary") or "")
                    entry["notes"] = [str(n) for n in json_array(record.get("notes"))]
                found.append(entry)
        return found

    def _own_fails(self, number: int) -> dict[str, list[tuple[int, str, Any]]]:
        """The pull request's own FAIL artifacts in the listing, by head,
        whose runs are not of another origin and did not judge a run that
        started on the draft (`_draft_judged`)."""
        ve = _ve()
        own: dict[str, list[tuple[int, str, Any]]] = {}
        artifacts = (
            [
                *self._live_legacy(),
                *self._index_hits(
                    [f"{INDEX_PREFIX}pr-{number}"],
                    ve._listing_clock() + ve.listing_cap()[0],
                ),
            ]
            if self.index_mode()
            else self._listing()
        )
        for item in map(json_object, artifacts):
            match = verdict_name(str(item.get("name") or ""))
            run_id = json_object(item.get("workflow_run")).get("id")
            if (
                item.get("expired") is not False
                or not match
                or int(match[1]) != number
                or match[3] in PASSES
                or not isinstance(run_id, int)
                or isinstance(run_id, bool)
                or self._run_state(run_id, shared=True) == FOREIGN
                or self._draft_judged(match[2], run_id)
            ):
                continue
            own.setdefault(match[2], []).append(
                (run_id, str(item.get("name")), item.get("id"))
            )
        return own

    def link_refusal(self, number: int) -> str | None:
        """Why the pull request's issue link is not one the pr-merge lane
        takes from a pull request the lane opened, or None when it is."""
        mp = _ve().merge_policy
        try:
            pull = json_object(
                self._graphql(CLOSING_QUERY, number, "closing issues").get(
                    "pullRequest"
                )
            )
            issue, refusal = mp._linked_issue(pull, self.repo)
            if refusal is None:
                owner, _, name = self.repo.partition("/")
                permission = mp.permission_reader(self.repo)
                refusal = mp.trust_refusal(
                    owner,
                    name,
                    issue,
                    lambda actor: mp.is_human(
                        actor,
                        repo=self.repo,
                        agent_identity=None,
                        permission=permission,
                    ),
                    {},
                )
        except (_UnreadableError, mp.PolicyReadError) as exc:
            return f"unreadable: {exc}"
        if refusal is None:
            self._linked[number] = pull
            self.linked_issue[number] = issue.get("number")
        return refusal


__all__ = ["_ReaderIndexMixin"]
