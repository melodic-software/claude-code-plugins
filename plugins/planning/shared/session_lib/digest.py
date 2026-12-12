"""Round digest assembly, late activity collection, and participant turn summaries."""

from __future__ import annotations

from session_lib.constants import (
    DEVICES,
    HOST,
    OTHER,
    OTHER_OPTION,
    DomainError,
)
from session_lib.runtime import facade
from session_lib.text import _edited, _element, _files, _where, clip


class DigestMixin:
    """Round digest assembly, late interactions, review flags, and participant counts."""

    def _previous_send(self, n):
        """Return timestamp of the latest digest sent before round n, or 0.0."""
        sent = [
            r["status"]["sentAt"]
            for r in self.state["rounds"]
            if r["n"] < n and "sentAt" in r["status"]
        ]
        return max(sent, default=0.0)

    def _digest_questions(self, n, by):
        st = self.state
        questions, discussion_chars = [], 0
        max_comments = facade.MAX_DIGEST_COMMENTS
        max_comment_len = facade.MAX_DIGEST_COMMENT
        max_disc_chars = facade.MAX_DIGEST_DISCUSSION_CHARS
        for q in st["questions"]:
            if q["round"] != n:
                continue
            entry = {
                "id": q["id"],
                "text": q["text"],
                **({"scope": q["scope"]} if q.get("scope") else {}),
            }
            entry.update(purpose=q["purpose"], format=q["format"]["kind"])
            disagreements = self._digest_disagreements(q, by)
            if disagreements:
                entry["disagreements"] = disagreements
            entry["outcome"] = self._outcome(q, by)
            entry.update(self._digest_turns(q, by))
            comments = [
                c for c in st["discussions"].get(q["id"], []) if self._comment_shown(c)
            ]
            listed = []
            for c in reversed(comments[-max_comments:]):
                text = clip(c["text"], max_comment_len)
                if discussion_chars + len(text) > max_disc_chars:
                    break
                discussion_chars += len(text)
                listed.append(
                    {
                        "text": text,
                        **({"clipped": True} if len(text) < len(c["text"]) else {}),
                        **by(c["pid"]),
                        **({"edited": True} if "edited" in c else {}),
                        **({"askedClaude": True} if "request" in c else {}),
                    }
                )
            if listed:
                entry["discussion"] = listed[::-1]
            if len(comments) > len(listed):
                entry["discussionMore"] = (
                    f"{len(comments) - len(listed)} earlier comments on the page"
                )
            questions.append(entry)
        return questions

    def _digest_late(self, prev, by):
        st = self.state
        late = []
        for q in st["questions"]:
            late.extend(
                {
                    "id": q["id"],
                    "round": c["late"]["round"],
                    "text": self._said(q, c),
                    **_files(c),
                    **by(c["pid"]),
                    **_edited(c),
                }
                for c in st["cards"].get(q["id"], [])
                if c["kind"] == "person"
                and c.get("late")
                and c["at"] > prev
                and self._shown(c)
            )
            for pid, mark in st.get("lateActs", {}).get(q["id"], {}).items():
                if mark["at"] > prev and self._active(pid):
                    late.extend(
                        {"id": q["id"], "round": mark["round"], **act, **by(pid)}
                        for act in self._late_acts(q, pid)
                    )
        return late

    def _digest_review(self):
        st = self.state
        review = []
        for q in st["questions"]:
            newest = {}
            for f in q["needsReview"]:
                if (
                    f["why"]["kind"] != "possibly-reopened"
                    or newest.get(f["because"], f)["why"]["kind"] == "possibly-reopened"
                ):
                    newest[f["because"]] = f
            for because, f in newest.items():
                lk = st["locks"].get(because)
                now_ = (
                    {"kind": "locked", "text": lk["source"].get("text", "")}
                    if lk
                    else {"kind": "unlocked"}
                )
                item = {"id": q["id"], "because": because, "now": now_}
                if f["why"]["kind"] == "suggested":
                    item["suggestion"] = f["why"]["suggestion"]
                if f["why"]["kind"] == "possibly-reopened":
                    item["possiblyReopened"] = True
                review.append(item)
        return review

    def _digest_reopened(self, by):
        st = self.state
        reopened = []
        for i in self._reopen_items():
            q = self._question(i["qid"])
            raised = list(dict.fromkeys(e["by"] for _, e in self._reopened(q["id"])))
            locked = self._locked_card(q["id"])
            held = [
                d
                for p in raised
                if self._active(p)
                for d in st.get("disagreements", {}).get(q["id"], [])
                if d["pid"] == p and d["card"] == locked
            ]
            lines = [
                {**said, "reason": d["reason"], **by(d["pid"])}
                for d in held
                if (said := self._named(q, d["card"])) is not None
            ]
            reopened.append(
                {
                    "id": q["id"],
                    "locked": st["locks"][q["id"]]["source"]["text"],
                    "disagreements": lines,
                }
            )
        return reopened

    def _digest_results(self, prev, by):
        st = self.state
        results, more, chars = [], 0, 0
        max_results = facade.MAX_DIGEST_RESULTS
        max_chars = facade.MAX_DIGEST_CHARS
        shown_results = (
            r
            for lst in st["results"].values()
            for r in lst
            if self._result_shown(r) and r.get("publishedAt", r["at"]) > prev
        )
        for r in shown_results:
            chars += len(r["summary"])
            if len(results) >= max_results or chars > max_chars:
                more += 1
                continue
            guest = r["by"]["kind"] == "guest-claude"
            results.append(
                {
                    **_where(r),
                    "id": r["id"],
                    "kind": r["kind"],
                    "summary": r["summary"],
                    **({"from": "guest-claude", **by(r["by"]["pid"])} if guest else {}),
                }
            )
        return results, more

    def _digest(self, n):
        st = self.state
        names = st["session"]["settings"]["digestNames"]

        def by(pid):
            return (
                {"by": st["people"][pid]["name"]}
                if names and pid in st["people"]
                else {}
            )

        prev = self._previous_send(n)
        results, more = self._digest_results(prev, by)
        max_proposals = facade.MAX_DIGEST_PROPOSALS
        proposals = [
            {"id": p["id"], "text": p["text"], **by(p["pid"])}
            for p in st["proposals"]
            if p["status"]["kind"] == "new" and self._active(p["pid"])
        ]
        proposals_more = len(proposals) - max_proposals
        proposals = proposals[:max_proposals]
        notes = [
            {
                "qid": a["qid"],
                "variant": a["variant"],
                "text": a["text"],
                "element": _element(a["anchor"]["selector"]),
                **by(a["pid"]),
            }
            for a in st["annotations"]
            if a["at"] > prev and self._active(a["pid"])
        ]
        digest = {
            "round": n,
            "names": names,
            "questions": self._digest_questions(n, by),
            "late": self._digest_late(prev, by),
            "needsReview": self._digest_review(),
            "possiblyReopened": self._digest_reopened(by),
            "results": results,
            **({"resultsMore": f"{more} more on the page"} if more else {}),
            "proposals": proposals,
            **(
                {"proposalsMore": f"{proposals_more} more on the page"}
                if proposals_more > 0
                else {}
            ),
            "annotations": notes,
            "people": self._digest_people(n),
        }
        if names:
            digest["aboutYou"] = [
                {
                    "name": st["people"][p]["name"],
                    "techComfort": a["techComfort"],
                    **({"note": a["note"]} if a.get("note") else {}),
                }
                for p, a in st["aboutYou"].items()
                if self._active(p)
            ]
        return digest

    def _said(self, q, c):
        """Return one-line summary of a person card's text or structured pick."""
        labels = {**self._options(q), OTHER: OTHER_OPTION["label"]}
        if c["text"]:
            return c["text"]
        if "picks" in c:
            return ", ".join(labels[o] for o in c["picks"])
        if "order" in c:
            return " > ".join(labels[o] for o in c["order"])
        if "value" in c:
            return labels[str(c["value"])]
        return labels.get(c.get("pick"), "")

    def _named(self, q, ref):
        """Return digest text and files for card ref, or None if missing."""
        try:
            return {"text": self._card_text(q, ref), **_files(self._card(q["id"], ref))}
        except DomainError:
            return None

    def _digest_disagreements(self, q, by):
        """Return active disagreements on q whose target answer still exists."""
        return [
            {**named, "reason": d["reason"], **by(d["pid"])}
            for d in self.state.get("disagreements", {}).get(q["id"], [])
            if self._active(d["pid"])
            and (named := self._named(q, d["card"])) is not None
        ]

    def _digest_turns(self, q, by):
        """Summarize passes, silent guests, and targeted participants for q."""
        st, qid = self.state, q["id"]
        guests = [p for p in st["people"] if p != HOST and self._active(p)]
        targets = [p for p in q.get("for", ()) if self._active(p)]

        def who(p):
            return {"by": st["people"][p]["name"]} if p in targets else by(p)

        passes = st.get("passes", {}).get(qid, {})
        out = {
            "passed": [
                {**who(p), **({"reason": r["reason"]} if "reason" in r else {})}
                for p, r in passes.items()
                if self._active(p)
            ],
            "silent": sum(1 for p in guests if not self._acts(qid, p)),
        }
        if targets:
            out["for"] = [st["people"][p]["name"] for p in targets]
            out["missing"] = [
                st["people"][p]["name"] for p in targets if not self._took_part(q, p)
            ]
        return out

    def _late_acts(self, q, pid):
        """Return non-card acts (vote, back, reaction, disagree, pass) held by pid on q."""
        st, qid, out = self.state, q["id"], []
        ref = st["votes"].get(qid, {}).get(pid)
        if (
            ref
            and not ref.startswith("o:")
            and (said := self._named(q, ref)) is not None
        ):
            out.append({"act": "vote", **said})
        out += [
            {"act": "back", **said}
            for r in st.get("backs", {}).get(qid, {}).get(pid, [])
            if (said := self._named(q, r)) is not None
        ]
        for r, held in st["reactions"].get(qid, {}).items():
            if pid in held and (said := self._named(q, r)) is not None:
                out.append({"act": "reaction", **said, "reactions": list(held[pid])})
        out += [
            {"act": "disagree", **said, "reason": d["reason"]}
            for d in st.get("disagreements", {}).get(qid, [])
            if d["pid"] == pid and (said := self._named(q, d["card"])) is not None
        ]
        mine = st.get("passes", {}).get(qid, {}).get(pid)
        if mine is not None:
            out.append(
                {
                    "act": "pass",
                    "text": "",
                    **({"reason": mine["reason"]} if "reason" in mine else {}),
                }
            )
        return out

    def _digest_people(self, n):
        st = self.state
        qs = [q for q in st["questions"] if q["round"] == n]
        answered, devices = set(), {}
        for q in qs:
            for c in st["cards"].get(q["id"], []):
                if c["kind"] == "person" and self._shown(c):
                    kind = c.get("device") or c.get("deviceInfo", {}).get("kind")
                    if kind:
                        devices[c["pid"]] = kind
            answered.update(
                p for p in st["people"] if self._active(p) and self._took_part(q, p)
            )
        joined = sum(1 for p in st["people"] if p != HOST and self._active(p))
        out = {"joined": joined, "answered": len(answered)}
        if devices:
            out["devices"] = {
                k: sum(1 for d in devices.values() if d == k) for k in DEVICES
            }
        return out
