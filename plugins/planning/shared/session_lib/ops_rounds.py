"""Claude round ops: ack, open-round, close-round, placements, and proposal-to-question."""

from __future__ import annotations

from collections.abc import Collection, Sequence
from dataclasses import dataclass, field
from typing import Any

from session_lib.constants import (
    CLAUDE,
    HOST,
    MAX_NOTE,
    PROPOSAL_ACTIONS,
    DomainError,
)
from session_lib.question_parse import QuestionContext
from session_lib.text import _bad, _files, _text


@dataclass
class RoundDraft:
    """Questions and placed proposals collected for round n before state changes."""

    n: int
    known: set[str]
    made: list[dict[str, Any]] = field(default_factory=list[dict[str, Any]])
    seen: set[str] = field(default_factory=set[str])

    def add(self, q: dict[str, Any]) -> None:
        self.known.add(q["id"])
        self.made.append(q)

    def context(
        self, round_n: int, origin: dict[str, Any], where: str
    ) -> QuestionContext:
        """Return the parse context for the next question, reported at field where."""
        return QuestionContext(
            round_n=round_n,
            origin=origin,
            known=self.known,
            field=where,
            made=tuple(self.made),
        )


class OpsRoundsMixin:
    """Round-transition ops and proposal placement orchestration for apply()."""

    def _op_ack_round(self, op):
        r = self._step("ack", CLAUDE)
        if r["n"] != op["round"]:
            raise DomainError(
                409,
                "wrong-status",
                f"Round {op['round']} is not the round waiting for Claude.",
                status=r["status"]["kind"],
            )
        r["status"] = {
            "kind": "working",
            "sentAt": r["status"]["sentAt"],
            "ackAt": self.now(),
            "eventSeq": r["status"]["eventSeq"],
        }
        return {"round": r["n"]}

    def _digested_proposals(self, r):
        """Return ids of proposals listed in round r's digest that are still new."""
        seq = r["status"].get("eventSeq")
        ev = next((e for e in self.state["log"]["events"] if e["seq"] == seq), None)
        listed = {p["id"] for p in ev["digest"]["proposals"]} if ev else set()
        return {
            p["id"]
            for p in self.state["proposals"]
            if p["id"] in listed
            and p["status"]["kind"] == "new"
            and self._active(p["pid"])
        }

    @staticmethod
    def _close(cur: dict[str, Any], at: float, next_n: int | None) -> None:
        """Mark the working round cur closed at the given time."""
        s = cur["status"]
        cur["status"] = {
            "kind": "closed",
            "sentAt": s["sentAt"],
            "ackAt": s["ackAt"],
            "closedAt": at,
            "next": next_n,
        }

    def _op_open_round(self, op):
        st = self.state
        cur = self._current_round()
        if cur is not None and cur["status"]["kind"] != "closed":
            self._step("open-round", CLAUDE)
        working = cur is not None and cur["status"]["kind"] == "working"
        required = self._digested_proposals(cur) if working else set()
        n = self._next_round_n()
        if len(op["questions"]) > self.round_max:
            raise DomainError(
                400,
                "too-long",
                f"A round holds at most {self.round_max} questions.",
                field="questions",
                max=self.round_max,
            )
        draft = RoundDraft(n, {q["id"] for q in st["questions"]})
        for i, qi in enumerate(op["questions"]):
            ctx = draft.context(n, {"kind": "claude"}, f"questions[{i}]")
            draft.add(self._parse_question(qi, ctx))
        effects = self._parse_placements(op.get("placements", []), required, draft)
        made = draft.made
        self._check_round_room(n, made)
        now = self.now()
        if working:
            self._close(cur, now, n)
        elif cur is not None:
            cur["status"]["next"] = n
        st["rounds"].append({"n": n, "openedAt": now, "status": {"kind": "open"}})
        for q in made:
            self._add_question(q)
        placed = self._place(effects)
        count = self._round_size(n)
        for p in list(st["people"]):
            self._notify(
                p,
                "round",
                f"Round {n} is here.",
                body=f"{count} question{'' if count == 1 else 's'}",
            )
        return {"round": n, "ids": [q["id"] for q in made], "placed": placed}

    def _op_close_round(self, op):
        cur = self._step("close-round", CLAUDE)
        required = self._digested_proposals(cur)
        draft = RoundDraft(cur["n"] + 1, {q["id"] for q in self.state["questions"]})
        effects = self._parse_placements(op.get("placements", []), required, draft)
        self._check_round_room(draft.n, draft.made)
        self._close(cur, self.now(), None)
        for q in draft.made:
            self._add_question(q)
        return {"round": cur["n"], "placed": self._place(effects)}

    def _check_round_room(self, n, made):
        """Refuse when round n or n + 1 would exceed round_max with made questions."""
        for target in {n, n + 1}:
            size = self._round_size(target) + sum(
                1 for q in made if q["round"] == target
            )
            if size > self.round_max:
                raise DomainError(
                    409,
                    "round-full",
                    f"Round {target} would hold {size} questions; the most is {self.round_max}.",
                )

    def _parse_question_placement(
        self,
        pl: dict[str, Any],
        prop: dict[str, Any],
        where: str,
        draft: RoundDraft,
    ) -> tuple[dict[str, Any], dict[str, Any], None]:
        kind = pl["as"]
        round_n = draft.n if kind == "question" else draft.n + 1
        origin = {"kind": "proposal", "proposal": prop["id"]}
        if pl.get("question") is not None:
            qi = dict(pl["question"])
            if kind == "later-round":
                for d in pl["after"]:
                    if d not in draft.known:
                        raise _bad(f"{where}.after", f"{d} is not a question.")
                qi["dependsOn"] = list(dict.fromkeys([*qi["dependsOn"], *pl["after"]]))
            ctx = draft.context(round_n, origin, f"{where}.question")
            q = self._parse_question(qi, ctx)
        else:
            q = self._gather_question(prop, round_n, origin, draft.known)
        draft.add(q)
        return (prop, {"kind": "question", "question": q["id"]}, None)

    def _parse_one_placement(
        self, pl: dict[str, Any], where: str, draft: RoundDraft
    ) -> tuple[dict[str, Any], dict[str, Any] | None, tuple[str, str, str] | None]:
        prop = self._proposal(pl["proposal"])
        if prop["id"] in draft.seen:
            raise _bad(where, f"Proposal {prop['id']} is placed twice.")
        draft.seen.add(prop["id"])
        self._proposal_in(prop, ("new",))
        kind = pl["as"]
        if kind in ("question", "later-round"):
            return self._parse_question_placement(pl, prop, where, draft)
        if kind == "suggestion":
            target = self._question(pl["target"], f"{where}.target")
            if target["id"] not in self.state["locks"]:
                raise DomainError(
                    409,
                    "not-locked",
                    f"A suggestion goes on a locked question; {target['id']} is not locked.",
                )
            text = _text(pl, "text", optional=True) or prop["text"]
            note = (
                _text(pl, "reason", limit=MAX_NOTE, optional=True)
                or "Claude placed this proposal here as a suggested change."
            )
            return (prop, None, (target["id"], text, note))
        if kind == "merge":
            target = self._question(pl["target"], f"{where}.target")
            return (
                prop,
                {
                    "kind": "merged",
                    "question": target["id"],
                    "reason": _text(pl, "reason"),
                },
                None,
            )
        return (prop, {"kind": kind, "reason": _text(pl, "reason")}, None)

    def _parse_placements(
        self,
        placements: Sequence[dict[str, Any]],
        required: Collection[str],
        draft: RoundDraft,
    ) -> list[Any]:
        """Validate every proposal placement before mutating state; return effects list."""
        effects = [
            self._parse_one_placement(pl, f"placements[{i}]", draft)
            for i, pl in enumerate(placements)
        ]
        missing = sorted(set(required) - draft.seen)
        if missing:
            raise _bad(
                "placements",
                f"Every proposal in the digest needs a placement; missing {', '.join(missing)}.",
            )
        return effects

    def _place(self, effects):
        st = self.state
        placed = []
        for prop, status, suggestion in effects:
            if suggestion is not None:
                target, text, note = suggestion
                sid = self._next("S")
                st["suggestions"].setdefault(target, []).append(
                    {
                        "id": sid,
                        "pid": prop["pid"],
                        "text": text,
                        "note": note,
                        "at": self.now(),
                        "fromProposal": prop["id"],
                        "status": {"kind": "open"},
                        **_files(prop),
                    }
                )
                status = {"kind": "suggested", "question": target, "suggestion": sid}
                self._flag(target, {"kind": "suggested", "suggestion": sid})
            prop["status"] = status
            said = {
                "question": f"Your proposal became question {status.get('question')}.",
                "suggested": f"Your proposal became a suggested change on question {status.get('question')}.",
                "merged": f"Your proposal was merged into question {status.get('question')}.",
                "later": "Your proposal was moved to Later.",
                "not-placed": "Your proposal was not placed.",
            }[status["kind"]]
            self._notify(
                prop["pid"],
                "proposal",
                said,
                body=status.get("reason"),
                qid=status.get("question"),
            )
            placed.append(
                {
                    "proposal": prop["id"],
                    "as": status["kind"],
                    **(
                        {"question": status["question"]} if "question" in status else {}
                    ),
                }
            )
        return placed

    def _op_make_question_from(self, op):
        prop = self._proposal(op["proposal"])
        self._proposal_in(prop, PROPOSAL_ACTIONS["question"])
        n = self._next_round_n()
        known = {q["id"] for q in self.state["questions"]}
        ctx = QuestionContext(
            round_n=n,
            origin={"kind": "host", "proposal": prop["id"], "by": HOST},
            known=known,
            field="question",
        )
        q = self._parse_question(op["question"], ctx)
        self._check_question_slot(n)
        return self._promote(prop, q, n)
