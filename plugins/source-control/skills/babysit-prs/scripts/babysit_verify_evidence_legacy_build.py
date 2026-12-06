"""Resumable per-run legacy FAILs builder and CLI handler."""

from __future__ import annotations

import argparse
import importlib
import json
import os
import sys
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, json_object
from babysit_verify_evidence_constants import (
    FAIL_PREFIX_RE,
    INDEX_PREFIX,
    LEGACY_FAILS_VERSION,
    WORKFLOW_PATH,
)
from babysit_verify_evidence_models import _is_id, _listed_entry, _UnreadableError
from babysit_verify_evidence_pacer import (
    LEGACY_CHECKPOINT_VERSION,
    LISTING_FAILS_PAGES_CAP,
    RERUN_LOOKBACK,
    RUN_WINDOW_MINIMUM,
    RUNNING_STATUSES,
    _BuildStoppedError,
    _kept_run,
    _paced_gh,
    _Pacer,
    _stamp,
    _windows,
    cutover_of,
)
from babysit_verify_evidence_reader import Reader


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


@dataclass
class _PerRunBuild:
    """`build_legacy_fails`, resumable from a checkpoint file."""

    reader: Reader
    since: datetime
    cutover: datetime
    checkpoint_path: Path
    lookback: timedelta = RERUN_LOOKBACK
    state: dict[str, Any] = field(default_factory=dict)

    def load(self) -> None:
        fresh = {
            "version": LEGACY_CHECKPOINT_VERSION,
            "repo": self.reader.repo,
            "since": self.since.isoformat(),
            "cutover": self.cutover.isoformat(),
            "lookback": self.lookback.total_seconds(),
            "windows": {},
            "lookbackWindows": {},
            "runs": {},
        }
        try:
            saved = json_object(
                json.loads(self.checkpoint_path.read_text(encoding="utf-8"))
            )
        except FileNotFoundError:
            self.state = fresh
            return
        except (OSError, ValueError) as exc:
            raise _UnreadableError(f"the checkpoint cannot be read: {exc}") from exc
        if any(
            saved.get(k) != fresh[k]
            for k in ("version", "repo", "since", "cutover", "lookback")
        ):
            raise _UnreadableError(
                "the checkpoint is for another repository, range or cutover"
            )
        self.state = saved

    def save(self) -> None:
        tmp = self.checkpoint_path.with_name(self.checkpoint_path.name + ".tmp")
        tmp.write_text(json.dumps(self.state), encoding="utf-8")
        os.replace(tmp, self.checkpoint_path)

    def _window_page(self, created: str, page: int) -> tuple[list[Any], int]:
        body = json_object(
            self.reader._actions(
                [
                    "api",
                    f"repos/{self.reader.repo}/actions/workflows/{Path(WORKFLOW_PATH).name}"
                    f"/runs?created={created}&per_page={_ve().LISTING_PAGE_SIZE}&page={page}",
                ],
                f"verifier runs created {created}",
            )
        )
        runs, count = body.get("workflow_runs"), body.get("total_count")
        if not is_json_array(runs) or type(count) is not int:
            raise _UnreadableError(f"the verifier runs created {created} are malformed")
        return runs, count

    def _window(
        self, start: datetime, end: datetime, *, last: bool = False
    ) -> list[dict[str, Any]]:
        """Every verifier run created in [start, end), or [start, end] for
        the `last` window."""
        ve = _ve()
        created = (
            f"{_stamp(start)}..{_stamp(end if last else end - timedelta(seconds=1))}"
        )
        found: dict[int, dict[str, Any]] = {}
        totals: set[Any] = set()
        page = 1
        while True:
            runs, count = self._window_page(created, page)
            if count >= ve.RUN_SEARCH_CAP:
                middle = ve.split_created_window(start, end, RUN_WINDOW_MINIMUM)
                if middle is None:
                    raise _UnreadableError(f"{count} verifier runs created {created}")
                return self._window(start, middle) + self._window(
                    middle, end, last=last
                )
            totals.add(count)
            for run in map(json_object, runs):
                if not _is_id(run.get("id"), run.get("id")):
                    raise _UnreadableError(
                        f"a verifier run created {created} has no id"
                    )
                found[run["id"]] = _kept_run(run)
            page_size = ve.LISTING_PAGE_SIZE
            if len(runs) < page_size or page >= ve.RUN_SEARCH_CAP // page_size:
                break
            page += 1
        if totals != {len(found)}:
            raise _UnreadableError(
                f"the verifier runs created {created} list {len(found)} of {sorted(totals)}"
            )
        for record in found.values():
            if record.get("status") != "completed":
                raise _UnreadableError(
                    f"verifier run {record['id']} is {record.get('status')}"
                )
        return list(found.values())

    def _run(self, record: dict[str, Any]) -> dict[str, Any]:
        """The FAILs of one completed verifier run, from its artifacts read in
        one page that must hold its `total_count`."""
        run_id = record["id"]
        if record.get("status") != "completed":
            raise _UnreadableError(f"verifier run {run_id} is {record.get('status')}")
        page_size = _ve().LISTING_PAGE_SIZE
        body = json_object(
            self.reader._actions(
                [
                    "api",
                    f"repos/{self.reader.repo}/actions/runs/{run_id}/artifacts"
                    f"?per_page={page_size}",
                ],
                f"artifacts of run {run_id}",
            )
        )
        items, count = body.get("artifacts"), body.get("total_count")
        if (
            not is_json_array(items)
            or type(count) is not int
            or count != len({json_object(a).get("id") for a in items})
            or count != len(items)
            or count >= page_size
            or not all(map(_listed_entry, items))
            or any(
                json_object(a.get("workflow_run")).get("id") != run_id for a in items
            )
        ):
            raise _UnreadableError(
                f"the artifacts of run {run_id} do not hold their count"
            )
        names = [str(a.get("name") or "") for a in items]
        fails = [
            a
            for a, name in zip(items, names, strict=True)
            if FAIL_PREFIX_RE.match(name) and a["expired"] is False
        ]
        if not fails:
            return {"why": "none", "entries": []}
        if any(n.startswith(INDEX_PREFIX) for n in names):
            return {"why": "indexed", "entries": []}
        try:
            origin = self.reader._origin(record, run_id, shared=False)
        except _UnreadableError as exc:
            raise _UnreadableError(f"the origin of run {run_id}: {exc}") from exc
        if not origin:
            return {"why": "foreign", "entries": []}
        return {
            "why": "kept",
            "entries": [
                {
                    "id": a["id"],
                    "name": a["name"],
                    "created_at": a.get("created_at"),
                    "expires_at": a.get("expires_at"),
                    "expired": False,
                    "workflow_run": {"id": run_id},
                    "origin": True,
                    "head_ref": self.reader._head_ref(run_id, a["name"], a["id"], ""),
                }
                for a in fails
            ],
        }

    def _listing_fails(self) -> list[dict[str, Any]]:
        """Every unexpired FAIL-shaped artifact one whole listing shows, by
        id, name and run, read page by page."""
        page_size = _ve().LISTING_PAGE_SIZE
        found: dict[Any, dict[str, Any]] = {}
        page = 1
        while True:
            body = json_object(
                self.reader._actions(
                    [
                        "api",
                        f"repos/{self.reader.repo}/actions/artifacts"
                        f"?per_page={page_size}&page={page}",
                    ],
                    f"artifact listing page {page}",
                )
            )
            items, count = body.get("artifacts"), body.get("total_count")
            if not is_json_array(items) or type(count) is not int:
                raise _UnreadableError(f"artifact listing page {page} is malformed")
            for item in map(json_object, items):
                name = str(item.get("name") or "")
                if FAIL_PREFIX_RE.match(name) and item.get("expired") is False:
                    found[item.get("id")] = {
                        "id": item.get("id"),
                        "name": name,
                        "run": json_object(item.get("workflow_run")).get("id"),
                        "created_at": item.get("created_at"),
                    }
            if len(items) < page_size or page * page_size >= count:
                break
            if page >= LISTING_FAILS_PAGES_CAP:
                raise _UnreadableError(f"the artifact listing runs past {page} pages")
            page += 1
        return list(found.values())

    def _run_record(self, run_id: int) -> dict[str, Any]:
        """A run the listing named outside every window, read by id."""
        record = json_object(
            self.reader._actions(
                ["api", f"repos/{self.reader.repo}/actions/runs/{run_id}"],
                f"run {run_id}",
            )
        )
        if not _is_id(record.get("id"), run_id):
            raise _UnreadableError(f"run {run_id} could not be read")
        return _kept_run(record)

    def _running_check(self) -> None:
        """No verifier run created before the cutover is still to finish."""
        ve = _ve()
        when = ve._when
        page_size = ve.LISTING_PAGE_SIZE
        for status in RUNNING_STATUSES:
            body = json_object(
                self.reader._actions(
                    [
                        "api",
                        f"repos/{self.reader.repo}/actions/workflows/{Path(WORKFLOW_PATH).name}"
                        f"/runs?status={status}&per_page={page_size}",
                    ],
                    f"{status} verifier runs",
                )
            )
            listed, count = body.get("workflow_runs"), body.get("total_count")
            if (
                not is_json_array(listed)
                or type(count) is not int
                or count != len(listed)
                or count >= page_size
            ):
                raise _UnreadableError(
                    f"the {status} verifier runs do not hold their count"
                )
            for run in map(json_object, listed):
                created = when(run.get("created_at"))
                if created is None or created <= self.cutover:
                    raise _UnreadableError(
                        f"verifier run {run.get('id')} from before the cutover is {status}"
                    )

    def _uploaded_since(self) -> None:
        """Every listed FAIL was uploaded at or after `since`, or refuse."""
        when = _ve()._when
        early = []
        for item in self.state["listed"]:
            created = when(item.get("created_at"))
            if created is None:
                raise _UnreadableError(
                    f"listed FAIL {item.get('id')} of run {item.get('run')} "
                    "has no creation time"
                )
            if created < self.since:
                early.append((created, item))
        if early:
            created, item = min(early, key=lambda e: e[0])
            raise _UnreadableError(
                f"{len(early)} listed FAIL(s) uploaded before --since "
                f"{_stamp(self.since)}, the earliest artifact {item.get('id')} of run "
                f"{item.get('run')} at {_stamp(created)}: lower --since to at most "
                f"{_stamp(created)}, remove the checkpoint file and run again"
            )

    def _read_run(self, record: dict[str, Any]) -> None:
        """Read and keep `record`'s FAILs unless the checkpoint holds them."""
        runs = self.state["runs"]
        if str(record["id"]) not in runs:
            runs[str(record["id"])] = self._run(record)
            self.save()

    def _collect_windows(self) -> None:
        when = _ve()._when
        early = self.state["lookbackWindows"]
        for start, end in _windows(self.since - self.lookback, self.since):
            key = _stamp(start)
            if key not in early:
                early[key] = self._window(start, end)
                self.save()
            for record in early[key]:
                updated = when(record.get("updated_at"))
                if updated is None or updated >= self.since:
                    self._read_run(record)
        windows = self.state["windows"]
        spans = _windows(self.since, self.cutover)
        for n, (start, end) in enumerate(spans):
            key = _stamp(start)
            if key not in windows:
                windows[key] = self._window(start, end, last=n == len(spans) - 1)
                self.save()
            for record in windows[key]:
                self._read_run(record)

    def _collect_listed_runs(self) -> list[int]:
        runs = self.state["runs"]
        added: list[int] = []
        for item in self.state["listed"]:
            run_id = item["run"]
            if not _is_id(run_id, run_id):
                continue
            if str(run_id) not in runs:
                runs[str(run_id)] = self._run(self._run_record(run_id))
                added.append(run_id)
                self.save()
        return added

    def build(self) -> dict[str, Any]:
        self.load()
        runs = self.state["runs"]
        self._running_check()
        self._collect_windows()
        self._running_check()
        listed = self.state.get("listed")
        if not is_json_array(listed) or any("created_at" not in i for i in listed):
            self.state["listed"] = self._listing_fails()
            self.save()
        self._running_check()
        self._uploaded_since()
        added = self._collect_listed_runs()
        entries = [e for held in runs.values() for e in held["entries"]]
        kept = {e["id"] for e in entries}
        missing = sorted(
            {
                item["run"]
                for item in self.state["listed"]
                if _is_id(item["run"], item["run"])
                and item["id"] not in kept
                and runs[str(item["run"])]["why"] not in ("indexed", "foreign")
            }
        )
        if missing:
            raise _UnreadableError(
                f"the listing holds FAILs no run read holds, in runs {missing}"
            )
        return {
            "version": LEGACY_FAILS_VERSION,
            "repo": self.reader.repo,
            "cutover": self.cutover.isoformat(),
            "since": self.since.isoformat(),
            "runs": len(runs),
            "listedFails": len(self.state["listed"]),
            "addedFromListing": sorted(added),
            "artifacts": sorted(entries, key=lambda e: e["id"]),
        }


@dataclass(frozen=True)
class _BuildLegacyFailsRequest:
    reader: Reader
    since: datetime
    cutover: datetime
    now: datetime
    checkpoint: Path
    lookback: timedelta = RERUN_LOOKBACK


def build_legacy_fails(*args: Any, **kwargs: Any) -> dict[str, Any]:
    """The legacy FAILs file (`Reader._legacy`), the union of per-run windows
    and one whole artifact listing."""
    req = _BuildLegacyFailsRequest(*args, **kwargs)
    if not req.since < req.cutover <= req.now:
        raise _UnreadableError(
            "the range must run from --since to a cutover in the past"
        )
    return _PerRunBuild(
        req.reader, req.since, req.cutover, req.checkpoint, req.lookback
    ).build()


def _legacy_fails_main(args: argparse.Namespace, now: datetime | None) -> int:
    """`legacy-fails`: write the legacy FAILs file to `--out`. Exit 0 written,
    1 refused (nothing written), 2 usage, 3 stopped on a limit."""
    ve = _ve()
    reader = ve.Reader(args.repo, args.branch, now=now, legacy_path=None)
    since = ve._when(args.since)
    asked = ve._when(args.cutover) if args.cutover else None
    if since is None or (args.cutover and asked is None):
        print(
            "legacy-fails: --since and --cutover must be times with a zone",
            file=sys.stderr,
        )
        return 2
    pacer = _Pacer(
        ve.postmerge.gh_capture,
        args.calls_per_second,
        args.window_cap,
        args.min_remaining,
        args.breaker_file,
        f"{args.checkpoint}.window",
    )
    try:
        with _paced_gh(pacer):
            pacer.open_window()
            cutover = cutover_of(reader, args.merge_sha)
            if asked is not None:
                if asked < cutover:
                    raise _UnreadableError(
                        f"--cutover {asked.isoformat()} is before {cutover.isoformat()}, "
                        "when FAIL_INDEX reached main (with its margin)"
                    )
                cutover = asked
            built = ve.build_legacy_fails(
                reader,
                since,
                cutover,
                now or ve._wall_clock(),
                Path(args.checkpoint),
                timedelta(days=args.rerun_lookback_days),
            )
    except _BuildStoppedError as exc:
        pacer.report()
        print(
            f"legacy-fails: stopped, resume from {args.checkpoint}: {exc}",
            file=sys.stderr,
        )
        return 3
    except _UnreadableError as exc:
        pacer.report()
        if pacer.stopped:
            print(
                f"legacy-fails: stopped, resume from {args.checkpoint}: {pacer.stopped}",
                file=sys.stderr,
            )
            return 3
        print(f"legacy-fails: refused, nothing written: {exc}", file=sys.stderr)
        return 1
    pacer.report()
    Path(args.out).write_text(json.dumps(built, indent=1) + "\n", encoding="utf-8")
    print(
        f"legacy-fails: {len(built['artifacts'])} FAILs from {built['runs']} runs, "
        f"{pacer.calls} calls",
        file=sys.stderr,
    )
    return 0


__all__ = ["_PerRunBuild", "_legacy_fails_main", "build_legacy_fails"]
