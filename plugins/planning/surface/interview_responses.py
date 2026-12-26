from __future__ import annotations

from collections.abc import Callable
from typing import Any

from interview_lookup import latest_decision
from interview_store import objects

DECISIONS = {"accept", "alt", "own", "defer", "hedged", "reopen"}


def handled_check(doc: dict[str, Any]) -> Callable[[int], bool]:
    upto = doc.get("handledSeq") or 0
    beyond: set[int] = set(doc.get("handled") or [])
    return lambda seq: seq <= upto or seq in beyond


def is_handled(doc: dict[str, Any], seq: int) -> bool:
    return handled_check(doc)(seq)


def unhandled_events(doc: dict[str, Any], r: dict[str, Any]) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = r.get("events", [])
    handled = handled_check(doc)
    return [
        e
        for e in events
        if not e.get("withdrawn")
        and not e.get("autoHandled")
        and not handled(e.get("seq", 0))
    ]


def proposal_answer(
    q: dict[str, Any] | None, events: list[dict[str, Any]] | None
) -> Any:
    if not (isinstance(q, dict) and q.get("proposed")):
        return None
    alts = [
        e.get("alt")
        for e in sorted(events or [], key=lambda e: e.get("seq", 0))
        if e.get("id") == q.get("id")
        and e.get("kind") == "proposal"
        and not e.get("withdrawn")
    ]
    return alts[-1] if alts else "pending"


def chain_end(qs: dict[str, Any], q: dict[str, Any]) -> Any:
    seen, cur = {q.get("id")}, q
    while (nxt := cur.get("supersededBy")) in qs and nxt not in seen:
        seen.add(nxt)
        cur = qs[nxt]
    return q.get("supersededBy") if cur is q else cur.get("id")


def _decision(record: dict[str, Any] | None) -> Any:
    return (record or {}).get("decision")


def round_complete(doc: dict[str, Any], r: dict[str, Any], qid: Any) -> bool:
    qs = objects(doc.get("questions"))
    decided: dict[Any, Any] = r["responses"]
    rnd = next((q.get("round") for q in qs if q.get("id") == qid), None)
    return not any(
        q.get("round") == rnd
        and not q.get("archived")
        and not q.get("supersededBy")
        and proposal_answer(q, r["events"]) in (None, "accept", "edit")
        and not _decision(decided.get(q.get("id")))
        and not _decision(q.get("terminal"))
        for q in qs
    )


def clear_hold(q: dict[str, Any]) -> None:
    for key in ("waiting", "waitsOn", "waitingBy", "waitingSince"):
        q.pop(key, None)


def release_user_holds(doc: dict[str, Any], r: dict[str, Any]) -> None:
    events: list[dict[str, Any]] = r.get("events") or []
    for q in objects(doc.get("questions")):
        if (
            q.get("waiting")
            and q.get("waitingBy") == "user"
            and any(
                e.get("id") == q.get("id")
                and e.get("kind") in ("accept", "alt", "own")
                and not e.get("withdrawn")
                and (
                    e.get("seq", 0) > q["setAsideSeq"]
                    if q.get("setAsideSeq") is not None
                    else (e.get("at") or "") > (q.get("waitingSince") or "9")
                )
                for e in events
            )
        ):
            clear_hold(q)


def content_rev(q: dict[str, Any], events: list[dict[str, Any]]) -> int:
    qid = q.get("id")
    return (q.get("contentRev") or 0) + sum(
        1
        for e in events
        if e.get("id") == qid and e.get("kind") in DECISIONS | {"undo"}
    )


def decision_view(event: dict[str, Any], prev_text: str = "") -> dict[str, Any]:
    kind, text = event["kind"], event.get("text") or ""
    return {
        "decision": None if kind == "reopen" else kind,
        "alt": event.get("alt") if kind == "alt" else None,
        "text": text if text.strip() or kind != "reopen" else prev_text,
        "updatedAt": event["at"],
        "seq": event["seq"],
    }


def history_line(event: dict[str, Any]) -> dict[str, Any]:
    line = {
        "at": event["at"],
        "by": "user",
        "kind": event.get("kind"),
        "alt": event.get("alt"),
        "text": event.get("text") or "",
        "seq": event["seq"],
    }
    if event.get("kind") == "undo":
        line["undoSeq"] = event.get("undoSeq")
    return line


def fold_decisions(events: list[dict[str, Any]]) -> dict[str, Any] | None:
    view = None
    for e in events:
        view = decision_view(e, view["text"] if view else "")
    return view


def rebuild_responses(
    events: list[dict[str, Any]],
) -> tuple[dict[str, Any], dict[str, list[dict[str, Any]]]]:
    responses: dict[Any, Any] = {}
    history: dict[str, list[dict[str, Any]]] = {}
    undone = {e.get("undoSeq") for e in events if e.get("kind") == "undo"}
    withdrawn: set[Any] = set()
    ordered = sorted(events, key=lambda e: e["seq"])
    for e in ordered:
        kind, qid = e.get("kind"), e.get("id")
        if kind == "undo":
            target = e.get("undoSeq")
            withdrawn.add(target)
            live = [
                x
                for x in ordered
                if x["seq"] < e["seq"]
                and x.get("id") == qid
                and x.get("kind") in DECISIONS
                and x["seq"] not in withdrawn
            ]
            if live:
                responses[qid] = fold_decisions(live)
            else:
                responses.pop(qid, None)
        elif kind in DECISIONS and qid:
            if e.get("withdrawn") and e["seq"] not in undone:
                withdrawn.add(e["seq"])
            else:
                prev = responses.get(qid, {}).get("text", "")
                responses[qid] = decision_view(e, prev)
        if qid:
            history.setdefault(qid, []).append(history_line(e))
    for lines in history.values():
        for line in lines:
            if line["seq"] in withdrawn:
                line["withdrawn"] = True
    return responses, history


def open_prereqs(
    doc: dict[str, Any], r: dict[str, Any], q: dict[str, Any]
) -> list[str]:
    qs = {x.get("id"): x for x in objects(doc.get("questions"))}
    needs: list[str] = q.get("dependsOn") or []
    responses: dict[str, Any] = r.get("responses") or {}
    out: list[str] = []
    for p in needs:
        x = qs.get(p)
        if (
            not x
            or x.get("archived")
            or x.get("supersededBy")
            or p in out
            or proposal_answer(x, r.get("events")) == "decline"
        ):
            continue
        if x.get("waiting") or not _decision(latest_decision(x, responses)):
            out.append(p)
    return out


def check_alt(q: dict[str, Any], kind: str, alt: Any) -> None:
    if kind == "alt":
        keys = {a.get("key") for a in objects(q.get("alternatives"))}
        if not (isinstance(alt, str) and alt in keys):
            raise ValueError("alt must be one of the question's alternatives[].key")
    else:
        n = len(q.get("commits") or [])
        if not (isinstance(alt, str) and alt.isdecimal() and int(alt) < n):
            raise ValueError(
                f"confirm needs alt: a commitment index, a decimal string below {n}"
            )
