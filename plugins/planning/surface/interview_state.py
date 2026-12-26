from __future__ import annotations

import bisect
import heapq
from dataclasses import dataclass, field
from typing import Any

from interview_lookup import natural
from interview_responses import DECISIONS, handled_check, proposal_answer
from interview_store import objects


def question_states(
    doc: dict[str, Any], r: dict[str, Any]
) -> dict[str, tuple[str, bool]]:
    return derive_states(doc, r)[0]


def supersede_chains(doc: dict[str, Any]) -> dict[str, list[dict[str, Any]]]:
    by_id: dict[str, dict[str, Any]] = {
        q["id"]: q
        for q in objects(doc.get("questions"))
        if isinstance(q.get("id"), str)
    }
    out: dict[str, list[dict[str, Any]]] = {}
    for qid, q in by_id.items():
        chain: list[dict[str, Any]] = []
        seen, prev = {qid}, q.get("supersedes")
        while isinstance(prev, str) and prev in by_id and prev not in seen:
            seen.add(prev)
            p = by_id[prev]
            link: dict[str, Any] = {"id": prev, "round": p.get("round", 1)}
            if p.get("stage"):
                link["stage"] = p["stage"]
            chain.append(link)
            prev = p.get("supersedes")
        if chain:
            out[qid] = chain[::-1]
    return out


def decision_value(e: dict[str, Any], recs: int) -> tuple[Any, ...]:
    kind, text = e["kind"], " ".join((e.get("text") or "").split())
    if kind == "alt":
        return (kind, e.get("alt"))
    if kind == "accept":
        return (kind, recs)
    return (kind, recs, text) if kind == "hedged" else (kind, text)


def unchecked_constraints(doc: dict[str, Any]) -> dict[str, list[str]]:
    ids = [c["id"] for c in objects(doc.get("constraints")) if c.get("id")]
    gaps: dict[str, list[str]] = {}
    for q in objects(doc.get("questions")):
        if (
            q.get("id")
            and isinstance(q.get("checkedAgainst"), list)
            and not q.get("archived")
            and not q.get("supersededBy")
        ):
            missing = [c for c in ids if c not in q["checkedAgainst"]]
            if missing:
                gaps[q["id"]] = missing
    return gaps


def answer_order(questions: list[Any], threshold: int) -> list[str]:
    path = [
        q
        for q in objects(questions)
        if isinstance(q.get("id"), str)
        and q.get("state") not in ("archived", "proposed")
        and not q.get("supersededBy")
    ]
    open_ids = [q["id"] for q in path if q.get("waiting") or not q.get("answered")]
    if len(open_ids) <= threshold:
        return []
    deps: dict[str, set[str]] = {
        q["id"]: set(q.get("dependsOn") or []) - {q["id"]} for q in path
    }
    children: dict[str, set[str]] = {}
    for qid, parents in deps.items():
        for p in parents:
            children.setdefault(p, set()).add(qid)

    def blast(qid: str) -> int:
        seen: set[str] = set()
        todo = [qid]
        while todo:
            fresh = children.get(todo.pop(), set()) - seen - {qid}
            seen |= fresh
            todo += fresh
        return len(seen)

    rank = {qid: (-blast(qid), natural(qid)) for qid in open_ids}
    waits = {qid: len(deps[qid] & rank.keys()) for qid in open_ids}
    ready = [(rank[qid], qid) for qid, n in waits.items() if not n]
    heapq.heapify(ready)
    order: list[str] = []
    while waits:
        if not ready:
            best = min(waits, key=rank.__getitem__)
            ready = [(rank[best], best)]
        qid = heapq.heappop(ready)[1]
        order.append(qid)
        del waits[qid]
        for c in children.get(qid, ()):
            if c in waits:
                waits[c] -= 1
                if not waits[c]:
                    heapq.heappush(ready, (rank[c], c))
    return order


def _build_replay(
    qs: list[dict[str, Any]],
    events: list[dict[str, Any]],
    children: dict[str, list[str]],
) -> list[tuple[Any, ...]]:
    terminal: list[dict[str, Any]] = [
        {
            "id": q["id"],
            "kind": t["decision"],
            "alt": t.get("alt"),
            "text": t.get("text") or "",
            "at": t["updatedAt"],
            "rev": t.get("rev") or 0,
        }
        for q in qs
        for t in objects([q.get("terminal")])
        if t.get("decision") and isinstance(t.get("updatedAt"), str)
    ]

    def slot(at: str) -> int:
        return next(
            (i for i, e in enumerate(events) if (e.get("at") or "") >= at),
            len(events),
        )

    changes: list[dict[str, Any]] = [
        {
            "id": q["id"],
            "kind": "rec",
            "at": h.get("at") or "",
            "seq": h["pageSeq"],
            "rev": h.get("rev") or 0,
            "hit": [*(h.get("affects") or []), *children.get(q["id"], [])],
        }
        for q in qs
        for h in objects(q.get("history"))
        if isinstance(h.get("pageSeq"), int)
    ]

    seqs: list[int] = [e.get("seq", 0) for e in events]

    def after(seq: int) -> int:
        return bisect.bisect_right(seqs, seq)

    reviews: list[tuple[Any, ...]] = [
        (
            after(h["reviewSeq"])
            if isinstance(h.get("reviewSeq"), int)
            else slot(h.get("at") or ""),
            0,
            h.get("at") or "",
            h.get("rev") or 0,
            {"id": q["id"], "kind": "review"},
        )
        for q in qs
        for h in objects(q.get("history"))
        if isinstance(h.get("reviewSeq"), int)
        or h.get("kind") in ("revise", "depends", "group")
    ]
    replay: list[tuple[Any, ...]] = [(i, 1, "", 0, e) for i, e in enumerate(events)]
    replay += [(slot(t["at"]), 0, t["at"], t["rev"], t) for t in terminal]
    replay += [(after(c["seq"]), 0, c["at"], c["rev"], c) for c in changes]
    replay += reviews
    return sorted(replay, key=lambda x: x[:4])


@dataclass
class _Replay:
    value: dict[str, tuple[Any, ...] | None] = field(
        default_factory=dict[str, tuple[Any, ...] | None]
    )
    stale: set[str] = field(default_factory=set[str])
    changed: dict[str, list[str]] = field(default_factory=dict[str, list[str]])
    ahead: dict[str, set[str]] = field(default_factory=dict[str, set[str]])
    pending: dict[str, list[str]] = field(default_factory=dict[str, list[str]])
    recs: dict[str, int] = field(default_factory=dict[str, int])

    def live(self, qid: str) -> bool:
        return self.value.get(qid) is not None


def _apply_decision_replay(
    e: dict[str, Any], state: _Replay, children: dict[str, list[str]]
) -> None:
    qid = e["id"]
    state.stale.discard(qid)
    state.changed.pop(qid, None)
    before = state.value.get(qid)
    if e["kind"] == "reopen":
        now, state.ahead[qid] = None, set()
    else:
        now = decision_value(e, state.recs.get(qid, 0))
        state.ahead[qid] = set(e.get("outOfOrder") or [])
        state.pending.pop(qid, None)
    state.value[qid] = now
    if before is not None and now != before:
        for c in children.get(qid, []):
            if c == qid:
                continue
            if state.live(c):
                state.stale.add(c)
            elif qid not in state.pending.setdefault(c, []):
                state.pending[c].append(qid)
    elif now is not None and before is None:
        state.stale.update(c for c in children.get(qid, []) if state.live(c))
    if now is not None:
        for c, waited in state.ahead.items():
            if qid in waited and c != qid:
                waited.discard(qid)
                if state.live(c):
                    state.stale.add(c)


def _replay_derived(
    replay: list[tuple[Any, ...]], children: dict[str, list[str]]
) -> tuple[set[str], dict[str, list[str]], dict[str, list[str]]]:
    state = _Replay()
    for *_, e in replay:
        qid = e["id"]
        if e["kind"] in ("rec", "review"):
            state.pending.pop(qid, None)
        if e["kind"] == "review":
            continue
        if e["kind"] == "rec":
            state.recs[qid] = state.recs.get(qid, 0) + 1
            hit = {c for c in e["hit"] if c != qid and state.live(c)}
            state.stale.update(hit)
            for c in hit:
                sources = state.changed.setdefault(c, [])
                if qid not in sources:
                    sources.append(qid)
            continue
        _apply_decision_replay(e, state, children)
    return state.stale, state.changed, state.pending


def _upstream_stale(qid: str, deps: dict[str, list[str]], stale: set[str]) -> list[str]:
    seen, level = {qid}, list(deps.get(qid, []))
    found: list[str] = []
    while level:
        level = sorted(set(level) - seen)
        seen.update(level)
        found += [p for p in level if p in stale]
        level = [g for p in level for g in deps.get(p, [])]
    return found


def derive_states(
    doc: dict[str, Any], r: dict[str, Any]
) -> tuple[
    dict[str, tuple[str, bool]],
    dict[str, list[str]],
    dict[str, list[str]],
    dict[str, list[str]],
]:
    qs = [q for q in objects(doc.get("questions")) if q.get("id")]
    deps: dict[str, list[str]] = {q["id"]: list(q.get("dependsOn") or []) for q in qs}
    children: dict[str, list[str]] = {}
    log: list[dict[str, Any]] = r.get("events") or []
    for qid, parents in deps.items():
        for p in parents:
            children.setdefault(p, []).append(qid)
    events = sorted(
        (
            e
            for e in log
            if e.get("kind") in DECISIONS
            and e.get("id") in deps
            and not e.get("withdrawn")
        ),
        key=lambda e: e.get("seq", 0),
    )
    replay = _build_replay(qs, events, children)
    stale, changed, pending = _replay_derived(replay, children)
    answers = {q["id"]: proposal_answer(q, r.get("events")) for q in qs}
    archived = {
        q["id"] for q in qs if q.get("archived") or answers[q["id"]] == "decline"
    }
    proposed = {qid for qid, a in answers.items() if a == "pending"} - archived
    stale -= archived
    pending = {c: ids for c, ids in pending.items() if c not in archived}
    for qid, missing in unchecked_constraints(doc).items():
        if qid in archived or qid in proposed:
            continue
        pending[qid] = [*pending.get(qid, []), *missing]
        stale.discard(qid)
    handled = handled_check(doc)
    revising = {
        e["id"]
        for e in events
        if e.get("deliveredAt")
        and not e.get("autoHandled")
        and not handled(e.get("seq", 0))
    }
    out: dict[str, tuple[str, bool]] = {}
    up: dict[str, list[str]] = {}
    for qid in deps:
        if qid in archived:
            state = "archived"
        elif qid in proposed:
            state = "proposed"
        elif qid in stale:
            state = "stale"
        elif qid in pending:
            state = "upstream-changed"
        elif up.setdefault(qid, _upstream_stale(qid, deps, stale)):
            state = "upstream-pending"
        else:
            state = "open"
        out[qid] = (state, qid in revising)
    return (
        out,
        {c: ids for c, ids in changed.items() if c in stale},
        {c: ids for c, ids in up.items() if ids},
        pending,
    )
