"""People join, admission queue, name disambiguation, and room eviction."""

from __future__ import annotations

import collections
import hmac
import re

from session_lib.constants import (
    BROWSERS,
    COLORS,
    DEVICES,
    HOST,
    MAX_NAME,
    MAX_WAITING,
    DomainError,
)
from session_lib.runtime import facade
from session_lib.text import (
    _body,
    _choice,
    _name_key,
    _person_name,
    iso,
    sha256,
)


class PeopleMixin:
    """Guest joining, admission queue, unique names, and idle-participant eviction."""

    def _check_join_limits(self, st, key, address, now):
        if self._ended():
            raise DomainError(403, "ended", "This session has ended.")
        guest_key = st["session"]["guestKey"]
        try:
            sent = key.encode()
        except UnicodeEncodeError:
            sent = None
        if guest_key and (
            sent is None or not hmac.compare_digest(sent, guest_key.encode())
        ):
            raise DomainError(
                403,
                "bad-guest-key",
                "This invite link is no longer valid; ask the host for the new one.",
            )
        self._prune_joins(now)
        window = (guest_key, address)
        recent = [
            t for t in self._joins.get(window, []) if now - t < facade.JOIN_WINDOW
        ]
        if len(recent) >= facade.JOINS_PER_WINDOW:
            raise DomainError(
                429, "join-rate", "Too many joins from here; wait a minute."
            )
        by_key = [
            t
            for t in self._key_joins.get(guest_key, [])
            if now - t < facade.JOIN_KEY_WINDOW
        ]
        if len(by_key) >= facade.JOINS_PER_KEY:
            raise DomainError(
                429,
                "join-rate",
                "Too many people joined through this link just now; wait a few minutes, or ask the host for a new link.",
            )
        waiting = st["session"]["settings"].get("approveJoins", False)
        if (
            waiting
            and sum(
                1 for p in st["people"].values() if p["status"]["kind"] == "waiting"
            )
            >= MAX_WAITING
        ):
            raise DomainError(
                503,
                "waiting-full",
                f"{MAX_WAITING} people are already waiting to join. Ask the host to let them in, then try again.",
            )
        return guest_key, window, recent, by_key, waiting

    def _find_returning_match(self, st, name, here, waiting):
        if waiting or not name or st["session"]["settings"]["names"] != "full":
            return None
        target_key = _name_key(name)
        return next(
            (
                {"pid": p, "name": v["name"]}
                for p, v in st["people"].items()
                if p != HOST
                and p not in here
                and v["status"]["kind"] == "active"
                and _name_key(v["name"]) == target_key
            ),
            None,
        )

    def join(self, pid, body, *, address=""):
        """POST /api/join: HOST updates owner name; guests receive a secret and pid."""
        body = _body(body)
        name = _person_name(body, empty_ok=True)
        key = body.get("key") if isinstance(body.get("key"), str) else ""
        device = _choice(body, "device", DEVICES, optional=True)
        raw_browser = body.get("browser")
        browser = (
            None
            if raw_browser is None
            else raw_browser
            if raw_browser in BROWSERS
            else "other"
        )
        now = self.now()
        if pid == HOST:
            with self._tx() as st:
                host = st["people"][HOST]
                if name and name != host["name"]:
                    host["name"] = self._unique_name(name, HOST)
                return {"pid": HOST, "name": host["name"]}
        with self._tx() as st:
            guest_key, window, recent, by_key, waiting = self._check_join_limits(
                st, key, address, now
            )
            self._make_room()
            new = self.ids.token(9)
            while new in st["people"] or new == HOST:
                new = self.ids.token(9)
            secret = self.ids.token(32)
            here = self._present()
            was = self._find_returning_match(st, name, here, waiting)
            final = self._unique_name(name or self._guest_name(), new)
            hint = {k: v for k, v in (("device", device), ("browser", browser)) if v}
            st["people"][new] = {
                "pid": new,
                "name": final,
                "joinedAt": now,
                "role": "guest",
                "trusted": False,
                "color": self._free_color(),
                "status": {"kind": "waiting", "at": now, **hint}
                if waiting
                else {"kind": "active"},
            }
            st["credentials"]["secrets"][sha256(secret)] = new
            same = self._same_name(name, new, here)
            if waiting or same:
                names = st["session"]["settings"]["digestNames"]
                self._event(
                    "person-joined",
                    person=new,
                    waiting=bool(waiting),
                    **hint,
                    **({"name": final} if names else {}),
                    sameName=[
                        {k: v for k, v in m.items() if names or k != "name"}
                        for m in same
                    ],
                )
        with self._lock:
            self._joins.pop(window, None)
            self._joins[window] = [*recent, now]
            self._key_joins[guest_key] = [*by_key, now]
            if device:
                self._presence[new] = {
                    "at": now,
                    "device": device,
                    "tabs": collections.OrderedDict(),
                }
                self._presence_rev += 1
        return {
            "pid": new,
            "secret": secret,
            "name": final,
            **({"was": was} if was else {}),
            **({"waiting": True} if waiting else {}),
        }

    def act_on_join(self, pid, body):
        """POST /api/join/act: owner admits or declines a waiting guest."""
        action = _choice(body, "action", ("admit", "decline"))
        doomed = []
        with self._tx() as st:
            self._owner(pid)
            target = self._target_person(body)
            person = st["people"][target]
            if person["status"]["kind"] != "waiting":
                raise DomainError(
                    409,
                    "wrong-status",
                    "This person is not waiting to join.",
                    status=person["status"]["kind"],
                )
            if action == "admit":
                self._admit(target)
            else:
                person["status"] = {"kind": "removed", "at": self.now(), "by": HOST}
                self._drop_watcher(target)
                doomed = self._end_uploads_of(target, self.now())
                self._presence_rev += 1
        for f in doomed:
            self._discard(f)
        return {"pid": target, "status": person["status"]["kind"]}

    def _admit(self, target):
        self.state["people"][target]["status"] = {"kind": "active"}
        self._presence_rev += 1

    def _prune_joins(self, now):
        """Evict join-rate records whose rate windows have expired."""
        join_window = facade.JOIN_WINDOW
        key_window = facade.JOIN_KEY_WINDOW
        while self._joins:
            if now - next(iter(self._joins.values()))[-1] < join_window:
                break
            self._joins.popitem(last=False)
        for key in [
            k for k, times in self._key_joins.items() if now - times[-1] >= key_window
        ]:
            self._key_joins.pop(key)

    def _same_name(self, name, new, here):
        """Return absent active guests sharing name (ignoring numeric disambiguation suffix)."""
        if not name:
            return []
        key = _name_key(name)

        def same(n):
            norm = _name_key(n)
            return key in (norm, re.sub(r" [0-9]+\Z", "", norm))

        out = []
        for p, v in self.state["people"].items():
            if (
                p not in (HOST, new)
                and p not in here
                and self._active(p)
                and same(v["name"])
            ):
                seen = self._presence.get(p)
                out.append(
                    {
                        "pid": p,
                        "name": v["name"],
                        **(
                            {"device": seen["device"]}
                            if seen and seen.get("device")
                            else {}
                        ),
                        **({"lastSeen": iso(self._seen(seen))} if seen else {}),
                    }
                )
        return out

    def _names_hidden_from(self, pid):
        """Return True when initials/someone mode hides names from pid."""
        role = self.state["people"].get(pid, {}).get("role")
        return self.state["session"]["settings"]["names"] != "full" and role not in (
            "owner",
            "leader",
        )

    def _unique_name(self, name, pid):
        """Disambiguate duplicate names with ' 2', ' 3', ... when full names are visible."""
        if self.state["session"]["settings"]["names"] != "full" and pid != HOST:
            return name
        taken = {
            _name_key(v["name"]) for p, v in self.state["people"].items() if p != pid
        }
        out, n = name, 2
        while _name_key(out) in taken:
            suffix = f" {n}"
            out, n = name[: MAX_NAME - len(suffix)] + suffix, n + 1
        return out

    def _guest_name(self):
        """Assign 'Guest N' for nameless joins without leaking typed names when hidden."""
        n = sum(1 for p in self.state["people"] if p != HOST) + 1
        if self.state["session"]["settings"]["names"] != "full":
            return f"Guest {n}"
        taken = {_name_key(v["name"]) for v in self.state["people"].values()}
        while f"guest {n}" in taken:
            n += 1
        return f"Guest {n}"

    def _free_color(self):
        used = [
            v["color"]
            for v in self.state["people"].values()
            if v["status"]["kind"] == "active"
        ]
        free = [c for c in COLORS if c not in used]
        return free[0] if free else min(COLORS, key=used.count)

    def _holds_content(self, pid):
        st = self.state
        p = st["people"][pid]
        if (
            pid == HOST
            or p["role"] != "guest"
            or p["trusted"]
            or p["status"]["kind"] == "waiting"
            or pid in self._present()
        ):
            return True
        if any(
            c["kind"] == "person" and c["pid"] == pid
            for cards in st["cards"].values()
            for c in cards
        ):
            return True
        if any(
            pid in by
            for by in [
                *st["votes"].values(),
                *st.get("backs", {}).values(),
                *st.get("passes", {}).values(),
            ]
        ):
            return True
        if any(pid in q.get("for", ()) for q in st["questions"]):
            return True
        records = [
            *st["proposals"],
            *st["chat"],
            *st["requests"],
            *st["annotations"],
            *st["uploads"],
        ]
        records += [s for lst in st["suggestions"].values() for s in lst]
        records += [c for lst in st["discussions"].values() for c in lst]
        records += [d for lst in st.get("disagreements", {}).values() for d in lst]
        records += [t for lst in st.get("cleared", {}).values() for t in lst]
        return any(r["pid"] == pid for r in records) or any(
            r["by"] == pid for r in st.get("reports", {}).values()
        )

    def _make_room(self):
        st = self.state
        if len(st["people"]) < facade.MAX_PEOPLE:
            return
        idle = [p for p in st["people"] if not self._holds_content(p)]
        if not idle:
            raise DomainError(503, "full", "This session is full.")
        gone = min(
            idle,
            key=lambda p: (
                self._seen(self._presence[p])
                if p in self._presence
                else st["people"][p]["joinedAt"],
                p,
            ),
        )
        self._forget(gone)

    def _forget(self, pid):
        st = self.state
        st["people"].pop(pid)
        for key in (
            st["prefs"],
            st["notifications"],
            st["aboutYou"],
            st["discussionSeen"],
        ):
            key.pop(pid, None)
        for h in [h for h, p in st["credentials"]["secrets"].items() if p == pid]:
            st["credentials"]["secrets"].pop(h)
        self._drop_watcher(pid)
        self._presence.pop(pid, None)
        for key in [k for k in self._last_write if k[0] == pid]:
            self._last_write.pop(key)
