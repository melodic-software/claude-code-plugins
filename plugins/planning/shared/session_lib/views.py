"""Cached base state projection and public card, chat, and file helpers."""

from __future__ import annotations

import copy
import json

from session_lib.constants import (
    GENERAL,
    HOST,
    MENTION,
    REACTIONS,
    UPLOAD_ACCEPTED,
)
from session_lib.runtime import facade, question_shape
from session_lib.text import (
    _answers,
    _flat,
    _question_view,
    card_ref,
    mention_texts,
)
from session_lib.validation import _approved, _avatars, _pics_by_q, _shows_as_image


class ViewsMixin:
    """Cached base snapshot and public card, chat, file, and request-count helpers."""

    def _base(self):
        """Build and cache the viewer-independent snapshot payload once per state rev."""
        st = self.state
        if self._base_cache and self._base_cache[0] == st["rev"]:
            return self._base_cache[1]
        active = {p for p in st["people"] if self._active(p)}
        folded = {
            q["id"]: {
                a["key"]
                for a in q["alternatives"]
                if question_shape.restates(a["text"], q.get("recommendation"))
            }
            for q in st["questions"]
        }
        cards = {
            qid: [
                self._public_card(qid, c, active)
                for c in lst
                if self._shown(c)
                and not (
                    c["kind"] == "claude"
                    and c["key"] in folded.get(qid, ())
                    and not self._backed(qid, card_ref(c))
                )
            ]
            for qid, lst in st["cards"].items()
        }
        suggestions = {}
        for qid, lst in st["suggestions"].items():
            by = st["suggestionVotes"].get(qid, {})
            suggestions[qid] = [
                {
                    **s,
                    "votes": sorted(
                        v for v, sid in by.items() if sid == s["id"] and v in active
                    ),
                }
                for s in lst
                if s["pid"] in active
            ]
        cur = self._current_round()
        chat = self._visible_chat(active)
        chat_window = facade.CHAT_WINDOW
        discussions = self._discussions_for(None, active)
        avatars = {
            p: u["id"] for p, u in _avatars(st["uploads"]).items() if _approved(u)
        }
        base = {
            "rev": st["rev"],
            "title": st["session"]["title"],
            "goal": st["session"]["goal"],
            "intro": st["session"].get("intro", ""),
            **{k: st["session"][k] for k in ("repo", "commit") if k in st["session"]},
            "ended": self._ended(),
            "settings": st["session"]["settings"],
            "rounds": st["rounds"],
            "round": {"n": cur["n"], "status": cur["status"]["kind"]} if cur else None,
            "questions": [_question_view(q) for q in st["questions"]],
            "cards": cards,
            "locks": st["locks"],
            "suggestions": suggestions,
            "disagreements": {
                q: [d for d in lst if d["pid"] in active]
                for q, lst in st.get("disagreements", {}).items()
            },
            "results": {
                q: shown
                for q, lst in st["results"].items()
                if (shown := [r for r in lst if self._result_shown(r)])
            },
            "chat": chat[-chat_window:],
            "discussions": discussions,
            "annotations": [a for a in st["annotations"] if a["pid"] in active],
            "people": [
                {
                    **{
                        k: v[k]
                        for k in ("pid", "name", "role", "trusted", "color", "joinedAt")
                    },
                    **({"avatar": avatars[v["pid"]]} if v["pid"] in avatars else {}),
                }
                for v in st["people"].values()
                if v["pid"] in active
            ],
            "requestCounts": self._request_counts(),
            "files": self._files_of(
                [
                    *_answers(cards),
                    *chat[-chat_window:],
                    *_flat(discussions),
                    *_flat(suggestions),
                ]
            ),
            "mentions": {
                p: st["people"][p]["name"]
                for p in self._mentioned_anywhere()
                if p in st["people"] and p not in active
            },
        }
        self._public_uploads = {
            uid
            for r in [*_answers(cards), *chat, *_flat(discussions), *_flat(suggestions)]
            for uid in r.get("attachments", [])
        }
        self._carried = {u["id"] for u in st["uploads"] if u.get("carried")}
        self._loose_pics = [
            u
            for u in st["uploads"]
            if u.get("qid")
            and _shows_as_image(u)
            and not u.get("draft")
            and not u.get("carried")
            and self._active(u["pid"])
        ]
        approved = [u for u in self._loose_pics if _approved(u)]
        if approved:
            base["questionPics"] = _pics_by_q(approved)
            base["files"].update(
                self._files_of([{"attachments": [u["id"] for u in approved]}])
            )
            self._public_uploads |= {u["id"] for u in approved}
        if len(chat) > chat_window:
            base["chatBefore"] = base["chat"][0]["id"]
            touched = max(
                (self._chat_touch.get(m["id"], 0) for m in chat[:-chat_window]),
                default=0,
            )
            if touched:
                base["chatTouched"] = touched
        base = json.loads(json.dumps(base))
        self._base_cache = (st["rev"], base)
        return base

    def _mentioned_anywhere(self):
        """Return sorted pids mentioned in public text, excluding hidden comments."""
        hidden = {
            id(c)
            for lst in self.state["discussions"].values()
            for c in lst
            if "hidden" in c
        }
        return sorted(
            {
                p
                for h, k in mention_texts(self.state)
                if id(h) not in hidden
                for p in MENTION.findall(h[k])
            }
        )

    def _files_of(self, records):
        """Return viewer metadata for accepted uploads attached to records."""
        ups = {u["id"]: u for u in self.state["uploads"]}
        out = {}
        for rec in records:
            for uid in rec.get("attachments", []):
                u = ups.get(uid)
                if u is not None and u["status"]["kind"] in UPLOAD_ACCEPTED:
                    pic = _shows_as_image(u)
                    out[uid] = {
                        "file": u["file"],
                        "ext": u["ext"],
                        "size": u["size"],
                        "status": u["status"]["kind"],
                        **(
                            {"image": True}
                            if pic and _approved(u)
                            else {"awaitsHost": True}
                            if pic
                            else {}
                        ),
                    }
        return out

    def _backed(self, qid, ref):
        """Return True if card ref has votes, backs, reactions, or holds the question lock."""
        st = self.state
        return (
            any(r == ref for r in st["votes"].get(qid, {}).values())
            or any(ref in refs for refs in st.get("backs", {}).get(qid, {}).values())
            or any(st["reactions"].get(qid, {}).get(ref, {}).values())
            or (st["locks"].get(qid) or {}).get("source", {}).get("card") == ref
        )

    def _public_card(self, qid, c, active):
        """Serialize a public card with ref, sorted active votes, and reaction counts."""
        ref = card_ref(c)
        shown = {
            k: v for k, v in c.items() if k not in ("view", "deviceInfo", "history")
        }
        shown["ref"] = ref
        shown["votes"] = sorted(self._votes_on(qid, ref))
        shown["reactions"] = self._reaction_counts(qid, ref, active)
        return shown

    def _reaction_counts(self, qid, ref, active):
        """Count active voters holding each reaction on card ref of qid."""
        counts = dict.fromkeys(REACTIONS, 0)
        for voter, held in self.state["reactions"].get(qid, {}).get(ref, {}).items():
            if voter in active:
                for r in held:
                    counts[r] += 1
        return counts

    @staticmethod
    def _public_chat(m, active):
        """Filter a chat message's emoji reactions to active participants."""
        if "reactions" not in m:
            return m
        reactions = {
            e: kept
            for e, pids in m["reactions"].items()
            if (kept := [p for p in pids if p in active])
        }
        out = {k: v for k, v in m.items() if k != "reactions"}
        return {**out, "reactions": reactions} if reactions else out

    def _visible_chat(self, active):
        """Return chat messages authored by active participants, oldest first."""
        return [
            self._public_chat(m, active)
            for m in self.state["chat"]
            if m["pid"] in active
        ]

    def _masked_chat(self, msgs, pid):
        """Mask other participants' reaction pids when names are hidden from viewer pid."""
        me = self._person(pid)
        if (
            me["role"] in ("owner", "leader")
            or self.state["session"]["settings"]["names"] == "full"
        ):
            return msgs
        return [
            {
                **m,
                "reactions": {
                    e: [p if p == pid else "" for p in ps]
                    for e, ps in m["reactions"].items()
                },
            }
            if "reactions" in m
            else m
            for m in msgs
        ]

    def _own_view_cards(self, pid, active):
        """Return per-question card overrides for owner (hidden + versions) or author (own hidden)."""
        owner = pid == HOST
        out = {}
        for qid, lst in self.state["cards"].items():
            needs_override = any(
                c["kind"] == "person"
                and c["pid"] in active
                and (
                    ("hidden" in c and (owner or c["pid"] == pid))
                    or (owner and "history" in c)
                )
                for c in lst
            )
            if not needs_override:
                continue
            rebuilt = []
            for c in lst:
                if c["kind"] == "person" and (
                    c["pid"] not in active
                    or ("hidden" in c and not (owner or c["pid"] == pid))
                ):
                    continue
                card = self._public_card(qid, c, active)
                if owner and "history" in c:
                    card["versions"] = len(c["history"])
                rebuilt.append(card)
            out[qid] = copy.deepcopy(rebuilt)
        return out

    def _request_counts(self):
        by_q = {}
        for r in self.state["requests"]:
            if (
                r["runner"] == "host"
                and r["status"]["kind"] in ("pending", "running")
                and self._active(r["pid"])
            ):
                key = r.get("qid", GENERAL)
                by_q[key] = by_q.get(key, 0) + 1
        return {"open": sum(by_q.values()), "byQ": by_q}
