from __future__ import annotations

import contextlib
import http.client
import json
import shutil
import socket
import threading
import time
from pathlib import Path
from typing import Any

import detached
import live_sandbox
import liveserve
import session
import share as share_cli
import tunnel
from session import DomainError

LIVE_COPIES = "live"
CONTROL_PING_SECONDS = 0.75
CONTROL_PING_BYTES = 4096


class _PingSocket(socket.socket):
    def __init__(self) -> None:
        super().__init__()
        self.deadline = time.monotonic() + CONTROL_PING_SECONDS
        self.settimeout(CONTROL_PING_SECONDS)

    def remaining(self) -> float:
        seconds = self.deadline - time.monotonic()
        if seconds <= 0:
            raise TimeoutError
        return seconds

    def recv_into(self, buffer, nbytes=0, flags=0):
        self.settimeout(self.remaining())
        return super().recv_into(buffer, nbytes, flags)


def control_listener(port: int) -> bool:
    try:
        with _PingSocket() as sock:
            sock.connect(("127.0.0.1", port))
            sock.settimeout(sock.remaining())
            sock.sendall(
                f"GET /api/ping HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nConnection: close\r\n\r\n".encode(
                    "ascii"
                )
            )
            with http.client.HTTPResponse(sock) as response:
                response.begin()
                if (
                    response.status != 200
                    or response.headers.get_content_type() != "application/json"
                    or response.length is None
                    or not 0 < response.length <= CONTROL_PING_BYTES
                ):
                    return False
                body = response.read(CONTROL_PING_BYTES)
                if response.length:
                    return False
                p = json.loads(body)
    except (OSError, ValueError, RecursionError, http.client.HTTPException):
        return False
    return isinstance(p, dict) and "pid" in p and "dataDir" in p


class _SandboxTokenError(DomainError):
    pass


class QuickTunnelStarter:
    def __init__(self, app: Any) -> None:
        self.app, self.d = app, app.dir
        self.retry: dict[str, tuple[float, int]] = {}
        self._token_failures: dict[str, int] = {}
        self._ending: dict[str, tuple[str, bool]] = {}
        self._sandbox_lock = threading.Lock()

    def path(self, lid: str) -> Path:
        return tunnel.live_path(self.d, lid)

    def _port_problem(self, port: int) -> str | None:
        if port in (self.app.guest_port, self.app.control_port):
            return "A live prototype never runs on the session's own guest or control port."
        if self.app.is_control_listener(port):
            return f"Port {port} answers as a shared session's control listener, which is never tunneled."
        return None

    def check_port(self, port: int) -> None:
        if problem := self._port_problem(port):
            raise DomainError(400, "bad-field", problem, field="port")

    def _unsafe_target(self, entry: dict[str, Any], *, watch: bool) -> bool:
        target = entry["target"]
        if target["kind"] != "port":
            return False
        port, lid = target["port"], entry["id"]
        if watch and not self.listening(port):
            self.app.log.info(
                "live %s: nothing listens on port %d any more, so it ended", lid, port
            )
        elif problem := self._port_problem(port):
            self.app.log.warning(
                "live %s: closing tunnel to port %d. %s", lid, port, problem
            )
        else:
            return False
        self.forget(lid, entry, "failed")
        return True

    def serve(
        self, entry: dict[str, Any], fresh: bool = True
    ) -> tuple[int, dict[str, Any] | None]:
        target = entry["target"]
        if target["kind"] == "port":
            self.check_port(target["port"])
            return target["port"], None
        lid = entry["id"]
        if (self.d / LIVE_COPIES).is_symlink():
            raise DomainError(
                502,
                "live-failed",
                f"{LIVE_COPIES}/ in the data folder is a link, so no copy is made.",
            )
        dest = detached.make_private_dir(self.d / LIVE_COPIES) / lid
        if fresh:
            src = session._live_folder(str(self.d / target["folder"]), self.d)
            try:
                liveserve.copy_build(self.d / src, dest)
            except (liveserve.BuildRefused, OSError) as exc:
                raise DomainError(
                    400,
                    "bad-field",
                    f"The build folder cannot be served: {exc}",
                    field="folder",
                ) from None
        log = self.path(lid).with_suffix(".serve.log")
        detached.make_private_dir(log.parent)
        proc, port = liveserve.spawn(dest, log, env=tunnel.child_env())
        start = detached.started(proc.pid) if port else None
        if port is None or start is None:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
            raise DomainError(
                502, "live-failed", "The live prototype's static server did not start."
            )
        detached.release(proc)
        return port, {
            "pid": proc.pid,
            "marker": liveserve.MARKER,
            "processStart": start,
            "port": port,
        }

    def _sandbox(
        self, entry: dict[str, Any], running: dict[str, Any] | None = None
    ) -> live_sandbox.LiveSandbox | None:
        app = self.app
        if (
            running is not None
            and live_sandbox.is_quick_live_url(running.get("url"))
            and tunnel.config(running) == ("", "")
        ):
            return None
        try:
            sandbox = live_sandbox.read_sandbox_config(self.d)
            if running is not None and (
                not sandbox
                or tunnel.config(running) != (sandbox.hostname, sandbox.token_file)
                or running.get("url") != f"https://{sandbox.hostname}"
                or self._busy(entry["id"], sandbox.hostname)
            ):
                raise ValueError("The live sandbox no longer matches this prototype.")
            if sandbox:
                check = live_sandbox.check_sandbox(
                    sandbox,
                    self.d,
                    interview_hosts=(app.tunnel_host, app.retired_host),
                )
                if check.conflict:
                    raise ValueError(check.conflict)
                if check.token_problem:
                    if running is None:
                        app.session.set_live_sandbox_hostname("")
                        app.log.warning(
                            "live sandbox validation failed: %s",
                            app.loggable(check.token_problem),
                        )
                    raise _SandboxTokenError(
                        400,
                        "bad-field",
                        "Check the live sandbox and interview token files.",
                    )
        except (OSError, ValueError) as exc:
            app.log.warning(
                "live sandbox validation failed: %s", self.app.loggable(exc)
            )
            app.session.set_live_sandbox_hostname("")
            raise DomainError(
                400,
                "bad-field",
                "Check the live sandbox token files and use a separate site and named tunnel from the interview.",
            ) from None
        if sandbox and not sandbox.api_file and entry["target"]["kind"] == "folder":
            raise DomainError(
                400,
                "bad-field",
                "Folder targets choose an ephemeral port and need live_sandbox_api_token_file to route the sandbox.",
                field="folder",
            )
        app.session.set_live_sandbox_hostname(sandbox.hostname if sandbox else "")
        return sandbox

    def _busy(self, lid: str, hostname: str) -> bool:
        origin = f"https://{hostname}"
        return any(
            e["id"] != lid and e["status"].get("url") == origin
            for e in self.app.session.live_entries()
        ) or any(
            rec["id"] != lid and "endedAt" not in rec and rec.get("url") == origin
            for _, rec in tunnel.live_records(self.d)
        )

    @contextlib.contextmanager
    def _reserve(self, lid: str, sandbox: live_sandbox.LiveSandbox | None):
        if not sandbox:
            yield
            return
        busy = DomainError(
            409,
            "live-busy",
            "Another live prototype is using the sandbox. Stop it first.",
        )
        if not self._sandbox_lock.acquire(blocking=False):
            raise busy
        try:
            if self._busy(lid, sandbox.hostname):
                raise busy
            yield
        finally:
            self._sandbox_lock.release()

    def _connect(
        self,
        path: Path,
        port: int,
        sandbox: live_sandbox.LiveSandbox | None,
        *,
        server: dict[str, Any] | None = None,
        fresh: bool = False,
    ) -> str:
        named = sandbox if sandbox and sandbox.api_file else None
        known: frozenset[str] = frozenset()
        if named:
            known = share_cli.ours(*(rec for _, rec in tunnel.live_records(self.d)))
        if fresh:
            connector = (tunnel.read_live(path) or {}).get("connector")
            tunnel.write_live(
                path,
                {
                    "id": path.stem,
                    "port": port,
                    **({"connector": connector} if connector else {}),
                    **({"server": server} if server else {}),
                },
            )
        if sandbox:
            if named:
                why, _ = share_cli.route(named, port, known=known)
            else:
                why, _ = share_cli.link_holder(sandbox.hostname)
            if why:
                self.app.log.warning(
                    "live %s: sandbox ingress refused: %s",
                    path.stem,
                    self.app.loggable(why),
                )
                raise tunnel.TunnelDown("The live sandbox ingress could not be set.")
        rec = tunnel.start_live(path, port, server=server, fresh=fresh, sandbox=sandbox)
        if named:
            try:
                why, _ = share_cli.confirm(named, port, rec, known=known)
            except Exception as exc:
                why = str(exc) or type(exc).__name__
            if why:
                self.app.log.warning(
                    "live %s: sandbox confirmation failed: %s",
                    path.stem,
                    self.app.loggable(why),
                )
                tunnel.end_live(path, "failed")
                raise tunnel.TunnelDown(
                    "The live sandbox ingress could not be confirmed."
                )
        return rec["url"]

    def start(self, entry: dict[str, Any]) -> str:
        if not tunnel.binary():
            raise DomainError(
                503,
                "live-unavailable",
                f"A live prototype needs cloudflared: {tunnel.MISSING}",
            )
        lid, path = entry["id"], self.path(entry["id"])
        sandbox = self._sandbox(entry)
        with self._reserve(lid, sandbox):
            tunnel.end_live(path, "stopped")
            port, srv = self.serve(entry)
            try:
                url = self._connect(path, port, sandbox, server=srv, fresh=True)
            except (tunnel.TunnelDown, TimeoutError, OSError) as exc:
                if srv:
                    detached.stop(srv["pid"], srv["marker"], srv["processStart"])
                self.end(entry, "failed")
                self.app.log.warning(
                    "live %s: the tunnel did not start: %s",
                    lid,
                    self.app.loggable(str(exc), 300),
                )
                raise DomainError(
                    502,
                    "live-failed",
                    "The live prototype's tunnel did not start. It waits for Approve again.",
                ) from None
        self.retry.pop(lid, None)
        return url

    def end(self, entry: dict[str, Any], reason: str):
        done = tunnel.end_live(self.path(entry["id"]), reason)
        if entry["target"]["kind"] == "folder":
            shutil.rmtree(self.d / LIVE_COPIES / entry["id"], ignore_errors=True)
        elif done is not None:
            self.app.log.info(
                "live %s: its tunnel ended; the server on port %d keeps running (the owner's own)",
                entry["id"],
                entry["target"]["port"],
            )
        return done

    def stop(self, entry: dict[str, Any]) -> None:
        self.retry.pop(entry["id"], None)
        self._token_failures.pop(entry["id"], None)
        self.end(entry, "stopped")

    def forget(
        self, lid: str, entry: dict[str, Any], reason: str, *, record: bool = True
    ) -> None:
        app = self.app
        self.retry.pop(lid, None)
        self._token_failures.pop(lid, None)
        self._ending[lid] = (reason, record)
        self.end(entry, reason)
        if record:
            if app.session.live_status(lid) == "starting":
                app.session.live_start_failed(lid)
            elif app.session.live_ended(lid, reason):
                app.changed()
        with app._live_lock:
            app._live_begun.pop(lid, None)
        self._ending.pop(lid, None)

    def restart(
        self,
        entry: dict[str, Any],
        rec: dict[str, Any],
        server_ok: bool,
        sandbox: live_sandbox.LiveSandbox | None,
    ) -> str:
        path = self.path(entry["id"])
        with self._reserve(entry["id"], sandbox):
            srv = None
            if entry["target"]["kind"] == "folder" and server_ok:
                port = rec["server"]["port"]
            else:
                if not server_ok:
                    tunnel.end_live(path, "failed")
                port, srv = self.serve(entry, fresh=False)
            try:
                return self._connect(path, port, sandbox, server=srv)
            except BaseException:
                if srv:
                    detached.stop(srv["pid"], srv["marker"], srv["processStart"])
                raise

    @staticmethod
    def listening(port: int) -> bool:
        try:
            socket.create_connection(("127.0.0.1", port), timeout=0.5).close()
            return True
        except OSError:
            return False

    def _handle_restart_failure(
        self, lid: str, entry: dict[str, Any], fails: int, exc: Exception
    ) -> None:
        app = self.app
        with app._live_lock:
            gone = (
                lid not in app._live_begun or app.session.live_status(lid) != "running"
            )
        if gone:
            self.retry.pop(lid, None)
            self.end(entry, "stopped")
            return
        fails += 1
        restarts, backoff, max_backoff = app.live_restart_policy()
        app.log.warning(
            "live %s: restart %d of %d failed: %s",
            lid,
            fails,
            restarts,
            self.app.loggable(str(exc), 300),
        )
        if fails < restarts:
            self.retry[lid] = (
                time.monotonic() + min(max_backoff, backoff * 2 ** (fails - 1)),
                fails,
            )
            return
        self.forget(lid, entry, "failed")

    def _handle_token_failure(
        self, lid: str, entry: dict[str, Any], exc: _SandboxTokenError
    ) -> None:
        limit = self.app.live_restart_policy()[0]
        failures = self._token_failures.get(lid, 0) + 1
        self.app.log.warning(
            "live %s: token check %d of %d failed. %s", lid, failures, limit, exc
        )
        if failures < limit:
            self._token_failures[lid] = failures
        else:
            self.forget(lid, entry, "failed")

    def _watch_one(self, lid: str, entry: dict[str, Any]) -> None:
        app = self.app
        if lid in self._ending:
            reason, record = self._ending[lid]
            self.forget(lid, entry, reason, record=record)
            return
        rec = tunnel.read_live(self.path(lid)) or {}
        if rec.get("reason") == "stopped":
            self.forget(lid, entry, "stopped")
            return
        if self._unsafe_target(entry, watch=True):
            return
        try:
            sandbox = self._sandbox(entry, running=rec)
        except _SandboxTokenError as exc:
            self._handle_token_failure(lid, entry, exc)
            return
        except DomainError:
            self.forget(lid, entry, "failed")
            return
        self._token_failures.pop(lid, None)
        server_ok = entry["target"]["kind"] == "port" or tunnel.server_running(rec)
        if "endedAt" not in rec and server_ok and tunnel.tunnel_running(rec):
            self.retry.pop(lid, None)
            return
        when, fails = self.retry.get(lid, (0.0, 0))
        if (
            time.monotonic() < when
            or app.session.live_status(lid) != "running"
            or app._stop.is_set()
        ):
            return
        try:
            url = self.restart(entry, rec, server_ok, sandbox)
        except (DomainError, tunnel.TunnelDown, TimeoutError, OSError) as exc:
            self._handle_restart_failure(lid, entry, fails, exc)
            return
        self.retry.pop(lid, None)
        try:
            moved = app.session.live_moved(lid, url)
        except DomainError:
            moved = None
        if moved is None:
            self.forget(lid, entry, "failed")
        elif moved:
            app.log.info("live %s: restarted at a new address", lid)
            app.changed()
        else:
            self.forget(lid, entry, "stopped", record=False)

    @contextlib.contextmanager
    def _supervise(self, lid: str, action: str):
        try:
            yield
        except Exception:
            self.app.log.exception("live %s: %s failed", self.app.loggable(lid), action)

    def watch(self) -> None:
        with self.app._live_lock:
            begun = dict(self.app._live_begun)
        for lid, entry in begun.items():
            with self._supervise(lid, "watch"):
                self._watch_one(lid, entry)

    def _resume_one(self, entry: dict[str, Any]) -> None:
        lid = entry["id"]
        rec = tunnel.read_live(self.path(lid))
        if (
            entry["status"]["kind"] == "running"
            and rec
            and "endedAt" not in rec
            and (tunnel.tunnel_running(rec) or tunnel.server_running(rec))
        ):
            if self._unsafe_target(entry, watch=False):
                return
            if entry["status"]["url"] == rec.get("url"):
                try:
                    self._sandbox(entry, running=rec)
                except DomainError:
                    self.forget(lid, entry, "failed")
                return
        reason = "stopped" if rec and rec.get("reason") == "stopped" else "failed"
        self.forget(lid, entry, reason)

    def resume(self) -> None:
        app = self.app
        for e in app.session.live_entries():
            if e["status"]["kind"] not in ("starting", "running"):
                continue
            lid = e["id"]
            app._live_begun[lid] = e
            with self._supervise(lid, "resume"):
                self._resume_one(e)
        for path, rec in tunnel.live_records(self.d):
            if "endedAt" not in rec and rec["id"] not in app._live_begun:
                with self._supervise(rec["id"], "cleanup"):
                    tunnel.end_live(path, "failed")
