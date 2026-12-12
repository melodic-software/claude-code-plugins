"""Problem reports, follow-up additions, screenshots, and fault spikes."""

from __future__ import annotations

import base64
import copy
import re

from session_lib.constants import (
    HOST,
    MAX_REPORT_ADDS,
    MAX_REPORT_IMAGES,
    REPORTS_DIR,
    DomainError,
)
from session_lib.media import (
    UPLOAD_KINDS,
    _report_ctx,
    _report_image,
    _report_images,
    _report_pics,
    _write_chunk,
)
from session_lib.runtime import facade
from session_lib.text import _bad, _body, _choice, _ident, _text


class ReportsMixin:
    """Problem reports, additions, owner review actions, and screenshot retrieval."""

    def report(self, pid, body):
        """POST /api/report: submit a bug report with context and optional screenshots."""
        body = _body(body)
        text = _text(body, "text")
        ctx = _report_ctx(body.get("ctx"))
        images = _report_images(body)
        now, saved = self.now(), []
        try:
            with self._tx() as st:
                self._writer(pid)
                if (
                    now - self._reported.get(pid, float("-inf"))
                    < facade.REPORT_INTERVAL
                ):
                    raise DomainError(
                        429,
                        "slow-down",
                        "You sent a report a moment ago. Try again in a few seconds.",
                    )
                reports = st.setdefault("reports", {})
                if len(reports) >= facade.MAX_REPORTS:
                    raise DomainError(
                        429, "too-many-reports", "This session holds no more reports."
                    )
                max_open = facade.MAX_OPEN_REPORTS
                if (
                    sum(
                        1
                        for r in reports.values()
                        if r["by"] == pid and r["status"] == "open"
                    )
                    >= max_open
                ):
                    raise DomainError(
                        429,
                        "too-many-pending",
                        f"You have {max_open} reports waiting already.",
                    )
                fid = self._next("F")
                rec = {"by": pid, "text": text, "ctx": ctx, "status": "open", "ts": now}
                for n, (data, ext) in enumerate(images, 1):
                    name = (
                        f"{REPORTS_DIR}/{fid}.{ext}"
                        if n == 1
                        else f"{REPORTS_DIR}/{fid}-p{n}.{ext}"
                    )
                    if n == 1:
                        rec["image"] = name
                    else:
                        rec.setdefault("moreImages", []).append(name)
                    saved.append(self.path.parent / name)
                    _write_chunk(saved[-1], 0, data)
                reports[fid] = rec
        except BaseException:
            for f in saved:
                self._discard(f)
            raise
        with self._lock:
            self._reported[pid] = now
        return {"id": fid}

    def add_to_report(self, pid, body):
        """POST /api/report/add: reporter appends text or screenshot to an unresolved report."""
        body = _body(body)
        text = _text(body, "text", empty_ok=True)
        image = _report_image(body.get("image"))
        if not text and not image:
            raise DomainError(400, "empty", "Add a line or a screenshot.", field="text")
        now, saved = self.now(), None
        try:
            with self._write_as(pid, "report-add") as st:
                fid = _ident(body, "id")
                r = st.get("reports", {}).get(fid)
                if r is None or r["by"] != pid:
                    raise DomainError(404, "not-found", f"No report {fid[:20]}.")
                if r["status"] == "resolved":
                    raise DomainError(
                        409,
                        "wrong-status",
                        f"Report {fid} is fixed.",
                        status=r["status"],
                    )
                max_open = facade.MAX_OPEN_REPORTS
                if (
                    r["status"] == "seen"
                    and sum(
                        1
                        for x in st["reports"].values()
                        if x["by"] == pid and x["status"] == "open"
                    )
                    >= max_open
                ):
                    raise DomainError(
                        429,
                        "too-many-pending",
                        f"You have {max_open} reports waiting already.",
                    )
                adds = r.setdefault("adds", [])
                if len(adds) >= MAX_REPORT_ADDS:
                    raise DomainError(
                        409,
                        "too-many",
                        f"A report takes at most {MAX_REPORT_ADDS} additions.",
                        max=MAX_REPORT_ADDS,
                    )
                add = {"ts": now, **({"text": text} if text else {})}
                if image:
                    add["image"] = f"{REPORTS_DIR}/{fid}-{len(adds) + 1}.{image[1]}"
                    saved = self.path.parent / add["image"]
                    _write_chunk(saved, 0, image[0])
                adds.append(add)
                r["status"] = "open"
                r.pop("asked", None)
                self._unseen(HOST, "report:" + fid)
        except BaseException:
            if saved:
                self._discard(saved)
            raise
        return {"id": fid, "adds": len(adds), "status": "open"}

    def _report(self, fid):
        r = self.state.get("reports", {}).get(fid) if isinstance(fid, str) else None
        if r is None:
            raise DomainError(404, "not-found", f"No report {str(fid)[:20]}.")
        return r

    def act_on_report(self, pid, body):
        """POST /api/report/act: owner marks report seen/resolved or forwards it to Claude."""
        action = _choice(body, "action", ("seen", "resolved", "ask"))
        with self._tx():
            self._owner(pid)
            return self._act_on_report(pid, _ident(body, "id"), action)

    def _act_on_report(self, pid, fid, action):
        r = self._report(fid)
        if action == "ask":
            if r["status"] == "resolved" or "asked" in r:
                state = "asked" if "asked" in r else r["status"]
                raise DomainError(
                    409, "wrong-status", f"Report {fid} is {state}.", status=state
                )
            r["asked"] = self.now()
            adds = r.get("adds", [])
            self._event(
                "report-filed",
                report=fid,
                qid=r["ctx"].get("qid"),
                text=r["text"],
                images=len(_report_pics(r)),
                adds=[a["text"] for a in adds if "text" in a],
                addImages=sum(1 for a in adds if "image" in a),
            )
            return {"id": fid, "status": r["status"], "asked": True}
        if r["status"] == "resolved" or r["status"] == action:
            raise DomainError(
                409,
                "wrong-status",
                f"Report {fid} is {r['status']}.",
                status=r["status"],
            )
        r["status"] = action
        said = (
            "saw your problem report"
            if action == "seen"
            else "marked your problem report resolved"
        )
        self._notify(r["by"], "report", f"The host {said}.", actor=pid)
        return {"id": fid, "status": action}

    def fault_spike(self, fault, count, window, threshold):
        """Emit fault-spike event with server metrics when a fault threshold trips."""
        with self._tx():
            self._event(
                "fault-spike",
                fault=fault,
                count=count,
                window=window,
                threshold=threshold,
            )

    def report_image(self, pid, body):
        """GET /api/report/image: return a report screenshot as a data URL (owner only)."""
        with self._lock:
            self._owner(pid)
            fid = _ident(_body(body), "id")
            r = self._report(fid)
            n, pic = body.get("add"), body.get("pic")
            if n is not None and not (
                isinstance(n, str) and re.fullmatch(r"[1-9][0-9]{0,2}", n)
            ):
                raise _bad("add", "add must name an addition by its number.")
            if pic is not None and (
                n is not None
                or not (
                    isinstance(pic, str)
                    and re.fullmatch(rf"[1-{MAX_REPORT_IMAGES}]", pic)
                )
            ):
                raise _bad(
                    "pic",
                    f"pic must name one of the report's pictures, 1 to {MAX_REPORT_IMAGES}, without add.",
                )
            if n is None:
                pics, i = _report_pics(r), int(pic or 1)
                stored = pics[i - 1] if i <= len(pics) else ""
            else:
                adds = r.get("adds", [])
                stored = (
                    adds[int(n) - 1].get("image", "") if int(n) <= len(adds) else ""
                )
        f = self.path.parent / stored
        if not stored or not f.is_file():
            raise DomainError(404, "not-found", f"Report {fid} has no picture.")
        mime = UPLOAD_KINDS[stored.rsplit(".", 1)[1]][0]
        return {
            "id": fid,
            "image": f"data:{mime};base64,{base64.b64encode(f.read_bytes()).decode()}",
        }

    @staticmethod
    def _adds_view(r):
        """Render report additions with boolean image flags instead of file paths."""
        return [
            {**{k: v for k, v in a.items() if k != "image"}, "image": "image" in a}
            for a in r.get("adds", [])
        ]

    def _report_view(self, fid, r):
        """Render report for owner without exposing local storage paths."""
        return {
            "id": fid,
            **{
                k: copy.deepcopy(v)
                for k, v in r.items()
                if k not in ("image", "moreImages", "adds")
            },
            "image": "image" in r,
            "images": len(_report_pics(r)),
            "adds": self._adds_view(r),
        }

    def _my_report_view(self, fid, r):
        """Render report for its reporter without context or file paths."""
        return {
            "id": fid,
            "text": r["text"],
            "status": r["status"],
            "ts": r["ts"],
            "image": "image" in r,
            "images": len(_report_pics(r)),
            "adds": self._adds_view(r),
        }
