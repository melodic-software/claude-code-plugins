"""Incremental artifact listing and near-expiry verification mixin for Reader."""

from __future__ import annotations

import importlib
import sys
from datetime import datetime
from email.utils import parsedate_to_datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array
from babysit_verify_evidence_constants import (
    COUNT_MISSED,
    COUNT_OVER,
    EARLY_DELETION_LEAD,
    LISTING_OVERLAP,
    NEAR_EXPIRY_CAP_CAUSE,
    NEAR_EXPIRY_DEADLINE_CAUSE,
    _CountMissed,
)
from babysit_verify_evidence_models import _is_artifact_id, _listed_entry


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


class _ReaderIncrementalMixin:
    def _read_fresh_pages(
        self, high: int, floor: datetime, deadline: float
    ) -> tuple[dict[int, dict[str, Any]], int, datetime, int, bool] | None:
        ve = _ve()
        fresh: dict[int, dict[str, Any]] = {}
        total: Any = None
        server_now: datetime | None = None
        page = 1
        reached = False
        while True:
            read = self._incremental_page(page, deadline)
            if read is None:
                return None
            body, headers = read
            items = body.get("artifacts")
            if not is_json_array(items) or not all(_listed_entry(a) for a in items):
                return None
            if page == 1:
                total = body.get("total_count")
                try:
                    server_now = parsedate_to_datetime(headers.get("date", ""))
                except (TypeError, ValueError):
                    return None
                if server_now.tzinfo is None or not _is_artifact_id(total):
                    return None
            for item in items:
                fresh.setdefault(item["id"], item)
            reached = any(
                a["id"] <= high
                and a["created_at"] is not None
                and ve._when(a["created_at"]) < floor
                for a in items
            )
            if reached or len(items) < ve.LISTING_PAGE_SIZE:
                break
            page += 1
        if server_now is None:
            return None
        return fresh, total, server_now, page, reached

    def _incremental_retry_exhausted(
        self, total: int, spent: tuple[int, int], started: float
    ) -> bool:
        ve = _ve()
        pages = self._near_expiry_reads - spent[0]
        ids = self._artifact_reads - spent[1]
        cap = ve.listing_cap()[0]
        took = ve._listing_clock() - started
        fits = ve.listing_timeout(total, cap) is not None
        fallback = ve.listing_seconds(total) if fits else 0.0
        return (
            ve.NEAR_EXPIRY_PAGE_CAP - self._near_expiry_reads < pages
            or ve.NEAR_EXPIRY_ID_READ_CAP - self._artifact_reads < ids
            or (
                cap < ve.LISTING_TIMEOUT_SECONDS
                and cap < took + max(ve.INCREMENTAL_WAITS) + fallback
            )
        )

    def _incremental_outcome(
        self,
        listing: list[dict[str, Any]],
        miss: dict[str, Any],
        flags: tuple[str, int, bool, bool, str | None],
        budget: tuple[tuple[int, int], float],
    ) -> list[dict[str, Any]] | _CountMissed | None:
        stage, total, over, near, unsettled = flags
        spent, started = budget
        if unsettled == NEAR_EXPIRY_DEADLINE_CAUSE or (near and unsettled):
            self._near_expiry_spent = unsettled in (
                NEAR_EXPIRY_CAP_CAUSE,
                NEAR_EXPIRY_DEADLINE_CAUSE,
            )
            miss["cause"] = unsettled
            self._print_miss(miss)
            return None
        if len(listing) == total:
            return listing
        self._print_miss(miss)
        if len(listing) > total:
            return COUNT_OVER
        if stage == "incremental" and (over or near):
            if self._incremental_retry_exhausted(total, spent, started):
                return COUNT_OVER
        elif over:
            return COUNT_OVER
        return COUNT_MISSED

    def _incremental(
        self,
        base: tuple[datetime, list[dict[str, Any]]] | None = None,
        deadline: float | None = None,
        stage: str = "incremental",
    ) -> list[dict[str, Any]] | _CountMissed | None:
        """Every repository artifact, as the base (`_incremental_base`) and
        the newest pages read now show them; when the pages read but the
        result does not hold the live count, `COUNT_MISSED` for fewer and
        `COUNT_OVER` for more; else None."""
        ve = _ve()
        self._page_transient = self._near_expiry_spent = False
        spent = (self._near_expiry_reads, self._artifact_reads)
        started = ve._listing_clock()
        if base is not None and not all(_listed_entry(a) for a in base[1]):
            return None
        base = base or self._incremental_base()
        if base is None:
            return None
        base_at, carried = base
        high = max((a["id"] for a in carried), default=0)
        if deadline is None:
            deadline = ve._listing_clock() + ve.listing_cap()[0]
        read_fresh = self._read_fresh_pages(high, base_at - LISTING_OVERLAP, deadline)
        if read_fresh is None:
            return None
        fresh, total, server_now, page, reached = read_fresh
        lowest = min(fresh) if reached else 0
        kept = [
            a
            for a in carried
            if a["id"] < lowest
            and a["expired"] is False
            and (a["expires_at"] is None or ve._when(a["expires_at"]) > server_now)
        ]
        listing = sorted([*fresh.values(), *kept], key=lambda a: -a["id"])
        regions = 0
        unsettled: str | None = None
        over = len(listing) > total
        limit = server_now + EARLY_DELETION_LEAD
        near = len(listing) == total and any(
            a["expires_at"] is not None and ve._when(a["expires_at"]) <= limit
            for a in kept
        )
        if over or near:
            self._over_counted |= over
            reread = self._near_expiry(
                listing, len(fresh), len(listing) - total, server_now, deadline
            )
            if reread is None:
                return None
            listing, regions, unsettled = reread
        miss: dict[str, Any] = {
            "stage": stage,
            "listed": len(listing),
            "total_count": total,
            "fresh": len(fresh),
            "kept": len(kept),
            "pages": page,
            "region_pages": regions,
            "base_age_seconds": round((server_now - base_at).total_seconds()),
        }
        return self._incremental_outcome(
            listing, miss, (stage, total, over, near, unsettled), (spent, started)
        )

    def _near_expiry_groups(
        self, listing: list[dict[str, Any]], start: int, server_now: datetime
    ) -> list[list[int]]:
        ve = _ve()
        limit = server_now + EARLY_DELETION_LEAD
        near = [
            i
            for i in range(start, len(listing))
            if listing[i]["expires_at"] is not None
            and server_now < ve._when(listing[i]["expires_at"]) <= limit
        ]
        size = ve.LISTING_PAGE_SIZE
        groups: list[list[int]] = []
        for i in near:
            if groups and i - groups[-1][1] <= size:
                groups[-1][1] = i
            else:
                groups.append([i, i])
        return groups

    def _read_bracket_page(
        self, page: int, deadline: float
    ) -> tuple[list[dict[str, Any]] | None, str | None]:
        ve = _ve()
        if self._near_expiry_reads >= ve.NEAR_EXPIRY_PAGE_CAP:
            return None, NEAR_EXPIRY_CAP_CAUSE
        read = self._incremental_page(page, deadline)
        self._near_expiry_reads += 1
        if read is None:
            if self._page_transient or deadline - ve._listing_clock() > 0:
                return None, "abort"
            return None, NEAR_EXPIRY_DEADLINE_CAUSE
        items = read[0].get("artifacts")
        if not is_json_array(items) or not all(map(_listed_entry, items)):
            return None, "abort"
        return items, None

    def _bracket_group(
        self,
        listing: list[dict[str, Any]],
        bounds: tuple[int, int],
        surplus: int,
        deadline: float,
    ) -> tuple[dict[int, dict[str, Any]], bool, int, str | None] | None:
        size = _ve().LISTING_PAGE_SIZE
        first, last = bounds
        top, bottom = listing[first]["id"], listing[last]["id"]
        page = max(0, first - surplus) // size + 1
        ups = surplus // size + 2
        downs = (last - first) // size + 2 + surplus // size + 1
        seen: dict[int, dict[str, Any]] = {}
        ended = False
        reads = 0
        while True:
            items, err = self._read_bracket_page(page, deadline)
            if err != NEAR_EXPIRY_CAP_CAUSE:
                reads += 1
            if err == "abort":
                return None
            if err is not None:
                return seen, ended, reads, err
            if items is None:
                return None
            if not seen and (not items or max(a["id"] for a in items) < top):
                if page == 1 or ups == 0:
                    break
                ups -= 1
                page -= 1
                continue
            seen.update((a["id"], a) for a in items)
            if len(items) < size:
                ended = True
                break
            if min(a["id"] for a in items) <= bottom or downs == 0:
                break
            downs -= 1
            page += 1
        if not seen or (not ended and min(seen) > bottom):
            return seen, ended, reads, "unbracketed"
        return seen, ended, reads, None

    def _check_omitted_ids(
        self,
        listing: list[dict[str, Any]],
        decided: dict[int, dict[str, Any]],
        spans: list[tuple[int, int]],
        deadline: float,
    ) -> tuple[set[int], str | None] | None:
        ve = _ve()
        gone: set[int] = set()
        for a in listing:
            if a["id"] in decided or not any(
                low <= a["id"] <= high for low, high in spans
            ):
                continue
            if self._artifact_reads >= ve.NEAR_EXPIRY_ID_READ_CAP:
                return gone, NEAR_EXPIRY_CAP_CAUSE
            self._artifact_reads += 1
            answer = self._artifact_gone(a["id"], deadline)
            if answer is None:
                if self._page_transient:
                    return None
                cause = (
                    NEAR_EXPIRY_DEADLINE_CAUSE
                    if deadline - ve._listing_clock() <= 0
                    else "id-answer"
                )
                return gone, cause
            if answer:
                gone.add(a["id"])
        return gone, None

    def _near_expiry(
        self,
        listing: list[dict[str, Any]],
        start: int,
        surplus: int,
        server_now: datetime,
        deadline: float,
    ) -> tuple[list[dict[str, Any]], int, str | None] | None:
        """`listing` with the ids around its entries from `start` on that
        expire within `EARLY_DELETION_LEAD` of `server_now` decided by the
        pages that hold them now, the pages read, and None when every such
        entry was decided, else why not."""
        groups = self._near_expiry_groups(listing, start, server_now)
        decided: dict[int, dict[str, Any]] = {}
        spans: list[tuple[int, int]] = []
        reads = 0
        for first, last in groups:
            bracket = self._bracket_group(listing, (first, last), surplus, deadline)
            if bracket is None:
                return None
            seen, ended, group_reads, cause = bracket
            reads += group_reads
            if cause is not None:
                return listing, reads, cause
            spans.append((0 if ended else min(seen), max(seen)))
            decided.update(seen)
        omitted = self._check_omitted_ids(listing, decided, spans, deadline)
        if omitted is None:
            return None
        gone, cause = omitted
        if cause is not None:
            return listing, reads, cause
        merged = {a["id"]: a for a in listing if a["id"] not in gone} | decided
        return sorted(merged.values(), key=lambda a: -a["id"]), reads, None

    def _out_of_time(
        self, listing: list[dict[str, Any]], reads: int, deadline: float
    ) -> tuple[list[dict[str, Any]], int, str] | None:
        """`_near_expiry`'s answer when a read gave nothing: unsettled for
        `NEAR_EXPIRY_DEADLINE_CAUSE` when the deadline ran out (a 5xx past its
        waits stays transient), else None."""
        if self._page_transient or deadline - _ve()._listing_clock() > 0:
            return None
        return listing, reads, NEAR_EXPIRY_DEADLINE_CAUSE

    def _near_expiry_out_of_time(
        self, deadline: float | None, stage: str, reads: int
    ) -> bool:
        """Whether a whole listing or top-up page that failed did so for want
        of time after this listing's near-expiry reads began."""
        if (
            deadline is None
            or deadline - _ve()._listing_clock() > 0
            or not (self._near_expiry_reads or self._artifact_reads)
        ):
            return False
        self._print_miss(
            {
                "stage": stage,
                "whole_listings": reads,
                "cause": NEAR_EXPIRY_DEADLINE_CAUSE,
            }
        )
        return True

    def _artifact_gone(self, artifact_id: int, deadline: float) -> bool | None:
        """Whether GitHub no longer holds the artifact: True on a 404 or an
        expired record, False on a live one, None for any other answer."""
        read = self._api_object(
            f"repos/{self.repo}/actions/artifacts/{artifact_id}", deadline
        )
        if not isinstance(read, tuple):
            return True if read == 404 else None
        record = read[0]
        if record.get("id") != artifact_id or not isinstance(
            record.get("expired"), bool
        ):
            return None
        return record["expired"]

    def _incremental_page(
        self, page: int, deadline: float
    ) -> tuple[dict[str, Any], dict[str, str]] | None:
        """One incremental page's body and headers (`_api_object`); None for
        any failure."""
        read = self._api_object(
            f"repos/{self.repo}/actions/artifacts"
            f"?per_page={_ve().LISTING_PAGE_SIZE}&page={page}",
            deadline,
        )
        return read if isinstance(read, tuple) else None


__all__ = ["_ReaderIncrementalMixin"]
