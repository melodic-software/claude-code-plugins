"""Claude apply dispatcher, asset/live/result ops, owner token sync, and event delivery."""

from __future__ import annotations

import contextlib
import copy
import hashlib
import hmac
import json
import re
import secrets

from session_lib.constants import (
    ASSET_KINDS,
    ASSET_MAX,
    COMMIT,
    HOST,
    MAX_GOAL,
    MAX_INTRO,
    MAX_LIVES,
    MAX_NOTE,
    MAX_TITLE,
    PORTS_FILE,
    REPO,
    DomainError,
)
from session_lib.inputs import _settings_patch
from session_lib.media import _asset_source, _asset_type
from session_lib.runtime import facade, liveserve, replace_into
from session_lib.text import _bad, _on, _text, sha256
from session_lib.validation import _live_folder, ops_error


class OpsMixin:
    """Atomic apply dispatcher, content/live ops, owner token sync, and event log delivery."""

    def apply(self, doc):
        """Apply Claude's ops atomically after validating against ops.schema.json."""
        err = ops_error(doc)
        if err:
            m = re.match(r"\$\.ops\[(\d+)\]", err)
            at = {"op": int(m.group(1))} if m else {}
            long = re.search(
                r"\$\.ops\[\d+\]\.([^\s:;()]+): allows at most (\d+) characters", err
            )
            if long:
                raise DomainError(
                    400,
                    "too-long",
                    err,
                    field=long.group(1),
                    max=int(long.group(2)),
                    **at,
                )
            raise DomainError(400, "bad-field", err, field="ops", **at)
        with self._lock:
            self._undo = []
            try:
                with self._tx():
                    results = []
                    for i, op in enumerate(doc["ops"]):
                        try:
                            results.append(
                                getattr(self, "_op_" + op["op"].replace("-", "_"))(op)
                            )
                        except DomainError as exc:
                            exc.details.setdefault("op", i)
                            raise
                    return {"results": results}
            except BaseException:
                for f, before in reversed(self._undo):
                    with contextlib.suppress(OSError):
                        if before is None:
                            f.unlink()
                        else:
                            facade.write_private(f, before.decode("utf-8"))
                raise

    def _op_set_title(self, op):
        self.state["session"]["title"] = _text(op, "title", limit=MAX_TITLE)
        return {"title": self.state["session"]["title"]}

    def _op_set_goal(self, op):
        self.state["session"]["goal"] = _text(op, "goal", limit=MAX_GOAL, empty_ok=True)
        return {"goal": self.state["session"]["goal"]}

    def _op_set_repo(self, op):
        """Update or clear GitHub repo and optional 40-char commit SHA together."""
        repo, commit, sess = op["repo"], op.get("commit"), self.state["session"]
        if repo and not REPO.fullmatch(repo):
            raise _bad("repo", "repo must be a GitHub owner/name.")
        if commit is not None and not (repo and COMMIT.fullmatch(commit)):
            raise _bad(
                "commit",
                "commit must be a full 40-character lowercase SHA, with a repo.",
            )
        sess.pop("repo", None)
        sess.pop("commit", None)
        if repo:
            sess["repo"] = repo
            if commit:
                sess["commit"] = commit
        return {"repo": repo, **({"commit": commit} if commit else {})}

    def _op_set_intro(self, op):
        """Set or clear session intro text."""
        return self._put_intro(_text(op, "intro", limit=MAX_INTRO, empty_ok=True))

    def _op_set_style(self, op):
        """Set session round presentation style."""
        _settings_patch(self.state["session"]["settings"], {"style": op["style"]})
        return {"style": op["style"]}

    def _op_result(self, op):
        """Store a Claude result on a question or for a session-wide request."""
        q = None if op.get("qid") is None else self._question(op["qid"])
        req = None
        if op.get("request") is not None:
            req = self._request(op["request"], runner="host")
            if req["status"]["kind"] != "running":
                raise DomainError(
                    409,
                    "wrong-status",
                    f"Request {req['id']} is {req['status']['kind']}.",
                    status=req["status"]["kind"],
                )
            if req.get("qid") != (q and q["id"]):
                raise _bad("qid", f"Request {req['id']} is {_on(req)}.")
        elif q is None:
            raise _bad(
                "qid",
                "A result names its question, or the request about the whole session it answers.",
            )
        out = req is not None and (
            req["pid"] == HOST
            or (
                not self._review()
                and req["kind"] in ("ask", "research")
                and self._active(req["pid"])
            )
        )
        me = req is not None and req.get("audience") == "me"
        res = self._new_result(
            q and q["id"], req, op, {"kind": "host-claude"}, out and not me
        )
        if out and me:
            res["private"] = True
        elif out:
            res["publishedAt"] = res["at"]
            self._claude_says(res, req)
        if out and req["pid"] != HOST:
            self._done(res, req, None)
        return {"id": res["id"], "published": res["published"]}

    def _op_fail_request(self, op):
        req = self._request(op["request"], runner="host")
        if req["status"]["kind"] not in ("pending", "running"):
            raise DomainError(
                409,
                "wrong-status",
                f"Request {req['id']} is {req['status']['kind']}.",
                status=req["status"]["kind"],
            )
        reason = _text(op, "reason", limit=MAX_NOTE)
        req["status"] = {
            "kind": "failed",
            "at": self.now(),
            "reason": reason,
            "cancelled": False,
        }
        self._notify(
            req["pid"],
            "request",
            f"Your request {_on(req)} failed.",
            qid=req.get("qid"),
            body=reason,
        )
        return {"id": req["id"], "status": "failed"}

    def _op_add_reference(self, op):
        return self._edit_reference({"qid": op["qid"], "reference": op["reference"]})

    def _op_remove_reference(self, op):
        return self._edit_reference({"qid": op["qid"], "remove": op["index"]})

    def _op_set_purpose(self, op):
        return self._set_purpose(op)

    def _op_set_for(self, op):
        return self._set_for(op)

    def _op_add_asset(self, op):
        """Copy a local image or HTML file into assets/ under its content hash id."""
        src = _asset_source(op["path"], self.path.parent)
        data = src.read_bytes()
        if len(data) > ASSET_MAX:
            raise DomainError(
                400,
                "too-long",
                f"An asset is at most {ASSET_MAX} bytes.",
                field="path",
                max=ASSET_MAX,
            )
        ext = _asset_type(data, op.get("as"))
        aid = f"{hashlib.sha256(data).hexdigest()[:16]}.{ext}"
        self.assets_dir.mkdir(parents=True, exist_ok=True)
        dest = self.assets_dir / aid
        if not dest.exists():
            tmp = dest.with_name(f".{aid}.{secrets.token_hex(4)}.tmp")
            tmp.write_bytes(data)
            replace_into(tmp, dest)
            self._undo.append((dest, None))
        meta = {
            "id": aid,
            "kind": ASSET_KINDS[ext],
            "bytes": len(data),
            "at": self.now(),
            "scale": op.get("scale", 1),
        }
        meta_path = self.assets_dir / f".{aid}.json"
        self._undo.append(
            (meta_path, meta_path.read_bytes() if meta_path.exists() else None)
        )
        facade.write_private(meta_path, json.dumps(meta) + "\n")
        return meta

    def _op_add_live(self, op):
        """Register a pending live prototype backed by a staging folder or localhost port."""
        if not self._live_on():
            raise DomainError(
                403,
                "live-off",
                "Live prototypes are off in this session; the owner turns them on in Settings.",
            )
        if self._ended():
            raise DomainError(
                409, "wrong-status", "The session has ended.", status="ended"
            )
        label = _text(op, "label")
        note = _text(op, "note", limit=MAX_NOTE) if op.get("note") is not None else None
        if "port" in op:
            target = {"kind": "port", "port": self._live_port(op["port"])}
        else:
            target = {
                "kind": "folder",
                "folder": _live_folder(op["folder"], self.path.parent),
            }
            try:
                liveserve.scan_build(self.path.parent / target["folder"])
            except (liveserve.BuildRefused, OSError) as exc:
                raise _bad(
                    "folder", f"add-live serves a folder of regular files only: {exc}"
                ) from None
        lives = self.state.get("lives", [])
        if sum(1 for e in lives if e["status"]["kind"] != "ended") >= MAX_LIVES:
            raise DomainError(
                409,
                "lives-full",
                f"A session runs at most {MAX_LIVES} live prototypes at once; stop one first.",
                max=MAX_LIVES,
            )
        lid = f"L{1 + max((int(e['id'][1:]) for e in lives), default=0)}"
        entry = {
            "id": lid,
            "label": label,
            **({"note": note} if note else {}),
            "target": target,
            "at": self.now(),
            "status": {"kind": "pending"},
        }
        self.state.setdefault("lives", []).append(entry)
        return {"id": lid, "status": "pending"}

    def _live_port(self, port):
        """Reject ports matching the session's own guest or control listeners."""
        try:
            ports = json.loads(
                (self.path.parent / PORTS_FILE).read_text(encoding="utf-8")
            )
            own = {int(ports["guest"]), int(ports["control"])}
        except (OSError, ValueError, KeyError, TypeError) as exc:
            raise DomainError(
                503,
                "live-unavailable",
                "The session's own ports are unknown, so no port can be checked; run share.sh ensure-running.",
            ) from exc
        if port in own:
            raise _bad(
                "port",
                "A live prototype never runs on the session's own guest or control port.",
            )
        return port

    def _op_resolve_report(self, op):
        return self._act_on_report(HOST, op["id"], op["action"])

    def _op_share_result(self, op):
        return self._share_result(HOST, op["id"])

    def _op_take_down_result(self, op):
        return self._act_on_result(HOST, op["id"], "takedown")

    def _op_handle(self, op):
        log = self.state["log"]
        for seq in op["seqs"]:
            if seq > log["seq"]:
                raise DomainError(404, "not-found", f"No event {seq}.")
        log["handled"] = sorted(set(log["handled"]) | set(op["seqs"]))
        return {"handled": list(op["seqs"])}

    def reset_owner_token(self, token, issued_at):
        """Sync owner token from secrets file unless predating the last rotation."""
        with self._lock:
            owner = self.state["credentials"]["owner"]
            if self.is_owner_token(token):
                return False
            if owner["rotatedAt"] > issued_at:
                raise DomainError(
                    409,
                    "owner-token-stale",
                    "The owner token in the secrets file predates the session's last owner-link rotation; "
                    "delete .shared-secrets.json to issue a new owner link.",
                )
            with self._tx() as st:
                st["credentials"]["owner"] = {
                    "tokenHash": sha256(token),
                    "rotatedAt": issued_at,
                }
                st["credentials"].pop("devices", None)
            return True

    def is_owner_token(self, token):
        return hmac.compare_digest(
            sha256(token), self.state["credentials"]["owner"]["tokenHash"]
        )

    def owner_rotated_at(self):
        """Return timestamp of the last owner link rotation."""
        return self.state["credentials"]["owner"]["rotatedAt"]

    def clamp_owner_rotation(self):
        """Clamp a future owner rotation timestamp back to now after clock rollback."""
        with self._lock:
            at, now = self.owner_rotated_at(), self.now()
            if at <= now:
                return None
            with self._tx() as st:
                st["credentials"]["owner"]["rotatedAt"] = now
            return at

    def set_share(self, url):
        """Record the active guest share URL, updating changedAt when replacing a prior URL."""
        with self._lock:
            old = self.state["session"]["share"]
            if old["url"] == url:
                return False
            with self._tx() as st:
                share = {"url": url}
                if old["url"]:
                    share["changedAt"] = self.now()
                elif "changedAt" in old:
                    share["changedAt"] = old["changedAt"]
                st["session"]["share"] = share
            return True

    def log_copy(self):
        """Return a deep copy of the event log for session-bridge delivery."""
        with self._lock:
            return copy.deepcopy(self.state["log"])

    def mark_delivered(self, log):
        """Persist deliveredAt stamps applied by the transport to a copy of the event log."""
        stamps = {
            e["seq"]: e["deliveredAt"]
            for e in log.get("events", [])
            if e.get("deliveredAt")
        }
        with self._lock:
            fresh = [
                e
                for e in self.state["log"]["events"]
                if e["seq"] in stamps and not e.get("deliveredAt")
            ]
            if not fresh:
                return
            with self._tx():
                for e in fresh:
                    e["deliveredAt"] = stamps[e["seq"]]
