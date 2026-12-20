"""Whole-listing, saved-listing, and job-coordination mixin for Reader."""

from __future__ import annotations

import contextlib
import importlib
import json
import sys
from datetime import datetime, timedelta
from pathlib import Path
from types import ModuleType
from typing import Any

from babysit_gh import READ_FLOOR_REFUSAL
from babysit_util import is_json_array, is_json_object, json_object
from babysit_verify_evidence_constants import (
    COUNT_MISSED,
    COUNT_OVER,
    DEADLINE_UNREADABLE,
    FAILED_LISTING_SUFFIX,
    LISTING_CARRY_MAX_AGE,
    LISTING_MISS_PREFIX,
    OVERCOUNT_FALLBACK_SUFFIX,
    _CountMissed,
    _overcount_refusal,
)
from babysit_verify_evidence_models import (
    _CutShortError,
    _is_artifact_id,
    _listed_entry,
    _TransientError,
    _UnreadableError,
)


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


class _ReaderListingMixin:
    def _listing(self) -> list[dict[str, Any]]:
        """`_current_listing`, noting when it began to be read
        (`run_cache.note`)."""
        listing = self._current_listing()
        if self._fetched_at is not None:
            _ve().run_cache.note(self._fetched_at)
        return listing

    def _try_incremental_listing(
        self, base: tuple[datetime, list[dict[str, Any]]] | None
    ) -> list[dict[str, Any]] | _CountMissed | None:
        ve = _ve()
        listing: list[dict[str, Any]] | _CountMissed | None = COUNT_MISSED
        if base is None:
            return listing
        deadline = ve._listing_clock() + ve.listing_cap()[0]
        for wait in (*ve.INCREMENTAL_WAITS, None):
            listing = self._incremental(base, deadline, "incremental")
            if (
                listing is not COUNT_MISSED
                or wait is None
                or ve.no_incremental_waits()
                or deadline - ve._listing_clock() - wait <= 0
            ):
                break
            ve._listing_sleep(wait)
        return listing

    def _run_full_listing(self) -> list[dict[str, Any]]:
        taken = self._overcount_taken() if self._over_counted else None
        if taken is not None:
            self._listing_error = _overcount_refusal(taken)
            raise _UnreadableError(self._listing_error)
        try:
            listing = self._complete_listing()
        except (_UnreadableError, RuntimeError) as exc:
            self._listing_error = str(exc)
            if self._overcount_mine and READ_FLOOR_REFUSAL in self._listing_error:
                self._release_overcount()
            elif self._overcount_mine:
                self._note_overcount(self._listing_error)
            if self._whole_paged and (
                isinstance(exc, _CutShortError) or not isinstance(exc, _TransientError)
            ):
                self._note_failed_listing(self._listing_error)
            raise _UnreadableError(self._listing_error) from exc
        if self._overcount_mine:
            self._note_overcount("listed")
        return listing

    def _current_listing(self) -> list[dict[str, Any]]:
        """Every repository artifact, read at most `listing_max_age` before
        this judgment (from the run's saved listing when it is that recent): a
        failed read is kept too, so one outage refuses each later entry
        without paging again."""
        ve = _ve()
        if self._listing_error is not None:
            raise _UnreadableError(self._listing_error)
        max_age = None if self._any_age else self.listing_max_age
        if self._artifacts is not None and ve._recent(self._fetched_at, max_age):
            return self._artifacts
        saved = None if self._own else self._load_saved(self.listing_path, max_age)
        if saved is not None:
            self._fetched_at, self._artifacts = saved
            self._base = saved
            self._saved = True
            return self._artifacts
        failed = self._failed_listing()
        if failed is not None:
            self._listing_error = failed
            raise _UnreadableError(failed)
        fetched_at = ve._wall_clock()
        self._over_counted, self._overcount_mine = False, False
        self._near_expiry_reads = self._artifact_reads = 0
        listing = self._try_incremental_listing(self._incremental_base())
        self.listing_mode = "incremental"
        if not isinstance(listing, list):
            self.listing_mode = "full"
            listing = self._run_full_listing()
        self._artifacts, self._fetched_at = listing, fetched_at
        self._base = (fetched_at, listing)
        self._saved = self._own = False
        self._save(listing, fetched_at)
        return listing

    def listing(self) -> list[dict[str, Any]]:
        """Every repository artifact, as a judgment reads it, saved to
        `listing_path` for the run's gate processes. Raises `RuntimeError`
        when it cannot be read."""
        try:
            return self._listing()
        except _UnreadableError as exc:
            raise RuntimeError(str(exc)) from exc

    @property
    def saved(self) -> bool:
        """Whether the listing judged on was read from `listing_path`."""
        return self._saved

    def refresh(self) -> None:
        """Drop a saved listing: the next judgment pages the API itself (and
        saves that listing for the rest of the run). In index mode every
        judgment reads the index afresh."""
        if self._saved:
            self._artifacts, self._saved, self._own = None, False, True

    def _load_saved(
        self, path: str | None, max_age: timedelta | None
    ) -> tuple[datetime, list[dict[str, Any]]] | None:
        """The listing saved at `path` and when it began to be read. A
        missing or malformed file, or one with no `fetchedAt` within
        `max_age`, is none, so the listing is read from the API instead."""
        if not path:
            return None
        try:
            saved = json_object(json.loads(Path(path).read_text(encoding="utf-8")))
            fetched_at = datetime.fromisoformat(saved["fetchedAt"])
        except (OSError, ValueError, KeyError, TypeError):
            return None
        listing = saved.get("artifacts")
        if (
            not _ve()._recent(fetched_at, max_age)
            or not is_json_array(listing)
            or not all(map(is_json_object, listing))
        ):
            return None
        return fetched_at, listing

    def _incremental_base(self) -> tuple[datetime, list[dict[str, Any]]] | None:
        """The newest whole listing begun at most `LISTING_CARRY_MAX_AGE` ago
        whose every entry `_listed_entry` takes: this Reader's own or the
        run's saved one."""
        ve = _ve()
        bases = [
            base
            for base in (
                self._base,
                self._load_saved(self.listing_path, LISTING_CARRY_MAX_AGE),
            )
            if base is not None
            and ve._recent(base[0], LISTING_CARRY_MAX_AGE)
            and all(_listed_entry(a) for a in base[1])
        ]
        return max(bases, key=lambda base: base[0], default=None)

    def _complete_listing(self) -> list[dict[str, Any]]:
        """Every repository artifact from whole listings: each read is added
        to the ones before it by id, and the union is kept only when the
        top-up `_incremental` reads on it holds GitHub's live `total_count`."""
        ve = _ve()
        self._whole_paged = False
        self._near_expiry_reads = self._artifact_reads = 0
        cap, bound = ve.listing_cap()
        callers = cap < ve.LISTING_TIMEOUT_SECONDS
        if callers and cap <= 0:
            raise _UnreadableError(f"{DEADLINE_UNREADABLE}: no time is left of {bound}")
        total = self._live_count(cap if callers else None)
        cap, bound = ve.listing_cap()
        budget = ve.listing_timeout(total, cap)
        if budget is None:
            spent = (
                f"{DEADLINE_UNREADABLE}: " if cap < ve.LISTING_TIMEOUT_SECONDS else ""
            )
            raise _UnreadableError(
                f"{spent}repository artifacts: {total} artifacts in "
                f"{ve.listing_pages(total)} pages need {ve.listing_seconds(total):.0f} s "
                f"for a whole listing and its top-up at {ve.LISTING_PAGE_SECONDS:.0f} s "
                f"a page, past {bound}, so none is started"
            )
        full = ve.listing_timeout(total, ve.LISTING_TIMEOUT_SECONDS)
        if self._over_counted and not self._claim_overcount():
            raise _UnreadableError(_overcount_refusal(self._overcount_taken() or ""))
        try:
            return self._whole_listings(budget)
        except (_UnreadableError, RuntimeError) as exc:
            error, deadline = str(exc), self._read_deadline
            if (
                full is not None
                and budget < full
                and deadline is not None
                and deadline - ve._listing_clock() <= max(ve.LISTING_WAITS)
                and not error.startswith(DEADLINE_UNREADABLE)
            ):
                raise _UnreadableError(
                    f"{DEADLINE_UNREADABLE}: {error} (out of {bound})"
                ) from exc
            raise

    def _whole_listings(self, budget: float) -> list[dict[str, Any]]:
        """`_complete_listing`'s whole listings and their top-ups, all inside
        `budget`."""
        ve = _ve()
        union: dict[int, dict[str, Any]] = {}
        deadline: float | None = None
        listing: list[dict[str, Any]] | _CountMissed | None = None
        reads = 0
        while reads < (1 if self._over_counted else ve.LISTING_READS):
            reads += 1
            read_at = ve._wall_clock()
            self._whole_paged = True
            try:
                payload = self._read_listing(deadline, budget)
            except _UnreadableError as exc:
                if isinstance(
                    exc, _TransientError
                ) or not self._near_expiry_out_of_time(
                    deadline, "whole-listing", reads
                ):
                    raise
                raise _TransientError(str(exc)) from exc
            deadline = self._read_deadline
            for item in ve.flatten_paginated_items(
                payload, "repository artifacts", items_key="artifacts"
            ):
                if is_json_object(item) and _is_artifact_id(item.get("id")):
                    union[item["id"]] = item
                else:
                    raise _UnreadableError("repository artifacts: an entry with no id")
            listing = self._incremental(
                (read_at, list(union.values())), deadline, "top-up"
            )
            if isinstance(listing, list):
                return listing
            if listing is not COUNT_MISSED:
                break
        if listing is COUNT_OVER:
            cause = "held more artifacts than"
        elif listing is None:
            cause = "could not be checked against"
        else:
            cause = "never held"
        noun = "listing" if reads == 1 else "listings"
        transient = listing is None and (
            self._page_transient
            or self._near_expiry_spent
            or self._near_expiry_out_of_time(deadline, "top-up", reads)
        )
        raise (_TransientError if transient else _UnreadableError)(
            f"repository artifacts: {reads} whole {noun} {cause} "
            "GitHub's live artifact count"
        )

    @staticmethod
    def _print_miss(miss: dict[str, Any]) -> None:
        """One `LISTING_MISS_PREFIX` line on stderr carrying `miss`."""
        print(
            f"{LISTING_MISS_PREFIX} {json.dumps(miss, sort_keys=True)}",
            file=sys.stderr,
            flush=True,
        )

    def _failed_listing(self) -> str | None:
        """Why an earlier Reader of this job could not list, if one noted it
        (`FAILED_LISTING_SUFFIX`)."""
        text = self._read_beside(FAILED_LISTING_SUFFIX)
        if text is None:
            return None
        return text or "repository artifacts: an earlier listing in this job failed"

    def _overcount_taken(self) -> str | None:
        """How the job's over-count whole listing ended ("" while it pages),
        or None when no Reader of the job has taken it
        (`OVERCOUNT_FALLBACK_SUFFIX`)."""
        return self._read_beside(OVERCOUNT_FALLBACK_SUFFIX)

    def _claim_overcount(self) -> bool:
        """Whether this Reader may take the job's one whole listing for an
        over-count, noting it taken. With no `listing_path` there is no job
        to note it for, so it may; a failed write leaves the next Reader to
        take it too."""
        path = self._beside(OVERCOUNT_FALLBACK_SUFFIX)
        if path is None:
            return True
        try:
            with path.open("x", encoding="utf-8"):
                pass
        except FileExistsError:
            return False
        except OSError:
            return True
        self._overcount_mine = True
        return True

    def _release_overcount(self) -> None:
        """Best effort: drop this Reader's claim on the job's over-count whole
        listing (`_claim_overcount`), so a later Reader may take it."""
        path = self._beside(OVERCOUNT_FALLBACK_SUFFIX)
        if path is not None:
            with contextlib.suppress(OSError):
                path.unlink()
        self._overcount_mine = False

    def _note_overcount(self, outcome: str) -> None:
        """Best effort: how the job's over-count whole listing ended, so a
        later Reader's refusal carries a caller-limit refusal's prefix."""
        path = self._beside(OVERCOUNT_FALLBACK_SUFFIX)
        if path is not None:
            with contextlib.suppress(OSError):
                path.write_text(outcome, encoding="utf-8")

    def _note_failed_listing(self, error: str) -> None:
        """Best effort: a failed write leaves the next Reader to list. A
        refusal for want of one caller's time (`DEADLINE_UNREADABLE`) or
        below a pool's read floor (`READ_FLOOR_REFUSAL`) is not noted: a later
        caller may have the time, or find the pool reset."""
        path = self._beside(FAILED_LISTING_SUFFIX)
        if (
            path is not None
            and not error.startswith(DEADLINE_UNREADABLE)
            and READ_FLOOR_REFUSAL not in error
        ):
            with contextlib.suppress(OSError):
                note = f"{error} (an earlier listing in this job)"
                path.write_text(note, encoding="utf-8")

    def _save(self, listing: list[dict[str, Any]], fetched_at: datetime) -> None:
        """Best effort: a failed write leaves the next candidate to list."""
        if self.listing_path:
            payload = {"fetchedAt": fetched_at.isoformat(), "artifacts": listing}
            self._replace_text(Path(self.listing_path), json.dumps(payload))

    def _live_count(self, timeout: float | None = None) -> int:
        """GitHub's live `total_count` of the repository's artifacts, from one
        one-artifact page, read again after each of `LISTING_WAITS` on a 5xx
        or a fast network error; `_Unreadable` when it does not read."""
        ve = _ve()
        label = "repository artifact count"
        args = ["api", f"repos/{self.repo}/actions/artifacts?per_page=1"]
        deadline = None if timeout is None else ve._listing_clock() + timeout
        left = timeout
        for wait in (*ve.LISTING_WAITS, None):
            try:
                page = self._actions_once(args, label, left)
                break
            except _TransientError:
                if wait is None or (
                    deadline is not None and deadline - ve._listing_clock() - wait <= 0
                ):
                    raise
                ve._listing_sleep(wait)
                if deadline is not None:
                    left = deadline - ve._listing_clock()
        total = json_object(page).get("total_count")
        if not _is_artifact_id(total) or total < 0:
            raise _UnreadableError(f"{label}: no total_count")
        return total

    def _read_listing(
        self, deadline: float | None = None, budget: float | None = None
    ) -> Any:
        """The listing payload, read again after each of `LISTING_WAITS` on a
        5xx, a fast network error or a page body cut short while time is
        left."""
        ve = _ve()
        if budget is None:
            budget = ve.LISTING_TIMEOUT_SECONDS
        args = [
            "api",
            f"repos/{self.repo}/actions/artifacts?per_page=100",
            "--paginate",
            "--slurp",
        ]
        if deadline is None:
            deadline = ve._listing_clock() + budget
            timeout = budget
        else:
            timeout = deadline - ve._listing_clock()
            if timeout <= 0:
                raise _UnreadableError("repository artifacts: no time left to list")
        self._read_deadline = deadline
        for wait in ve.LISTING_WAITS:
            ok, value = self._try_list_artifacts(args, timeout, deadline, wait)
            if ok:
                return value
            timeout = value
        return self._actions_once(args, "repository artifacts", timeout)

    def _try_list_artifacts(
        self, args: list[str], timeout: Any, deadline: Any, wait: float
    ) -> tuple[bool, Any]:
        ve = _ve()
        try:
            return True, self._actions_once(args, "repository artifacts", timeout)
        except _TransientError:
            if deadline - ve._listing_clock() - wait <= 0:
                raise
            ve._listing_sleep(wait)
            next_timeout = deadline - ve._listing_clock()
            if next_timeout <= 0:
                raise
            return False, next_timeout


__all__ = ["_ReaderListingMixin"]
