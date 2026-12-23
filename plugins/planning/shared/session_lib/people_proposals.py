"""Claude-proposed guest merges and admissions."""

from __future__ import annotations

from session_lib.constants import HOST, MAX_NOTE, MERGED_NOTE, DomainError
from session_lib.runtime import facade
from session_lib.text import _bad, _choice, _ident, _text


class PeopleProposalsMixin:
    """Claude identity merge/admit proposals and owner approval workflow."""

    def _validate_propose_targets(self, kind, people):
        st = self.state
        for field, p in people.items():
            if p == HOST:
                raise _bad(field, "The owner is never merged or let in by a proposal.")
            if p not in st["people"]:
                raise DomainError(404, "not-found", "No such person.", field=field)
        if len(set(people.values())) < len(people):
            raise _bad("to", "Pick two different people.")
        record = {"kind": kind, **people}
        if not self._proposal_live(record):
            raise DomainError(
                409,
                "wrong-status",
                "Only a guest who is in, or for an admit one who waits, and neither a leader nor trusted.",
            )
        joined = [
            e
            for e in st["log"]["events"]
            if e["kind"] == "person-joined"
            and e["person"] == people.get("from", people.get("pid"))
        ]
        if not any(
            e["waiting"]
            if kind == "admit"
            else people["to"] in [m["pid"] for m in e["sameName"]]
            for e in joined
        ):
            raise DomainError(
                409,
                "not-reported",
                "Propose only the join a person-joined event reported: its person, and for a merge one of its sameName.",
            )
        return record

    def _propose(self, kind, op, **people):
        st = self.state
        record = self._validate_propose_targets(kind, people)
        lst = st.setdefault("claudeProposals", [])
        same = [p for p in lst if {k: p.get(k) for k in record} == record]
        if any(p["status"]["kind"] == "dismissed" for p in same):
            raise DomainError(
                409, "dismissed", "The owner dismissed this proposal already."
            )
        if any(
            p["status"]["kind"] == "pending" and self._proposal_live(p) for p in same
        ):
            raise DomainError(
                409,
                "wrong-status",
                "This proposal already waits for the owner.",
                status="pending",
            )
        cap = facade.MAX_CLAUDE_PROPOSALS
        open_ = self._open_claude_proposals()
        if len(open_) >= cap:
            raise DomainError(
                409, "full", f"{cap} proposals already wait for the owner."
            )
        if len(lst) >= cap:
            old = next(
                (
                    p
                    for p in lst
                    if p not in open_ and p["status"]["kind"] != "dismissed"
                ),
                None,
            )
            if old is None:
                raise DomainError(
                    409, "full", f"{cap} proposals are kept, each waiting or dismissed."
                )
            lst.remove(old)
        kid = self._next("K")
        names = {p: st["people"][p]["name"] for p in people.values()}
        note = _text(op, "note", limit=MAX_NOTE, optional=True)
        lst.append(
            {
                "id": kid,
                **record,
                "names": names,
                "reasons": list(dict.fromkeys(op["reasons"])),
                **({"note": note} if note else {}),
                "at": self.now(),
                "status": {"kind": "pending"},
            }
        )
        return {"id": kid}

    def _op_propose_merge(self, op):
        return self._propose("merge", op, **{"from": op["from"], "to": op["to"]})

    def _op_propose_admit(self, op):
        return self._propose("admit", op, pid=op["pid"])

    def _proposal_live(self, p):
        """Return True while proposed people remain unchanged guests in required status."""
        people = self.state["people"]
        need = (
            {p["pid"]: "waiting"}
            if p["kind"] == "admit"
            else {p["from"]: "active", p["to"]: "active"}
        )
        return all(
            q in people
            and people[q]["status"]["kind"] == kind
            and people[q]["role"] == "guest"
            and not people[q]["trusted"]
            and people[q]["name"] == p.get("names", {}).get(q, people[q]["name"])
            for q, kind in need.items()
        )

    def _open_claude_proposals(self):
        """Return pending Claude identity proposals whose people remain live."""
        return [
            p
            for p in self.state.get("claudeProposals", [])
            if p["status"]["kind"] == "pending" and self._proposal_live(p)
        ]

    def act_on_claude_proposal(self, pid, body):
        """POST /api/claude-proposal/act: approve or dismiss a Claude identity proposal."""
        action = _choice(body, "action", ("approve", "dismiss"))
        kid = _ident(body, "id")
        now = self.now()
        with self._tx() as st:
            self._owner(pid)
            p = next((p for p in st.get("claudeProposals", []) if p["id"] == kid), None)
            if p is None:
                raise DomainError(404, "not-found", "No such proposal.")
            if p["status"]["kind"] != "pending":
                raise DomainError(
                    409,
                    "wrong-status",
                    "This proposal was already answered.",
                    status=p["status"]["kind"],
                )
            stale = action == "approve" and not self._proposal_live(p)
            if stale:
                p["status"] = {"kind": "stale", "at": now}
            elif action == "dismiss":
                p["status"] = {"kind": "dismissed", "at": now}
            else:
                p["status"] = {"kind": "approved", "at": now}
                if p["kind"] == "admit":
                    self._admit(p["pid"])
                else:
                    self._merge(p["from"], p["to"])
                    self._notify(p["to"], "merge", MERGED_NOTE, actor=pid)
        if stale:
            raise DomainError(
                409,
                "stale",
                "The people in this proposal changed since Claude made it. Nothing was merged or let in.",
            )
        return {"status": p["status"]["kind"]}
