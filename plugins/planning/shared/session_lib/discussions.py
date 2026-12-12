"""Per-question discussion comments, edits, moderation, reactions, and read marks."""

from __future__ import annotations

import math

from session_lib.constants import (
    ASK_CLAUDE,
    CHAT_EMOJI,
    CHAT_REACT_ANY,
    HOST,
    DomainError,
)
from session_lib.runtime import facade
from session_lib.text import _bad, _body, _bool, _choice, _ident, _text


class DiscussionsMixin:
    """Question discussion comments, moderation, emoji reactions, and read watermarks."""

    def _comment_target(self, body):
        """Return (question, comment) for an existing active-author comment."""
        q = self._question(_body(body).get("qid"))
        cid = _ident(body, "id")
        c = next(
            (
                c
                for c in self.state["discussions"].get(q["id"], [])
                if c["id"] == cid and self._active(c["pid"])
            ),
            None,
        )
        if c is None:
            raise DomainError(404, "not-found", "No such comment.")
        return q, c

    def _own_comment(self, pid, body):
        """Return (question, comment) owned by pid, else 404."""
        q, c = self._comment_target(body)
        if c["pid"] != pid:
            raise DomainError(404, "not-found", "No such comment.")
        return q, c

    def _drop_comment_excerpts(self, cid):
        for lst in self.state["notifications"].values():
            for n in lst:
                if n.get("comment") == cid:
                    n.pop("body", None)

    def _check_comment_caps(self, st, pid, lst):
        max_mine = facade.MAX_MY_COMMENTS
        if sum(1 for c in lst if c["pid"] == pid) >= max_mine:
            raise DomainError(
                409,
                "too-many-comments",
                f"You can leave at most {max_mine} comments on one question.",
                max=max_mine,
            )
        max_per_q = facade.MAX_COMMENTS
        if sum(1 for c in lst if self._comment_shown(c)) >= max_per_q:
            raise DomainError(
                409,
                "discussion-full",
                f"A question's Discussion holds at most {max_per_q} comments.",
                max=max_per_q,
            )
        max_all = facade.MAX_ALL_COMMENTS
        if (
            sum(
                1
                for x in st["discussions"].values()
                for c in x
                if self._comment_shown(c)
            )
            >= max_all
        ):
            raise DomainError(
                409,
                "discussion-full",
                f"This session holds at most {max_all} comments.",
                max=max_all,
            )

    def comment(self, pid, body):
        """POST /api/discussion: add a comment on a question and notify participants."""
        text = _text(body, "text")
        with self._write_as(pid, "discussion") as st:
            q = self._question(body.get("qid"))
            if self._round(q["round"]) is None:
                raise DomainError(
                    409, "round-not-open", f"Round {q['round']} has not opened yet."
                )
            lst = st["discussions"].setdefault(q["id"], [])
            self._check_comment_caps(st, pid, lst)
            text = self._tokenize(pid, text)
            att = self._attachments(pid, body)
            asks = bool(ASK_CLAUDE.search(text))
            now = self.now()
            c = {
                "id": self._next("D"),
                "pid": pid,
                "text": text,
                "at": now,
                **({"attachments": att} if att else {}),
            }
            refused = self._ask_from(c, pid, q, now) if asks else None
            mark = st["discussionSeen"].get(pid, {}).get(q["id"], 0.0)
            if not any(
                x["pid"] != pid and x["at"] > mark and self._comment_visible(pid, x)
                for x in lst
            ):
                st["discussionSeen"].setdefault(pid, {})[q["id"]] = now
            lst.append(c)
            mentioned = self._mentioned(text, pid)
            self._notify_mentions(
                text,
                pid,
                f"in the Discussion on question {q['id']}",
                qid=q["id"],
                comment=c["id"],
            )
            for p in dict.fromkeys(x["pid"] for x in lst[:-1]):
                if p not in mentioned:
                    old = next(
                        (
                            n
                            for n in reversed(st["notifications"].get(p, []))
                            if n.get("rollup", {}).get("key") == "disc:" + q["id"]
                            and not n["read"]
                        ),
                        None,
                    )
                    k = old["rollup"]["n"] + 1 if old else 1
                    self._notify(
                        p,
                        "discussion",
                        f"{k} new comment{'' if k == 1 else 's'} in the Discussion on question {q['id']}.",
                        actor=pid,
                        rollup="disc:" + q["id"],
                        qid=q["id"],
                        comment=c["id"],
                    )
            if "request" in c:
                self._wrote(pid, "request", now)
            return self._posted(c, refused)

    def _comment_shown(self, c):
        return "hidden" not in c and self._active(c["pid"])

    def _comment_visible(self, pid, c):
        """Return True if pid can read comment c."""
        return self._active(c["pid"]) and ("hidden" not in c or pid in (HOST, c["pid"]))

    def edit_comment(self, pid, body):
        """POST /api/discussion/edit: author edits a comment that has not filed a request."""
        text = _text(body, "text")
        with self._lock:
            self._writer(pid)
            self._throttle(pid, "discussion-edit", self.now())
            _, c = self._own_comment(pid, body)
            if "request" in c:
                raise DomainError(
                    409,
                    "sent-to-claude",
                    "This comment went to Claude as a request, so its text stays as sent. Delete it or add a new comment.",
                )
            if self._tokenize(pid, text) == c["text"]:
                return {"id": c["id"], "edited": False}
        with self._write_as(pid, "discussion-edit"):
            q, c = self._own_comment(pid, body)
            before, c["text"] = c["text"], self._tokenize(pid, text)
            c["edited"] = self.now()
            self._drop_comment_excerpts(c["id"])
            if "hidden" not in c:
                self._notify_mentions(
                    c["text"],
                    pid,
                    f"in the Discussion on question {q['id']}",
                    before=before,
                    qid=q["id"],
                    comment=c["id"],
                )
            return {"id": c["id"], "edited": True}

    def delete_comment(self, pid, body):
        """POST /api/discussion/delete: author deletes their comment."""
        with self._write_as(pid, "discussion-delete") as st:
            q, c = self._own_comment(pid, body)
            st["discussions"][q["id"]].remove(c)
            if not st["discussions"][q["id"]]:
                st["discussions"].pop(q["id"])
            self._drop_comment_excerpts(c["id"])
            return {"id": c["id"], "deleted": True}

    def hide_comment(self, pid, body):
        """POST /api/discussion/hide: owner hides or restores a discussion comment."""
        on = _bool(body, "on")
        with self._lock:
            self._owner(pid)
            self._throttle(pid, "discussion-hide", self.now())
            _, c = self._comment_target(body)
            if ("hidden" in c) == on:
                return {"id": c["id"], "hidden": on}
        with self._write_as(pid, "discussion-hide", check=self._owner):
            _, c = self._comment_target(body)
            if on:
                c["hidden"] = {"by": pid, "at": self.now()}
                self._drop_comment_excerpts(c["id"])
                r = next(
                    (
                        r
                        for r in self.state["requests"]
                        if r["id"] == c.get("request")
                        and r["status"]["kind"] == "pending"
                    ),
                    None,
                )
                if r is not None:
                    self._decline(r, pid)
            else:
                c.pop("hidden", None)
            return {"id": c["id"], "hidden": on}

    def react_comment(self, pid, body):
        """POST /api/discussion/react: toggle an emoji reaction on a visible comment."""
        emoji = _choice(body, "emoji", CHAT_EMOJI)
        on = _bool(body, "on")
        cid = _ident(body, "id")
        route = f"discussion-react:{cid}"
        now = self.now()
        with self._lock:
            self._writer(pid)
            self._throttle(pid, "discussion-react", now, CHAT_REACT_ANY)
            self._throttle(pid, route, now)
            _, c = self._comment_target(body)
            if "hidden" in c:
                raise DomainError(404, "not-found", "No such comment.")
            if (pid in c.get("reactions", {}).get(emoji, [])) == on:
                return {"id": cid, "emoji": emoji, "on": on}
        with self._write_as(pid, route):
            _, c = self._comment_target(body)
            self._toggle_reaction(c, emoji, pid, on, "comment")
        self._wrote(pid, "discussion-react", now)
        return {"id": cid, "emoji": emoji, "on": on}

    def read_discussion(self, pid, body):
        """POST /api/discussion/read: advance pid's read watermark on a question discussion."""
        at = _body(body).get("at")
        if not (
            isinstance(at, (int, float))
            and not isinstance(at, bool)
            and math.isfinite(at)
            and at >= 0
        ):
            raise _bad("at", "at is the time of the newest comment the page showed.")
        with self._lock:
            self._person(pid)
            self._throttle(pid, "discussion-read", self.now())
            q = self._question(body.get("qid"))
            newest = max(
                (
                    c["at"]
                    for c in self.state["discussions"].get(q["id"], [])
                    if self._comment_visible(pid, c)
                ),
                default=0.0,
            )
            mark = min(float(at), newest)
            if mark <= self.state["discussionSeen"].get(pid, {}).get(q["id"], 0.0):
                return {"qid": q["id"], "read": False}
        with self._write_as(pid, "discussion-read", check=self._person) as st:
            seen = st["discussionSeen"].setdefault(pid, {})
            seen[q["id"]] = max(mark, seen.get(q["id"], 0.0))
            return {"qid": q["id"], "read": True}

    def _comment_view(self, c, active):
        out = {k: v for k, v in c.items() if k != "reactions"}
        reactions = {
            e: [p for p in ps if p in active]
            for e, ps in c.get("reactions", {}).items()
        }
        reactions = {e: ps for e, ps in reactions.items() if ps}
        return {**out, "reactions": reactions} if reactions else out

    def _discussions_for(self, pid, active):
        """Return visible discussion comments per question for viewer pid."""
        out = {}
        for qid, lst in self.state["discussions"].items():
            shown = [
                self._comment_view(c, active)
                for c in lst
                if self._comment_visible(pid, c)
            ]
            if shown:
                out[qid] = shown
        return out
