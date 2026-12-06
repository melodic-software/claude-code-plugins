"""Presence heartbeats, profile updates, and owner role/trust/removal actions."""

from __future__ import annotations

import collections
import math
import re

from session_lib.constants import (
    COLORS,
    HOST,
    MAX_NOTE,
    MAX_TABS,
    TAB_ID,
    TECH_COMFORT,
    DomainError,
)
from session_lib.runtime import facade
from session_lib.text import (
    _bad,
    _body,
    _bool,
    _choice,
    _ident,
    _person_name,
    _text,
    _visible,
)
from session_lib.validation import wire_error


def _person_identity(pid, person):
    return {
        "pid": pid,
        "name": person["name"],
        "role": person["role"],
        "trusted": person["trusted"],
    }


def _validate_heartbeat_body(body):
    body = _body(body)
    err = wire_error(body, "heartbeat")
    if err:
        m = re.match(r"\$\.(\w+)", err)
        raise _bad(m.group(1) if m else "body", err)
    for field in ("lastInput", "lastFocus"):
        if not math.isfinite(body.get(field, 0)):
            raise _bad(field, f"{field} must be a finite number of seconds.")
    tab = body.get("tab", "")
    if "tab" in body and not TAB_ID.fullmatch(tab):
        raise _bad("tab", "tab must name the tab: 1 to 32 letters, digits, - or _.")
    return body, tab


def _build_heartbeat_beat(body, old, shown, now):
    visible = body.get("visible", True)
    away = body.get("away") is True
    beat = {
        **shown,
        "seen": now,
        "visible": visible,
        "inputAt": now - body.get("lastInput", 0),
    }
    if not visible:
        beat["hiddenAt"] = (
            old.get("hiddenAt", now) if not old.get("visible", True) else now
        )
    if away:
        beat["awayAt"] = old.get("awayAt", now)
    if "lastFocus" in body:
        at = now - body["lastFocus"]
        if "focusAt" in old:
            if "focusId" not in body and "focusId" not in old:
                at = min(old["focusAt"], at)
            elif body.get("focusId") == old.get("focusId"):
                at = old["focusAt"]
        beat["focusAt"] = at
        if "focusId" in body:
            beat["focusId"] = body["focusId"]
    else:
        beat.update({k: old[k] for k in ("focusAt", "focusId") if k in old})
    return beat


class PeopleProfilesMixin:
    """Presence heartbeats, profile settings, and owner role/trust/removal controls."""

    def _check_heartbeat_throttle(self, pid, tab, state):
        old, shown, changed, now = state
        interval = facade.HEARTBEAT_INTERVAL
        route = f"heartbeat-change:{tab}" if changed else f"heartbeat:{tab}"
        last = self._last_write.get((pid, route), float("-inf"))
        if now - last < interval:
            if (
                not changed
                and old is not None
                and all(old[k] == v for k, v in shown.items())
            ):
                return route, last, True
            prev_last = self._last_write.get(
                (pid, f"heartbeat-prev:{tab}"), float("-inf")
            )
            if not changed or now - prev_last < interval:
                raise DomainError(
                    429, "slow-down", "Wait a moment before sending again."
                )
        return route, last, False

    def heartbeat(self, pid, body):
        """POST /api/heartbeat: update per-tab in-memory presence, allowed while ended."""
        body, tab = _validate_heartbeat_body(body)
        visible = body.get("visible", True)
        away = body.get("away") is True
        shown = {
            "q": _visible((body.get("q") or "")[:16]),
            "typing": body.get("typing") is True,
            "chatTyping": body.get("chatTyping") is True,
        }
        with self._lock:
            person = self._person(pid)
            now = self.now()
            offline_after = facade.OFFLINE_AFTER
            rec = self._presence.get(pid)
            was = (
                self._presence_entry(pid, rec, now)
                if rec and now - self._seen(rec) < offline_after
                else None
            )
            rec = self._presence.setdefault(
                pid, {"at": now, "tabs": collections.OrderedDict()}
            )
            old = rec["tabs"].get(tab)
            changed = old is not None and (
                old["visible"] != visible or (old.get("awayAt") is not None) != away
            )
            route, last, noop = self._check_heartbeat_throttle(
                pid, tab, (old, shown, changed, now)
            )
            if noop:
                return _person_identity(pid, person)
            recent = rec.setdefault("recent", collections.deque(maxlen=MAX_TABS))
            if len(recent) == MAX_TABS and now - recent[0] < facade.HEARTBEAT_INTERVAL:
                raise DomainError(
                    429, "slow-down", "Wait a moment before sending again."
                )
            beat = _build_heartbeat_beat(body, old or {}, shown, now)
            tabs = rec["tabs"]
            tabs.pop(tab, None)
            for t in [t for t, b in tabs.items() if now - b["seen"] >= offline_after]:
                tabs.pop(t)
            while len(tabs) >= MAX_TABS:
                tabs.popitem(last=False)
            tabs[tab] = beat
            if self._presence_entry(pid, rec, now) != was:
                self._presence_rev += 1
            if changed and last > float("-inf"):
                self._wrote(pid, f"heartbeat-prev:{tab}", last)
            self._wrote(pid, route, now)
            recent.append(now)
            if changed:
                self._wrote(pid, f"heartbeat:{tab}", now)
            return _person_identity(pid, person)

    def rename(self, pid, body):
        """POST /api/rename: rename self, or owner renames another pid."""
        name = _person_name(body)
        target = _ident(body, "pid", optional=True) or pid
        route, check = (
            ("rename", None) if target == pid else (f"rename:{target}", self._owner)
        )
        with self._write_as(pid, route, check=check) as st:
            if target not in st["people"]:
                raise DomainError(404, "not-found", "No such person.", field="pid")
            st["people"][target]["name"] = self._unique_name(name, target)
            return {"pid": target, "name": st["people"][target]["name"]}

    def set_color(self, pid, body):
        color = _choice(body, "color", COLORS)
        with self._write_as(pid, "color") as st:
            st["people"][pid]["color"] = color
            return {"color": color}

    def set_about_you(self, pid, body):
        comfort = _choice(body, "techComfort", TECH_COMFORT)
        note = _text(body, "note", limit=MAX_NOTE, optional=True)
        with self._write_as(pid, "about-you") as st:
            st["aboutYou"][pid] = {
                "techComfort": comfort,
                **({"note": note} if note else {}),
                "at": self.now(),
            }
            return {"techComfort": comfort}

    def _target_person(self, body, field="pid"):
        target = _ident(body, field)
        if target not in self.state["people"]:
            raise DomainError(404, "not-found", "No such person.", field=field)
        if target == HOST:
            raise _bad(field, "The owner's own role, trust and presence cannot change.")
        return target

    def set_role(self, pid, body):
        role = _choice(body, "role", ("leader", "guest"))
        with self._tx() as st:
            self._owner(pid)
            target = self._target_person(body)
            person = st["people"][target]
            if person["status"]["kind"] != "active":
                raise DomainError(
                    409,
                    "wrong-status",
                    "Restore or admit this person first.",
                    status=person["status"]["kind"],
                )
            if person["role"] != role:
                person["role"] = role
                note = (
                    "You are now a leader: you can lock answers, mark rounds ready and place proposals."
                    if role == "leader"
                    else "You are no longer a leader."
                )
                self._notify(target, "role", note, actor=pid)
            return {"role": role}

    def set_trust(self, pid, body):
        on = _bool(body, "on")
        with self._tx() as st:
            self._owner(pid)
            target = self._target_person(body)
            person = st["people"][target]
            if person["status"]["kind"] != "active" and on:
                raise DomainError(
                    409,
                    "wrong-status",
                    "Restore or admit this person first.",
                    status=person["status"]["kind"],
                )
            if person["trusted"] != on:
                person["trusted"] = on
                if on:
                    self._notify(target, "role", "The owner trusted you.", actor=pid)
            return {"trusted": on}

    def set_removed(self, pid, body):
        """POST /api/person/remove: remove or restore a guest, dropping watcher and live uploads."""
        on = _bool(body, "on")
        doomed = []
        with self._tx() as st:
            self._owner(pid)
            target = self._target_person(body)
            person = st["people"][target]
            if on or person["status"]["kind"] == "removed":
                self._drop_watcher(target)
            if on:
                person.update(
                    role="guest",
                    trusted=False,
                    status={"kind": "removed", "at": self.now(), "by": HOST},
                )
                self._presence.pop(target, None)
                doomed = self._end_uploads_of(target, self.now())
            else:
                person["status"] = {"kind": "active"}
            self._presence_rev += 1
        for f in doomed:
            self._discard(f)
        return {"removed": on}
