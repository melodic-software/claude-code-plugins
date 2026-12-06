"""Answering, picking options, passing, and placing person cards."""

from __future__ import annotations

from dataclasses import dataclass

from session_lib.constants import (
    MAX_CITES,
    MAX_NOTE,
    NONE,
    OTHER,
    VIEWS,
    DomainError,
    _is_int,
)
from session_lib.inputs import _device_info
from session_lib.text import (
    _answer_where,
    _bad,
    _body,
    _bool,
    _choice,
    _text,
    card_ref,
)


@dataclass(frozen=True)
class CardPlacement:
    """Placement metadata attached when committing an answer or pick card."""

    pid: str
    device: str | None
    info: dict | None
    view: str
    late: dict | None


def _validate_cites(cites):
    if cites is None:
        return None
    if not isinstance(cites, list) or not all(isinstance(c, str) for c in cites):
        raise _bad("cites", "cites must list result ids.")
    if len(cites) > MAX_CITES:
        raise DomainError(
            400,
            "too-long",
            f"An answer cites at most {MAX_CITES} results.",
            field="cites",
            max=MAX_CITES,
        )
    return cites


def _normalize_multi_none(fields, mine):
    picks = fields.get("picks", [])
    if NONE in picks and len(picks) > 1:
        fields["picks"] = (
            [i for i in picks if i != NONE]
            if NONE in (mine or {}).get("picks", ())
            else [NONE]
        )


class AnswersMixin:
    """Pass, written answer, structured option pick, and card placement."""

    def _unpass(self, qid, pid):
        """Clear pid's pass record on qid once they answer, pick, or vote."""
        by_q = self.state.get("passes", {})
        if by_q.get(qid, {}).pop(pid, None) is not None and not by_q[qid]:
            by_q.pop(qid)
            if not by_q:
                self.state.pop("passes")

    def pass_(self, pid, body):
        """POST /api/pass: record or withdraw a participant pass on q."""
        on = _bool(body, "on", default=True)
        reason = (
            _text(body, "reason", limit=MAX_NOTE, optional=True, empty_ok=True)
            if on
            else ""
        )
        with self._write_as(pid, "pass") as st:
            q = self._question(body.get("qid"))
            late = self._answerable(q)
            if on and not reason and pid in q.get("for", ()):
                raise DomainError(
                    400,
                    "empty",
                    "This question was asked of you: say why you pass.",
                    field="reason",
                )
            if on:
                st.setdefault("passes", {}).setdefault(q["id"], {})[pid] = {
                    **({"reason": reason} if reason else {}),
                    "ts": self.now(),
                }
            else:
                self._unpass(q["id"], pid)
            self._mark_late(q["id"], pid, late)
            return {"pass": on}

    def _validate_answer_target(self, body, cites):
        q = self._question(body.get("qid"))
        if q["purpose"] == "poll":
            raise DomainError(
                409, "wrong-purpose", "A poll takes a pick, not a written answer."
            )
        if q["format"]["kind"] in ("multi", "scale", "rank"):
            raise DomainError(
                400,
                "bad-action",
                "This question takes a pick; a comment goes with the pick.",
            )
        late = self._answerable(q)
        device = self._device_for(q, body)
        qid = q["id"]
        if cites is not None:
            published = {
                r["id"]
                for r in self.state["results"].get(qid, [])
                if self._result_shown(r)
            }
            if any(c not in published for c in cites):
                raise _bad("cites", "cites must name results shown on this question.")
        return q, late, device

    def _save_answer_card(self, q, mine, card, placement):
        qid = q["id"]
        if mine:
            votes = len(self._votes_on(qid, card_ref(mine)))
            if mine.get("editedAfterVotes"):
                card["editedAfterVotes"] = mine["editedAfterVotes"]
            if votes and (
                mine["text"] != card["text"]
                or mine.get("attachments") != card.get("attachments")
            ):
                card["editedAfterVotes"] = votes
        self._place_card(qid, card, mine, placement)
        if mine and self._is_other(mine):
            self._unback(qid, card_ref(card))
        if q["format"]["kind"] != "text":
            self.state["votes"].get(qid, {}).pop(placement.pid, None)
        self._unpass(qid, placement.pid)
        if "hidden" not in card:
            self._notify_mentions(
                card["text"],
                placement.pid,
                _answer_where(qid),
                before=mine["text"] if mine else "",
                qid=qid,
            )
        return card_ref(card)

    def answer(self, pid, body):
        """POST /api/answer: write, edit, or clear one's own answer card."""
        text = _text(body, "text", empty_ok=True)
        view = _choice(body, "view", VIEWS)
        info = _device_info(body.get("deviceInfo"))
        cites = _validate_cites(body.get("cites"))
        now = self.now()
        with self._tx():
            self._writer(pid)
            self._throttle(pid, "answer", now)
            text = self._tokenize(pid, text)
            q, late, device = self._validate_answer_target(body, cites)
            qid = q["id"]
            cards = self._cards(qid)
            mine = next(
                (
                    c
                    for c in cards
                    if c["kind"] == "person"
                    and c["pid"] == pid
                    and c.get("device") == device
                ),
                None,
            )
            if not text and not _body(body).get("attachments"):
                if mine:
                    self._clear_card(qid, mine)
                ref = None
            else:
                card = {
                    "kind": "person",
                    "pid": pid,
                    **({"device": device} if device else {}),
                    "text": text,
                    "at": now,
                }
                card["cites"] = (
                    list(cites)
                    if cites is not None
                    else (mine["cites"] if mine else [])
                )
                self._attach(card, pid, body, mine)
                placement = CardPlacement(
                    pid=pid, device=device, info=info, view=view, late=late
                )
                ref = self._save_answer_card(q, mine, card, placement)
        self._wrote(pid, "answer", now)
        return {"card": ref}

    def _validate_other_fields(self, fields, other, comment):
        chose_other = self._is_other({"kind": "person", **fields})
        if chose_other and not other:
            raise DomainError(
                400,
                "empty",
                "Something else needs your own option, in other.",
                field="other",
            )
        if other and not chose_other:
            raise _bad("other", "other goes only with picking Something else.")
        if other and comment:
            raise _bad(
                "comment",
                "Your own option is your card's text; send it in other, without a comment.",
            )
        return chose_other

    def _sync_pick_vote(self, q, pid, key, fields):
        if key != "pick":
            return
        chose_other = self._is_other({"kind": "person", **fields})
        votes = self.state["votes"].setdefault(q["id"], {})
        if fields and not chose_other:
            votes[pid] = f"o:{fields['pick']}"
        elif q["format"]["kind"] != "text" or votes.get(pid, "").startswith("o:"):
            votes.pop(pid, None)

    def pick(self, pid, body):
        """POST /api/pick: record a structured format pick and optional comment/other text."""
        body = _body(body)
        comment = _text(body, "comment", empty_ok=True)
        other = _text(body, "other", optional=True)
        view = _choice(body, "view", VIEWS)
        info = _device_info(body.get("deviceInfo"))
        now = self.now()
        with self._tx():
            self._writer(pid)
            self._throttle(pid, "pick", now)
            comment, other = (
                self._tokenize(pid, comment, "comment"),
                self._tokenize(pid, other, "other"),
            )
            q = self._question(body.get("qid"))
            key, fields = self._parse_pick(q, body)
            late = self._answerable(q)
            device = self._device_for(q, body)
            qid = q["id"]
            cards = self._cards(qid)
            mine = next(
                (
                    c
                    for c in cards
                    if c["kind"] == "person"
                    and c["pid"] == pid
                    and c.get("device") == device
                ),
                None,
            )
            _normalize_multi_none(fields, mine)
            chose_other = self._validate_other_fields(fields, other, comment)
            was_other = mine is not None and self._is_other(mine)
            self._sync_pick_vote(q, pid, key, fields)
            text = other or comment
            if not fields and not text:
                if mine:
                    self._clear_card(qid, mine)
            else:
                card = {
                    "kind": "person",
                    "pid": pid,
                    **({"device": device} if device else {}),
                    "text": text,
                    "at": now,
                    **fields,
                }
                card["cites"] = mine["cites"] if mine else []
                self._attach(card, pid, body, mine)
                backers = len(self._votes_on(qid, card_ref(card))) if was_other else 0
                if was_other and chose_other and mine.get("editedAfterVotes"):
                    card["editedAfterVotes"] = mine["editedAfterVotes"]
                if backers and chose_other and mine["text"] != text:
                    card["editedAfterVotes"] = backers
                placement = CardPlacement(
                    pid=pid, device=device, info=info, view=view, late=late
                )
                self._place_card(qid, card, mine, placement)
                if was_other and not chose_other:
                    self._unback(qid, card_ref(card))
                self._unpass(qid, pid)
                if text and "hidden" not in card:
                    self._notify_mentions(
                        text,
                        pid,
                        _answer_where(qid),
                        before=mine["text"] if mine else "",
                        qid=qid,
                    )
        self._wrote(pid, "pick", now)
        return {key: fields.get(key)}

    def _parse_list_pick(self, q, body, kind, known):
        key = "options" if kind == "multi" else "order"
        ids = body.get(key)
        if ids is None or ids == []:
            return ("picks" if kind == "multi" else "order"), {}
        if not isinstance(ids, list) or not all(isinstance(i, str) for i in ids):
            raise _bad(key, f"{key} must list option ids.")
        if len(set(ids)) != len(ids):
            raise _bad(key, f"{key} names an option twice.")
        if any(i not in known for i in ids):
            raise DomainError(400, "no-such-option", "No such option on this question.")
        if kind == "multi":
            return "picks", {
                "picks": [i for i in [*self._options(q), OTHER] if i in ids]
            }
        if {i for i in ids if i != OTHER} != set(self._options(q)):
            raise _bad("order", "A rank needs a full order: every option once.")
        return "order", {"order": list(ids)}

    def _parse_pick(self, q, body):
        """Parse format-specific pick input into (return_key, card_fields)."""
        kind = q["format"]["kind"]
        known = set(self._options(q)) | ({OTHER} if self._has_other(q) else set())
        if kind == "scale":
            v = body.get("value")
            fmt = q["format"]
            if v is not None and not (_is_int(v) and fmt["min"] <= v <= fmt["max"]):
                raise _bad(
                    "value",
                    f"value must be a whole number from {fmt['min']} to {fmt['max']}.",
                )
            return "value", ({} if v is None else {"value": v})
        if kind in ("multi", "rank"):
            return self._parse_list_pick(q, body, kind, known)
        option = body.get("option")
        if not isinstance(option, str):
            raise _bad("option", "option must name one of the question's options.")
        if option and option not in known:
            raise DomainError(400, "no-such-option", "No such option on this question.")
        return "pick", ({"pick": option} if option else {})

    def _place_card(self, qid, card, mine, placement: CardPlacement):
        """Attach device/view/late/moderation metadata and insert or replace card on qid."""
        if placement.info or (mine and mine.get("deviceInfo")):
            card["deviceInfo"] = placement.info or mine["deviceInfo"]
        card["view"] = placement.view
        if placement.late:
            card["late"] = placement.late
        self._carry(
            mine or self._take_cleared(qid, placement.pid, placement.device), card
        )
        self._keep_hidden_across_devices(qid, placement.pid, card)
        cards = self._cards(qid)
        if mine:
            cards[cards.index(mine)] = card
        else:
            cards.append(card)
