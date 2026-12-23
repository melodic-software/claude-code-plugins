"""Answer card storage, moderation, edit history, clearing, and attachments."""

from __future__ import annotations

import copy
from typing import Any

from session_lib.constants import (
    DEVICES,
    MAX_ATTACHMENTS,
    MAX_HISTORY,
    MAX_NOTE,
    UPLOAD_ACCEPTED,
    DomainError,
)
from session_lib.text import (
    _answer_where,
    _bad,
    _body,
    _bool,
    _choice,
    _ident,
    _moderated,
    _text,
    card_ref,
)


class CardsMixin:
    """Card lookup, moderation, version history, tombstones, and upload attachments."""

    def _cards(self, qid):
        return self.state["cards"].setdefault(qid, [])

    def _card_of(self, qid: str, pid: str, device: str | None) -> dict[str, Any] | None:
        """Return pid's own card for device on qid, or None."""
        cards: list[dict[str, Any]] = self._cards(qid)
        return next(
            (
                c
                for c in cards
                if c["kind"] == "person"
                and c["pid"] == pid
                and c.get("device") == device
            ),
            None,
        )

    def _shown_people_cards(self, qid: str) -> list[dict[str, Any]]:
        """Return the person cards on qid that everyone sees."""
        cards: list[dict[str, Any]] = self.state["cards"].get(qid, [])
        return [c for c in cards if c["kind"] == "person" and self._shown(c)]

    def _shown(self, c):
        """Return True when everyone sees card c (non-person, or active and not hidden)."""
        return c["kind"] != "person" or (self._active(c["pid"]) and "hidden" not in c)

    def _card(self, qid, ref):
        """Return the publicly shown card matching ref on qid, else 404."""
        for c in self.state["cards"].get(qid, []):
            if card_ref(c) == ref:
                if not self._shown(c):
                    break
                return c
        raise DomainError(404, "no-such-card", "No such answer on this question.")

    def _find_person_card(self, qid: str, ref: str) -> dict[str, Any] | None:
        """Return the active author's card matching ref on qid, or None."""
        cards: list[dict[str, Any]] = self.state["cards"].get(qid, [])
        return next(
            (
                c
                for c in cards
                if c["kind"] == "person"
                and card_ref(c) == ref
                and self._active(c["pid"])
            ),
            None,
        )

    def _person_card(self, body):
        """Return (question, card) for owner hide/edit on an active author's card."""
        q = self._question(_body(body).get("qid"))
        ref = _ident(body, "card")
        card = self._find_person_card(q["id"], ref)
        if card is None:
            raise DomainError(404, "no-such-card", "No such answer on this question.")
        return q, card

    @staticmethod
    def _keep_version(card, new_text):
        """Append the replaced text to card history, retaining original plus latest versions."""
        if card["text"] == new_text or not card["text"]:
            return
        by = (
            card["edited"]
            if "edited" in card
            else {"by": card["pid"], "at": card["at"]}
        )
        history = card.setdefault("history", [])
        history.append({"text": card["text"], "by": by["by"], "at": by["at"]})
        del history[1 : max(1, len(history) - MAX_HISTORY + 1)]

    def hide_card(self, pid, body):
        """POST /api/card/hide: owner hides or restores a person card."""
        on = _bool(body, "on")
        reason = _text(body, "reason", limit=MAX_NOTE, optional=True)
        with self._tx():
            self._owner(pid)
            q, card = self._person_card(body)
            src = self.state["locks"].get(q["id"], {}).get("source", {})
            if on and card_ref(card) in (src.get("card"), src.get("from")):
                raise DomainError(
                    409,
                    "locked",
                    "This is the locked answer. Unlock the question first, then hide it.",
                )
            if on:
                card["hidden"] = {
                    "by": pid,
                    "at": self.now(),
                    **({"reason": reason} if reason else {}),
                }
                self._drop_excerpts(q["id"], card["pid"])
            else:
                card.pop("hidden", None)
            return {"card": card_ref(card), "hidden": on}

    def edit_card(self, pid, body):
        """POST /api/card/edit: owner replaces card text and preserves prior text in history."""
        text = _text(body, "text")
        with self._tx():
            self._owner(pid)
            q, card = self._person_card(body)
            text = self._tokenize(card["pid"], text)
            if text != card["text"]:
                ref = card_ref(card)
                votes = len(self._votes_on(q["id"], ref))
                if votes:
                    card["editedAfterVotes"] = votes
                if self._is_other(card):
                    self._unback(q["id"], ref)
                self._keep_version(card, text)
                card["text"] = text
                card["edited"] = {"by": pid, "at": self.now()}
                self._drop_excerpts(q["id"], card["pid"])
            return {"card": card_ref(card), "text": card["text"]}

    def _drop_excerpts(self, qid, author):
        """Strip body text from mention notifications triggered by author's answers on qid."""
        title = f"mentioned you {_answer_where(qid)}."
        for lst in self.state["notifications"].values():
            for n in lst:
                if (
                    n["kind"] == "mention"
                    and n.get("by") == author
                    and n.get("qid") == qid
                    and n["title"] == title
                ):
                    n.pop("body", None)

    def card_history(self, pid, body):
        """GET /api/card/history: owner inspects prior versions or cleared tombstone."""
        with self._lock:
            self._owner(pid)
            q = self._question(_body(body).get("qid"))
            ref = _ident(body, "card")
            card = self._find_person_card(q["id"], ref)
            if card is not None:
                return {"card": ref, "history": copy.deepcopy(card.get("history", []))}
            t = next(
                (
                    t
                    for t in self.state.get("cleared", {}).get(q["id"], [])
                    if self._cleared_ref(t) == ref and self._active(t["pid"])
                ),
                None,
            )
            if t is None:
                raise DomainError(
                    404, "no-such-card", "No such answer on this question."
                )
            return {
                "card": ref,
                "cleared": True,
                "clearedAt": t["clearedAt"],
                "text": t["text"],
                "history": copy.deepcopy(t.get("history", [])),
            }

    @staticmethod
    def _cleared_ref(t):
        return card_ref({"kind": "person", **t})

    def _carry(self, prior, card):
        """Carry moderation marks and edit history forward onto a reposted card."""
        if prior is None:
            return
        if _moderated(prior):
            old = {**prior, "history": copy.deepcopy(prior.get("history", []))}
            self._keep_version(old, card["text"])
            if old["history"]:
                card["history"] = old["history"]
        if "hidden" in prior:
            card["hidden"] = copy.deepcopy(prior["hidden"])
        if "edited" in prior and all(
            prior.get(k) == card.get(k)
            for k in ("text", "pick", "picks", "value", "order")
        ):
            card["edited"] = copy.deepcopy(prior["edited"])

    def _clear_card(self, qid, card):
        """Remove a person's card, leaving a moderation tombstone if hidden or edited."""
        if _moderated(card):
            t = {
                k: copy.deepcopy(card[k])
                for k in ("pid", "device", "text", "at", "hidden", "edited", "history")
                if k in card
            }
            t["clearedAt"] = self.now()
            lst = self.state.setdefault("cleared", {}).setdefault(qid, [])
            lst[:] = [x for x in lst if self._cleared_ref(x) != card_ref(card)] + [t]
        self._drop_card(qid, card)

    def _keep_hidden_across_devices(self, qid, pid, card):
        """Propagate hidden status across device slots for the same author on qid."""
        if "hidden" in card:
            return
        held = [
            c for c in self._cards(qid) if c["kind"] == "person" and c["pid"] == pid
        ]
        held += [
            t for t in self.state.get("cleared", {}).get(qid, []) if t["pid"] == pid
        ]
        sib = next((c for c in held if c is not card and c.get("hidden")), None)
        if sib:
            card["hidden"] = copy.deepcopy(sib["hidden"])

    def _take_cleared(self, qid, pid, device):
        """Pop and return the cleared tombstone for (qid, pid, device), or None."""
        by_q = self.state.get("cleared", {})
        lst = by_q.get(qid, [])
        t = next(
            (t for t in lst if t["pid"] == pid and t.get("device") == device), None
        )
        if t is not None:
            lst.remove(t)
            if not lst:
                by_q.pop(qid)
            if not by_q:
                self.state.pop("cleared")
        return t

    def _drop_card(self, qid, card):
        ref = card_ref(card)
        self.state["cards"][qid].remove(card)
        self._unback(qid, ref)
        self.state["reactions"].get(qid, {}).pop(ref, None)
        by_q = self.state.get("disagreements", {})
        if qid in by_q:
            by_q[qid] = [d for d in by_q[qid] if d["card"] != ref]
            if not by_q[qid]:
                by_q.pop(qid)

    def _device_for(self, q, body):
        device = _choice(body, "device", DEVICES, optional=True)
        if q["answerScope"] == "device":
            if device is None:
                raise _bad(
                    "device",
                    "This question takes one answer per device: name the device.",
                )
            return device
        return None

    def _votes_on(self, qid, ref):
        """Return active voters backing card ref on qid, excluding hidden option pickers."""
        voters = [v for v, r in self.state["votes"].get(qid, {}).items() if r == ref]
        voters += [
            v
            for v, refs in self.state.get("backs", {}).get(qid, {}).items()
            if ref in refs and v not in voters
        ]
        if ref.startswith("o:"):
            hidden = {
                c["pid"]
                for c in self.state["cards"].get(qid, [])
                if c["kind"] == "person" and "hidden" in c
            }
            voters = [v for v in voters if v not in hidden]
        return [v for v in voters if self._active(v)]

    def _acts(self, qid, pid):
        """Return the set of participation acts pid has performed on qid."""
        st = self.state
        held = {
            "card": any(
                c["kind"] == "person" and c["pid"] == pid and self._shown(c)
                for c in st["cards"].get(qid, [])
            ),
            "vote": pid in st["votes"].get(qid, {}),
            "back": pid in st.get("backs", {}).get(qid, {}),
            "reaction": any(pid in by for by in st["reactions"].get(qid, {}).values()),
            "disagree": any(
                d["pid"] == pid for d in st.get("disagreements", {}).get(qid, [])
            ),
            "pass": pid in st.get("passes", {}).get(qid, {}),
        }
        return {k for k, v in held.items() if v}

    def _took_part(self, q, pid):
        """Return True if pid took part on q (targeted people must answer, vote, back, or pass)."""
        acts = self._acts(q["id"], pid)
        return bool(
            acts - {"reaction", "disagree"} if pid in q.get("for", ()) else acts
        )

    def _owes(self, q, pid):
        """Return True when q still expects an answer from pid."""
        if self._took_part(q, pid):
            return False
        return pid in q.get("for", ()) or not any(
            c["kind"] == "person" and c["pid"] != pid and self._shown(c)
            for c in self.state["cards"].get(q["id"], [])
        )

    def _mark_late(self, qid, pid, late):
        """Record a closed-round interaction so the next digest includes it."""
        if late:
            self.state.setdefault("lateActs", {}).setdefault(qid, {})[pid] = {
                **late,
                "at": self.now(),
            }

    def _attach(self, card, pid, body, mine):
        """Attach validated upload ids to an answer or pick card."""
        ids = _body(body).get("attachments")
        ids = (
            (list(mine.get("attachments", [])) if mine else [])
            if ids is None
            else self._attachment_ids(pid, ids)
        )
        if ids:
            card["attachments"] = ids

    def _attachment_ids(self, pid, ids):
        """Validate up to MAX_ATTACHMENTS accepted non-avatar upload ids owned by pid."""
        if (
            not isinstance(ids, list)
            or not all(isinstance(i, str) for i in ids)
            or len(set(ids)) != len(ids)
        ):
            raise _bad("attachments", "attachments must list upload ids, each once.")
        if len(ids) > MAX_ATTACHMENTS:
            raise DomainError(
                400,
                "too-long",
                f"At most {MAX_ATTACHMENTS} files go with one post.",
                field="attachments",
                max=MAX_ATTACHMENTS,
            )
        for uid in ids:
            u = self._upload(uid)
            if u["pid"] != pid:
                raise DomainError(404, "no-such-upload", f"No upload {uid[:40]}.")
            if u["status"]["kind"] not in UPLOAD_ACCEPTED:
                raise DomainError(
                    409,
                    "wrong-status",
                    "Attach a file once the host has accepted it.",
                    status=u["status"]["kind"],
                )
            if u.get("avatar"):
                raise DomainError(
                    409,
                    "wrong-status",
                    "A profile picture goes with no post.",
                    status="avatar",
                )
        for uid in ids:
            u = self._upload(uid)
            u.pop("draft", None)
            u["carried"] = True
        return list(ids)

    def _attachments(self, pid, body):
        """Validate attachments on non-card posts when uploads are enabled."""
        ids = _body(body).get("attachments")
        if ids is None or ids == []:
            return []
        if not isinstance(ids, list):
            raise _bad("attachments", "attachments must list upload ids, each once.")
        if not self.state["session"]["settings"]["uploads"]:
            raise DomainError(403, "uploads-off", "Uploads are off in this session.")
        return self._attachment_ids(pid, ids)

    def _unback(self, qid, ref):
        """Drop votes and backs referencing a removed or modified Something else card."""
        votes = self.state["votes"].get(qid, {})
        for voter in [v for v, r in votes.items() if r == ref]:
            votes.pop(voter)
        backs = self.state.get("backs", {})
        by = backs.get(qid, {})
        for voter in [v for v, refs in by.items() if ref in refs]:
            by[voter].remove(ref)
            if not by[voter]:
                by.pop(voter)
        if qid in backs and not by:
            backs.pop(qid)
        if "backs" in self.state and not backs:
            self.state.pop("backs")
