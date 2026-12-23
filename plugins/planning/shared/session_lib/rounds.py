"""Round transitions, question lookup, option helpers, targets, and references."""

from __future__ import annotations

import copy
from typing import Any

from session_lib.constants import (
    CLAUDE,
    MAX_REFERENCES,
    OPTION_COUNTS,
    OTHER,
    PURPOSES,
    QID,
    ROUND_TRANSITIONS,
    DomainError,
    _is_int,
)
from session_lib.runtime import facade, question_shape
from session_lib.text import _bad, _body, _bool, _choice


class RoundsMixin:
    """Round lifecycle transitions, question registration, targets, and reference edits."""

    def _current_round(self):
        rounds = self.state["rounds"]
        return rounds[-1] if rounds else None

    def _round(self, n: int) -> dict[str, Any] | None:
        rounds: list[dict[str, Any]] = self.state["rounds"]
        return rounds[n - 1] if 1 <= n <= len(rounds) else None

    def _opened_round(self, q: dict[str, Any]) -> dict[str, Any]:
        """Return the round of question q, else 409 while it has not opened."""
        r = self._round(q["round"])
        if r is None:
            raise DomainError(
                409, "round-not-open", f"Round {q['round']} has not opened yet."
            )
        return r

    def _step(self, action, actor):
        """Validate action against ROUND_TRANSITIONS and actor role, returning current round."""
        r = self._current_round()
        status = r["status"]["kind"] if r else "none"
        if (status, action) not in ROUND_TRANSITIONS:
            raise DomainError(
                409,
                "wrong-status",
                f"The round is {status}; {action} does not apply.",
                status=status,
            )
        who, _ = ROUND_TRANSITIONS[(status, action)]
        if (who == "claude") != (actor is CLAUDE):
            raise DomainError(403, "owner-only", f"{action} is not available here.")
        if who == "owner":
            self._owner(actor)
        elif who == "moderator":
            self._moderator(actor)
        return r

    def ready_round(self, pid, body):
        on = _bool(body, "on")
        with self._tx():
            r = self._step("ready", pid)
            if on:
                r["status"]["ready"] = {"by": pid, "at": self.now()}
                for p in self._moderator_pids():
                    self._notify(
                        p, "ready", f"Round {r['n']} is marked ready.", actor=pid
                    )
            else:
                r["status"].pop("ready", None)
            return {"round": r["n"], "ready": on}

    def send_round(self, pid, body):
        """POST /api/round/send: owner sends digest and emits round-sent event."""
        _body(body)
        with self._tx():
            r = self._step("send", pid)
            digest = self._digest(r["n"])
            ev = self._event("round-sent", round=r["n"], digest=digest)
            r["status"] = {"kind": "sent", "sentAt": self.now(), "eventSeq": ev["seq"]}
            return {"round": r["n"]}

    def cancel_round(self, pid, body):
        return self._reopen_round(pid, body, "cancel", "round-cancelled")

    def reset_round(self, pid, body):
        """POST /api/round/reset: move working back to open and emit round-reset."""
        return self._reopen_round(pid, body, "reset", "round-reset")

    def _reopen_round(self, pid, body, action, event):
        _body(body)
        with self._tx():
            r = self._step(action, pid)
            self._event(event, round=r["n"], sentSeq=r["status"]["eventSeq"])
            r["status"] = {"kind": "open"}
            return {"round": r["n"]}

    def _next_round_n(self):
        return len(self.state["rounds"]) + 1

    def _round_size(self, n: int) -> int:
        return sum(1 for q in self.state["questions"] if q["round"] == n)

    def _check_question_slot(self, n: int) -> None:
        """Refuse one more question in round n when it is at round_max."""
        if self._round_size(n) >= self.round_max:
            raise DomainError(
                409,
                "round-full",
                f"Round {n} already holds {self.round_max} questions.",
            )

    @property
    def round_max(self):
        """Maximum questions per round: roundCap setting, capped by MAX_ROUND (MAX_ROUND in lightning)."""
        max_round = facade.MAX_ROUND
        settings = self.state["session"]["settings"]
        if settings.get("style") == "lightning":
            return max_round
        return min(settings.get("roundCap", max_round), max_round)

    def _question(self, qid, field="qid"):
        if not isinstance(qid, str):
            raise _bad(field, f"{field} must name a question.")
        q = next((q for q in self.state["questions"] if q["id"] == qid), None)
        if q is None:
            raise DomainError(404, "no-such-question", f"No question {qid}.")
        return q

    def _answerable(self, q, *, late_on_lock=False):
        """Verify question is open for answering/voting; return late marker on closed rounds."""
        r = self._round(q["round"])
        kind = r["status"]["kind"] if r else None
        if q["id"] in self.state["locks"] and not (late_on_lock and kind == "closed"):
            raise DomainError(
                409,
                "locked",
                f"Question {q['id']} is locked; suggest a change instead.",
            )
        if r is None:
            raise DomainError(
                409, "round-not-open", f"Round {q['round']} has not opened yet."
            )
        if kind in ("sent", "working"):
            raise DomainError(
                409,
                "round-sent",
                "This round went to Claude, so it is read-only; suggest a change instead.",
            )
        return {"round": q["round"]} if kind == "closed" else None

    def _options(self, q):
        """Map option id -> label for non-text question option cards."""
        fmt = q["format"]
        if fmt["kind"] in OPTION_COUNTS:
            return {o["id"]: o["label"] for o in fmt["options"] if not o.get("other")}
        if fmt["kind"] == "scale":
            labels = fmt["labels"]
            mid = (
                (fmt["min"] + fmt["max"]) // 2
                if (fmt["min"] + fmt["max"]) % 2 == 0 and "mid" in labels
                else None
            )
            named = {
                fmt["min"]: labels["min"],
                fmt["max"]: labels["max"],
                **({mid: labels["mid"]} if mid else {}),
            }
            return {
                str(v): f"{v} ({named[v]})" if v in named else str(v)
                for v in range(fmt["min"], fmt["max"] + 1)
            }
        if fmt["kind"] == "confirm":
            return {"yes": "Yes", "no": "No"}
        if fmt["kind"] == "prototype":
            return {v["id"]: v["label"] for v in fmt["variants"]}
        return {}

    @staticmethod
    def _has_other(q):
        return any(o.get("other") for o in q["format"].get("options", []))

    @staticmethod
    def _is_other(card):
        """Return True when a person card holds a custom Something else option."""
        return card["kind"] == "person" and OTHER in (
            card.get("pick"),
            *card.get("picks", ()),
            *card.get("order", ()),
        )

    def _add_question(self, q):
        st = self.state
        st["questions"].append(q)
        now = self.now()
        if q["format"]["kind"] == "text":
            cards = []
            rec = q.get("recommendation")
            if rec and not question_shape.withheld(rec):
                cards.append({"kind": "claude", "key": "rec", "at": now})
            cards += [
                {"kind": "claude", "key": a["key"], "at": now}
                for a in q["alternatives"]
            ]
        else:
            cards = [{"kind": "option", "option": o} for o in self._options(q)]
        st["cards"][q["id"]] = cards

    def _next_qid(self, taken=()):
        nums = [
            int(i[1:])
            for i in [*(q["id"] for q in self.state["questions"]), *taken]
            if QID.fullmatch(i)
        ]
        return f"Q{max(nums, default=0) + 1}"

    def set_purpose(self, pid, body):
        """POST /api/question/purpose: owner overrides question purpose."""
        _choice(body, "purpose", PURPOSES)
        with self._tx():
            self._owner(pid)
            return {"purpose": self._set_purpose(body)["purpose"]}

    def _set_purpose(self, body):
        purpose = _choice(body, "purpose", PURPOSES)
        q = self._question(body.get("qid"))
        if purpose == "poll" and q["format"]["kind"] == "text":
            raise _bad("purpose", "A poll needs options; this is a text question.")
        if purpose == "gather" and q["id"] in self.state["locks"]:
            raise DomainError(
                409, "locked", "Unlock the question before making it a gather question."
            )
        if (purpose == "poll") != (q["purpose"] == "poll") and q["id"] in self.state[
            "locks"
        ]:
            raise DomainError(
                409,
                "locked",
                "Unlock the question before making it a poll or no longer a poll.",
            )
        q["purpose"] = purpose
        return {"qid": q["id"], "purpose": purpose}

    def set_for(self, pid, body):
        """POST /api/question/for: owner overrides which participants a question targets."""
        with self._tx():
            self._owner(pid)
            return self._set_for(body)

    def _set_for(self, body):
        q = self._question(_body(body).get("qid"))
        targets = self._targets(body.get("for"), "for")
        if targets:
            q["for"] = targets
        else:
            q.pop("for", None)
        return {"qid": q["id"], "for": targets}

    def _targets(self, v, field):
        """Resolve `for` list of active pids or names (casefolded) into unique pids."""
        if not isinstance(v, list) or not all(isinstance(t, str) for t in v):
            raise _bad(field, f"{field} must list people, by name or id.")
        out = []
        for t in v:
            pid = (
                t
                if self._active(t)
                else next(
                    (
                        p
                        for p, w in self.state["people"].items()
                        if self._active(p)
                        and w["name"].casefold() == t.strip().casefold()
                    ),
                    None,
                )
            )
            if pid is None:
                raise DomainError(
                    404,
                    "no-such-person",
                    f"No one called {t[:40]} is in this session.",
                    field=field,
                )
            if pid not in out:
                out.append(pid)
        return out

    def edit_reference(self, pid, body):
        """POST /api/question/reference: add or remove a question reference."""
        with self._tx():
            self._owner(pid)
            return self._edit_reference(body)

    def _edit_reference(self, body):
        q = self._question(_body(body).get("qid"))
        refs = q["references"]
        if "remove" in body or "index" in body:
            i = body.get("remove", body.get("index"))
            if not _is_int(i) or not 0 <= i < len(refs):
                raise DomainError(404, "not-found", "No such reference.")
            refs.pop(i)
        else:
            if len(refs) >= MAX_REFERENCES:
                raise DomainError(
                    400,
                    "too-long",
                    f"A question holds at most {MAX_REFERENCES} references.",
                    field="references",
                    max=MAX_REFERENCES,
                )
            refs.append(self._reference(body.get("reference"), "reference"))
        return {"references": copy.deepcopy(refs)}
