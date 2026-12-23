"""Chunked upload verification, atomic commit, and startup recovery."""

from __future__ import annotations

import contextlib
import hashlib
import os
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from session_lib.constants import (
    STORED_DIR,
    STORED_NAME,
    STORED_PATH,
    UPLOAD_LIVE,
    DomainError,
)
from session_lib.media import (
    ARCHIVE_KINDS,
    UPLOAD_KINDS,
    _archive_ok,
    _chunk_meta,
    _file_sha256,
    _mark_from_internet,
    _private_dirs,
    _write_chunk,
)
from session_lib.runtime import facade, replace_into
from session_lib.text import _bad

_RECEIVING = ("accepted", "uploading")


@dataclass(frozen=True)
class ChunkTransfer:
    """Where one checked chunk goes, and what completes the file it belongs to."""

    uid: str
    ext: str
    offset: int
    last: bool
    tmp: Path
    stored: str
    dest: Path
    now: float


def _check_receiving(u: dict[str, Any]) -> None:
    """Raise 409 when upload u no longer takes chunks."""
    kind = u["status"]["kind"]
    if kind not in _RECEIVING:
        raise DomainError(409, "wrong-status", f"That file is {kind}.", status=kind)


def _verify_and_write_chunk(
    meta: dict[str, Any], data: bytes, transfer: ChunkTransfer
) -> tuple[tuple[DomainError, str] | None, str | None]:
    """Validate chunk digest, file header, write bytes, and finalize archive/hash on last chunk."""
    tmp, dest, ext = transfer.tmp, transfer.dest, transfer.ext
    if hashlib.sha256(data).hexdigest() != meta["sha256"]:
        raise DomainError(
            400,
            "hash-mismatch",
            "That piece arrived damaged; send it again.",
            field="X-Chunk-Sha256",
        )
    if (
        meta["index"] == 0
        and ext in UPLOAD_KINDS
        and not UPLOAD_KINDS[ext][1](data[:4096])
    ):
        return (
            DomainError(
                415,
                "file-type",
                f"This file is not a {ext.upper()} file.",
                field="file",
            ),
            "Its contents are not what its name says.",
        ), None
    if not _write_chunk(tmp, transfer.offset, data):
        return (
            DomainError(
                409,
                "wrong-status",
                "What arrived before was lost; offer the file again.",
                status="failed",
            ),
            "What arrived before was lost.",
        ), None
    if not transfer.last:
        return None, None
    digest = _file_sha256(tmp)
    if digest != meta["fileSha256"]:
        return (
            DomainError(
                400,
                "hash-mismatch",
                "The file did not arrive intact; it was deleted.",
                field="X-File-Sha256",
            ),
            "The file did not arrive intact.",
        ), None
    if ext in ARCHIVE_KINDS and not _archive_ok(tmp, ext):
        return (
            DomainError(
                415,
                "file-type",
                f"This file is not a {ext.upper()} file.",
                field="file",
            ),
            "Its contents are not what its name says.",
        ), None
    _private_dirs(dest.parent)
    replace_into(tmp, dest)
    _mark_from_internet(dest)
    return None, digest


class UploadsTransferMixin:
    """Chunk transfer pipeline and startup upload reconciliation."""

    def _chunk_target(self, pid, m):
        """Validate chunk ownership, accepted/uploading status, total chunks, and concurrency."""
        self._writer(pid)
        u = self._upload(m["id"])
        if u["pid"] != pid:
            raise DomainError(404, "no-such-upload", f"No upload {m['id']}.")
        _check_receiving(u)
        if m["total"] != u["chunks"]:
            raise _bad("X-Chunk-Total", f"This file takes {u['chunks']} pieces.")
        if u["id"] in self._sending:
            raise DomainError(
                409,
                "wrong-status",
                "A piece of this file is on its way already.",
                status="sending",
            )
        return u

    def _chunk_repeat(
        self, pid: str, u: dict[str, Any], index: int, now: float
    ) -> dict[str, int] | None:
        """Return the received count for a repeat, or None when piece index is next."""
        received = u["status"].get("received", 0)
        if index < received:
            return {"received": received}
        if index > received:
            raise DomainError(
                409,
                "chunk-gap",
                f"Send piece {received + 1} next.",
                received=received,
            )
        self._throttle(pid, "upload-chunk", now, facade.CHUNK_INTERVAL)
        return None

    def chunk_plan(self, pid, meta):
        """Return expected chunk byte length or already-received count before reading body."""
        m = _chunk_meta(meta)
        with self._lock:
            u = self._chunk_target(pid, m)
            repeat = self._chunk_repeat(pid, u, m["index"], self.now())
            return repeat or {"length": self._chunk_length(u, m["index"])}

    def upload_chunk(self, pid, meta, data):
        """POST /api/upload/chunk: receive one ordered chunk, verifying hashes and file type."""
        m = _chunk_meta(meta)
        now = self.now()
        try:
            return self._take_chunk(pid, m, data, now)
        finally:
            self._wrote(pid, "upload-chunk", now)

    def _prepare_chunk_transfer(self, pid, m, data, now):
        with self._lock:
            u = self._chunk_target(pid, m)
            repeat = self._chunk_repeat(pid, u, m["index"], now)
            if repeat is not None:
                return repeat, None
            expected_len = self._chunk_length(u, m["index"])
            if len(data) != expected_len:
                raise _bad("Content-Length", f"This piece is {expected_len} bytes.")
            last = m["index"] == u["chunks"] - 1
            if last and "fileSha256" not in m:
                raise _bad(
                    "X-File-Sha256", "The last piece carries the whole file's sha256."
                )
            uid, ext, offset = u["id"], u["ext"], m["index"] * facade.CHUNK_SIZE
            tmp = self._pending_file(u)
            if tmp is None:
                raise DomainError(
                    409,
                    "wrong-status",
                    "What arrived before was lost; offer the file again.",
                    status="lost",
                )
            name = f"{time.strftime('%Y%m%d', time.gmtime(now))}-{uid}{'.' + ext if ext else ''}"
            stored, dest = STORED_DIR + name, self.uploads_dir / "accepted" / name
            self._sending.add(uid)
            return None, ChunkTransfer(uid, ext, offset, last, tmp, stored, dest, now)

    def _commit_chunk_state(
        self,
        pid: str,
        m: dict[str, Any],
        data: bytes,
        transfer: ChunkTransfer,
        digest: str | None,
    ) -> tuple[str, list[str]]:
        uid, stored = transfer.uid, transfer.stored
        replaced: list[str] = []
        with self._tx():
            u = self._upload(uid)
            _check_receiving(u)
            if transfer.last:
                self._end_upload(
                    u, {"kind": "done", "stored": stored, "sha256": digest}
                )
                if u.get("avatar"):
                    old = [
                        x
                        for x in self.state["uploads"]
                        if x is not u
                        and x["pid"] == pid
                        and x.get("avatar")
                        and x["status"]["kind"] == "done"
                    ]
                    for x in old:
                        replaced.append(x["status"]["stored"])
                        self._end_upload(
                            x, {"kind": "removed", "at": transfer.now, "by": pid}
                        )
                else:
                    self._event(
                        "upload-received",
                        upload=uid,
                        file=u["file"],
                        stored=stored,
                        qid=u["qid"],
                    )
            else:
                u["status"] = {
                    "kind": "uploading",
                    "tmp": transfer.tmp.name,
                    "received": m["index"] + 1,
                    "bytes": transfer.offset + len(data),
                }
        return u["status"]["kind"], replaced

    def _take_chunk(self, pid, m, data, now):
        repeat, transfer = self._prepare_chunk_transfer(pid, m, data, now)
        if repeat is not None:
            return repeat
        uid, tmp = transfer.uid, transfer.tmp
        try:
            failure, digest = _verify_and_write_chunk(m, data, transfer)
            if failure:
                self._discard(tmp)
                with self._tx():
                    u = self._upload(uid)
                    if u["status"]["kind"] in _RECEIVING:
                        self._end_upload(u, {"kind": "failed", "reason": failure[1]})
                raise failure[0]
            try:
                status_kind, replaced = self._commit_chunk_state(
                    pid, m, data, transfer, digest
                )
            except BaseException:
                if transfer.last:
                    self._discard(transfer.dest)
                with self._lock:
                    if self._upload(uid)["status"]["kind"] not in _RECEIVING:
                        self._discard(tmp)
                raise
            for stored_old in replaced:
                if STORED_PATH.fullmatch(stored_old):
                    self._discard(self.path.parent / stored_old)
        finally:
            self._sending.discard(uid)
        return {"received": m["index"] + 1, "status": status_kind}

    def recover_uploads(self):
        """Reconcile pending and accepted upload files on server startup; return deleted file count."""
        pending, accepted = self.uploads_dir / "pending", self.uploads_dir / "accepted"
        with self._lock:
            gone = {
                u["pid"]
                for u in self.state["uploads"]
                if u["status"]["kind"] in UPLOAD_LIVE and not self._active(u["pid"])
            }
            if gone:
                with self._tx():
                    for pid in gone:
                        self._end_uploads_of(pid, self.now())
            ups = [
                u for u in self.state["uploads"] if u["status"]["kind"] in _RECEIVING
            ]
            live = {f.name: u for u in ups if (f := self._pending_file(u))}
            done = {
                Path(u["status"]["stored"]).name
                for u in self.state["uploads"]
                if u["status"]["kind"] == "done"
            }
            stray = [
                f
                for f in (pending.iterdir() if pending.is_dir() else ())
                if f.is_symlink() or (f.is_file() and f.name not in live)
            ]
            stray += [
                f
                for f in (accepted.iterdir() if accepted.is_dir() else ())
                if STORED_NAME.fullmatch(f.name)
                and f.name not in done
                and (f.is_file() or f.is_symlink())
            ]
            removed = 0
            for f in stray:
                with contextlib.suppress(OSError):
                    f.unlink()
                    removed += 1
            lost = [u["id"] for u in ups if self._pending_file(u) is None]
            for name, u in live.items():
                f, want = pending / name, u["status"].get("bytes", 0)
                have = f.stat().st_size if f.is_file() and not f.is_symlink() else 0
                if have > want:
                    os.truncate(f, want)
                elif have < want:
                    lost.append(u["id"])
            if lost:
                with self._tx():
                    for uid in lost:
                        u = self._upload(uid)
                        if self._pending_file(u):
                            self._discard(self._pending_file(u))
                        u["status"] = {"kind": "accepted", "tmp": self.ids.hex(16)}
            return removed
