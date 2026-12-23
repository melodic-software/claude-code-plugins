"""Session lifecycle, transactional persistence, auth resolution, and throttling."""

from __future__ import annotations

import collections
import contextlib
import copy
import hmac
import json
import math
import os
import threading
import time
from pathlib import Path

from session_lib.constants import (
    COLORS,
    DEFAULT_SETTINGS,
    HOST,
    IDLE_AFTER,
    LAST_SCHEMA_VERSION,
    MAX_GOAL,
    MAX_NAME,
    MAX_TITLE,
    SEQ_KEYS,
    DomainError,
    Ids,
    _is_int,
)
from session_lib.inputs import _settings_patch
from session_lib.runtime import facade
from session_lib.text import _merged_error, _text, sha256
from session_lib.validation import document_error

_INIT_OPTION_KEYS = frozenset(
    {"clock", "ids", "validate_writes", "assets_dir", "plugin_version"}
)
_CREATE_OPTION_KEYS = frozenset(
    {
        "goal",
        "settings",
        "owner_name",
        "plugin_version",
        "clock",
        "ids",
        "validate_writes",
        "assets_dir",
        "owner_token",
    }
)
_LOAD_OPTION_KEYS = frozenset(
    {"plugin_version", "clock", "ids", "validate_writes", "assets_dir"}
)


def _check_options(caller: str, options: dict, allowed: frozenset[str]) -> None:
    extra = set(options) - allowed
    if extra:
        bad = sorted(extra)[0]
        raise TypeError(f"{caller}() got an unexpected keyword argument {bad!r}")


class SessionCoreMixin:
    """Lifecycle, atomic persistence, identity checks, throttling, and presence helpers."""

    def __init__(self, path, state, **options):
        _check_options("Session.__init__", options, _INIT_OPTION_KEYS)
        clock = options.get("clock", time.time)
        ids = options.get("ids")
        validate_writes = options.get("validate_writes", False)
        assets_dir = options.get("assets_dir")
        plugin_version = options.get("plugin_version", "")

        self.path = Path(path)
        self.state = state
        self.clock = clock
        self.ids = ids or Ids()
        self.validate_writes = validate_writes
        self.assets_dir = (
            Path(assets_dir) if assets_dir else self.path.parent / "assets"
        )
        self.plugin_version = plugin_version
        self._lock = threading.RLock()
        self._saved = json.dumps(state, ensure_ascii=False)
        self._presence = {}
        self._presence_rev = 0
        self._merged_into_owner = set()
        self._merged_pids = set()
        self._last_write = collections.OrderedDict()
        self._write_override = self._resolve_write_interval()
        self._joins = collections.OrderedDict()
        self._key_joins = {}
        self._reported = {}
        self._base_cache = self._guest_q_cache = None
        self._chat_touch, self._chat_touches = {}, 0
        self._undo = []
        self.uploads_dir = self.path.parent / "uploads"
        self._sending = set()
        self.on_owner_token = None
        self._pairing = None

    @classmethod
    def create(cls, path, *, title, **options):
        """Create a new session file at path (refused if it exists) -> (Session, owner token)."""
        _check_options("Session.create", options, _CREATE_OPTION_KEYS)
        goal = options.get("goal", "")
        settings = options.get("settings")
        owner_name = options.get("owner_name", "Host")
        plugin_version = options.get("plugin_version", "")
        clock = options.get("clock", time.time)
        ids = options.get("ids") or Ids()
        validate_writes = options.get("validate_writes", False)
        assets_dir = options.get("assets_dir")
        owner_token = options.get("owner_token")

        path = Path(path)
        if path.exists():
            raise FileExistsError(f"{path} already exists")
        now = float(clock())
        title = _text({"title": title}, "title", limit=MAX_TITLE)
        goal = _text({"goal": goal}, "goal", limit=MAX_GOAL, empty_ok=True)
        name = _text({"name": owner_name}, "name", limit=MAX_NAME)
        token = owner_token or ids.token(32)
        state = {
            "pluginVersion": plugin_version,
            "writtenBy": plugin_version,
            "rev": 0,
            "session": {
                "title": title,
                "goal": goal,
                "createdAt": now,
                "phase": {"kind": "live"},
                "share": {"url": ""},
                "guestKey": ids.token(9),
                # Off so a guest's ask and research answers are shared on arrival: waiting for the host's Share,
                # two of three people never found them (https://github.com/melodic-software/claude-code-plugins/pull/8412).
                "settings": _settings_patch(
                    {**copy.deepcopy(DEFAULT_SETTINGS), "reviewAnswers": False},
                    settings or {},
                ),
                "seq": dict.fromkeys(SEQ_KEYS, 0),
            },
            "people": {
                HOST: {
                    "pid": HOST,
                    "name": name,
                    "joinedAt": now,
                    "role": "owner",
                    "trusted": True,
                    "color": COLORS[0],
                    "status": {"kind": "active"},
                }
            },
            "credentials": {
                "owner": {"tokenHash": sha256(token), "rotatedAt": now},
                "secrets": {},
            },
            "rounds": [],
            "questions": [],
            "cards": {},
            "votes": {},
            "reactions": {},
            "locks": {},
            "suggestions": {},
            "suggestionVotes": {},
            "proposals": [],
            "chat": [],
            "requests": [],
            "results": {},
            "uploads": [],
            "annotations": [],
            "prefs": {},
            "notifications": {},
            "inboxSeen": {},
            "discussions": {},
            "discussionSeen": {},
            "mergeRequests": [],
            "aboutYou": {},
            "disagreements": {},
            "log": {"seq": 0, "events": [], "handled": []},
        }
        s = cls(
            path,
            state,
            clock=clock,
            ids=ids,
            validate_writes=validate_writes,
            assets_dir=assets_dir,
            plugin_version=plugin_version,
        )
        s._write_current()
        return s, token

    @classmethod
    def load(cls, path, **options):
        """Parse and validate state.json, refusing files older than LAST_SCHEMA_VERSION."""
        _check_options("Session.load", options, _LOAD_OPTION_KEYS)
        plugin_version = options.get("plugin_version", "")
        clock = options.get("clock", time.time)
        ids = options.get("ids")
        validate_writes = options.get("validate_writes", False)
        assets_dir = options.get("assets_dir")

        path = Path(path)
        raw = path.read_text(encoding="utf-8")
        try:
            doc = json.loads(raw)
        except ValueError as exc:
            raise DomainError(
                500, "state-invalid", f"{path.name} is not JSON: {exc}"
            ) from exc
        if not isinstance(doc, dict):
            raise DomainError(
                500, "state-invalid", f"{path.name} is not a JSON object."
            )
        version = doc.pop("schemaVersion", None)
        if _is_int(version) and version < LAST_SCHEMA_VERSION:
            raise DomainError(
                500,
                "state-too-old",
                f"{path.name} is at schemaVersion {version}, from before this build; it reads only "
                f"{LAST_SCHEMA_VERSION}. Start a new session, or restart it under the previous build first so it migrates to {LAST_SCHEMA_VERSION}.",
            )
        err = document_error(doc)
        if err:
            raise DomainError(500, "state-invalid", f"{path.name}: {err}")
        return cls(
            path,
            doc,
            clock=clock,
            ids=ids,
            validate_writes=validate_writes,
            assets_dir=assets_dir,
            plugin_version=plugin_version,
        )

    def _write_current(self):
        text = json.dumps(self.state, ensure_ascii=False, allow_nan=False)
        facade.write_private(self.path, text + "\n")
        self._saved = text

    @contextlib.contextmanager
    def _tx(self):
        """Commit state on success or restore the last saved snapshot on any exception."""
        with self._lock:
            try:
                yield self.state
                self._commit()
            except BaseException:
                self.state = json.loads(self._saved)
                raise

    def _mutate(self, change):
        """Apply change(state) as one transactional write."""
        with self._tx() as st:
            change(st)

    def _commit(self):
        st = self.state
        st["rev"] += 1
        if self.plugin_version:
            st["writtenBy"] = self.plugin_version
        try:
            text = json.dumps(st, ensure_ascii=False, allow_nan=False)
        except (TypeError, ValueError) as exc:
            raise DomainError(
                500, "state-invalid", f"Nothing was written: {exc}"
            ) from exc
        if self.validate_writes:
            err = document_error(st)
            if err:
                raise DomainError(500, "state-invalid", f"Nothing was written: {err}")
        elif HOST in st["credentials"]["secrets"].values():
            raise DomainError(
                500,
                "state-invalid",
                "Nothing was written: a session secret would name the owner.",
            )
        facade.write_private(self.path, text + "\n")
        self._saved = text

    def now(self):
        return float(self.clock())

    def _next(self, key):
        seq = self.state["session"]["seq"]
        seq[key] = seq.get(key, 0) + 1
        return f"{key}{seq[key]}"

    def resolve(self, *, secret=None, owner_token=None, watcher=None):
        """Resolve acting pid from X-Watcher-Key, X-Owner-Token, or X-Session-Secret."""
        with self._lock:
            creds = self.state["credentials"]
            if watcher:
                pid = creds.get("watchers", {}).get(sha256(watcher))
                if not pid:
                    raise DomainError(
                        401,
                        "unknown-session",
                        "This watcher key is no longer valid. Copy a new one from the session page.",
                    )
                self._person(pid)
                return pid
            if owner_token:
                h = sha256(owner_token)
                if hmac.compare_digest(
                    h, creds["owner"]["tokenHash"]
                ) or h in creds.get("devices", {}):
                    return HOST
                raise DomainError(
                    401, "unknown-session", "This owner link is no longer valid."
                )
            if secret:
                h = sha256(secret)
                pid = creds["secrets"].get(h)
                if pid:
                    self._person(pid)
                    return pid
                if h in self._merged_into_owner:
                    raise _merged_error()
            raise DomainError(401, "unknown-session", "Join the session again.")

    def check(self, pid):
        """Return pid while active and readable, else raise DomainError."""
        with self._lock:
            self._person(pid)
        return pid

    def _person(self, pid):
        person = self.state["people"].get(pid) if isinstance(pid, str) else None
        if person is None:
            if pid in self._merged_pids:
                raise _merged_error()
            raise DomainError(401, "unknown-session", "Join the session again.")
        if person["status"]["kind"] == "removed":
            raise DomainError(
                403, "removed", "The owner removed you from this session."
            )
        if person["status"]["kind"] == "waiting":
            sess = self.state["session"]
            raise DomainError(
                403,
                "waiting",
                "The host has not let you in yet.",
                title=sess["title"],
                intro=sess.get("intro", ""),
            )
        return person

    def _ended(self):
        return self.state["session"]["phase"]["kind"] == "ended"

    def _writer(self, pid):
        """Return active person allowed to write (only owner may write while ended)."""
        person = self._person(pid)
        if self._ended() and pid != HOST:
            raise DomainError(403, "ended", "This session has ended.")
        return person

    def _moderator(self, pid):
        person = self._writer(pid)
        if person["role"] not in ("owner", "leader"):
            raise DomainError(
                403, "moderator-only", "Only the owner or a leader can do that."
            )
        return person

    def _owner(self, pid):
        person = self._writer(pid)
        if pid != HOST:
            raise DomainError(403, "owner-only", "Only the owner can do that.")
        return person

    def _active(self, pid):
        p = self.state["people"].get(pid)
        return p is not None and p["status"]["kind"] == "active"

    @staticmethod
    def _resolve_write_interval():
        """Read the test-only SHARED_TEST_WRITE_INTERVAL once, at construction.

        A value that is not a finite, non-negative number falls back to
        facade.WRITE_INTERVAL, so a stray or malformed variable cannot turn
        writes into errors.
        """
        raw = os.environ.get("SHARED_TEST_WRITE_INTERVAL", "")
        if raw == "":
            return None
        try:
            value = float(raw)
        except ValueError:
            return None
        if not math.isfinite(value) or value < 0:
            return None
        return value

    def _write_interval(self):
        if self._write_override is not None:
            return self._write_override
        return facade.WRITE_INTERVAL

    def _throttle(self, pid, route, now, interval=None):
        limit = self._write_interval() if interval is None else interval
        if now - self._last_write.get((pid, route), float("-inf")) < limit:
            raise DomainError(429, "slow-down", "Wait a moment before sending again.")

    def _wrote(self, pid, route, now):
        """Record an accepted write and evict entries older than throttle windows."""
        key = (pid, route)
        keep = max(facade.WRITE_INTERVAL, facade.HEARTBEAT_INTERVAL)
        with self._lock:
            self._last_write.pop(key, None)
            self._last_write[key] = now
            while self._last_write:
                first = next(iter(self._last_write.values()))
                if now - first < keep:
                    break
                self._last_write.popitem(last=False)

    @contextlib.contextmanager
    def _write_as(self, pid, route, *, check=None):
        """Run one throttled transactional write for pid on route."""
        now = self.now()
        with self._tx() as st:
            (check or self._writer)(pid)
            self._throttle(pid, route, now)
            yield st
        self._wrote(pid, route, now)

    @staticmethod
    def _seen(v):
        """Return the latest heartbeat timestamp across tabs, or join time if none."""
        return next(reversed(v["tabs"].values()))["seen"] if v["tabs"] else v["at"]

    def _present(self):
        now = self.now()
        offline_after = facade.OFFLINE_AFTER
        return {
            p
            for p, v in self._presence.items()
            if now - self._seen(v) < offline_after and self._active(p)
        }

    @staticmethod
    def _away_since(v, now):
        """Return timestamp when a present person went away, or None while active."""
        since = []
        if v.get("awayAt") is not None:
            since.append(v["awayAt"])
        if not v.get("visible", True):
            since.append(v.get("hiddenAt", v["seen"]))
        input_at = v.get("inputAt", v["seen"])
        if now - input_at >= IDLE_AFTER:
            since.append(input_at + IDLE_AFTER)
        return min(since) if since else None
