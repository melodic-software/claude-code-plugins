"""Guest question proposals, side chat, chat reactions, and guest question caching."""

from __future__ import annotations

from collections.abc import Iterable, Sequence
from typing import Any

from session_lib.constants import (
    ASK_CLAUDE,
    CHAT_EMOJI,
    CHAT_REACT_ANY,
    HOST,
    MAX_CHAT_EMOJI,
    MAX_EXCERPT,
    MAX_MY_CHAT_EMOJI,
    MAX_MY_PROPOSALS,
    PROPOSAL_ACTIONS,
    VOTE_ROLLUP_WINDOW,
    DomainError,
)
from session_lib.inputs import _guest_questions, prototype_tiers
from session_lib.requests import RequestSpec
from session_lib.runtime import facade
from session_lib.text import (
    _bad,
    _body,
    _bool,
    _choice,
    _ident,
    _text,
    clip,
    one_line,
)


class ProposalsChatMixin:
    """Question proposals, side chat messaging, emoji reactions, and asset visibility."""

    def _proposal(self, prop_id):
        p = next((p for p in self.state["proposals"] if p["id"] == prop_id), None)
        if p is None or not self._active(p["pid"]):
            raise DomainError(404, "no-such-proposal", f"No proposal {prop_id}.")
        return p

    @staticmethod
    def _proposal_in(prop: dict[str, Any], allowed: Sequence[str]) -> None:
        """Raise 409 when prop is not in one of the allowed statuses."""
        status = prop["status"]["kind"]
        if status not in allowed:
            raise DomainError(
                409,
                "wrong-status",
                f"Proposal {prop['id']} is {status}.",
                status=status,
            )

    def propose(self, pid, body):
        text = _text(body, "text")
        with self._write_as(pid, "propose"):
            text = self._tokenize(pid, text)
            if (
                sum(
                    1
                    for p in self.state["proposals"]
                    if p["pid"] == pid and p["status"]["kind"] == "new"
                )
                >= MAX_MY_PROPOSALS
            ):
                raise DomainError(
                    429,
                    "too-many-pending",
                    f"You have {MAX_MY_PROPOSALS} proposals waiting already.",
                    field="text",
                )
            prop = self._new_proposal(
                pid, text, {"kind": "direct"}, self._attachments(pid, body)
            )
            self._notify_mentions(text, pid, "in a proposal")
        return {"id": prop["id"]}

    def _new_proposal(self, author, text, via, att=()):
        if len(self.state["proposals"]) >= facade.MAX_PROPOSALS:
            raise DomainError(
                429, "too-many-proposals", "This session holds no more proposals."
            )
        prop = {
            "id": self._next("P"),
            "pid": author,
            "text": text,
            "at": self.now(),
            "via": via,
            "status": {"kind": "new"},
            **({"attachments": list(att)} if att else {}),
        }
        self.state["proposals"].append(prop)
        self._queue_note(self._moderator_pids(), author)
        return prop

    def act_on_proposal(self, pid, body):
        """POST /api/proposal/act: moderator turns a proposal into a question, parks, restores, or defers."""
        action = _choice(body, "action", tuple(PROPOSAL_ACTIONS))
        reason = _text(body, "reason", optional=True)
        with self._tx():
            self._moderator(pid)
            prop = self._proposal(_ident(body, "id"))
            self._proposal_in(prop, PROPOSAL_ACTIONS[action])
            out = {}
            if action == "question":
                n = self._next_round_n()
                self._check_question_slot(n)
                out = self._proposal_question(pid, prop, n)
            elif action == "park":
                prop["status"] = {"kind": "parked", "by": pid}
                self._notify(
                    prop["pid"],
                    "proposal",
                    "Your proposal was parked by a moderator.",
                    actor=pid,
                )
            elif action == "restore":
                prop["status"] = {"kind": "new"}
            else:
                prop["status"] = {
                    "kind": "later",
                    "reason": reason or "Off this session's goal.",
                }
                self._notify(
                    prop["pid"],
                    "proposal",
                    "Your proposal was moved to Later.",
                    actor=pid,
                    body=prop["status"]["reason"],
                )
            return {"status": prop["status"]["kind"], **out}

    def _gather_question(
        self,
        prop: dict[str, Any],
        round_n: int,
        origin: dict[str, Any],
        known: Iterable[str] = (),
    ) -> dict[str, Any]:
        """Build the default text gather question for prop, with an id not in known."""
        return {
            "id": self._next_qid(known),
            "text": prop["text"],
            "alternatives": [],
            "dependsOn": [],
            "round": round_n,
            "purpose": "gather",
            "format": {"kind": "text"},
            "answerScope": "person",
            "references": [],
            "origin": origin,
            "needsReview": [],
        }

    def _promote(
        self,
        prop: dict[str, Any],
        q: dict[str, Any],
        n: int,
        actor: str | None = None,
    ) -> dict[str, Any]:
        """Add q to round n from prop and notify its author unless they are actor."""
        self._add_question(q)
        prop["status"] = {"kind": "question", "question": q["id"]}
        self._notify(
            prop["pid"],
            "proposal",
            f"Your proposal became question {q['id']}, in round {n}.",
            actor=actor,
            qid=q["id"],
        )
        return {"question": q["id"], "round": n}

    def _proposal_question(self, pid, prop, n):
        """Create a gather question in round n from prop and notify its author."""
        origin = {"kind": "host", "proposal": prop["id"], "by": pid}
        return self._promote(prop, self._gather_question(prop, n, origin), n, pid)

    def approve_proposals(self, pid, body):
        """POST /api/proposal/all: owner promotes a batch of new proposals atomically."""
        max_proposals = facade.MAX_PROPOSALS
        ids = _body(body).get("ids")
        if (
            not isinstance(ids, list)
            or not 0 < len(ids) <= max_proposals
            or not all(isinstance(i, str) for i in ids)
            or len(set(ids)) < len(ids)
        ):
            raise _bad("ids", f"ids lists 1 to {max_proposals} proposals, each once.")
        with self._tx():
            self._owner(pid)
            props = [self._proposal(i) for i in ids]
            for prop in props:
                self._proposal_in(prop, ("new",))
            n = self._next_round_n()
            room = self.round_max - self._round_size(n)
            if len(props) > room:
                raise DomainError(
                    409,
                    "round-full",
                    f"Round {n} has room for {max(room, 0)} more questions, not {len(props)}.",
                    room=max(room, 0),
                )
            return {
                "round": n,
                "questions": [
                    self._proposal_question(pid, prop, n)["question"] for prop in props
                ],
            }

    def chat(self, pid, body):
        """POST /api/chat: post a side-chat message (optional reply and @Claude ask)."""
        text = _text(body, "text")
        reply_to = _ident(body, "replyTo", optional=True)
        now = self.now()
        with self._tx() as st:
            self._writer(pid)
            if not st["session"]["settings"]["chat"]:
                raise DomainError(403, "chat-off", "Chat is off in this session.")
            self._throttle(pid, "chat", now)
            text = self._tokenize(pid, text)
            att = self._attachments(pid, body)
            msg = {
                "id": self._next("M"),
                "pid": pid,
                "text": text,
                "at": now,
                **({"attachments": att} if att else {}),
            }
            skip = ()
            if reply_to is not None:
                to = next(
                    (
                        m
                        for m in st["chat"]
                        if m["id"] == reply_to and self._active(m["pid"])
                    ),
                    None,
                )
                if to is None:
                    raise DomainError(
                        404, "not-found", "The message you replied to is gone."
                    )
                msg["replyTo"] = {
                    "id": to["id"],
                    "pid": to["pid"],
                    "excerpt": clip(one_line(to["text"]), MAX_EXCERPT),
                    **({"claude": True} if "claude" in to else {}),
                }
                if "claude" not in to:
                    self._notify(
                        to["pid"],
                        "reply",
                        "replied to your message.",
                        actor=pid,
                        by=pid,
                        body=clip(one_line(text), 160),
                        msg=msg["id"],
                    )
                    skip = (to["pid"],)
            refused = (
                self._ask_from(msg, pid, None, now) if ASK_CLAUDE.search(text) else None
            )
            st["chat"].append(msg)
            del st["chat"][: -facade.MAX_CHAT]
            self._notify_mentions(text, pid, "in chat", skip=skip, msg=msg["id"])
        self._wrote(pid, "chat", now)
        if "request" in msg:
            self._wrote(pid, "request", now)
        return self._posted(msg, refused)

    def _ask_from(self, post, pid, q, now):
        """File an @Claude ask request for a chat message or discussion comment."""
        try:
            spec = RequestSpec(
                kind="ask",
                text=post["text"],
                runner="host",
                now=now,
                msg=post["id"] if q is None else None,
                att=post.get("attachments", ()),
            )
            post["request"] = self._new_request(pid, q, spec)["id"]
        except DomainError as e:
            if e.code not in ("slow-down", "too-many-pending"):
                raise
            return e
        return None

    @staticmethod
    def _posted(post, refused):
        """Build response payload for a chat message or discussion comment."""
        if refused:
            return {
                "id": post["id"],
                "requestRefused": refused.code,
                "message": f"Posted, but not sent to Claude: {refused.message}",
            }
        return {
            "id": post["id"],
            **({"request": post["request"]} if "request" in post else {}),
        }

    def react_chat(self, pid, body):
        """POST /api/chat/react: toggle an emoji reaction on a chat message."""
        emoji = _choice(body, "emoji", CHAT_EMOJI)
        on = _bool(body, "on")
        mid = _ident(body, "id")
        now = self.now()
        route = f"chat-react:{mid}"
        with self._tx() as st:
            self._writer(pid)
            self._throttle(pid, "chat-react", now, CHAT_REACT_ANY)
            if not st["session"]["settings"]["chat"]:
                raise DomainError(403, "chat-off", "Chat is off in this session.")
            self._throttle(pid, route, now)
            msg = self._chat_message(mid)
            if self._toggle_reaction(msg, emoji, pid, on, "message"):
                n = sum(len(ps) for ps in msg["reactions"].values())
                self._notify(
                    None if "claude" in msg else msg["pid"],
                    "reaction",
                    f"{n} {'reaction' if n == 1 else 'reactions'} on your chat message.",
                    actor=pid,
                    rollup=f"chat:{mid}",
                    window=VOTE_ROLLUP_WINDOW,
                    msg=mid,
                )
            self._touch_chat(mid)
        self._wrote(pid, route, now)
        self._wrote(pid, "chat-react", now)
        return {"id": mid, "emoji": emoji, "on": on}

    def _chat_message(self, mid):
        """Return active-author chat message mid or raise 404."""
        msg = next(
            (
                m
                for m in self.state["chat"]
                if m["id"] == mid and self._active(m["pid"])
            ),
            None,
        )
        if msg is None:
            raise DomainError(404, "not-found", "No such message.")
        return msg

    @staticmethod
    def _toggle_reaction(target, emoji, pid, on, noun):
        """Toggle pid's emoji reaction on a chat message or comment within emoji caps."""
        reactions = target.setdefault("reactions", {})
        pids = reactions.get(emoji, [])
        added = on and pid not in pids
        if added:
            if emoji not in reactions and len(reactions) >= MAX_CHAT_EMOJI:
                raise DomainError(
                    409,
                    "reaction-cap",
                    f"A {noun} takes at most {MAX_CHAT_EMOJI} different emoji.",
                    max=MAX_CHAT_EMOJI,
                )
            if sum(1 for ps in reactions.values() if pid in ps) >= MAX_MY_CHAT_EMOJI:
                raise DomainError(
                    409,
                    "reaction-cap",
                    f"You can put at most {MAX_MY_CHAT_EMOJI} emoji on one {noun}.",
                    max=MAX_MY_CHAT_EMOJI,
                )
            reactions[emoji] = [*pids, pid]
        elif not on and pid in pids:
            pids.remove(pid)
            if not pids:
                reactions.pop(emoji)
        if not reactions:
            target.pop("reactions")
        return added

    def _touch_chat(self, mid):
        """Record a chat mutation outside the sliding window so pages re-fetch it."""
        self._chat_touches += 1
        self._chat_touch[mid] = self._chat_touches

    def propose_from_chat(self, pid, body):
        """POST /api/chat/propose: moderator promotes a chat message to a proposal."""
        with self._tx():
            self._moderator(pid)
            mid = _ident(body, "id")
            msg = self._chat_message(mid)
            if msg.get("proposed"):
                raise DomainError(
                    409,
                    "wrong-status",
                    "This message is already a proposal.",
                    status="proposed",
                )
            if "claude" in msg:
                raise DomainError(
                    409,
                    "wrong-status",
                    "Claude's answer is not anyone's proposal.",
                    status="claude",
                )
            prop = self._new_proposal(
                msg["pid"],
                msg["text"],
                {"kind": "chat", "message": mid, "by": pid},
                msg.get("attachments", ()),
            )
            msg["proposed"] = prop["id"]
            self._touch_chat(mid)
            self._notify(
                msg["pid"],
                "proposal",
                "Your chat message became a proposal.",
                actor=pid,
                msg=mid,
            )
            return {"proposal": prop["id"]}

    def _guest_questions(self):
        """Return cached per-rev guest question views filtered by active prototype tiers."""
        st = self.state
        if not (self._guest_q_cache and self._guest_q_cache[0] == st["rev"]):
            self._guest_q_cache = (
                st["rev"],
                _guest_questions(
                    self._base()["questions"],
                    prototype_tiers(st["session"]["settings"]),
                ),
            )
        return self._guest_q_cache[1]

    def asset_hidden(self, pid, name):
        """Return True if an HTML prototype snapshot asset is hidden from pid."""
        with self._lock:
            return (
                pid != HOST
                and name.endswith(".html")
                and "snapshot" not in prototype_tiers(self.state["session"]["settings"])
            )
