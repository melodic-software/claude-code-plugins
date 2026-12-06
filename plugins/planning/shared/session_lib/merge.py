"""Identity merging and guest merge request workflow."""

from __future__ import annotations

from session_lib.constants import HOST, MERGED_NOTE, DomainError
from session_lib.runtime import facade
from session_lib.text import (
    _bad,
    _choice,
    _ident,
    _retoken,
    card_ref,
    ref_author,
)


def _swap_pid(pid, src, dst):
    return dst if pid == src else pid


def _is_own_ref(voter, ref):
    return ref_author(ref) == voter


def _merge_by_voter(by, src, dst):
    return {
        _swap_pid(v, src, dst): x for v, x in by.items() if not (v == src and dst in by)
    }


class MergeMixin:
    """Person merges and guest merge request approval."""

    def _merge_target(self, body, field):
        """Validate merge target: `to` may be HOST, `from` never may."""
        target = _ident(body, field)
        if target not in self.state["people"]:
            raise DomainError(404, "not-found", "No such person.", field=field)
        if target == HOST and field == "from":
            raise _bad(
                field,
                "The owner cannot be merged into anyone; merge the other identity into the owner.",
            )
        return target

    def merge_people(self, pid, body):
        """POST /api/person/merge: move all state from `from` to `to`, then forget `from`."""
        with self._tx():
            self._owner(pid)
            src = self._merge_target(body, "from")
            dst = self._merge_target(body, "to")
            if src == dst:
                raise _bad("to", "Pick two different people.")
            if "waiting" in (
                self.state["people"][src]["status"]["kind"],
                self.state["people"][dst]["status"]["kind"],
            ):
                raise DomainError(
                    409,
                    "wrong-status",
                    "Admit or decline the waiting join first.",
                    status="waiting",
                )
            self._merge(src, dst)
            return {"pid": dst}

    def request_merge(self, pid, body):
        """POST /api/merge-request: request owner approval to merge into an earlier identity."""
        now = self.now()
        with self._tx() as st:
            self._writer(pid)
            self._throttle(pid, "merge-request", now)
            to = _ident(body, "to")
            if pid == HOST or to in (HOST, pid):
                raise _bad("to", "Pick someone else who was here before.")
            if not self._active(to):
                raise DomainError(404, "not-found", "No such person.", field="to")
            if any(
                m["from"] == pid and m["status"]["kind"] == "pending"
                for m in st["mergeRequests"]
            ):
                raise DomainError(
                    409,
                    "wrong-status",
                    "You already asked; the owner has not answered yet.",
                    status="pending",
                )
            mid = self._next("G")
            st["mergeRequests"].append(
                {
                    "id": mid,
                    "from": pid,
                    "to": to,
                    "at": now,
                    "status": {"kind": "pending"},
                }
            )
        self._wrote(pid, "merge-request", now)
        return {"id": mid}

    def act_on_merge_request(self, pid, body):
        action = _choice(body, "action", ("approve", "decline"))
        mid = _ident(body, "id")
        now = self.now()
        with self._tx() as st:
            self._owner(pid)
            m = next((m for m in st["mergeRequests"] if m["id"] == mid), None)
            if m is None:
                raise DomainError(404, "not-found", "No such merge request.")
            if m["status"]["kind"] != "pending":
                raise DomainError(
                    409,
                    "wrong-status",
                    "This merge request was already answered.",
                    status=m["status"]["kind"],
                )
            if action == "decline" or HOST in (m["from"], m["to"]):
                m["status"] = {"kind": "declined", "at": now, "why": "host"}
            elif not (self._active(m["from"]) and self._active(m["to"])):
                m["status"] = {"kind": "declined", "at": now, "why": "gone"}
            else:
                self._merge(m["from"], m["to"])
                m["status"] = {"kind": "approved", "at": now}
                self._notify(m["to"], "merge", MERGED_NOTE, actor=pid)
            return {"status": m["status"]["kind"]}

    def _merge_cards_and_votes(self, src, dst):
        st = self.state
        moved = {}
        for qid, cards in st["cards"].items():
            for card in [c for c in cards if c["kind"] == "person" and c["pid"] == src]:
                old = card_ref(card)
                twin = next(
                    (
                        c
                        for c in cards
                        if c["kind"] == "person"
                        and c["pid"] == dst
                        and c.get("device") == card.get("device")
                    ),
                    None,
                )
                if twin is None:
                    card["pid"] = dst
                elif twin["at"] >= card["at"]:
                    cards.remove(card)
                else:
                    cards.remove(twin)
                    card["pid"] = dst
                moved[(qid, old)] = card_ref({**card, "pid": dst})
        for qid, by in st["votes"].items():
            fixed = _merge_by_voter(
                {v: moved.get((qid, r), r) for v, r in by.items()}, src, dst
            )
            st["votes"][qid] = {v: r for v, r in fixed.items() if not _is_own_ref(v, r)}
        for qid, by in st.get("backs", {}).items():
            union = {}
            for voter, refs in by.items():
                target_voter = _swap_pid(voter, src, dst)
                kept = union.setdefault(target_voter, [])
                kept += [
                    r
                    for r in (moved.get((qid, r), r) for r in refs)
                    if r not in kept and not _is_own_ref(target_voter, r)
                ]
            st["backs"][qid] = {v: refs for v, refs in union.items() if refs}
        return moved

    def _merge_cleared_and_discussions(self, src, dst):
        st = self.state
        for lst in st.get("cleared", {}).values():
            newest = {}
            for t in sorted(lst, key=lambda t: t["clearedAt"]):
                t["pid"] = _swap_pid(t["pid"], src, dst)
                newest[self._cleared_ref(t)] = t
            lst[:] = list(newest.values())
        all_cards = [
            *(c for cards in st["cards"].values() for c in cards),
            *(t for lst in st.get("cleared", {}).values() for t in lst),
        ]
        for c in all_cards:
            for version in [c.get("edited"), *c.get("history", ())]:
                if version:
                    version["by"] = _swap_pid(version["by"], src, dst)
        for m in [*st["chat"], *(c for lst in st["discussions"].values() for c in lst)]:
            for pids in m.get("reactions", {}).values():
                pids[:] = list(dict.fromkeys(_swap_pid(p, src, dst) for p in pids))
        for c in (c for lst in st["discussions"].values() for c in lst):
            c["pid"] = _swap_pid(c["pid"], src, dst)
            if "hidden" in c:
                c["hidden"]["by"] = _swap_pid(c["hidden"]["by"], src, dst)

    def _merge_reactions_and_decisions(self, src, dst, moved):
        st = self.state
        for qid, by_card in st["reactions"].items():
            fixed = {}
            for ref, by in by_card.items():
                mapped = moved.get((qid, ref), ref)
                into = fixed.setdefault(mapped, {})
                for voter, reaction in _merge_by_voter(by, src, dst).items():
                    into.setdefault(voter, reaction)
            st["reactions"][qid] = {
                r: {v: x for v, x in by.items() if not _is_own_ref(v, r)}
                for r, by in fixed.items()
            }
        for qid, lst in st.get("disagreements", {}).items():
            kept = {}
            for d in sorted(lst, key=lambda d: d["pid"] == src):
                updated = {
                    **d,
                    "pid": _swap_pid(d["pid"], src, dst),
                    "card": moved.get((qid, d["card"]), d["card"]),
                }
                if not _is_own_ref(updated["pid"], updated["card"]):
                    kept.setdefault((updated["pid"], updated["card"]), updated)
            lst[:] = sorted(kept.values(), key=lambda d: d["at"])
        for qid in [q for q, lst in st.get("disagreements", {}).items() if not lst]:
            st["disagreements"].pop(qid)
        for e in st.get("decisions", ()):
            e["by"] = _swap_pid(e["by"], src, dst)
            if "card" in e:
                e["card"] = moved.get((e["qid"], e["card"]), e["card"])

    def _merge_locks(self, src, dst, moved):
        st = self.state
        for key in ("passes", "lateActs"):
            for by in st.get(key, {}).values():
                rec = by.pop(src, None)
                if rec is not None:
                    by.setdefault(dst, rec)
        for q in st["questions"]:
            if "for" in q:
                q["for"] = list(dict.fromkeys(_swap_pid(p, src, dst) for p in q["for"]))
            if q["origin"]["kind"] == "host":
                q["origin"]["by"] = _swap_pid(q["origin"]["by"], src, dst)
        for qid, lk in st["locks"].items():
            lk["by"] = _swap_pid(lk["by"], src, dst)
            src_kind = lk["source"]["kind"]
            if src_kind == "card":
                lk["source"]["card"] = moved.get(
                    (qid, lk["source"]["card"]), lk["source"]["card"]
                )
            elif src_kind == "edited" and lk["source"]["from"]:
                lk["source"]["from"] = moved.get(
                    (qid, lk["source"]["from"]), lk["source"]["from"]
                )

    def _merge_suggestions(self, src, dst):
        st = self.state
        for qid, lst in st["suggestions"].items():
            for s in lst:
                s["pid"] = _swap_pid(s["pid"], src, dst)
            authors = {s["id"]: s["pid"] for s in lst}
            if qid in st["suggestionVotes"]:
                st["suggestionVotes"][qid] = {
                    v: s
                    for v, s in _merge_by_voter(
                        st["suggestionVotes"][qid], src, dst
                    ).items()
                    if authors.get(s) != v
                }

    def _merge_records_and_ownership(self, src, dst):
        st = self.state
        for rec in [
            *st["proposals"],
            *st["chat"],
            *st["requests"],
            *st["uploads"],
            *st["annotations"],
        ]:
            rec["pid"] = _swap_pid(rec["pid"], src, dst)
        for u in st["uploads"]:
            if "by" in u["status"]:
                u["status"]["by"] = _swap_pid(u["status"]["by"], src, dst)
        for rep in st.get("reports", {}).values():
            rep["by"] = _swap_pid(rep["by"], src, dst)
        self._merge_nested_ownership(src, dst)

    def _merge_nested_ownership(self, src, dst):
        st = self.state
        for p in st["proposals"]:
            if p["via"]["kind"] == "chat":
                p["via"]["by"] = _swap_pid(p["via"]["by"], src, dst)
            if p["status"]["kind"] == "parked":
                p["status"]["by"] = _swap_pid(p["status"]["by"], src, dst)
        for m in st["chat"]:
            if "replyTo" in m:
                m["replyTo"]["pid"] = _swap_pid(m["replyTo"]["pid"], src, dst)
        for r in (r for lst in st["results"].values() for r in lst):
            if r["by"]["kind"] == "guest-claude":
                r["by"]["pid"] = _swap_pid(r["by"]["pid"], src, dst)
        for r in st["rounds"]:
            ready = r["status"].get("ready")
            if ready:
                ready["by"] = _swap_pid(ready["by"], src, dst)

    def _merge_notifications(self, src, dst, moved):
        st = self.state
        for lst in st["notifications"].values():
            for n in lst:
                if n.get("by") == src:
                    n["by"] = dst
        notes = st["notifications"].pop(src, [])
        for n in notes:
            if n["kind"] == "votes" and "rollup" in n:
                qid, _, ref = n["rollup"]["key"].partition(":")
                n["rollup"]["key"] = f"{qid}:{moved.get((qid, ref), ref)}"
        if notes:
            cap = facade.NOTIFY_CAP
            st["notifications"][dst] = sorted(
                notes + st["notifications"].get(dst, []), key=lambda n: n["at"]
            )[-cap:]

    def _merge_seen_and_prefs(self, src, dst):
        st = self.state
        seen = st["inboxSeen"].pop(src, {})
        if seen:
            st["inboxSeen"][dst] = {**seen, **st["inboxSeen"].get(dst, {})}
        dseen = st["discussionSeen"].pop(src, {})
        if dseen:
            mine = st["discussionSeen"].setdefault(dst, {})
            for qid, at in dseen.items():
                mine[qid] = max(at, mine.get(qid, 0.0))
        src_prefs = st["prefs"].pop(src, {})
        if src_prefs:
            st["prefs"][dst] = {**src_prefs, **st["prefs"].get(dst, {})}
        about = st["aboutYou"].pop(src, None)
        if about and dst not in st["aboutYou"]:
            st["aboutYou"][dst] = about

    def _merge_merge_requests(self, src, dst):
        st = self.state
        now = self.now()
        kept = []
        for m in st["mergeRequests"]:
            if src in (m["from"], m["to"]):
                if m["status"]["kind"] == "pending":
                    m["status"] = {"kind": "declined", "at": now, "why": "gone"}
                m["from"], m["to"] = (
                    _swap_pid(m["from"], src, dst),
                    _swap_pid(m["to"], src, dst),
                )
                if m["from"] == m["to"] or HOST in (m["from"], m["to"]):
                    continue
            kept.append(m)
        st["mergeRequests"][:] = kept

    def _merge_credentials(self, src, dst):
        st = self.state
        if dst == HOST:
            for r in st["requests"]:
                if (
                    r["pid"] == HOST
                    and r["runner"] == "self"
                    and r["status"]["kind"] in ("pending", "running")
                ):
                    r.update(runner="host", status={"kind": "pending"})
        secrets_map = st["credentials"]["secrets"]
        for h, p in list(secrets_map.items()):
            if p == src:
                if dst == HOST:
                    secrets_map.pop(h)
                    self._merged_into_owner.add(h)
                else:
                    secrets_map[h] = dst
        if dst == HOST:
            self._merged_pids.add(src)
        self._drop_watcher(src)
        st["people"].pop(src)
        self._presence.pop(src, None)
        self._presence_rev += 1

    def _merge(self, src, dst):
        """Merge all state owned by src into dst, then remove src."""
        if src == HOST:
            raise _bad("from", "The owner cannot be merged.")
        for k, v in self.state.items():
            if k != "credentials" and isinstance(v, (dict, list)):
                _retoken(v, f"<@{src}>", f"<@{dst}>")
        moved = self._merge_cards_and_votes(src, dst)
        self._merge_cleared_and_discussions(src, dst)
        self._merge_reactions_and_decisions(src, dst, moved)
        self._merge_locks(src, dst, moved)
        self._merge_suggestions(src, dst)
        self._merge_records_and_ownership(src, dst)
        self._merge_notifications(src, dst, moved)
        self._merge_seen_and_prefs(src, dst)
        self._merge_merge_requests(src, dst)
        self._merge_credentials(src, dst)
