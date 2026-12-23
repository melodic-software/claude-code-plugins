"""Summary, anonymous view, upload image fetch, chat paging, and presence views."""

from __future__ import annotations

import base64
import copy
import re
from typing import Any

from session_lib.constants import (
    CHAT_PAGE_MAX,
    HOST,
    IMAGE_KINDS,
    STORED_PATH,
    TYPING_TTL,
    DomainError,
)
from session_lib.media import UPLOAD_KINDS
from session_lib.runtime import facade
from session_lib.text import _bad, _body, _ident
from session_lib.validation import _approved, _shows_as_image


class ViewsPresenceMixin:
    """Summary, anonymous view, image fetch, chat paging, and live presence projections."""

    def summary(self):
        """Return session status summary for share.sh status."""
        with self._lock:
            st = self.state
            cur = self._current_round()
            handled = set(st["log"]["handled"])
            active = [p for p in st["people"] if p != HOST and self._active(p)]
            return {
                "title": st["session"]["title"],
                "intro": bool(st["session"].get("intro")),
                "ended": self._ended(),
                "guestKey": st["session"]["guestKey"],
                "share": copy.deepcopy(st["session"]["share"]),
                "round": {"n": cur["n"], "status": cur["status"]["kind"]}
                if cur
                else None,
                "people": {
                    "joined": len(active),
                    "here": len(self._present() - {HOST}),
                },
                "queue": {
                    "requests": sum(
                        1
                        for r in st["requests"]
                        if r["runner"] == "host"
                        and r["status"]["kind"] == "pending"
                        and self._active(r["pid"])
                    ),
                    "results": sum(
                        1
                        for lst in st["results"].values()
                        for r in lst
                        if self._held(r) and self._from_active(r)
                    ),
                    "uploads": sum(
                        1 for u in st["uploads"] if u["status"]["kind"] == "offered"
                    ),
                    "merges": sum(
                        1
                        for m in st["mergeRequests"]
                        if m["status"]["kind"] == "pending"
                    ),
                    "joins": sum(
                        1
                        for p in st["people"].values()
                        if p["status"]["kind"] == "waiting"
                    ),
                    "proposals": sum(
                        1
                        for p in st["proposals"]
                        if p["status"]["kind"] == "new" and self._active(p["pid"])
                    ),
                    "reports": sum(
                        1
                        for r in st.get("reports", {}).values()
                        if r["status"] == "open"
                    ),
                },
                "unhandled": sum(
                    1
                    for e in st["log"]["events"]
                    if e["seq"] not in handled and not e.get("withdrawn")
                ),
            }

    def presence_rev(self):
        """Return monotonic counter incremented on presence changes."""
        return self._presence_rev

    def anonymous_view(self):
        """GET /api/state without identity: return join dialog metadata only."""
        with self._lock:
            s = self.state["session"]
            return {
                "title": s["title"],
                "ended": self._ended(),
                "joinNeedsKey": bool(s["guestKey"]),
            }

    def upload_image(self, pid, body):
        """GET /api/upload/image: return a visible received image upload as a data URL."""
        uid = _ident(_body(body), "id")
        with self._lock:
            me = self._person(pid)
            u = next((u for u in self.state["uploads"] if u["id"] == uid), None)
            shown = (
                u is not None and _shows_as_image(u) and self._sees_upload(pid, me, u)
            )
            stored = u["status"]["stored"] if shown else ""
        f = (
            self.path.parent / stored
            if stored and STORED_PATH.fullmatch(stored)
            else None
        )
        max_size = facade.SHOWN_IMAGE_MAX
        data = (
            f.read_bytes()
            if f is not None and f.is_file() and f.stat().st_size <= max_size
            else b""
        )
        mime = next(
            (
                UPLOAD_KINDS[k][0]
                for k in sorted(IMAGE_KINDS)
                if data and UPLOAD_KINDS[k][1](data[:64])
            ),
            None,
        )
        if mime is None:
            raise DomainError(404, "not-found", f"No picture {uid[:40]}.")
        return {
            "id": uid,
            "image": f"data:{mime};base64,{base64.b64encode(data).decode()}",
        }

    def _sees_upload(self, pid: str, me: dict[str, Any], u: dict[str, Any]) -> bool:
        """Return True if viewer pid is authorized to fetch upload u."""
        self._base()
        if pid in (HOST, u["pid"]):
            return True
        if not _approved(u):
            return False
        if u.get("avatar"):
            return not self._names_hidden_from(pid) and any(
                p.get("avatar") == u["id"] for p in self._base()["people"]
            )
        if u["id"] in self._public_uploads:
            return True
        return (
            me["role"] == "leader"
            and self._active(u["pid"])
            and any(
                u["id"] in p.get("attachments", ()) for p in self.state["proposals"]
            )
        )

    def chat_page(self, pid, query):
        """GET /api/chat: page older chat messages before or around a message id."""
        before, around = query.get("before"), query.get("around")
        if (before is None) == (around is None):
            raise _bad("before", "Give before or around, a message id.")
        raw = query.get("limit", str(facade.CHAT_WINDOW))
        if not re.fullmatch(r"[0-9]{1,3}", raw) or not 1 <= int(raw) <= CHAT_PAGE_MAX:
            raise _bad(
                "limit", f"limit must be a whole number from 1 to {CHAT_PAGE_MAX}."
            )
        limit = int(raw)
        with self._lock:
            self._person(pid)
            msgs = self._visible_chat(
                {p for p in self.state["people"] if self._active(p)}
            )
            at = next(
                (i for i, m in enumerate(msgs) if m["id"] == (before or around)), None
            )
            if at is None:
                raise DomainError(404, "not-found", "No such message.")
            end = at if before else min(len(msgs), max(0, at - limit // 2) + limit)
            start = max(0, end - limit)
            out = {"chat": copy.deepcopy(self._masked_chat(msgs[start:end], pid))}
            if files := self._files_of(msgs[start:end]):
                out["files"] = files
            if start:
                out["before"] = msgs[start]["id"]
            return out

    def _presence_view(self):
        """Build viewer-independent time and presence payload."""
        now = self.now()
        here = self._present()
        return {
            "serverTime": now,
            "presence": [
                self._presence_entry(p, v, now)
                for p, v in self._presence.items()
                if p in here
            ],
            "lastSeen": {
                p: self._seen(v)
                for p, v in self._presence.items()
                if p not in here and self._active(p)
            },
        }

    def presence_view(self, pid):
        with self._lock:
            self._person(pid)
            return self._presence_view()

    def _presence_entry(self, pid, v, now):
        """Compute one wire.schema presence entry across a participant's live tabs."""
        offline_after = facade.OFFLINE_AFTER
        live = [b for b in v["tabs"].values() if now - b["seen"] < offline_after]
        if not live:
            return {
                "pid": pid,
                "q": "",
                "typing": False,
                "chatTyping": False,
                "state": "active",
            }
        ranked = any("focusAt" in b for b in live)
        shown = max(
            reversed(live),
            key=lambda b: (
                (b["visible"], b.get("focusAt", float("-inf"))) if ranked else 0
            ),
        )
        fresh = now - shown["seen"] < TYPING_TTL
        entry = {
            "pid": pid,
            "q": shown["q"],
            "typing": shown["typing"] and fresh,
            "chatTyping": shown["chatTyping"] and fresh,
        }
        sinces = [self._away_since(b, now) for b in live]
        return (
            {**entry, "state": "active"}
            if None in sinces
            else {**entry, "state": "away", "since": max(sinces)}
        )

    def _behind(self) -> dict[str, int]:
        """Return per-active-guest count of unanswered open questions in the current round."""
        st: dict[str, Any] = self.state
        cur = self._current_round()
        if cur is None or cur["status"]["kind"] != "open":
            return {}
        answered: set[str] = {
            qid
            for qid, cards in st["cards"].items()
            if any(self._shown(c) for c in cards if c["kind"] == "person")
        }
        qs = [
            q
            for q in st["questions"]
            if q["round"] == cur["n"] and q["id"] not in st["locks"]
        ]
        return {
            p: sum(
                1
                for q in qs
                if (p in q.get("for", ()) or q["id"] not in answered)
                and self._owes(q, p)
            )
            for p in st["people"]
            if p != HOST and self._active(p)
        }
