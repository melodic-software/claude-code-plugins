"""Voting, backing, reactions, disagreements, tallies, and decision logging."""

from __future__ import annotations

from typing import Any

from session_lib.constants import (
    MAX_NOTE,
    OPPOSITE,
    OTHER,
    REACTIONS,
    VOTE_ROLLUP_WINDOW,
    DomainError,
)
from session_lib.text import _bad, _body, _bool, _ident, _text, card_ref, ref_author


def _card_format_points(kind, card):
    if kind == "multi":
        return dict.fromkeys(card.get("picks", ()), 1)
    if kind == "scale":
        return {str(card["value"]): 1} if "value" in card else {}
    if kind == "rank":
        ranked = [o for o in card.get("order", ()) if o != OTHER]
        return {o: len(ranked) - 1 - i for i, o in enumerate(ranked)}
    return {}


class VotingMixin:
    """Card/suggestion voting, go-with, reactions, disagreements, tallies, and flags."""

    def _cards_of(self, qid: str, pid: str) -> list[dict[str, Any]]:
        """Return a new list of pid's own answer cards on qid."""
        return [
            c
            for c in self.state["cards"][qid]
            if c["kind"] == "person" and c["pid"] == pid
        ]

    def _clear_choice_card_on_vote(self, qid, pid):
        for mine in self._cards_of(qid, pid):
            if self._is_other(mine) or not (mine["text"] or "attachments" in mine):
                self._clear_card(qid, mine)
            else:
                mine.pop("pick", None)

    def vote(self, pid, body):
        """POST /api/vote: vote for an answer card or a suggestion."""
        on = _bool(body, "on")
        if _body(body).get("suggestion") is not None:
            return self._vote_suggestion(pid, body, on)
        ref = _ident(body, "card")
        with self._write_as(pid, "vote") as st:
            q, card, late = self._card_vote_question(body, ref, backing=True)
            if ref_author(ref) == pid:
                raise DomainError(
                    400, "cannot-vote-own", "You cannot vote for your own answer."
                )
            qid = q["id"]
            self._mark_late(qid, pid, late)
            if on:
                self._unpass(qid, pid)
            if q["format"]["kind"] == "multi":
                return self._back(qid, pid, card, on)
            votes = st["votes"].setdefault(qid, {})
            moved = False
            if on:
                moved = votes.get(pid) not in (None, ref)
                if q["format"]["kind"] == "choice":
                    self._clear_choice_card_on_vote(qid, pid)
                if votes.get(pid) != ref:
                    votes[pid] = ref
                    self._notify_vote(qid, card, pid)
            elif votes.get(pid) == ref:
                votes.pop(pid)
            return {"moved": moved}

    def _back(self, qid, pid, card, on):
        """Back or unback another person's Something else option on a multi question."""
        st, ref = self.state, card_ref(card)
        mine = st.setdefault("backs", {}).setdefault(qid, {}).setdefault(pid, [])
        if on and ref not in mine:
            mine.append(ref)
            self._notify_vote(qid, card, pid)
        elif not on:
            if ref in mine:
                mine.remove(ref)
            if st["votes"].get(qid, {}).get(pid) == ref:
                st["votes"][qid].pop(pid)
        if not mine:
            st["backs"][qid].pop(pid)
        if not st["backs"][qid]:
            st["backs"].pop(qid)
        if not st["backs"]:
            st.pop("backs")
        return {"moved": False}

    def _card_vote_question(self, body, ref, *, backing=False):
        """Return (question, card, late) for voting on an answer card."""
        if not self.state["session"]["settings"]["voting"]:
            raise DomainError(403, "voting-off", "Voting is off in this session.")
        q = self._question(body.get("qid"))
        if q["purpose"] == "gather":
            raise DomainError(
                409,
                "wrong-purpose",
                "This question gathers answers: react instead of voting.",
            )
        if q["format"]["kind"] != "text" and not (
            backing and self._is_other(self._card(q["id"], ref))
        ):
            raise DomainError(
                400, "bad-action", "On this question picking an option is the vote."
            )
        late = self._answerable(q)
        return q, self._card(q["id"], ref), late

    def _notify_vote(self, qid, card, actor):
        if card["kind"] != "person":
            return
        ref = card_ref(card)
        n = len(self._votes_on(qid, ref))
        self._notify(
            card["pid"],
            "votes",
            f"{n} {'person agrees' if n == 1 else 'people agree'} with your answer on question {qid}.",
            actor=actor,
            rollup=f"{qid}:{ref}",
            window=VOTE_ROLLUP_WINDOW,
            qid=qid,
        )

    def _vote_suggestion(self, pid, body, on):
        sid = _ident(body, "suggestion")
        with self._write_as(pid, "vote") as st:
            if not st["session"]["settings"]["voting"]:
                raise DomainError(403, "voting-off", "Voting is off in this session.")
            q = self._question(body.get("qid"))
            s = self._suggestion(q["id"], sid)
            if s["status"]["kind"] != "open":
                raise DomainError(
                    409,
                    "wrong-status",
                    "This suggestion is no longer open.",
                    status=s["status"]["kind"],
                )
            if s["pid"] == pid:
                raise DomainError(
                    400, "cannot-vote-own", "You cannot vote for your own suggestion."
                )
            votes = st["suggestionVotes"].setdefault(q["id"], {})
            moved = False
            if on:
                moved = votes.get(pid) not in (None, sid)
                votes[pid] = sid
            elif votes.get(pid) == sid:
                votes.pop(pid)
            return {"moved": moved}

    def go_with(self, pid, body):
        """POST /api/go-with: clear one's own answer and move vote to another card."""
        ref = _ident(body, "card")
        with self._write_as(pid, "go-with") as st:
            q, card, late = self._card_vote_question(body, ref)
            qid = q["id"]
            if ref_author(ref) == pid:
                raise DomainError(400, "cannot-vote-own", "That is your own answer.")
            self._mark_late(qid, pid, late)
            self._unpass(qid, pid)
            for mine in self._cards_of(qid, pid):
                self._clear_card(qid, mine)
            votes = st["votes"].setdefault(qid, {})
            moved = votes.get(pid) not in (None, ref)
            if votes.get(pid) != ref:
                votes[pid] = ref
                self._notify_vote(qid, card, pid)
            return {"moved": moved}

    def react(self, pid, body):
        """POST /api/react: toggle a reaction (or clear all with null) on a gather answer."""
        ref = _ident(body, "card")
        reaction = _body(body).get("reaction")
        if reaction is not None and reaction not in REACTIONS:
            raise _bad(
                "reaction", f"reaction must be one of {', '.join(REACTIONS)}, or null."
            )
        on = _bool(body, "on", default=True)
        with self._write_as(pid, "react") as st:
            q = self._question(body.get("qid"))
            if q["purpose"] != "gather":
                raise DomainError(
                    409,
                    "wrong-purpose",
                    "Reactions are for gather questions; vote instead.",
                )
            late = self._answerable(q)
            self._card(q["id"], ref)
            if ref_author(ref) == pid:
                raise DomainError(
                    400, "cannot-vote-own", "You cannot react to your own answer."
                )
            self._mark_late(q["id"], pid, late)
            by_card = st["reactions"].setdefault(q["id"], {})
            by = by_card.setdefault(ref, {})
            have = set() if reaction is None else set(by.get(pid, ())) - {reaction}
            if reaction is not None and on:
                have = (have - {OPPOSITE.get(reaction)}) | {reaction}
            mine = [r for r in REACTIONS if r in have]
            if mine:
                by[pid] = mine
            else:
                by.pop(pid, None)
            if not by:
                by_card.pop(ref)
            if not by_card:
                st["reactions"].pop(q["id"])
            return {"reactions": mine}

    def _record_lock_disagree(self, qid, pid, ref, state):
        on, reason, kept = state
        locked = self._locked_card(qid)
        if locked is None or ref != locked:
            return
        raised = {e["by"] for _, e in self._reopened(qid)}
        if on and pid not in raised:
            if not self._undo_take_back(qid, pid, reason):
                self._decided(qid, "late-disagree", pid, card=ref, reason=reason)
            self._flag(qid, {"kind": "possibly-reopened"})
        elif (
            not on
            and raised
            and not any(d["pid"] in raised and d["card"] == locked for d in kept)
        ):
            self._decided(qid, "withdrawn", pid)

    def disagree(self, pid, body):
        """POST /api/disagree: record or withdraw a disagreement reason on a decide answer."""
        ref = _ident(body, "card")
        on = _bool(body, "on", default=True)
        reason = _text(body, "reason", limit=MAX_NOTE) if on else None
        with self._write_as(pid, "disagree") as st:
            q = self._question(body.get("qid"))
            if q["purpose"] != "decide":
                raise DomainError(
                    409,
                    "wrong-purpose",
                    "Disagree is for decide questions; react or pick instead.",
                )
            late = self._answerable(q, late_on_lock=True)
            self._card(q["id"], ref)
            if ref_author(ref) == pid:
                raise DomainError(
                    400, "cannot-vote-own", "You cannot disagree with your own answer."
                )
            self._mark_late(q["id"], pid, late)
            by_q = st.setdefault("disagreements", {})
            kept = [
                d
                for d in by_q.get(q["id"], [])
                if not (d["pid"] == pid and d["card"] == ref)
            ]
            if on:
                kept.append(
                    {"pid": pid, "card": ref, "reason": reason, "at": self.now()}
                )
            if kept:
                by_q[q["id"]] = kept
            else:
                by_q.pop(q["id"], None)
            self._record_lock_disagree(q["id"], pid, ref, (on, reason, kept))
            return {"disagree": on}

    def _locked_card(self, qid):
        """Return card ref that qid is locked on, surviving rewordings, or None."""
        lk = self.state["locks"].get(qid)
        src = lk["source"] if lk else {}
        if src.get("kind") == "card":
            return src["card"]
        if src.get("kind") == "edited" and (src.get("from") or "").startswith(
            ("p:", "c:", "o:")
        ):
            return src["from"]
        if src.get("kind") == "edited" and src.get("from") is None:
            last = next(
                (
                    e
                    for e in reversed(self.state.get("decisions", ()))
                    if e["qid"] == qid and e["kind"] == "lock-change"
                ),
                None,
            )
            return last.get("card") if last else None
        return None

    def _tally(self, qid):
        """Compute card_ref -> support score from active votes, picks, and Borda ranks."""
        kind = self._question(qid)["format"]["kind"]
        cards = [c for c in self.state["cards"].get(qid, []) if self._shown(c)]
        tally = {ref: len(self._votes_on(qid, ref)) for ref in map(card_ref, cards)}
        for c in cards:
            if c["kind"] != "person":
                continue
            if self._is_other(c):
                tally[card_ref(c)] += 1
            for o, n in _card_format_points(kind, c).items():
                if f"o:{o}" in tally:
                    tally[f"o:{o}"] += n
        if kind == "rank":
            return {r: n for r, n in tally.items() if r.startswith("o:")}
        return tally

    def _backs(self, q, pid, ref):
        """Return True if pid supports card ref for sign-off purposes."""
        if ref_author(ref) == pid or pid in self._votes_on(q["id"], ref):
            return True
        if not ref.startswith("o:"):
            return False
        o, kind = ref[2:], q["format"]["kind"]
        for c in self.state["cards"].get(q["id"], []):
            if c["kind"] != "person" or c["pid"] != pid:
                continue
            ranked = [x for x in c.get("order", ()) if x != OTHER]
            if (
                (kind == "multi" and o in c.get("picks", ()))
                or (kind == "scale" and str(c.get("value")) == o)
                or (kind == "rank" and ranked[:1] == [o])
            ):
                return True
        return False

    def _card_text(self, q, ref):
        card = self._card(q["id"], ref)
        if card["kind"] == "person":
            label = self._options(q).get(card.get("pick"), "")
            return card["text"] or label
        if card["kind"] == "claude":
            if card["key"] == "rec":
                return q["recommendation"]
            return next(a["text"] for a in q["alternatives"] if a["key"] == card["key"])
        return self._options(q)[card["option"]]

    def _flag(self, because, why):
        """Flag every dependent question of because with deduplicated why, newest last."""
        flagged = []
        now = self.now()
        for d in self.state["questions"]:
            if because in d["dependsOn"]:
                d["needsReview"] = [
                    f
                    for f in d["needsReview"]
                    if not (f["because"] == because and f["why"] == why)
                ]
                d["needsReview"].append({"because": because, "at": now, "why": why})
                flagged.append(d["id"])
        return flagged

    def _decided(self, qid, kind, by, **fields):
        """Append one entry to the decision log, clearing possibly-reopened flags when resolved."""
        cleared = 0
        if kind != "late-disagree" and self._reopened(qid):
            for d in self.state["questions"]:
                kept = [
                    f
                    for f in d["needsReview"]
                    if not (
                        f["because"] == qid
                        and f["why"] == {"kind": "possibly-reopened"}
                    )
                ]
                cleared += len(d["needsReview"]) - len(kept)
                d["needsReview"] = kept
        log = self.state.setdefault("decisions", [])
        log.append(
            {
                "at": self.now(),
                "qid": qid,
                "kind": kind,
                "by": by,
                "seq": self._next_seq(log),
                **fields,
            }
        )
        self._trim_decisions()
        return cleared
