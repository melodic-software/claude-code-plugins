from __future__ import annotations

import argparse
import contextlib
import os
import re
import shutil
import stat
import sys
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import detached  # noqa: E402  (beside this file; sys.path is set just above)
import session_bridge  # noqa: E402

MAX_BYTES = 50 * 1024 * 1024
MAX_FILES = 2000
READY = re.compile(r"liveserve: serving http://127\.0\.0\.1:([0-9]{1,5})/")
START_SECONDS = 10.0
MARKER = "python" if detached.WINDOWS else "liveserve.py"
CSP = "default-src 'self'; connect-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'"
HEADERS = {
    "Content-Security-Policy": CSP,
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
    "Cache-Control": "no-store",
    "Cross-Origin-Opener-Policy": "same-origin",
}
SENDING = 16
WAIT = 10.0
CHUNK = 64 * 1024
TEXT = "text/plain; charset=utf-8"
TYPES = {
    ".html": "text/html; charset=utf-8",
    ".htm": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".mjs": "text/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json",
    ".map": "application/json",
    ".txt": TEXT,
    ".svg": "image/svg+xml",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".webp": "image/webp",
    ".avif": "image/avif",
    ".ico": "image/x-icon",
    ".woff": "font/woff",
    ".woff2": "font/woff2",
    ".ttf": "font/ttf",
    ".otf": "font/otf",
    ".wasm": "application/wasm",
    ".mp4": "video/mp4",
    ".webm": "video/webm",
}
_REPARSE = 0x400


class BuildRefusedError(ValueError):
    pass


BuildRefused = BuildRefusedError


def _linked(st):
    return stat.S_ISLNK(st.st_mode) or bool(
        getattr(st, "st_file_attributes", 0) & _REPARSE
    )


def scan_build(src):
    root = Path(src)
    try:
        st = os.lstat(root)
    except OSError as exc:
        raise BuildRefused(f"no build folder at {root}") from exc
    if _linked(st) or not stat.S_ISDIR(st.st_mode):
        raise BuildRefused(f"{root} is not a folder")
    files, total, stack = [], 0, [()]
    while stack:
        rel = stack.pop()
        with os.scandir(root.joinpath(*rel)) as it:
            entries = sorted(it, key=lambda e: e.name)
        for e in entries:
            where = "/".join((*rel, e.name))
            if e.name.startswith("."):
                raise BuildRefused(f"the build folder holds a hidden name: {where}")
            st = os.lstat(root.joinpath(*rel, e.name))
            if e.is_symlink() or _linked(st):
                raise BuildRefused(f"the build folder holds a link: {where}")
            if stat.S_ISDIR(st.st_mode):
                stack.append((*rel, e.name))
            elif stat.S_ISREG(st.st_mode):
                if st.st_nlink != 1:
                    raise BuildRefused(f"the build folder holds a hard link: {where}")
                files.append(((*rel, e.name), st.st_size, (st.st_dev, st.st_ino)))
                total += st.st_size
                if len(files) > MAX_FILES:
                    raise BuildRefused(
                        f"the build folder holds more than {MAX_FILES} files"
                    )
                if total > MAX_BYTES:
                    raise BuildRefused(
                        f"the build folder holds more than {MAX_BYTES // (1024 * 1024)} MB"
                    )
            else:
                raise BuildRefused(
                    f"the build folder holds something that is not a file or a folder: {where}"
                )
    return files


def copy_build(src, dest):
    base = Path(src).resolve()
    files = scan_build(base)
    dest = Path(dest)
    if dest.is_symlink() or dest.parent.is_symlink():
        raise BuildRefused(f"{dest} or its folder is a link")
    shutil.rmtree(dest, ignore_errors=True)
    detached.make_private_dir(dest)
    try:
        for rel, size, ident in files:
            _copy_one(base, rel, size, ident, dest)
    except BaseException:
        shutil.rmtree(dest, ignore_errors=True)
        raise
    return len(files)


def _copy_one(base, rel, size, ident, dest):
    source, name = base.joinpath(*rel), "/".join(rel)
    if source.parent.resolve() != base.joinpath(*rel[:-1]):
        raise BuildRefused(f"{name} changed while it was copied")
    flags = (
        os.O_RDONLY
        | getattr(os, "O_NOFOLLOW", 0)
        | getattr(os, "O_NONBLOCK", 0)
        | getattr(os, "O_BINARY", 0)
    )
    try:
        fd = os.open(source, flags)
    except OSError as exc:
        raise BuildRefused(f"{name} cannot be read: {exc.strerror or exc}") from exc
    with os.fdopen(fd, "rb") as f:
        st = os.fstat(f.fileno())
        data = f.read(size + 1) if stat.S_ISREG(st.st_mode) else b""
        if (
            not stat.S_ISREG(st.st_mode)
            or _linked(os.lstat(source))
            or len(data) != size
            or st.st_nlink != 1
            or (st.st_dev, st.st_ino) != ident
        ):
            raise BuildRefused(f"{name} changed while it was copied")
    detached.make_private_dir(dest.joinpath(*rel[:-1]))
    with detached.open_private(dest.joinpath(*rel), "wb") as out:
        out.write(data)


def resolve(root, target):
    path = urllib.parse.urlsplit(target).path
    if not path.startswith("/"):
        return None
    try:
        text = urllib.parse.unquote(path, errors="strict")
    except UnicodeDecodeError:
        return None
    if any(c in text for c in "\\\0:"):
        return None
    parts = [p for p in text.split("/") if p]
    if any(p.startswith(".") for p in parts):
        return None
    try:
        real = root.joinpath(*parts).resolve(strict=True)
        if real.is_dir():
            real = (real / "index.html").resolve(strict=True)
    except (OSError, RuntimeError):
        return None
    if not real.is_relative_to(root) or any(
        p.startswith(".") for p in real.relative_to(root).parts
    ):
        return None
    return real if real.is_file() else None


class Handler(BaseHTTPRequestHandler):
    server_version = "liveserve"
    sys_version = ""
    protocol_version = "HTTP/1.1"
    timeout = 30

    def __getattr__(self, name):
        if name.startswith("do_"):
            return self.refuse
        raise AttributeError(name)

    def log_message(self, format, *args):
        pass

    def end_headers(self):
        for k, v in HEADERS.items():
            self.send_header(k, v)
        super().end_headers()

    def answer(self, code, body, ctype, extra=None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def refuse(self):
        self.close_connection = True
        self.answer(
            405,
            b"Method not allowed\n",
            TEXT,
            {"Allow": "GET, HEAD", "Connection": "close"},
        )

    def do_GET(self):
        if (
            self.headers.get("Transfer-Encoding")
            or self.headers.get("Content-Length", "0").strip() != "0"
        ):
            self.close_connection = True
        f = resolve(self.server.root, self.path)
        if f is None:
            return self.answer(404, b"Not found\n", TEXT)
        if not self.server.sending.acquire(timeout=WAIT):
            return self.answer(503, b"Busy\n", TEXT, {"Retry-After": "5"})
        try:
            with Path(f).open("rb") as src:
                size = os.fstat(src.fileno()).st_size
                self.send_response(200)
                self.send_header(
                    "Content-Type",
                    TYPES.get(f.suffix.lower(), "application/octet-stream"),
                )
                self.send_header("Content-Length", str(size))
                self.end_headers()
                if self.command != "HEAD":
                    shutil.copyfileobj(src, self.wfile, CHUNK)
        except OSError:
            self.close_connection = True
        finally:
            self.server.sending.release()

    def do_HEAD(self):
        self.do_GET()


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = False

    def __init__(self, root, port=0):
        self.root = Path(root).resolve(strict=True)
        self.sending = threading.BoundedSemaphore(SENDING)
        super().__init__(("127.0.0.1", port), Handler)

    def server_bind(self):
        session_bridge.bind_without_lookup(self)


def spawn(root, log, env=None):
    proc = detached.spawn(
        detached.python(str(HERE / "liveserve.py"), "--root", str(root)),
        log=log,
        env=env,
        cwd=root,
    )
    deadline = time.monotonic() + float(
        os.environ.get("SHARED_LIVESERVE_SECONDS") or START_SECONDS
    )
    while time.monotonic() < deadline:
        with contextlib.suppress(OSError):
            m = READY.search(Path(log).read_text(encoding="utf-8", errors="replace"))
            if m:
                return proc, int(m.group(1))
        if proc.poll() is not None:
            return proc, None
        time.sleep(0.05)
    proc.kill()
    proc.wait()
    return proc, None


def main(argv=None):
    p = argparse.ArgumentParser(
        description="Serve one live prototype's build folder on 127.0.0.1."
    )
    p.add_argument("--root", required=True)
    p.add_argument("--port", type=int, default=0)
    a = p.parse_args(argv)
    try:
        httpd = Server(a.root, a.port)
    except OSError as exc:
        print(f"liveserve: cannot serve {a.root}: {exc}", file=sys.stderr)
        return 2
    print(f"liveserve: serving http://127.0.0.1:{httpd.server_address[1]}/", flush=True)
    with contextlib.suppress(KeyboardInterrupt):
        httpd.serve_forever(poll_interval=0.5)
    return 0


if __name__ == "__main__":
    sys.exit(main())
