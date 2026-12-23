"""User preferences, inbox/notification reads, session settings, links, and pairing."""

from __future__ import annotations

import copy
import hmac
import re
import secrets

from session_lib.constants import (
    BROWSERS,
    DEVICES,
    INBOX_MARKS,
    MAX_GOAL,
    MAX_INBOX_READ,
    MAX_INTRO,
    MAX_TITLE,
    PAIR_ALPHABET,
    PAIR_LENGTH,
    PAIR_MISSES,
    PAIR_SECONDS,
    PREFS,
    DomainError,
)
from session_lib.inputs import _settings_patch, prototype_tiers
from session_lib.runtime import facade
from session_lib.text import (
    _bad,
    _body,
    _bool,
    _choice,
    _text,
    sha256,
)


class AdminMixin:
    """Preferences, read state, session settings/metadata, link rotation, and pairing."""

    def set_prefs(self, pid, body):
        """POST /api/prefs: set or clear validated user preferences (allowed while ended)."""
        patch = _body(body).get("set")
        if not isinstance(patch, dict) or not patch:
            raise _bad("set", "Send set: {key: value}.")
        bad = sorted(
            str(k)[:40]
            for k, v in patch.items()
            if k not in PREFS or not (v is None or PREFS[k](v))
        )
        if bad:
            raise _bad("set", f"Unknown key or bad value: {', '.join(bad[:10])}.")
        now = self.now()
        with self._write_as(pid, "prefs", check=self._person) as st:
            mine = st["prefs"].setdefault(pid, {})
            for k, v in patch.items():
                if v is None:
                    mine.pop(k, None)
                else:
                    mine[k] = {"value": v, "at": now}
            if not mine:
                st["prefs"].pop(pid)
            return {
                "prefs": {k: copy.deepcopy(v["value"]) for k, v in mine.items()},
                "at": now,
            }

    def read_notifications(self, pid, body):
        """POST /api/notifications/read: mark specific or all notifications read."""
        body = _body(body)
        everything = body.get("all") is True
        ids = body.get("ids")
        if not everything and not (
            isinstance(ids, list) and ids and all(isinstance(i, str) for i in ids)
        ):
            raise _bad("ids", "Send ids: [...] or all: true.")
        want = None if everything else set(ids[: facade.NOTIFY_CAP])
        with self._write_as(pid, "notifications-read", check=self._person) as st:
            n = 0
            for note in st["notifications"].get(pid, []):
                if not note["read"] and (want is None or note["id"] in want):
                    note["read"] = True
                    n += 1
            return {"read": n}

    def read_inbox(self, pid, body):
        """POST /api/inbox/read: record seen statuses for pid's inbox items."""
        keys, saw = _body(body).get("keys"), body.get("saw", {})
        if not (
            isinstance(keys, list)
            and 0 < len(keys) <= MAX_INBOX_READ
            and all(isinstance(k, str) for k in keys)
        ):
            raise _bad("keys", f"Send keys: 1 to {MAX_INBOX_READ} Inbox item keys.")
        if not (
            isinstance(saw, dict)
            and len(saw) <= MAX_INBOX_READ
            and all(v in INBOX_MARKS for v in saw.values())
        ):
            raise _bad("saw", "saw maps an Inbox key to the status the page showed.")
        with self._lock:
            self._person(pid)
            self._throttle(pid, "inbox-read", self.now())
            items = {i["key"]: i["status"] for i in self._inbox(pid)}
            seen = self.state["inboxSeen"].get(pid, {})
            if not any(
                k in items and seen.get(k) != saw.get(k, items[k]) for k in keys
            ):
                return {"read": 0}
        with self._write_as(pid, "inbox-read", check=self._person) as st:
            items = {i["key"]: i["status"] for i in self._inbox(pid)}
            seen = {k: v for k, v in st["inboxSeen"].get(pid, {}).items() if k in items}
            n = 0
            for k in keys:
                if k in items and seen.get(k) != saw.get(k, items[k]):
                    seen[k] = saw.get(k, items[k])
                    n += 1
            if seen:
                st["inboxSeen"][pid] = seen
            else:
                st["inboxSeen"].pop(pid, None)
            return {"read": n}

    def update_settings(self, pid, body):
        """POST /api/session/settings: apply partial settings patch and stop lives if tier turns off."""
        _body(body)
        with self._tx() as st:
            self._owner(pid)
            was_live = "live" in prototype_tiers(st["session"]["settings"])
            _settings_patch(st["session"]["settings"], body)
            if was_live and "live" not in prototype_tiers(st["session"]["settings"]):
                self._end_lives("tier-off")
            return {"settings": copy.deepcopy(st["session"]["settings"])}

    def set_title(self, pid, body):
        title = _text(body, "title", limit=MAX_TITLE)
        with self._tx() as st:
            self._owner(pid)
            st["session"]["title"] = title
            return {"title": title}

    def set_goal(self, pid, body):
        goal = _text(body, "goal", limit=MAX_GOAL, empty_ok=True)
        with self._tx() as st:
            self._owner(pid)
            st["session"]["goal"] = goal
            return {"goal": goal}

    def set_intro(self, pid, body):
        """POST /api/session/intro: owner edits or clears session intro text."""
        intro = _text(body, "intro", limit=MAX_INTRO, empty_ok=True)
        with self._tx():
            self._owner(pid)
            return self._put_intro(intro)

    def _put_intro(self, intro):
        if intro:
            self.state["session"]["intro"] = intro
        else:
            self.state["session"].pop("intro", None)
        return {"intro": intro}

    def end_session(self, pid, body):
        """POST /api/session/end: end or reopen the session."""
        on = _bool(body, "on")
        with self._tx() as st:
            self._owner(pid)
            if on == self._ended():
                raise DomainError(
                    409,
                    "wrong-status",
                    "The session is already " + ("ended." if on else "live."),
                    status=st["session"]["phase"]["kind"],
                )
            later = [
                {"id": p["id"], "text": p["text"], "reason": p["status"]["reason"]}
                for p in st["proposals"]
                if p["status"]["kind"] == "later" and self._active(p["pid"])
            ]
            if on:
                st["session"]["phase"] = {"kind": "ended", "at": self.now()}
                st["credentials"].pop("devices", None)
                self._pairing = None
                self._end_lives("session-ended")
                self._event("session-ended", later=later)
            else:
                st["session"]["phase"] = {"kind": "live"}
            return {"later": len(later)}

    def rotate_guest_link(self, pid, body):
        """POST /api/link/guest: rotate guest invite key."""
        _body(body)
        with self._tx() as st:
            self._owner(pid)
            st["session"]["guestKey"] = self.ids.token(9)
            return {"guestKey": st["session"]["guestKey"]}

    def rotate_owner_link(self, pid, body):
        """POST /api/link/owner: rotate owner token and sign out paired devices."""
        _body(body)
        with self._tx() as st:
            self._owner(pid)
            token = self.ids.token(32)
            at = self.now()
            if self.on_owner_token is not None:
                self.on_owner_token(token, at)
            st["credentials"]["owner"] = {"tokenHash": sha256(token), "rotatedAt": at}
            st["credentials"].pop("devices", None)
            self._pairing = None
            return {"token": token}

    def pair_device(self, pid, body):
        """POST /api/owner/pair: generate a short-lived one-time pairing code."""
        _body(body)
        now = self.now()
        with self._lock:
            self._owner(pid)
            self._throttle(pid, "pair", now)
            max_devices = facade.MAX_DEVICES
            if len(self.state["credentials"].get("devices", {})) >= max_devices:
                raise DomainError(
                    409,
                    "devices-full",
                    f"{max_devices} other devices are signed in. Sign one out first.",
                    max=max_devices,
                )
            code = "".join(secrets.choice(PAIR_ALPHABET) for _ in range(PAIR_LENGTH))
            self._pairing = {
                "hash": sha256(code),
                "until": now + PAIR_SECONDS,
                "misses": {},
            }
        self._wrote(pid, "pair", now)
        return {"code": code, "expiresIn": PAIR_SECONDS}

    def redeem_pairing(self, _pid, body, *, address=""):
        """POST /api/owner/pair/redeem: exchange pairing code for a paired owner device token."""
        body = _body(body)
        code = (
            re.sub(r"[^0-9A-Z]", "", body["code"].upper())
            if isinstance(body.get("code"), str)
            else ""
        )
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
        with self._tx() as st:
            self._throttle(address, "pair-redeem", now)
            self._wrote(address, "pair-redeem", now)
            p = self._pairing
            if p is not None and now >= p["until"]:
                p = self._pairing = None
            if (
                p is None
                or p["misses"].get(address, 0) >= PAIR_MISSES
                or not hmac.compare_digest(sha256(code), p["hash"])
            ):
                if p is not None and p["misses"].get(address, 0) < PAIR_MISSES:
                    p["misses"][address] = p["misses"].get(address, 0) + 1
                raise DomainError(
                    403,
                    "bad-pair-code",
                    "That code is wrong or has expired. Ask the host for a new one.",
                )
            self._pairing = None
            token, did = self.ids.token(32), self.ids.token(6)
            hint = {k: v for k, v in (("device", device), ("browser", browser)) if v}
            st["credentials"].setdefault("devices", {})[sha256(token)] = {
                "id": did,
                "at": now,
                **hint,
            }
            return {"token": token, "id": did}

    def revoke_device(self, pid, body):
        """POST /api/owner/devices/revoke: sign out one paired owner device."""
        did = _body(body).get("id")
        with self._write_as(pid, "device-revoke", check=self._owner) as st:
            devices = st["credentials"].get("devices", {})
            h = next((h for h, d in devices.items() if d["id"] == did), None)
            if h is None:
                raise DomainError(404, "not-found", "That device is not signed in.")
            devices.pop(h)
            return {"id": did}
