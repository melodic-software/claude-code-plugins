"""Locking, unlocking, suggestions, decision log trimming, and review flags."""

from __future__ import annotations

from typing import Any

from session_lib.constants import HOST, MAX_NOTE, DomainError
from session_lib.runtime import facade
from session_lib.text import _body, _choice, _files, _ident, _text


class DecisionsMixin:
    """Lock/unlock lifecycle, suggestions, decision log retention, and review flag clearing."""

    @staticmethod
    def _next_seq(log):
        """Return one past the highest decision log seq so far."""
        return 1 + max((e.get("seq", i) for i, e in enumerate(log)), default=-1)

    def _undo_take_back(self, qid, pid, reason):
        """Fold a rapid re-disagree back into the prior late-disagree within churn window."""
        log = self.state.get("decisions", [])
        last = next(
            (i for i in range(len(log) - 1, -1, -1) if log[i]["qid"] == qid), None
        )
        if (
            last is None
            or log[last]["kind"] != "withdrawn"
            or log[last]["by"] != pid
            or self.now() - log[last]["at"] > facade.DISAGREE_CHURN_WINDOW
        ):
            return False
        del log[last]
        mine = next((i for i, e in self._reopened(qid) if e["by"] == pid), None)
        if mine is None:
            return False
        seq = self._next_seq(log)
        log.append({**log.pop(mine), "at": self.now(), "reason": reason, "seq": seq})
        return True

    def _trim_decisions(self):
        """Cap the decision log at MAX_DECISIONS while preserving active lock/reopen records."""
        log: list[dict[str, Any]] = self.state["decisions"]
        over = len(log) - facade.MAX_DECISIONS
        if over <= 0:
            return
        reopened = self._reopened_by_question()
        last_change = {
            e["qid"]: i for i, e in enumerate(log) if e["kind"] == "lock-change"
        }
        keep = set()
        for qid in self.state["locks"]:
            keep.update(i for i, _ in reopened.get(qid, ()))
            if qid in last_change:
                keep.add(last_change[qid])
        drop = set(sorted(range(len(log)), key=lambda i: (i in keep, i))[:over])
        log[:] = [e for i, e in enumerate(log) if i not in drop]

    def _reopened(self, qid):
        """Return (log_index, entry) pairs for active late-disagrees since the last lock action."""
        return self._reopened_by_question().get(qid, [])

    def _reopened_by_question(self) -> dict[str, list[tuple[int, dict[str, Any]]]]:
        """Map each question to its `_reopened` pairs in one pass; one with none is left out."""
        log: list[dict[str, Any]] = self.state.get("decisions", [])
        out: dict[str, list[tuple[int, dict[str, Any]]]] = {}
        for i, e in enumerate(log):
            if e["kind"] == "late-disagree":
                out.setdefault(e["qid"], []).append((i, e))
            else:
                out.pop(e["qid"], None)
        return out

    def _lock_changed(self, q, text):
        prev = q.get("lockedText")
        q["lockedText"] = text
        if prev is not None and prev != text:
            return self._flag(q["id"], {"kind": "lock-changed"})
        return []

    def _pick_lock_target(self, q, pid, ref):
        qid = q["id"]
        tally = self._tally(qid)
        most = max(tally.values(), default=0)
        if ref is not None:
            self._card(qid, ref)
        if most == 0 and not (pid == HOST and ref is not None):
            raise DomainError(
                409,
                "no-votes",
                "No answer has a vote yet; the owner's Lock this one still works.",
            )
        if ref is not None:
            target = ref
        else:
            tied = [r for r, n in tally.items() if n == most]
            if len(tied) > 1:
                raise DomainError(
                    409, "tie", "Answers are tied; the owner picks one.", tied=tied
                )
            target = tied[0]
        if self.state["session"]["settings"]["signoff"] and not (
            pid == HOST and ref is not None
        ):
            here = self._present()
            agree = {p for p in here if self._backs(q, p, target)}
            if agree != here:
                raise DomainError(
                    409,
                    "not-agreed",
                    "Not everyone here agrees yet.",
                    agree=len(agree),
                    total=len(here),
                )
        return target

    def lock(self, pid, body):
        """POST /api/lock: lock top/specified answer on decide, or close a poll."""
        ref = _ident(body, "card", optional=True)
        now = self.now()
        with self._tx() as st:
            self._moderator(pid)
            q = self._question(body.get("qid"))
            qid = q["id"]
            if q["purpose"] == "poll" and pid != HOST:
                raise DomainError(403, "owner-only", "Only the owner closes a poll.")
            if q["purpose"] == "gather":
                raise DomainError(
                    409,
                    "wrong-purpose",
                    "A gather question is not locked; its answers stand.",
                )
            if q["purpose"] == "poll":
                if ref is not None:
                    raise DomainError(
                        409,
                        "wrong-purpose",
                        "A poll closes as a whole; no single answer is locked.",
                    )
                self._answerable(q)
                st["locks"][qid] = {"at": now, "by": pid, "source": {"kind": "poll"}}
                self._decided(qid, "poll-close", pid)
                return {"closed": True, "flagged": []}
            self._answerable(q)
            target = self._pick_lock_target(q, pid, ref)
            text = self._card_text(q, target)
            card = self._card(qid, target)
            edited = {"editedBy": HOST} if "edited" in card else {}
            st["locks"][qid] = {
                "at": now,
                "by": pid,
                "source": {
                    "kind": "card",
                    "card": target,
                    "text": text,
                    **_files(card),
                    **edited,
                },
            }
            self._decided(qid, "lock", pid, text=text)
            flagged = self._lock_changed(q, text)
            return {"text": text, "flagged": flagged}

    def unlock(self, pid, body):
        """POST /api/unlock: remove lock, close open suggestions, and flag dependents."""
        now = self.now()
        with self._tx() as st:
            self._moderator(pid)
            q = self._question(body.get("qid") if isinstance(body, dict) else None)
            if q["purpose"] == "poll" and pid != HOST:
                raise DomainError(403, "owner-only", "Only the owner reopens a poll.")
            if q["id"] not in st["locks"]:
                raise DomainError(409, "not-locked", "This question is not locked.")
            st["locks"].pop(q["id"])
            closed = 0
            for s in st["suggestions"].get(q["id"], []):
                if s["status"]["kind"] == "open":
                    s["status"] = {"kind": "closed", "by": "unlock", "at": now}
                    closed += 1
            flagged = self._flag(q["id"], {"kind": "unlocked"})
            self._decided(
                q["id"], "poll-reopen" if q["purpose"] == "poll" else "unlock", pid
            )
            return {"closed": closed, "flagged": flagged}

    def _suggestion(self, qid, sid):
        s = next(
            (s for s in self.state["suggestions"].get(qid, []) if s["id"] == sid), None
        )
        if s is None or not self._active(s["pid"]):
            raise DomainError(404, "not-found", "No such suggestion.")
        return s

    def suggest(self, pid, body):
        """POST /api/suggest: propose a change on a locked or non-open-round question."""
        text = _text(body, "text")
        note = _text(body, "note", limit=MAX_NOTE, empty_ok=True)
        now = self.now()
        with self._write_as(pid, "suggest") as st:
            text, note = (
                self._tokenize(pid, text),
                self._tokenize(pid, note, "note", MAX_NOTE),
            )
            q = self._question(body.get("qid"))
            if (
                q["id"] not in st["locks"]
                and self._opened_round(q)["status"]["kind"] == "open"
            ):
                raise DomainError(
                    409, "not-locked", "This question is open: answer it instead."
                )
            att = self._attachments(pid, body)
            sid = self._next("S")
            kept = st["suggestions"].setdefault(q["id"], [])
            kept.append(
                {
                    "id": sid,
                    "pid": pid,
                    "text": text,
                    "note": note,
                    "at": now,
                    "status": {"kind": "open"},
                    **({"attachments": att} if att else {}),
                }
            )
            max_suggestions = facade.MAX_SUGGESTIONS
            dropped = {s["id"] for s in kept[:-max_suggestions]}
            if dropped:
                del kept[:-max_suggestions]
                votes = st["suggestionVotes"].get(q["id"], {})
                for voter in [v for v, s in votes.items() if s in dropped]:
                    votes.pop(voter)
            self._notify_mentions(
                f"{text} {note}",
                pid,
                f"in a suggestion on question {q['id']}",
                qid=q["id"],
            )
            self._queue_note(self._moderator_pids(), pid)
            return {"id": sid}

    def act_on_suggestion(self, pid, body):
        """POST /api/suggestion/act: adopt a suggestion into the lock or dismiss it."""
        action = _choice(body, "action", ("use", "dismiss"))
        sid = _ident(body, "id")
        now = self.now()
        with self._tx() as st:
            self._moderator(pid)
            q = self._question(body.get("qid"))
            s = self._suggestion(q["id"], sid)
            if s["status"]["kind"] != "open":
                raise DomainError(
                    409,
                    "wrong-status",
                    "This suggestion is no longer open.",
                    status=s["status"]["kind"],
                )
            flagged = []
            if action == "use":
                if q["id"] not in st["locks"]:
                    raise DomainError(
                        409,
                        "not-locked",
                        "Lock the question before using a suggestion.",
                    )
                if q["purpose"] == "poll":
                    raise DomainError(
                        409,
                        "wrong-purpose",
                        "A closed poll keeps its counts; no answer replaces them.",
                    )
                st["locks"][q["id"]] = {
                    "at": now,
                    "by": pid,
                    "source": {
                        "kind": "suggestion",
                        "suggestion": sid,
                        "text": s["text"],
                    },
                }
                s["status"] = {"kind": "used", "at": now}
                self._decided(q["id"], "lock-change", pid, text=s["text"])
                flagged = self._lock_changed(q, s["text"])
            else:
                s["status"] = {"kind": "dismissed", "at": now}
            return {"status": s["status"]["kind"], "flagged": flagged}

    def edit_lock(self, pid, body):
        """POST /api/lock/edit: replace locked answer text, optionally citing source card/suggestion."""
        text = _text(body, "text")
        source = _ident(body, "from", optional=True)
        now = self.now()
        with self._tx() as st:
            self._moderator(pid)
            text = self._tokenize(pid, text)
            q = self._question(body.get("qid"))
            if q["id"] not in st["locks"]:
                raise DomainError(409, "not-locked", "This question is not locked.")
            if q["purpose"] == "poll":
                raise DomainError(
                    409,
                    "wrong-purpose",
                    "A closed poll keeps its counts; it has no locked text to edit.",
                )
            used = None
            if source is not None:
                if source.startswith(("p:", "c:", "o:")):
                    self._card(q["id"], source)
                else:
                    used = self._suggestion(q["id"], source)
            reworded = self._locked_card(q["id"]) if source is None else None
            st["locks"][q["id"]] = {
                "at": now,
                "by": pid,
                "source": {"kind": "edited", "text": text, "from": source},
            }
            if used is not None and used["status"]["kind"] == "open":
                used["status"] = {"kind": "used", "at": now}
            self._decided(
                q["id"],
                "lock-change",
                pid,
                text=text,
                **({"card": reworded} if reworded else {}),
            )
            return {"flagged": self._lock_changed(q, text)}

    def keep_decision(self, pid, body):
        """POST /api/decision/keep: owner reaffirms a decision flagged by late disagreements."""
        with self._tx() as st:
            self._owner(pid)
            q = self._question(_body(body).get("qid"))
            if q["id"] not in st["locks"] or not self._reopened(q["id"]):
                raise DomainError(
                    409, "not-reopened", "No late Disagree has reopened this decision."
                )
            return {"cleared": self._decided(q["id"], "kept", pid)}

    def clear_review(self, pid, body):
        """POST /api/review/clear: drop Needs review flags on a question."""
        because = _ident(body, "because", optional=True)
        with self._tx():
            self._moderator(pid)
            q = self._question(body.get("qid"))
            before = len(q["needsReview"])
            q["needsReview"] = [
                f
                for f in q["needsReview"]
                if because is not None and f["because"] != because
            ]
            return {"cleared": before - len(q["needsReview"])}
