"""Claude result storage, visibility, sharing, takedown, and chat echoing."""

from __future__ import annotations

from session_lib.constants import (
    GENERAL,
    HOST,
    MAX_EXCERPT,
    MAX_REPORT,
    MAX_SUMMARY,
    MAX_TEXT,
    NOT_SHARED,
    REQUEST_KINDS,
    TAKEN_DOWN,
    DomainError,
)
from session_lib.inputs import _sources, _used
from session_lib.runtime import facade
from session_lib.text import (
    _choice,
    _ident,
    _on,
    _text,
    clip,
    one_line,
)


class ResultsMixin:
    """Result visibility, sharing, takedown, chat sync, and creation."""

    def _from_active(self, res):
        """Return True for host results or guest-Claude results from an active guest."""
        return res["by"]["kind"] != "guest-claude" or self._active(res["by"]["pid"])

    def _result_shown(self, res):
        """Return True when everyone may see result res."""
        return res["published"] and self._from_active(res)

    def _asker(self, res, askers=None):
        """Return pid who requested res, or None if unsolicited."""
        if res["by"]["kind"] == "guest-claude":
            return res["by"]["pid"]
        if res["request"] is None:
            return None
        if askers is not None:
            return askers.get(res["request"])
        return next(
            (r["pid"] for r in self.state["requests"] if r["id"] == res["request"]),
            None,
        )

    def _result_seen_by(self, res, pid, askers=None):
        """Return True when viewer pid is allowed to see result res."""
        if not self._from_active(res):
            return False
        if pid == HOST or res["published"]:
            return True
        return self._asker(res, askers) == pid and (
            res.get("private", False) or res["by"]["kind"] == "guest-claude"
        )

    @staticmethod
    def _held(res):
        """Return True when res awaits owner review before reaching its asker."""
        return not res["published"] and not res.get("private", False)

    def _review(self):
        """Return True when owner reviews answers before sharing."""
        return self.state["session"]["settings"].get("reviewAnswers", True)

    def _drop_result(self, key, res):
        """Remove res from results[key] and drop empty bucket."""
        lst = self.state["results"][key]
        lst.remove(res)
        if not lst:
            self.state["results"].pop(key)

    def _result_request(self, res):
        """Return the request linked to res, or None."""
        return next(
            (r for r in self.state["requests"] if r["id"] == res["request"]), None
        )

    def _find_result(self, rid):
        for lst in self.state["results"].values():
            for res in lst:
                if res["id"] == rid or (
                    res["request"] is not None and res["request"] == rid
                ):
                    return res
        raise DomainError(404, "not-found", f"No result {rid}.")

    def _act_on_result(self, pid, rid, action):
        res = self._find_result(rid)
        req = self._result_request(res)
        if action == "takedown":
            if not res["published"]:
                raise DomainError(
                    409,
                    "wrong-status",
                    "This result is not shared.",
                    status="unpublished",
                )
            self._take_down(res, req, pid)
            return {"id": res["id"], "published": False}
        if res["published"] and not (
            action == "discard" and res["by"]["kind"] == "guest-claude"
        ):
            raise DomainError(
                409, "wrong-status", "This result is already shown.", status="published"
            )
        if action == "discard" and res.get("private", False):
            raise DomainError(
                409,
                "wrong-status",
                "Its asker already has this answer.",
                status="private",
            )
        if action == "publish":
            if (
                self._held(res)
                and req
                and req.get("audience") == "me"
                and res["by"]["kind"] == "host-claude"
            ):
                res["private"] = True
                self._done(res, req, pid)
                return {"id": res["id"], "published": False}
            self._share(res, req, pid)
        else:
            self._drop_result(res.get("qid", GENERAL), res)
            if req:
                req["status"] = {
                    "kind": "failed",
                    "at": self.now(),
                    "reason": NOT_SHARED,
                    "cancelled": True,
                }
                self._notify(
                    req["pid"],
                    "request",
                    f"Your request {_on(req)} was not shared.",
                    actor=pid,
                    qid=req.get("qid"),
                )
        return {"id": res["id"], "published": action == "publish"}

    def _done(self, res, req, by):
        """Notify a result's asker that their request finished."""
        if req:
            self._notify(
                req["pid"],
                "request",
                f"Your request {_on(req)} is done.",
                actor=by,
                qid=req.get("qid"),
                msg=res.get("msg"),
                body=one_line(res["summary"])[:160],
            )

    def _share(self, res, req, by):
        """Publish result to everyone and post to chat for session-wide results."""
        reached = res.get("private", False)
        res["published"] = True
        res["publishedAt"] = self.now()
        res.pop("private", None)
        res.pop("takenDown", None)
        self._claude_says(res, req)
        if not reached:
            self._done(res, req, by)
        elif req:
            self._notify(
                req["pid"],
                "request",
                f"The answer to your request {_on(req)} was shared with everyone.",
                actor=by,
                qid=req.get("qid"),
                msg=res.get("msg"),
            )

    def _take_down(self, res, req, by):
        """Unshare a result back to private and replace any chat copy with TAKEN_DOWN."""
        res["published"] = False
        res["private"] = True
        res["takenDown"] = {"at": self.now()}
        self._chat_text(res, TAKEN_DOWN, {"takenDown": True})
        asker = self._asker(res)
        if asker is not None:
            self._notify(
                asker,
                "request",
                f"The answer to your request {_on(req or res)} was taken down.",
                actor=by,
                qid=res.get("qid"),
            )

    def share_result(self, pid, body):
        """POST /api/result/share: asker or owner shares an unshared result."""
        rid = _ident(body, "id")
        with self._write_as(pid, "result-share"):
            return self._share_result(pid, rid)

    def _share_result(self, pid, rid):
        try:
            res = self._find_result(rid)
        except DomainError:
            res = None
        if (
            res is None
            or (pid != HOST and self._asker(res) != pid)
            or not self._result_seen_by(res, pid)
        ):
            raise DomainError(404, "not-found", f"No result {rid}.")
        if res["published"]:
            raise DomainError(
                409,
                "wrong-status",
                "This answer is already shared.",
                status="published",
            )
        if pid != HOST and ("takenDown" in res or res["by"]["kind"] == "guest-claude"):
            raise DomainError(403, "host-only", "Only the host can share this answer.")
        self._share(res, self._result_request(res), pid)
        return {"id": res["id"], "published": True}

    def _claude_says(self, res, req):
        """Post or update Claude's chat message for a shared session-wide result."""
        st = self.state
        if "qid" in res or not st["session"]["settings"]["chat"]:
            return
        if self._chat_text(res, clip(res["summary"], MAX_TEXT), {"result": res["id"]}):
            return
        msg = {
            "id": self._next("M"),
            "pid": HOST,
            "text": clip(res["summary"], MAX_TEXT),
            "at": self.now(),
            "claude": {"result": res["id"]},
        }
        asked = next(
            (
                m
                for m in st["chat"]
                if req and m["id"] == req.get("msg") and self._active(m["pid"])
            ),
            None,
        )
        if asked:
            msg["replyTo"] = {
                "id": asked["id"],
                "pid": asked["pid"],
                "excerpt": clip(one_line(asked["text"]), MAX_EXCERPT),
            }
        st["chat"].append(msg)
        del st["chat"][: -facade.MAX_CHAT]
        res["msg"] = msg["id"]

    def _chat_text(self, res, text, claude):
        """Rewrite a result's chat message and any reply excerpts referencing it."""
        mid = res.get("msg")
        m = (
            next((m for m in self.state["chat"] if m["id"] == mid), None)
            if mid
            else None
        )
        if m is None:
            return False
        m["text"], m["claude"] = text, claude
        self._touch_chat(mid)
        for r in self.state["chat"]:
            if r.get("replyTo", {}).get("id") == mid:
                r["replyTo"]["excerpt"] = clip(one_line(text), MAX_EXCERPT)
                self._touch_chat(r["id"])
        return True

    def _new_result(self, qid, req, body, by, published):
        summary = _text(body, "summary", limit=MAX_SUMMARY)
        report = _text(body, "report", limit=MAX_REPORT, empty_ok=True)
        why = _text(body, "why", limit=MAX_TEXT, empty_ok=True)
        res = {
            "id": self._next("X"),
            **({"qid": qid} if qid else {}),
            "at": self.now(),
            "request": req["id"] if req else None,
            "kind": req["kind"] if req else _choice(body, "kind", REQUEST_KINDS),
            "used": _used(body.get("used")),
            "why": why,
            "summary": summary,
            "sources": _sources(body.get("sources")),
            "report": report,
            "by": by,
            "published": published,
        }
        self.state["results"].setdefault(qid or GENERAL, []).append(res)
        if req:
            req["status"] = {"kind": "done", "at": self.now(), "result": res["id"]}
        return res
