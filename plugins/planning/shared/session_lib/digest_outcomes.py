"""Question outcome summarizers for Claude round digests."""

from __future__ import annotations

import collections
import statistics

from session_lib.constants import ENDORSING, NONE, OTHER
from session_lib.text import _edited, _files, card_ref, ref_author


class DigestOutcomesMixin:
    """Outcome builders for locked, poll, gather, open, multi, scale, and rank questions."""

    def _locked_outcome(self, qid, lk, by):
        src = lk["source"]
        out = {"kind": "locked", "text": src["text"], **_files(src)}
        if src["kind"] == "card":
            ref = src["card"]
            out["source"] = {"p": "person", "o": "option"}.get(ref[0]) or (
                "claude-rec" if ref == "c:rec" else "claude-alt"
            )
            if ref_author(ref):
                out.update(by(ref_author(ref)))
            if src.get("editedBy"):
                out["edited"] = True
        elif src["kind"] == "suggestion":
            out["source"] = "suggestion"
            s = next(
                (
                    s
                    for s in self.state["suggestions"].get(qid, [])
                    if s["id"] == src["suggestion"]
                ),
                None,
            )
            if s:
                out.update(by(s["pid"]))
        else:
            out["source"] = "edited"
            out.update(by(lk["by"]))
        return out

    def _gather_outcome(self, q, people, by):
        st, qid = self.state, q["id"]
        answers, active = [], {p for p in st["people"] if self._active(p)}
        names = st["session"]["settings"]["digestNames"]
        labels = self._options(q)
        for c in people:
            picked = labels.get(c.get("pick"))
            if c["text"] or picked or "attachments" in c:
                ref = card_ref(c)
                endorsers = [
                    st["people"][v]["name"]
                    for v, held in st["reactions"].get(qid, {}).get(ref, {}).items()
                    if v in active and ENDORSING & set(held)
                ]
                answers.append(
                    {
                        "text": c["text"],
                        **({"picked": picked} if picked else {}),
                        **_files(c),
                        "reactions": self._reaction_counts(qid, ref, active),
                        "endorsedBy": endorsers if names else len(endorsers),
                        **by(c["pid"]),
                        **_edited(c),
                    }
                )
        return (
            {"kind": "gathered", "answers": answers}
            if answers
            else {"kind": "unanswered"}
        )

    def _open_outcome(self, q, by):
        qid = q["id"]
        tally = self._tally(qid)
        ranked = []
        for i, c in enumerate(self.state["cards"].get(qid, [])):
            ref = card_ref(c)
            if ref not in tally or (c["kind"] != "person" and tally[ref] == 0):
                continue
            if c["kind"] == "person":
                source = "person"
            elif c["kind"] == "claude":
                source = "claude-rec" if c["key"] == "rec" else "claude-alt"
            else:
                source = "option"
            entry = {
                "text": self._card_text(q, ref),
                "votes": tally[ref],
                "source": source,
            }
            if self._is_other(c):
                entry["other"] = True
            ranked.append(
                (
                    (-tally[ref], ref != "c:rec", c.get("at", 0.0), i),
                    {
                        **entry,
                        **_files(c),
                        **(by(c["pid"]) if c["kind"] == "person" else {}),
                        **_edited(c),
                    },
                )
            )
        if not ranked:
            return {"kind": "unanswered"}
        ranked.sort(key=lambda pair: pair[0])
        keep = 3 if q["format"]["kind"] == "text" else 6
        out = {"kind": "open", "top": [entry for _, entry in ranked[:keep]]}
        if len(ranked) > keep:
            out["topMore"] = f"{len(ranked) - keep} more answers on the page"
        return out

    def _outcome(self, q, by):
        st, qid = self.state, q["id"]
        lk = st["locks"].get(qid)
        if q["format"]["kind"] in ("multi", "scale", "rank") and not (
            lk and q["purpose"] != "poll"
        ):
            return self._format_outcome(q, by, closed=lk is not None)
        if q["purpose"] == "poll":
            tally = self._tally(qid)
            counts = [
                {"option": label, "votes": tally.get(f"o:{o}", 0)}
                for o, label in self._options(q).items()
            ]
            counts.extend(
                {
                    "option": c["text"],
                    "votes": tally[card_ref(c)],
                    "other": True,
                    **by(c["pid"]),
                    **_edited(c),
                }
                for c in self._own_options(q)
            )
            return {"kind": "poll", "closed": lk is not None, "counts": counts}
        if lk:
            return self._locked_outcome(qid, lk, by)
        if q["purpose"] == "gather":
            people = [
                c
                for c in st["cards"].get(qid, [])
                if c["kind"] == "person" and self._shown(c)
            ]
            return self._gather_outcome(q, people, by)
        return self._open_outcome(q, by)

    def _own_options(self, q):
        """Return active people's Something else cards on q."""
        return [
            c
            for c in self.state["cards"].get(q["id"], [])
            if self._is_other(c) and self._shown(c)
        ]

    def _format_outcome(self, q, by, *, closed):
        """Summarize multi, scale, or rank question responses for the digest."""
        qid, fmt = q["id"], q["format"]
        cards = [
            c
            for c in self.state["cards"].get(qid, [])
            if c["kind"] == "person" and self._shown(c)
        ]
        labels = self._options(q)
        others = [
            {
                "text": c["text"],
                "backers": len(self._votes_on(qid, card_ref(c))) + 1,
                **by(c["pid"]),
                **_edited(c),
            }
            for c in self._own_options(q)
        ]
        comments = [
            {"text": c["text"], **by(c["pid"]), **_edited(c)}
            for c in cards
            if c["text"] and not self._is_other(c)
        ]
        if fmt["kind"] == "multi":
            picked = [c["picks"] for c in cards if c.get("picks")]
            counts = [
                {
                    "option": label,
                    "picks": sum(1 for p in picked if o in p),
                    **({"none": True} if o == NONE else {}),
                }
                for o, label in labels.items()
            ]
            out = {
                "kind": "multi",
                "closed": closed,
                "people": len(picked),
                "counts": counts,
                "others": others,
                "comments": comments,
            }
        elif fmt["kind"] == "scale":
            values = sorted(c["value"] for c in cards if "value" in c)
            out = {
                "kind": "scale",
                "closed": closed,
                "people": len(values),
                "min": fmt["min"],
                "max": fmt["max"],
                "labels": dict(fmt["labels"]),
                "counts": [
                    {"value": v, "people": values.count(v)}
                    for v in range(fmt["min"], fmt["max"] + 1)
                ],
                "mean": round(statistics.fmean(values), 2) if values else None,
                "median": statistics.median(values) if values else None,
                "comments": comments,
            }
        else:
            ballots = [
                tuple(o for o in c["order"] if o != OTHER)
                for c in cards
                if c.get("order")
            ]
            points = dict.fromkeys(labels, 0)
            for b in ballots:
                for i, o in enumerate(b):
                    points[o] += len(b) - 1 - i
            place = {o: i for i, o in enumerate(labels)}
            borda = [
                {"option": labels[o], "points": points[o]}
                for o in sorted(labels, key=lambda o: (-points[o], place[o]))
            ]
            given = collections.Counter(ballots)
            orders = [
                {"order": [labels[o] for o in b], "people": n}
                for b, n in sorted(
                    given.items(), key=lambda kv: (-kv[1], [place[o] for o in kv[0]])
                )
            ]
            out = {
                "kind": "rank",
                "closed": closed,
                "people": len(ballots),
                "borda": borda,
                "orders": orders,
                "others": others,
                "comments": comments,
            }
        if not out["people"] and not others and not comments:
            return {"kind": "unanswered"}
        return out
