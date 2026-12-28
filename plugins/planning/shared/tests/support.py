from __future__ import annotations

import base64
import http.client
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from collections.abc import Mapping
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

if str(SHARED := Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(SHARED))

import detached

HERE = Path(__file__).resolve().parent
FIXTURES = HERE / "fixtures"

WINDOWS = os.name == "nt"
FAKE = str(FIXTURES / ("fake_cloudflared.py" if WINDOWS else "fake-cloudflared.sh"))
SHARE = SHARED / "share.py"


FIXTURE_TOKEN_HASH = "0" * 63 + "1"


def write_state_fixture(state, name, folder=FIXTURES):
    doc = json.loads(json.dumps(state))
    doc["credentials"]["owner"]["tokenHash"] = FIXTURE_TOKEN_HASH
    (Path(folder) / name).write_text(
        json.dumps(doc, ensure_ascii=False) + "\n", encoding="utf-8"
    )


def tmpdir(case):
    d = Path(tempfile.mkdtemp(prefix="shared-test-"))
    case.addCleanup(shutil.rmtree, d, ignore_errors=True)
    return d


def call(
    port: int, method: str, path: str, *args: Any, **opts: Any
) -> tuple[int, dict[str, str], Any]:
    if len(args) > 2:
        raise TypeError(
            f"call() takes at most 5 positional arguments ({3 + len(args)} given)"
        )
    body = args[0] if len(args) >= 1 else opts.pop("body", None)
    headers = args[1] if len(args) >= 2 else opts.pop("headers", None)
    raw = opts.pop("raw", None)
    timeout = opts.pop("timeout", 10)
    if opts:
        raise TypeError(f"call() got unexpected keyword arguments: {sorted(opts)}")
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)
    try:
        h = {"Host": f"127.0.0.1:{port}"}
        if body is not None:
            raw = json.dumps(body).encode("utf-8")
            h["Content-Type"] = "application/json"
        h.update(headers or {})
        conn.putrequest(method, path, skip_host=True, skip_accept_encoding=True)
        for k, v in h.items():
            conn.putheader(k, v)
        if raw is not None and "Content-Length" not in h:
            conn.putheader("Content-Length", str(len(raw)))
        conn.endheaders(raw)
        resp = conn.getresponse()
        data = resp.read()
        try:
            parsed = json.loads(data) if data else None
        except ValueError:
            parsed = data
        return resp.status, dict(resp.getheaders()), parsed
    finally:
        conn.close()


def raw_exchange(port: int, data: bytes, *, wait: float = 5.0) -> tuple[bytes, bool]:
    with socket.create_connection(("127.0.0.1", port), timeout=wait) as s:
        s.sendall(data)
        got, closed = b"", False
        deadline = time.monotonic() + wait
        while time.monotonic() < deadline:
            s.settimeout(max(0.05, deadline - time.monotonic()))
            try:
                chunk = s.recv(65536)
            except TimeoutError:
                break
            except ConnectionResetError:
                closed = True
                break
            if not chunk:
                closed = True
                break
            got += chunk
        return got, closed


def raw_head(
    port: int, line: str, headers: Mapping[str, object] | None = None
) -> bytes:
    fields = {"Host": f"127.0.0.1:{port}", **(headers or {})}
    head = "".join(f"{k}: {v}\r\n" for k, v in fields.items())
    return f"{line}\r\n{head}\r\n".encode("latin-1")


def read_to_close(s: socket.socket) -> bytes:
    got = b""
    while chunk := s.recv(4096):
        got += chunk
    return got


def wait_for(predicate, seconds=10.0, step=0.1):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        got = predicate()
        if got:
            return got
        time.sleep(step)
    return predicate()


def outside_cloudflared(
    case: Any, url_arg: str, log: Any, *extra: str, **opts: Any
) -> tuple[Any, str]:
    named = opts.pop("named", True)
    environ = opts.pop("environ", None)
    if opts:
        raise TypeError(
            f"outside_cloudflared() got unexpected keyword arguments: {sorted(opts)}"
        )
    args = ["tunnel", "--no-autoupdate", "--url", url_arg, *extra]
    environ = dict(environ or os.environ)
    if not named:
        cmd = [sys.executable, FAKE] if FAKE.endswith(".py") else [FAKE]
    elif WINDOWS:
        base = Path(detached.interpreter())
        where = tmpdir(case)
        for dll in base.parent.glob("*.dll"):
            shutil.copy2(dll, where / dll.name)
        cmd = [str(shutil.copy2(base, where / "cloudflared.exe")), FAKE]
        environ["PYTHONHOME"] = sys.base_prefix
    else:
        bash = shutil.which("bash")
        assert bash is not None
        cmd = [
            str(shutil.copy(Path(bash).resolve(), tmpdir(case) / "cloudflared")),
            FAKE,
        ]
    proc = detached.spawn([*cmd, *args], log=log, env=environ)
    case.addCleanup(lambda: (proc.kill(), proc.wait()))
    url = wait_for(
        lambda: (
            (
                m := re.search(
                    r"https://fake-[0-9a-f]{12}\.trycloudflare\.com",
                    log.read_text(encoding="utf-8", errors="replace"),
                )
            )
            and m.group(0)
        )
    )
    if not url and named:
        case.skipTest(
            f"a program named cloudflared could not run here: {log.read_text(encoding='utf-8', errors='replace')[-300:]}"
        )
    case.assertTrue(url)
    return proc, url


NO_CONNECTOR_PAGE = (
    b"<!DOCTYPE html><html><head><title>Cloudflare Tunnel error | interview.example.com | Cloudflare</title></head><body>\n"
    b'<h1 class="inline-block md:block mr-2 md:mb-2 font-light text-60 md:text-3xl text-black-dark leading-tight"\n'
    b'                    >\n                        <span data-translate="error">Error</span>\n                        <span>1033</span>\n'
    b"                    </h1>\n<script>properties:{errorCode: 1033 }</script></body></html>"
)


class QuietHandler(BaseHTTPRequestHandler):
    def log_message(self, *args: object) -> None:
        pass

    def answer(self, code: int, body: bytes, kind: str = "application/json") -> None:
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def serve_loopback(
    handler: type[BaseHTTPRequestHandler], case: unittest.TestCase | None = None
) -> tuple[ThreadingHTTPServer, str]:
    server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    if case is not None:
        case.addCleanup(lambda: (server.shutdown(), server.server_close()))
    return server, f"http://127.0.0.1:{server.server_address[1]}"


class FakeCloudflare:
    def __init__(
        self,
        case=None,
        edge=(530, NO_CONNECTOR_PAGE),
        api_status=200,
        connections=(),
        config=None,
    ):
        self.edge, self.api_status, self.puts, self.probes, self.api_gets = (
            edge,
            api_status,
            [],
            [],
            [],
        )
        self.connections, self.config = list(connections), config
        self.raced = None
        fake = self

        class Handler(QuietHandler):
            def api(self, result):
                ok = fake.api_status == 200
                doc = {
                    "success": ok,
                    "errors": []
                    if ok
                    else [{"code": 10000, "message": "Authentication error"}],
                    "result": result if ok else None,
                }
                self.answer(fake.api_status, json.dumps(doc).encode())

            def do_GET(self):
                if not self.path.startswith("/accounts/"):
                    fake.probes.append((self.headers.get("Host"), self.path))
                    return self.answer(*fake.edge, kind="text/html")
                fake.api_gets.append(self.path)
                if self.path.endswith("/connections"):
                    lists = fake.connections
                    if lists and isinstance(lists[0], list):
                        return self.api(lists.pop(0) if len(lists) > 1 else lists[0])
                    return self.api(lists)
                config = (
                    fake.raced if fake.raced is not None and fake.puts else fake.config
                )
                return self.api(
                    {"config": config, "source": "cloudflare", "version": 1}
                )

            def do_PUT(self):
                body = json.loads(
                    self.rfile.read(int(self.headers.get("Content-Length") or 0))
                )
                fake.puts.append((self.path, self.headers.get("Authorization"), body))
                if fake.api_status == 200:
                    fake.config = body["config"]
                self.api({"config": fake.config})

        self.server, self.url = serve_loopback(Handler, case)


def connector(cid, ip="192.0.2.20"):
    return {
        "id": cid,
        "conns": [
            {
                "client_id": cid,
                "colo_name": "fake01",
                "origin_ip": ip,
                "is_pending_reconnect": False,
            }
        ],
        "run_at": "2026-10-29T00:00:00Z",
    }


_FREE = []


def free_edge():
    if not _FREE:
        _FREE.append(FakeCloudflare())
    return _FREE[0].url


CLOSED_ORIGIN = "http://127.0.0.1:1"


def env(**extra):
    out = dict(
        os.environ,
        SHARED_CLOUDFLARED=FAKE,
        SHARED_TUNNEL_SECONDS="10",
        SHARED_LEASE_ORIGIN=free_edge(),
        SHARED_CF_API=CLOSED_ORIGIN,
    )
    out.update({k: v for k, v in extra.items() if v is not None})
    for k in [k for k, v in extra.items() if v is None]:
        out.pop(k, None)
    return out


def server_log(folder: Path) -> str:
    return (folder / "server.log").read_text(encoding="utf-8")


def share(d, *args, environ=None, timeout=90):
    cmd = (
        [sys.executable, str(SHARE)]
        + (["--dir", str(d)] if d is not None else [])
        + list(args)
    )
    p = subprocess.run(
        cmd,
        capture_output=True,
        encoding="utf-8",
        timeout=timeout,
        env=environ or env(),
    )
    lines = [x for x in p.stdout.splitlines() if x.startswith("{")]
    return p.returncode, (json.loads(lines[-1]) if lines else None), p.stderr


class ShareCase(unittest.TestCase):
    def setUp(self):
        self.root = tmpdir(self)
        self.d = self.root / "topic" / "shared" / "po"
        self.addCleanup(self.stop_all)

    def stop_all(self):
        if self.d.is_dir():
            share(self.d, "stop")

    def session_record(self):
        return json.loads((self.d / ".shared-session.json").read_text(encoding="utf-8"))

    def owner_token(self):
        return (
            (self.d / ".owner-link")
            .read_text(encoding="utf-8")
            .strip()
            .split("#owner=", 1)[1]
        )

    def guest_port(self):
        return json.loads((self.d / ".shared-ports.json").read_text(encoding="utf-8"))[
            "guest"
        ]

    def control(self, method, path, body=None):
        s = self.session_record()
        return call(s["port"], method, path, body, {"X-Shared-Token": s["token"]})


class NamedTunnelLeaseCase(ShareCase):
    HOST = "interview.example.com"
    ACCOUNT = "fedcba9876543210fedcba9876543210"
    TUNNEL = "c0ffee00-0000-4000-8000-000000000001"
    SECRET = base64.b64encode(b"fake-tunnel-secret-for-tests-32b").decode()
    API_TEXT = "fake-api-token-for-tests"

    def setUp(self) -> None:
        super().setUp()
        self.args = self.root / "cf-args.txt"
        self.token = self.root / "tunnel.token"
        self.token.write_text(
            base64.b64encode(
                json.dumps(
                    {"a": self.ACCOUNT, "t": self.TUNNEL, "s": self.SECRET}
                ).encode()
            ).decode(),
            encoding="utf-8",
        )
        self.api = self.root / "api.token"
        self.api.write_text(self.API_TEXT + "\n", encoding="utf-8")
        for f in (self.token, self.api):
            Path(f).chmod(0o600)

    def argv(
        self,
        *extra: str,
        run_file: str | None = None,
        api_file: str | None = None,
        routed: bool = True,
    ) -> list[str]:
        return [
            "ensure-running",
            *extra,
            "--tunnel-hostname",
            self.HOST,
            "--tunnel-token-file",
            str(run_file or self.token),
            *(["--tunnel-api-token-file", str(api_file or self.api)] if routed else []),
        ]

    def cf_env(self, cf: FakeCloudflare, **extra: str) -> dict[str, str]:
        return env(
            **{
                "FAKE_CF_ARGS": str(self.args),
                "SHARED_LEASE_ORIGIN": cf.url,
                "SHARED_CF_API": cf.url,
                **extra,
            }
        )

    def ensure(self, cf: FakeCloudflare, *, lease: str | None = None, api: bool = True):
        environ = self.cf_env(
            cf,
            SHARED_LEASE_ORIGIN=lease or cf.url,
            SHARED_PROBE_ORIGIN=cf.url,
            SHARED_PROBE_SECONDS="3",
        )
        return share(self.d, *self.argv(routed=api), environ=environ)
