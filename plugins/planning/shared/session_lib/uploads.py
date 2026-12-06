"""File upload offers, approval/removal, detachment, and view projection."""

from __future__ import annotations

import contextlib
from pathlib import Path

from session_lib.constants import (
    AVATAR_KINDS,
    AVATAR_MAX,
    FILE_EXT,
    GUEST_UPLOAD_MAX,
    HOST,
    MAX_NOTE,
    MAX_OPEN_UPLOADS,
    PERSON_THUMB_MAX,
    SESSION_THUMB_MAX,
    SESSION_UPLOAD_MAX,
    STORED_PATH,
    TMP_NAME,
    UPLOAD_ACCEPTED,
    UPLOAD_HELD,
    UPLOAD_LIVE,
    DomainError,
    _is_int,
)
from session_lib.media import GUEST_KINDS, UPLOAD_KINDS, _file_name, _thumb
from session_lib.runtime import facade
from session_lib.text import _bad, _body, _bool, _choice, _ident, _text
from session_lib.validation import _approved, _attaching, _shows_as_image


def _parse_offer_input(body):
    body = _body(body)
    name = _file_name(body)
    size = body.get("size")
    if not _is_int(size) or size < 1:
        raise _bad("size", "size must be the file's size in bytes.")
    _text(body, "type", limit=MAX_NOTE, empty_ok=True)
    ext = name.rsplit(".", 1)[1].lower() if "." in name else ""
    ext = ext if FILE_EXT.fullmatch(ext) else ""
    thumb = _thumb(body.get("thumb"), ext)
    qid = body.get("qid") or None
    avatar = _bool(body, "avatar")
    if avatar and ext not in AVATAR_KINDS:
        raise DomainError(
            415,
            "file-type",
            "A profile picture must be a PNG, JPEG or WebP picture.",
            field="file",
        )
    if avatar and size > AVATAR_MAX:
        raise DomainError(
            413,
            "upload-too-large",
            "A profile picture is 256 KB at most.",
            field="size",
            max=AVATAR_MAX,
        )
    if avatar and qid is not None:
        raise _bad("qid", "A profile picture belongs to no question.")
    return name, size, ext, thumb, qid, avatar


class UploadsMixin:
    """Upload offers, approval/removal lifecycle, detachment, and client serialization."""

    def _upload(self, uid):
        u = (
            next((u for u in self.state["uploads"] if u["id"] == uid), None)
            if isinstance(uid, str)
            else None
        )
        if u is None:
            raise DomainError(404, "no-such-upload", f"No upload {str(uid)[:40]}.")
        return u

    @staticmethod
    def _chunk_length(u, index):
        chunk_size = facade.CHUNK_SIZE
        return min(chunk_size, u["size"] - index * chunk_size)

    def _detach(self, uid):
        """Remove upload uid from all attaching records and clear emptied editable answer cards."""
        emptied = set()
        for _, c in _attaching(self.state):
            if uid in c.get("attachments", []):
                c["attachments"].remove(uid)
                if not c["attachments"]:
                    c.pop("attachments")
                    emptied.add(id(c))
        for lk in self.state["locks"].values():
            src = lk["source"]
            if uid in src.get("attachments", []):
                src["attachments"].remove(uid)
                if not src["attachments"]:
                    src.pop("attachments")
        for qid, cards in self.state["cards"].items():
            for c in [
                c
                for c in cards
                if id(c) in emptied
                and not c["text"]
                and not {"pick", "picks", "value", "order"} & c.keys()
            ]:
                try:
                    self._answerable(self._question(qid))
                except DomainError:
                    continue
                self._clear_card(qid, c)

    def _touch_carriers(self, uid):
        """Mark chat messages carrying uid as touched so older pages re-read them."""
        for m in self.state["chat"]:
            if uid in m.get("attachments", ()):
                self._touch_chat(m["id"])

    def _end_upload(self, u, status):
        """Set terminal status on u, strip thumb, detach unless done, and return pending file path."""
        self._touch_carriers(u["id"])
        doomed = self._pending_file(u)
        u["status"] = status
        u.pop("thumb", None)
        if status["kind"] != "done":
            self._detach(u["id"])
        return doomed

    def _end_uploads_of(self, pid, now):
        """Decline live uploads of a removed person and return pending paths to delete."""
        live = [
            u
            for u in self.state["uploads"]
            if u["pid"] == pid and u["status"]["kind"] in UPLOAD_LIVE
        ]
        return [
            f
            for u in live
            if (
                f := self._end_upload(
                    u, {"kind": "declined", "at": now, "why": "removed"}
                )
            )
        ]

    def _pending_file(self, u):
        """Return safe pending path for an accepted upload, or None."""
        tmp = u["status"].get("tmp", "")
        return self.uploads_dir / "pending" / tmp if TMP_NAME.fullmatch(tmp) else None

    @staticmethod
    def _discard(path):
        """Best-effort delete of a session-owned file."""
        with contextlib.suppress(OSError):
            Path(path).unlink(missing_ok=True)

    def _check_offer_quotas(self, st, pid, offer):
        size, ext, qid, avatar = offer
        person = st["people"][pid]
        owner = pid == HOST
        if not st["session"]["settings"]["uploads"] and not (avatar and owner):
            raise DomainError(
                403,
                "uploads-off",
                "The host has pictures off in this session."
                if avatar
                else "Uploads are off in this session.",
            )
        resolved_qid = self._question(qid)["id"] if qid is not None else None
        if ext not in GUEST_KINDS and not (owner or person["trusted"]):
            raise DomainError(
                415,
                "file-type",
                "Guests can send pictures, PDF, text, CSV and Office files.",
            )
        held = [u for u in st["uploads"] if u["status"]["kind"] in UPLOAD_HELD]
        if (
            sum(
                1
                for u in held
                if u["pid"] == pid and u["status"]["kind"] in UPLOAD_LIVE
            )
            >= MAX_OPEN_UPLOADS
        ):
            raise DomainError(
                429,
                "too-many-pending",
                f"You have {MAX_OPEN_UPLOADS} files waiting already.",
                field="file",
            )
        mine = sum(u["size"] for u in held if u["pid"] == pid)
        if not owner and mine + size > GUEST_UPLOAD_MAX:
            raise DomainError(
                413,
                "upload-too-large",
                "That is more than a guest can send.",
                max=GUEST_UPLOAD_MAX,
                left=max(0, GUEST_UPLOAD_MAX - mine),
            )
        total = self._session_upload_total()
        if total + size > SESSION_UPLOAD_MAX:
            raise DomainError(
                413,
                "upload-too-large",
                "This session holds no more files.",
                max=SESSION_UPLOAD_MAX,
                left=max(0, SESSION_UPLOAD_MAX - total),
            )
        return owner, resolved_qid, held

    def offer_upload(self, pid, body):
        """POST /api/upload/offer: register a file offer within type and byte quotas."""
        name, size, ext, thumb, qid, avatar = _parse_offer_input(body)
        doomed = []
        chunk_size = facade.CHUNK_SIZE
        with self._write_as(pid, "upload-offer") as st:
            owner, resolved_qid, held = self._check_offer_quotas(
                st, pid, (size, ext, qid, avatar)
            )
            uid = f"{self._next('U')}-{self.ids.hex(4)}"
            mime = (
                UPLOAD_KINDS[ext][0]
                if ext in UPLOAD_KINDS
                else "application/octet-stream"
            )
            rec = {
                "id": uid,
                "pid": pid,
                "at": self.now(),
                "qid": resolved_qid,
                "file": name,
                "ext": ext,
                "mime": mime,
                "size": size,
                "chunks": -(-size // chunk_size),
            }
            if avatar:
                rec["avatar"] = True
                doomed.extend(
                    self._end_upload(u, {"kind": "withdrawn", "at": rec["at"]})
                    for u in held
                    if u["pid"] == pid
                    and u.get("avatar")
                    and u["status"]["kind"] in UPLOAD_LIVE
                )
            else:
                rec["draft"] = True
            shown = [(u["pid"], len(u["thumb"])) for u in st["uploads"] if "thumb" in u]
            if (
                thumb
                and sum(n for p, n in shown if p == pid) + len(thumb)
                <= PERSON_THUMB_MAX
                and sum(n for _, n in shown) + len(thumb) <= SESSION_THUMB_MAX
            ):
                rec["thumb"] = thumb
            rec["status"] = (
                {"kind": "accepted", "tmp": self.ids.hex(16)}
                if owner or avatar
                else {"kind": "offered"}
            )
            st["uploads"].append(rec)
            if not owner:
                self._queue_note([HOST], pid)
            out = {
                "id": uid,
                "status": rec["status"]["kind"],
                "chunks": rec["chunks"],
                "chunkSize": chunk_size,
            }
        for f in doomed:
            if f:
                self._discard(f)
        return out

    def _session_upload_total(self):
        """Total bytes across accepted, uploading, and completed session uploads."""
        return sum(
            u["size"]
            for u in self.state["uploads"]
            if u["status"]["kind"] in UPLOAD_ACCEPTED
        )

    def _apply_upload_action(self, pid, u, action, now):
        uid = u["id"]
        if action == "approve":
            u["shown"] = True
            self._touch_carriers(uid)
            return None
        if action == "remove":
            stored = u["status"]["stored"]
            self._end_upload(u, {"kind": "removed", "at": now, "by": pid})
            if not u.get("avatar"):
                self._event("upload-removed", upload=uid, file=u["file"])
            return self.path.parent / stored if STORED_PATH.fullmatch(stored) else None
        if action == "accept":
            if not self._active(u["pid"]):
                raise DomainError(
                    409,
                    "wrong-status",
                    "Its sender is no longer in the session.",
                    status="removed",
                )
            total = self._session_upload_total()
            if total + u["size"] > SESSION_UPLOAD_MAX:
                raise DomainError(
                    413,
                    "upload-too-large",
                    "This session holds 5 GB of files at most, and this one would pass that. Decline it, or a file still on its way.",
                    field="accept",
                    max=SESSION_UPLOAD_MAX,
                    left=max(0, SESSION_UPLOAD_MAX - total),
                )
            u["status"] = {"kind": "accepted", "tmp": self.ids.hex(16)}
            return None
        return self._end_upload(
            u, {"kind": "declined" if action == "decline" else "withdrawn", "at": now}
        )

    def act_on_upload(self, pid, body):
        """POST /api/upload/act: accept, decline, withdraw, remove, or approve an upload."""
        action = _choice(
            body, "action", ("accept", "decline", "withdraw", "remove", "approve")
        )
        uid = _ident(body, "id")
        draft_only = _bool(body, "draftOnly")
        now = self.now()
        with self._tx():
            if action in ("withdraw", "remove") and pid != HOST:
                self._writer(pid)
                self._throttle(pid, "upload-act", now)
            else:
                self._owner(pid)
            u = self._upload(uid)
            if (action == "withdraw" or pid != HOST) and u["pid"] != pid:
                raise DomainError(404, "no-such-upload", f"No upload {uid[:40]}.")
            if draft_only and action in ("withdraw", "remove") and not u.get("draft"):
                raise DomainError(
                    409,
                    "wrong-status",
                    "That file went with something you sent, so it stays there.",
                    status="carried",
                )
            kind = u["status"]["kind"]
            allowed = {
                "accept": ("offered",),
                "remove": ("done",),
                "approve": ("done",),
            }.get(action, UPLOAD_LIVE)
            if kind not in allowed:
                raise DomainError(
                    409, "wrong-status", f"That file is {kind}.", status=kind
                )
            if action == "approve" and not (_shows_as_image(u) and not _approved(u)):
                raise DomainError(
                    409,
                    "wrong-status",
                    "Only a guest's received picture waits for approval.",
                    status="shown" if _approved(u) else kind,
                )
            doomed = self._apply_upload_action(pid, u, action, now)
        if action in ("withdraw", "remove") and pid != HOST:
            self._wrote(pid, "upload-act", now)
        if doomed:
            self._discard(doomed)
        return {"id": uid, "status": u["status"]["kind"]}

    def _upload_view(self, u, *, owner=False):
        """Serialize upload record for the client without exposing local file paths."""
        out = {
            k: u[k] for k in ("id", "pid", "at", "qid", "file", "ext", "size", "chunks")
        }
        if u.get("avatar"):
            out["avatar"] = True
        if _shows_as_image(u):
            out["image"] = True
            if _approved(u):
                out["shown"] = True
        out["status"] = {
            k: v for k, v in u["status"].items() if k not in ("tmp", "stored")
        }
        out["chunkSize"] = facade.CHUNK_SIZE
        if owner and "thumb" in u:
            out["thumb"] = u["thumb"]
        return out
