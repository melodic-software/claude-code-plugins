"""Inbox items, notifications, mention tokenization, and event logging."""

from __future__ import annotations

from typing import Any

from session_lib.constants import (
    HOST,
    INBOX_STATUS,
    MAX_MENTIONS,
    MAX_TEXT,
    MENTION,
    DomainError,
)
from session_lib.runtime import facade
from session_lib.text import _flat, _where, clip, iso, one_line, tokenize


class NotificationsMixin:
    """Inbox generation, notification rollups, mentions, and event log emission."""

    def _seen_now(self, pid, key):
        item = next((i for i in self._inbox(pid) if i["key"] == key), None)
        if item:
            self.state["inboxSeen"].setdefault(pid, {})[key] = item["status"]

    def _unseen(self, pid, key):
        """Clear pid's read mark for key so a returning inbox item reads as unread."""
        seen = self.state["inboxSeen"].get(pid)
        if seen and seen.pop(key, None) is not None and not seen:
            self.state["inboxSeen"].pop(pid)

    def _owner_waiting_items(self):
        st = self.state
        return [
            *(
                {
                    "key": "run:" + r["id"],
                    "kind": "run",
                    "id": r["id"],
                    **_where(r),
                    "by": r["pid"],
                    "at": r["at"],
                }
                for r in st["requests"]
                if r["runner"] == "host"
                and r["status"]["kind"] == "pending"
                and r["pid"] != HOST
                and self._active(r["pid"])
            ),
            *(
                {
                    "key": "share:" + x["id"],
                    "kind": "share",
                    "id": x["id"],
                    **_where(x),
                    **({"by": x["by"]["pid"]} if "pid" in x["by"] else {}),
                    "at": x["at"],
                }
                for x in _flat(st["results"])
                if self._held(x) and self._from_active(x)
            ),
            *(
                {
                    "key": "fail:" + r["id"],
                    "kind": "fail",
                    "id": r["id"],
                    **_where(r),
                    "by": r["pid"],
                    "at": r["status"]["at"],
                }
                for r in st["requests"]
                if r["runner"] == "host"
                and r["pid"] != HOST
                and self._active(r["pid"])
                and self._claude_failed(r)
            ),
            *(
                {
                    "key": "report:" + f,
                    "kind": "report",
                    "id": f,
                    "by": rep["by"],
                    "at": max([rep["ts"], *(a["ts"] for a in rep.get("adds", []))]),
                }
                for f, rep in st.get("reports", {}).items()
                if rep["status"] == "open" and "asked" not in rep
            ),
            *(
                {
                    "key": "merge:" + m["id"],
                    "kind": "merge",
                    "id": m["id"],
                    "by": m["from"],
                    "at": m["at"],
                }
                for m in st["mergeRequests"]
                if m["status"]["kind"] == "pending"
            ),
            *(
                {
                    "key": "join:" + v["pid"],
                    "kind": "join",
                    "id": v["pid"],
                    "by": v["pid"],
                    "at": v["status"]["at"],
                }
                for v in st["people"].values()
                if v["status"]["kind"] == "waiting"
            ),
            *(
                {
                    "key": "people:" + p["id"],
                    "kind": "people",
                    "id": p["id"],
                    "by": p.get("from", p.get("pid")),
                    "at": p["at"],
                }
                for p in self._open_claude_proposals()
            ),
            *self._reopen_items(),
        ]

    def _inbox(self, pid):
        """Build pid's Inbox: own requests plus owner waiting queues, with unread flags."""
        st = self.state
        results = {r["id"]: r for r in _flat(st["results"])}
        seen = st["inboxSeen"].get(pid, {})
        out = []
        for r in st["requests"]:
            if r["pid"] != pid:
                continue
            kind = r["status"]["kind"]
            item = {
                "key": r["id"],
                "group": "mine",
                "kind": "request",
                "id": r["id"],
                **_where(r),
                "at": r["at"],
            }
            item["changed"] = r["status"].get("at", r["status"].get("since", r["at"]))
            if kind == "done":
                res = results.get(r["status"]["result"])
                visible = res is not None and self._result_seen_by(res, pid)
                status = (
                    "unshared"
                    if not visible
                    else "answered"
                    if pid == HOST or not res["published"]
                    else "shared"
                )
                if visible:
                    item["result"] = res["id"]
            else:
                status = INBOX_STATUS[kind]
                if kind == "failed":
                    item["reason"] = r["status"]["reason"]
            out.append({**item, "status": status})
        if pid == HOST:
            out += [
                {**w, "group": "waiting", "changed": w["at"], "status": "open"}
                for w in self._owner_waiting_items()
            ]
        for i in out:
            i["unread"] = seen.get(i["key"]) != i["status"]
        return out

    def _reopen_items(self):
        """Return owner reopen inbox items for locked decisions with active late disagreements."""
        out = []
        reopened = self._reopened_by_question()
        for qid in self.state["locks"]:
            acts = reopened.get(qid)
            if acts:
                card = self._locked_card(qid)
                holding = {
                    d["pid"]
                    for d in self.state.get("disagreements", {}).get(qid, [])
                    if d["card"] == card
                }
                held = [e for _, e in acts if e["by"] in holding] or [acts[-1][1]]
                out.append(
                    {
                        "key": f"reopen:{qid}:{acts[-1][1].get('seq', acts[-1][0])}",
                        "kind": "reopen",
                        "id": qid,
                        "qid": qid,
                        "by": held[-1]["by"],
                        "at": held[-1]["at"],
                        "n": len(held),
                        "card": card,
                    }
                )
        return out

    @staticmethod
    def _claude_failed(r):
        """Return True for a host request that Claude failed (not cancelled by owner)."""
        return r["status"]["kind"] == "failed" and not r["status"]["cancelled"]

    def _moderator_pids(self):
        return [
            p
            for p, v in self.state["people"].items()
            if v["role"] in ("owner", "leader") and v["status"]["kind"] == "active"
        ]

    def _notify(self, pid, kind, title, **options):
        """Add or update a rolled-up notification for pid unless actor, inactive, or muted."""
        actor = options.pop("actor", None)
        rollup = options.pop("rollup", None)
        window = options.pop("window", None)
        st = self.state
        if pid == actor or not self._active(pid):
            return None
        muted = st["prefs"].get(pid, {}).get("mute", {}).get("value", [])
        if kind in muted:
            return None
        now = self.now()
        lst = st["notifications"].setdefault(pid, [])
        extra = {k: v for k, v in options.items() if v not in (None, "")}
        if rollup:
            old = next(
                (n for n in reversed(lst) if n.get("rollup", {}).get("key") == rollup),
                None,
            )
            if old and (
                now - old["rollup"]["since"] < window if window else not old["read"]
            ):
                old.update(title=title, at=now, read=False, **extra)
                old["rollup"]["n"] += 1
                lst.remove(old)
                lst.append(old)
                return old
        note = {
            "id": self._next("N"),
            "kind": kind,
            "title": title,
            "at": now,
            "read": False,
            **extra,
        }
        if rollup:
            note["rollup"] = {"key": rollup, "since": now, "n": 1}
        lst.append(note)
        del lst[: -facade.NOTIFY_CAP]
        return note

    def _next_rollup_count(self, pid, key):
        """Return the count pid's unread rollup for key reaches with one more item."""
        old = next(
            (
                n
                for n in reversed(self.state["notifications"].get(pid, []))
                if n.get("rollup", {}).get("key") == key and not n["read"]
            ),
            None,
        )
        return old["rollup"]["n"] + 1 if old else 1

    def _queue_note(self, pids, actor):
        """Update each moderator's rolled-up unread queue notification."""
        for p in pids:
            k = self._next_rollup_count(p, "queue")
            self._notify(
                p,
                "queue",
                f"{k} new item{'' if k == 1 else 's'} in the queue.",
                actor=actor,
                rollup="queue",
            )

    def _tokenize(self, by, text, field="text", limit=MAX_TEXT):
        """Convert @Name mentions by `by` into <@pid> tokens unless names are hidden."""
        if not text:
            return text
        names = (
            []
            if self._names_hidden_from(by)
            else [
                (v["name"], p)
                for p, v in self.state["people"].items()
                if self._active(p)
            ]
        )
        out = tokenize(text, names)
        if len(out) > limit:
            raise DomainError(
                400,
                "too-long",
                f"{field} allows at most {limit} characters; each mention takes more of them than its name.",
                field=field,
                max=limit,
            )
        return out

    def _plain(self, text, full):
        """Render <@pid> tokens as @Name or @someone."""
        people = self.state["people"]
        return MENTION.sub(
            lambda m: (
                "@"
                + (
                    people[m.group(1)]["name"]
                    if full and m.group(1) in people
                    else "someone"
                )
            ),
            text,
        )

    def _plain_all(self, obj, full):
        if isinstance(obj, str):
            return self._plain(obj, full)
        if isinstance(obj, dict):
            return {k: self._plain_all(v, full) for k, v in obj.items()}
        if isinstance(obj, list):
            return [self._plain_all(v, full) for v in obj]
        return obj

    def _mentioned(self, text, actor):
        """Return up to MAX_MENTIONS active pids mentioned in text, excluding actor."""
        out = []
        for p in MENTION.findall(str(text or "")):
            if p != actor and self._active(p) and p not in out:
                out.append(p)
        return out[:MAX_MENTIONS]

    def _notify_mentions(self, text: str, actor: Any, where: Any, **ref: Any) -> None:
        before = ref.pop("before", "")
        skip = ref.pop("skip", ())
        old = set(self._mentioned(before, actor))
        for p in self._mentioned(text, actor):
            if p not in old and p not in skip:
                self._notify(
                    p,
                    "mention",
                    f"mentioned you {where}.",
                    actor=actor,
                    by=actor,
                    body=clip(one_line(text), 160),
                    **ref,
                )

    def _event(self, kind, **fields):
        log = self.state["log"]
        log["seq"] += 1
        ev = {
            "seq": log["seq"],
            "at": iso(self.now()),
            "kind": kind,
            **self._plain_all(fields, self.state["session"]["settings"]["digestNames"]),
        }
        log["events"].append(ev)
        return ev
