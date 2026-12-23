"""Asset inspection, upload validation, archive safety, and chunk file I/O."""

from __future__ import annotations

import base64
import contextlib
import hashlib
import os
import re
import struct
import unicodedata
import zipfile
from pathlib import Path

from session_lib.constants import (
    ASSET_MAGIC,
    BROWSERS,
    DEVICES,
    MAX_FILE_NAME,
    MAX_REPORT_ERROR,
    MAX_REPORT_ERRORS,
    MAX_REPORT_IMAGES,
    MAX_THUMB,
    QID,
    REPORT_CTX,
    REPORT_IMAGE_MAX,
    SHA256_HEX,
    SLUG,
    STAGING,
    THUMB,
    THUMB_KINDS,
    UPLOAD_ID,
    VIEWS,
    ZIP_DIRECTORY_MAX,
    ZIP_ENTRIES_MAX,
    ZIP_RATIO_GRACE,
    ZIP_RATIO_MAX,
    ZIP_UNPACKED_MAX,
    DomainError,
    _is_int,
)
from session_lib.runtime import detached, facade
from session_lib.text import _DROPPED_KINDS, _bad, _choice, _text, _visible, one_line
from session_lib.validation import _resolved


def _asset_source(path, root):
    if not isinstance(path, str) or not Path(path).is_absolute():
        raise _bad("path", "path must be an absolute path to a local file.")
    real, base = _resolved(path, root, "path", f"No file at {path}.")
    if not real.is_relative_to(base):
        raise _bad(
            "path",
            f"add-asset reads files only from the session's data folder; save captures in {base / STAGING}.",
        )
    if not real.is_file() or any(
        part.startswith(".") for part in real.relative_to(base).parts
    ):
        raise _bad(
            "path", "path must name a regular file with no hidden folder or name."
        )
    return real


def _asset_type(data, wanted):
    """Return the extension proven by magic bytes or opening markup."""
    found = next((ext for magic, ext in ASSET_MAGIC if data.startswith(magic)), None)
    if found is None and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        found = "webp"
    if found is None:
        head = data[:2048].decode("utf-8", "replace").lstrip("\ufeff \t\r\n").lower()
        if head.startswith(("<!doctype html", "<html")):
            found = "html"
        elif head.startswith(("<svg", "<?xml")) and "<svg" in head:
            found = "svg"
    if found is None:
        raise _bad("path", "The file is not a PNG, JPEG, WebP, SVG or HTML file.")
    want = {"jpeg": "jpg"}.get(wanted, wanted)
    if want is not None and want != found:
        raise _bad("as", f"as says {wanted}, but the file is {found}.")
    return found


def _starts(*magics):
    return lambda head: head.startswith(magics)


def _plain_text(head):
    """Return True for UTF-8 bytes without NUL; allows a truncated trailing character."""
    if b"\x00" in head:
        return False
    try:
        head.decode("utf-8")
    except UnicodeDecodeError as exc:
        return exc.reason == "unexpected end of data" and exc.start >= len(head) - 3
    return True


_ZIP, _OLE = _starts(b"PK\x03\x04"), _starts(b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1")
UPLOAD_KINDS = {
    "png": ("image/png", _starts(b"\x89PNG\r\n\x1a\n")),
    "jpg": ("image/jpeg", _starts(b"\xff\xd8\xff")),
    "jpeg": ("image/jpeg", _starts(b"\xff\xd8\xff")),
    "gif": ("image/gif", _starts(b"GIF87a", b"GIF89a")),
    "webp": ("image/webp", lambda head: head[:4] == b"RIFF" and head[8:12] == b"WEBP"),
    "pdf": ("application/pdf", _starts(b"%PDF-")),
    "txt": ("text/plain", _plain_text),
    "md": ("text/markdown", _plain_text),
    "csv": ("text/csv", _plain_text),
    "tsv": ("text/tab-separated-values", _plain_text),
    "log": ("text/plain", _plain_text),
    "rtf": ("application/rtf", _starts(b"{\\rtf")),
    "doc": ("application/msword", _OLE),
    "xls": ("application/vnd.ms-excel", _OLE),
    "ppt": ("application/vnd.ms-powerpoint", _OLE),
    "docx": (
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        _ZIP,
    ),
    "xlsx": ("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", _ZIP),
    "pptx": (
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        _ZIP,
    ),
    "odt": ("application/vnd.oasis.opendocument.text", _ZIP),
    "ods": ("application/vnd.oasis.opendocument.spreadsheet", _ZIP),
    "odp": ("application/vnd.oasis.opendocument.presentation", _ZIP),
    "zip": ("application/zip", _ZIP),
}
GUEST_KINDS = frozenset(UPLOAD_KINDS) - {"zip"}
ARCHIVE_KINDS = {k for k, (_, check) in UPLOAD_KINDS.items() if check is _ZIP}
OOXML_KINDS, OPENDOC_KINDS = {"docx", "xlsx", "pptx"}, {"odt", "ods", "odp"}


def _file_name(body):
    """Sanitize an upload display name to one line without paths or control characters."""
    raw = _text(body, "file", limit=MAX_FILE_NAME * 2)
    name = one_line(
        "".join(
            c
            for c in re.split(r"[\\/]", raw)[-1]
            if unicodedata.category(c) not in (*_DROPPED_KINDS, "Cn")
        )
    )
    if not name or name in (".", ".."):
        raise _bad("file", "file must name the file.")
    if len(name) > MAX_FILE_NAME:
        raise DomainError(
            400,
            "too-long",
            f"file allows at most {MAX_FILE_NAME} characters.",
            field="file",
            max=MAX_FILE_NAME,
        )
    return name


def _data_url(m, field):
    try:
        data = base64.b64decode(m.group(2), validate=True)
    except ValueError as exc:
        raise _bad(field, f"{field} is not base64.") from exc
    return data, {"jpeg": "jpg"}.get(m.group(1), m.group(1))


def _thumb(v, ext):
    if v is None or v == "":
        return None
    m = THUMB.fullmatch(v) if isinstance(v, str) and len(v) <= MAX_THUMB else None
    if m is None or ext not in THUMB_KINDS:
        raise _bad(
            "thumb", "thumb must be a small PNG, JPEG or WebP data: URL, on a picture."
        )
    data, kind = _data_url(m, "thumb")
    if not UPLOAD_KINDS[kind][1](data[:64]):
        raise _bad("thumb", f"thumb says {m.group(1)}, but its bytes are not.")
    return v


def _report_image(v, field="image"):
    if v is None or v == "":
        return None
    m = THUMB.fullmatch(v) if isinstance(v, str) else None
    if m is None:
        raise DomainError(
            415,
            "file-type",
            "A report's picture must be a PNG, JPEG or WebP screenshot.",
            field=field,
        )
    data, kind = _data_url(m, field)
    if len(data) > REPORT_IMAGE_MAX:
        raise DomainError(
            413,
            "upload-too-large",
            "That picture is too large.",
            field=field,
            max=REPORT_IMAGE_MAX,
        )
    if not UPLOAD_KINDS[kind][1](data[:64]):
        raise DomainError(
            415,
            "file-type",
            f"The picture says {m.group(1)}, but its bytes are not.",
            field=field,
        )
    return data, kind


def _report_images(body):
    if "images" not in body:
        one = _report_image(body.get("image"))
        return [one] if one else []
    if "image" in body:
        raise _bad("image", "Send image or images, not both.")
    v = body["images"]
    if not isinstance(v, list) or len(v) > MAX_REPORT_IMAGES:
        raise DomainError(
            400,
            "bad-field",
            f"images lists at most {MAX_REPORT_IMAGES} pictures.",
            field="images",
            max=MAX_REPORT_IMAGES,
        )
    out = [_report_image(x, f"images[{i}]") for i, x in enumerate(v)]
    if None in out:
        raise _bad("images", "images lists only pictures.")
    return out


def _report_pics(r):
    return ([r["image"]] if "image" in r else []) + r.get("moreImages", [])


def _dims(v, field, keys):
    valid = (
        isinstance(v, dict)
        and set(v) == set(keys)
        and all(
            isinstance(v[k], (int, float))
            and not isinstance(v[k], bool)
            and 0 <= v[k] <= 100_000
            for k in keys
        )
    )
    if not valid:
        raise _bad(field, f"{field} must be {{{', '.join(keys)}}}, each a number.")
    return {k: round(float(v[k]), 2) for k in keys}


def _report_ctx(v):
    """Validate and sanitize client page context attached to a bug report."""
    if not isinstance(v, dict):
        raise _bad("ctx", "ctx must be an object.")
    extra = sorted(set(v) - set(REPORT_CTX))
    if extra:
        raise _bad("ctx", f"{extra[0][:40]} is not sent with a report.")
    out = {
        "view": _choice(v, "view", VIEWS),
        "device": _choice(v, "device", DEVICES),
        "browser": _choice(v, "browser", BROWSERS),
    }
    for k, pattern in (("tab", SLUG), ("build", SLUG), ("qid", QID)):
        if v.get(k) not in (None, ""):
            if not isinstance(v[k], str) or not pattern.fullmatch(v[k]):
                raise _bad(f"ctx.{k}", f"ctx.{k} is not one the page sends.")
            out[k] = v[k]
    if v.get("round") is not None:
        if not _is_int(v["round"]) or not 0 <= v["round"] <= 10_000:
            raise _bad("ctx.round", "ctx.round must be a round number.")
        out["round"] = v["round"]
    out["viewport"] = _dims(v.get("viewport"), "ctx.viewport", ("w", "h"))
    if v.get("visualViewport") is not None:
        out["visualViewport"] = _dims(
            v["visualViewport"], "ctx.visualViewport", ("w", "h", "scale")
        )
    errors = v.get("errors", [])
    if (
        not isinstance(errors, list)
        or len(errors) > MAX_REPORT_ERRORS
        or not all(isinstance(e, str) and len(e) <= MAX_REPORT_ERROR for e in errors)
    ):
        raise _bad(
            "ctx.errors",
            f"ctx.errors lists at most {MAX_REPORT_ERRORS} errors of {MAX_REPORT_ERROR} characters.",
        )
    out["errors"] = [one_line(_visible(e)) for e in errors]
    return out


def _directory_small(path):
    """Check EOCD and Zip64 entry/size limits before opening with zipfile."""
    with Path(path).open("rb") as f:
        f.seek(0, os.SEEK_END)
        f.seek(max(0, f.tell() - 22 - 65535))
        tail = f.read()
    at = tail.rfind(b"PK\x05\x06")
    if at < 0 or len(tail) - at < 22:
        return False
    _, _, _, _, count, size, _, _ = struct.unpack_from("<4s4H2LH", tail, at)
    if at >= 20 and tail[at - 20 : at - 16] == b"PK\x06\x07":
        if at < 76 or tail[at - 76 : at - 72] != b"PK\x06\x06":
            return False
        _, _, _, _, _, _, _, count64, size64, _ = struct.unpack_from(
            "<4sQ2H2L4Q", tail, at - 76
        )
        count, size = max(count, count64), max(size, size64)
    return count <= ZIP_ENTRIES_MAX and size <= ZIP_DIRECTORY_MAX


def _archive_ok(path, ext):
    """Verify archive directory bounds, path safety, zip-bomb ratios, and container signatures."""
    try:
        if not _directory_small(path):
            return False
        with zipfile.ZipFile(path) as z:
            infos = z.infolist()
            if any(
                re.match(r"[\\/]|[A-Za-z]:", i.filename)
                or ".." in re.split(r"[\\/]", i.filename)
                or (i.external_attr >> 16) & 0o170000 == 0o120000
                for i in infos
            ):
                return False
            if sum(i.file_size for i in infos) > ZIP_UNPACKED_MAX:
                return False
            if any(
                i.file_size > ZIP_RATIO_GRACE
                and i.file_size > ZIP_RATIO_MAX * i.compress_size
                for i in infos
            ):
                return False
            if ext in OOXML_KINDS:
                return "[Content_Types].xml" in z.namelist()
            if ext in OPENDOC_KINDS:
                first = infos[0] if infos else None
                return (
                    first is not None
                    and first.filename == "mimetype"
                    and first.header_offset == 0
                    and first.compress_type == zipfile.ZIP_STORED
                    and first.file_size <= 100
                    and z.read(first) == UPLOAD_KINDS[ext][0].encode()
                )
            return True
    except (
        zipfile.BadZipFile,
        OSError,
        ValueError,
        EOFError,
        NotImplementedError,
        RuntimeError,
    ):
        return False


def _mark_from_internet(path):
    """Apply Windows Zone.Identifier Mark of the Web on a received upload file."""
    if facade._WINDOWS:
        with (
            contextlib.suppress(OSError),
            Path(f"{path}:Zone.Identifier").open(
                "w", encoding="ascii", newline=""
            ) as f,
        ):
            f.write("[ZoneTransfer]\r\nZoneId=3\r\n")


def _chunk_meta(meta):
    uid = meta.get("id")
    if not isinstance(uid, str) or not UPLOAD_ID.fullmatch(uid):
        raise _bad("X-Upload-Id", "X-Upload-Id must name an upload.")
    out = {"id": uid}
    for key, field in (("index", "X-Chunk-Index"), ("total", "X-Chunk-Total")):
        v = meta.get(key)
        if not isinstance(v, str) or not re.fullmatch(r"0|[1-9][0-9]{0,5}", v):
            raise _bad(field, f"{field} must be a whole number.")
        out[key] = int(v)
    for key, field in (("sha256", "X-Chunk-Sha256"), ("fileSha256", "X-File-Sha256")):
        v = meta.get(key)
        if v is None and key == "fileSha256":
            continue
        if not isinstance(v, str) or not SHA256_HEX.fullmatch(v.lower()):
            raise _bad(field, f"{field} must be a sha256 in hex.")
        out[key] = v.lower()
    if out["index"] >= out["total"]:
        raise _bad("X-Chunk-Index", "X-Chunk-Index must be below X-Chunk-Total.")
    return out


def _private_dirs(folder):
    """Create uploads/ and its pending/ or accepted/ subfolder with 0700 permissions."""
    detached.make_private_dir(folder.parent)
    detached.make_private_dir(folder)


def _write_chunk(path, offset, data):
    """Write a chunk at offset in a private pending file; return False if earlier bytes are missing."""
    _private_dirs(path.parent)
    fd = os.open(
        path,
        os.O_RDWR
        | os.O_CREAT
        | getattr(os, "O_BINARY", 0)
        | getattr(os, "O_NOFOLLOW", 0),
        0o600,
    )
    with os.fdopen(fd, "r+b") as f:
        if os.fstat(f.fileno()).st_size < offset:
            return False
        f.truncate(offset)
        f.seek(offset)
        f.write(data)
        f.flush()
        os.fsync(f.fileno())
    return True


def _file_sha256(path):
    h = hashlib.sha256()
    with Path(path).open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()
