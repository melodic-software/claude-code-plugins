from __future__ import annotations

import argparse
import contextlib
import json
import os
import re
import sys
import time
import urllib.parse
from dataclasses import dataclass
from pathlib import Path
from typing import Any, NoReturn

if str(HERE := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(HERE))

import detached

RECORD = ".shared-tunnel.json"
LOG = "cloudflared.log"
LOCK = ".shared-tunnel.lock"
_LABEL = r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
HOSTNAME = re.compile(rf"(?=.{{4,253}}\Z)(?:{_LABEL}\.)+[a-z][a-z0-9-]{{0,61}}[a-z0-9]")
URL = re.compile(rf"https://(?!api\.){_LABEL}\.trycloudflare\.com")
# https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/trycloudflare/
BANNER = re.compile(r"\|\s+(" + URL.pattern + r")/?\s+\|")
# https://github.com/cloudflare/cloudflared/blob/2026.9.3/connection/observer.go
READY = re.compile(r"Registered tunnel connection")
CONNECTOR = re.compile(
    r"Generated Connector ID: ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})"
)
START_SECONDS = 30.0
RETIRE_SECONDS = 600.0
# TUNNEL_TOKEN takes precedence over --token-file: https://github.com/cloudflare/cloudflared/blob/2026.9.3/cmd/cloudflared/tunnel/subcommands.go
TOKEN_ENV = (
    "TUNNEL_TOKEN",
    "TUNNEL_TOKEN_FILE",
    "CLOUDFLARE_API_TOKEN",
    "CF_API_TOKEN",
)
EXE = "cloudflared.exe" if detached.WINDOWS else "cloudflared"
MISSING = "missing prerequisite: cloudflared (not on PATH; see the planning plugin's prerequisites.json)"


class TunnelDownError(Exception):
    pass


TunnelDown = TunnelDownError


def binary():
    return os.environ.get("SHARED_CLOUDFLARED") or detached.which("cloudflared")


def _command(exe, port, hostname="", token_file=""):
    head = detached.python(exe) if exe.endswith(".py") else [exe]
    if hostname:
        # https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/configure-tunnels/run-parameters/
        return [*head, "tunnel", "--no-autoupdate", "run", "--token-file", token_file]
    return [*head, "tunnel", "--no-autoupdate", "--url", f"http://127.0.0.1:{port}"]


def child_env():
    return {k: v for k, v in os.environ.items() if k.upper() not in TOKEN_ENV}


def hostname_problem(hostname: str) -> str | None:
    if not HOSTNAME.fullmatch(hostname or ""):
        return f"the tunnel hostname must be a DNS name such as interview.example.com, got {hostname!r}"
    if hostname == "trycloudflare.com" or hostname.endswith(".trycloudflare.com"):
        return "a trycloudflare.com address is a quick tunnel's: leave the tunnel hostname empty for one"
    return None


def token_path(path: str) -> str:
    return str(Path(path).expanduser()) if path.startswith("~") else path


def token_file_problem(
    path: str, what: str = "tunnel token file", option: str = "tunnel_token_file"
) -> str | None:
    if not path:
        return f"a named tunnel needs its {what} (the {option} option)"
    p = Path(path)
    if not p.is_absolute():
        return f"the {what} must be an absolute path, got {path!r}"
    try:
        st = p.stat()
    except OSError:
        return f"the {what} {path} does not exist"
    if not p.is_file() or not st.st_size:
        return f"the {what} {path} is not a file with a token in it"
    if not os.access(p, os.R_OK):
        return f"the {what} {path} cannot be read"
    if detached.WINDOWS:
        return _acl_problem(path, what)
    if st.st_mode & 0o077:
        return f"the {what} {path} can be read by other users: run chmod 600 on it"
    return None


EVERYONE = "S-1-1-0"
WINDOWS_ALLOWED = ("S-1-5-18", "S-1-5-32-544", "S-1-3-4")


def _acl_problem(path, what="tunnel token file"):
    got = _windows_acl(path)
    if got is None:
        return f"the permissions of the {what} {path} cannot be read"
    me, sids = got
    others = sorted(set(sids) - {me, *WINDOWS_ALLOWED})
    if others:
        return (
            f"the {what} {path} can be read by others ({', '.join(others)}): allow only your account, SYSTEM and"
            f' Administrators (icacls "{path}" /inheritance:r /grant:r "%USERNAME%:F" SYSTEM:F *S-1-5-32-544:F)'
        )
    return None


def _windows_acl(path):
    import ctypes
    from ctypes import wintypes

    advapi = ctypes.WinDLL("advapi32", use_last_error=True)
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    advapi.GetFileSecurityW.argtypes = [
        wintypes.LPCWSTR,
        wintypes.DWORD,
        ctypes.c_void_p,
        wintypes.DWORD,
        ctypes.POINTER(wintypes.DWORD),
    ]
    advapi.GetSecurityDescriptorDacl.argtypes = [
        ctypes.c_void_p,
        ctypes.POINTER(wintypes.BOOL),
        ctypes.POINTER(ctypes.c_void_p),
        ctypes.POINTER(wintypes.BOOL),
    ]
    advapi.GetAce.argtypes = [
        ctypes.c_void_p,
        wintypes.DWORD,
        ctypes.POINTER(ctypes.c_void_p),
    ]
    advapi.ConvertSidToStringSidW.argtypes = [
        ctypes.c_void_p,
        ctypes.POINTER(wintypes.LPWSTR),
    ]
    advapi.OpenProcessToken.argtypes = [
        wintypes.HANDLE,
        wintypes.DWORD,
        ctypes.POINTER(wintypes.HANDLE),
    ]
    advapi.GetTokenInformation.argtypes = [
        wintypes.HANDLE,
        ctypes.c_int,
        ctypes.c_void_p,
        wintypes.DWORD,
        ctypes.POINTER(wintypes.DWORD),
    ]
    kernel.GetCurrentProcess.restype = wintypes.HANDLE
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel.LocalFree.argtypes = [ctypes.c_void_p]

    def sid_text(sid):
        out = wintypes.LPWSTR()
        if not advapi.ConvertSidToStringSidW(sid, ctypes.byref(out)):
            return None
        try:
            return out.value
        finally:
            kernel.LocalFree(out)

    token = wintypes.HANDLE()
    if not advapi.OpenProcessToken(
        kernel.GetCurrentProcess(), 0x0008, ctypes.byref(token)
    ):
        return None
    try:
        need = wintypes.DWORD()
        advapi.GetTokenInformation(token, 1, None, 0, ctypes.byref(need))
        buf = ctypes.create_string_buffer(need.value or 1)
        if not advapi.GetTokenInformation(token, 1, buf, need, ctypes.byref(need)):
            return None
        me = sid_text(ctypes.c_void_p.from_buffer(buf).value)
    finally:
        kernel.CloseHandle(token)
    need = wintypes.DWORD()
    advapi.GetFileSecurityW(path, 4, None, 0, ctypes.byref(need))
    if not me or not need.value:
        return None
    sd = ctypes.create_string_buffer(need.value)
    present, defaulted, acl = wintypes.BOOL(), wintypes.BOOL(), ctypes.c_void_p()
    if not advapi.GetFileSecurityW(
        path, 4, sd, need, ctypes.byref(need)
    ) or not advapi.GetSecurityDescriptorDacl(
        sd, ctypes.byref(present), ctypes.byref(acl), ctypes.byref(defaulted)
    ):
        return None
    if not present.value or not acl.value:
        # https://learn.microsoft.com/en-us/windows/win32/secauthz/null-dacls-and-empty-dacls
        return me, [EVERYONE]
    sids = []
    for i in range(ctypes.c_uint16.from_address(acl.value + 4).value):
        ace = ctypes.c_void_p()
        if not advapi.GetAce(acl, i, ctypes.byref(ace)):
            return None
        kind, flags = (
            ctypes.c_uint8.from_address(ace.value).value,
            ctypes.c_uint8.from_address(ace.value + 1).value,
        )
        if kind == 1 or flags & 0x08:
            continue
        sids.append((sid_text(ace.value + 8) or "?") if kind == 0 else "?")
    return me, sids


def config(rec: dict[str, Any] | None) -> tuple[str, str]:
    rec = rec or {}
    return rec.get("hostname") or "", rec.get("tokenFile") or ""


def _load(path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _has_pid(rec):
    return isinstance(rec, dict) and isinstance(rec.get("pid"), int)


def read(data_dir):
    rec = _load(Path(data_dir) / RECORD)
    return rec if _has_pid(rec) and isinstance(rec.get("url"), str) else None


def _write(path, rec):
    detached.write_private(path, json.dumps(rec, indent=2) + "\n")


def _identity(rec, marker="cloudflared"):
    return (
        rec["pid"],
        rec.get("marker") or marker,
        rec.get("processStart") or "unknown",
    )


def _legacy_start(rec):
    pid = rec["pid"]
    if pid == os.getpid() or not detached.alive(
        pid, rec.get("marker") or "cloudflared"
    ):
        return None
    args = detached.command_line(pid)
    if args is None or "tunnel" not in args or not _points_at(args, rec.get("port")):
        return None
    return detached.started(pid)


def _ours(data_dir, rec, held):
    if rec.get("processStart"):
        return detached.alive(*_identity(rec))
    start = _legacy_start(rec)
    if start is None:
        return False
    d = Path(data_dir)
    if held:
        _write(d / RECORD, {**rec, "processStart": start})
    else:
        with detached.locked(d / LOCK):
            if read(d) == rec:
                _write(d / RECORD, {**rec, "processStart": start})
    rec["processStart"] = start
    return True


def alive(data_dir, held=False):
    rec = read(data_dir)
    return rec if rec and _ours(data_dir, rec, held) else None


def host(url: object) -> str:
    if not isinstance(url, str) or "://" not in url:
        return ""
    return url.split("://", 1)[1].rstrip("/")


def _wait_url(proc, log, seconds, pattern=BANNER):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        try:
            m = pattern.search(log.read_text(encoding="utf-8", errors="replace"))
        except OSError:
            m = None
        if m:
            return m.group(1) if pattern.groups else m.group(0)
        if proc.poll() is not None:
            return None
        time.sleep(0.1)
    return None


@dataclass(frozen=True)
class NamedTunnel:
    hostname: str
    token_file: str
    api_file: str = ""


@dataclass(frozen=True)
class StartOptions:
    hostname: str = ""
    token_file: str = ""
    retired_entry: dict[str, Any] | None = None
    verify: Any = None
    path: Path | None = None
    log_name: str = LOG
    fields: dict[str, Any] | None = None


def _start_unreadable(pid):
    return TunnelDown(
        f"when cloudflared pid {pid} started cannot be read, so it could not be told from a later program with its pid"
    )


def _fail_start(
    proc: Any, hostname: str, log: Path, url: str | None, problem: str | None
) -> NoReturn:
    if proc.poll() is None:
        proc.kill()
        proc.wait()
    if problem:
        raise TunnelDown(f"not switching: {problem}; the current tunnel keeps running")
    if url is None:
        what = (
            f"no connection for {hostname}"
            if hostname
            else "no trycloudflare.com address"
        )
        raise TunnelDown(f"cloudflared printed {what} in time (log: {log})")
    raise _start_unreadable(proc.pid)


_DEFAULT_START_OPTIONS = StartOptions()


def _start(
    data_dir, port, opts: StartOptions = _DEFAULT_START_OPTIONS
) -> dict[str, Any]:
    hostname = opts.hostname
    token_file = opts.token_file
    problem = hostname and (
        hostname_problem(hostname) or token_file_problem(token_file)
    )
    if problem:
        raise TunnelDown(problem)
    exe = binary()
    if not exe:
        raise TunnelDown(MISSING)
    d = Path(data_dir)
    log = d / opts.log_name
    try:
        proc = detached.spawn(
            _command(exe, port, hostname, token_file), log=log, env=child_env(), cwd=d
        )
    except OSError as exc:
        raise TunnelDown(f"cloudflared did not start: {exc}") from exc
    seconds = float(os.environ.get("SHARED_TUNNEL_SECONDS") or START_SECONDS)
    url = (
        (f"https://{hostname}" if _wait_url(proc, log, seconds, READY) else None)
        if hostname
        else _wait_url(proc, log, seconds)
    )
    start = detached.started(proc.pid) if url else None
    problem = None
    if start is not None and opts.verify:
        try:
            problem = opts.verify(url)
        except Exception as exc:
            problem = f"the tunnel check did not run: {exc}"
    if start is None or problem:
        _fail_start(proc, hostname, log, url, problem)
    marker = Path(
        (detached.describe(proc.pid) or exe) if detached.WINDOWS else exe
    ).stem.lower()
    rec = {
        **(opts.fields or {}),
        "pid": proc.pid,
        "url": url,
        "port": port,
        "startedAt": time.time(),
        "marker": marker,
        "processStart": start,
        "adopted": False,
    }
    if hostname:
        rec.update(hostname=hostname, tokenFile=token_file)
        with contextlib.suppress(OSError):
            m = CONNECTOR.search(log.read_text(encoding="utf-8", errors="replace"))
            if m:
                rec["connector"] = m.group(1)
    if opts.retired_entry:
        rec["retired"] = opts.retired_entry
    _write(opts.path or d / RECORD, rec)
    detached.release(proc)
    return rec


def _retire_seconds():
    return float(os.environ.get("SHARED_RETIRE_SECONDS") or RETIRE_SECONDS)


def ensure(data_dir, port, named=("", ""), *, verify=None, fields=None):
    hostname, token_file = named or ("", "")
    d = Path(data_dir)
    with detached.locked(d / LOCK):
        rec = alive(d, held=True)
        if rec and rec.get("port") == port and config(rec) == (hostname, token_file):
            if fields and any(rec.get(k) != v for k, v in fields.items()):
                rec.update(fields)
                _write(d / RECORD, rec)
            return rec
        if (
            hostname
            and rec
            and rec.get("port") == port
            and rec["url"] == f"https://{hostname}"
        ):
            _end(rec)
            rec = None
        old = (rec or read(d) or {}).get("retired")
        keep = rec if rec and rec.get("port") == port else None
        entry = old
        if keep and verify is not None:
            entry = {
                k: keep[k]
                for k in (
                    "pid",
                    "url",
                    "marker",
                    "processStart",
                    "adopted",
                    "tokenFile",
                )
                if k in keep
            } | {"until": time.time() + _retire_seconds()}
        elif rec:
            _end(rec)
            entry = None if keep else old
        new = _start(
            d,
            port,
            StartOptions(
                hostname=hostname,
                token_file=token_file,
                retired_entry=entry,
                verify=verify if keep else None,
                fields=fields,
            ),
        )
        if keep and old:
            _end(old)
        return new


def fall_back(data_dir, port):
    d = Path(data_dir)
    with detached.locked(d / LOCK):
        rec = alive(d, held=True)
        old = (rec or read(d) or {}).get("retired")
        if rec:
            _end(rec)
        if tunnel_running(old) and URL.fullmatch(str(old.get("url"))):
            back = {k: v for k, v in old.items() if k != "until"} | {
                "port": port,
                "startedAt": time.time(),
            }
            _write(d / RECORD, back)
            return back
    return ensure(d, port)


def retired(data_dir):
    old = (read(data_dir) or {}).get("retired")
    if not _has_pid(old) or time.time() >= float(old.get("until") or 0):
        return None
    return old if detached.alive(*_identity(old)) else None


def sweep(data_dir):
    d = Path(data_dir)
    if "retired" not in (read(d) or {}) or retired(d):
        return False
    with detached.locked(d / LOCK):
        rec = read(d)
        old = (rec or {}).get("retired")
        if not old or retired(d):
            return False
        rec.pop("retired")
        _write(d / RECORD, rec)
        return _has_pid(old) and _end(old)


def _url_arg(args):
    found = []
    for i, a in enumerate(args):
        flag, eq, value = a.partition("=")
        if flag in ("--url", "-url"):
            found.append(value if eq else (args[i + 1] if i + 1 < len(args) else None))
    return found[0] if len(found) == 1 else None


def _points_at(args, port):
    try:
        target = urllib.parse.urlsplit(_url_arg(args) or "")
        to = (target.scheme, target.hostname, target.port)
    except ValueError:
        return False
    return isinstance(port, int) and to in (
        ("http", "127.0.0.1", port),
        ("http", "localhost", port),
    )


def adoptable(pid, port):
    name = detached.exe_name(pid)
    if name is None or (name.lower() != EXE if detached.WINDOWS else name != EXE):
        return f"no cloudflared runs as pid {pid}" + (
            f" (its program is {name})" if name else ""
        )
    args = detached.command_line(pid)
    if args is None:
        return f"the command line of cloudflared pid {pid} cannot be read, so the port it points at is unknown"
    if not _points_at(args, port):
        return f"cloudflared pid {pid} does not point at port {port} on this machine (its --url must be http://127.0.0.1:{port})"
    return None


def adopt(data_dir, pid, url, port):
    if not URL.fullmatch(url.rstrip("/")):
        raise TunnelDown(f"{url} is not a trycloudflare.com address")
    why = adoptable(pid, port)
    if why:
        raise TunnelDown(why)
    start = detached.started(pid)
    if start is None:
        raise _start_unreadable(pid)
    d = Path(data_dir)
    with detached.locked(d / LOCK):
        rec = {
            "pid": pid,
            "url": url.rstrip("/"),
            "port": port,
            "startedAt": time.time(),
            "marker": "cloudflared",
            "processStart": start,
            "adopted": True,
        }
        _write(d / RECORD, rec)
        return rec


def _end(rec):
    return not rec.get("adopted") and detached.stop(*_identity(rec))


def stop(data_dir):
    d = Path(data_dir)
    with detached.locked(d / LOCK):
        rec = read(d)
        old = (rec or {}).get("retired")
        if _has_pid(old):
            _end(old)
        stopped = bool(rec) and _ours(d, rec, True) and _end(rec)
        (d / RECORD).unlink(missing_ok=True)
        return stopped


LIVE_DIR = ".shared-live"


def live_path(data_dir: str | Path, lid: str) -> Path:
    return Path(data_dir) / LIVE_DIR / f"{lid}.json"


def read_live(path: Path) -> dict[str, Any] | None:
    rec = _load(path)
    return rec if isinstance(rec, dict) and isinstance(rec.get("id"), str) else None


def live_records(data_dir: str | Path) -> list[tuple[Path, dict[str, Any]]]:
    folder = Path(data_dir) / LIVE_DIR
    found = (
        ((p, read_live(p)) for p in sorted(folder.glob("*.json")))
        if folder.is_dir()
        else ()
    )
    return [(p, rec) for p, rec in found if rec]


def _live_folder(path):
    folder = Path(path).parent
    if folder.is_symlink():
        raise TunnelDown(f"{folder} is a link")
    return detached.make_private_dir(folder)


def _live_lock(path):
    _live_folder(path)
    return detached.locked(Path(path).with_suffix(".lock"))


def write_live(path, rec):
    _live_folder(path)
    _write(Path(path), rec)


def _server(rec):
    srv = rec.get("server")
    return _identity(srv, "liveserve") if _has_pid(srv) else None


def tunnel_running(rec: dict[str, Any] | None) -> bool:
    return _has_pid(rec) and detached.alive(*_identity(rec))


def server_running(rec: dict[str, Any] | None) -> bool:
    srv = _server(rec or {})
    return bool(srv) and detached.alive(*srv)


def start_live(
    path: Path,
    port: int,
    server: dict[str, Any] | None = None,
    fresh: bool = False,
    sandbox: NamedTunnel | None = None,
) -> dict[str, Any]:
    path = Path(path)
    hostname = sandbox.hostname if sandbox else ""
    if sandbox and (problem := hostname_problem(hostname)):
        raise TunnelDown(problem)
    if not binary():
        raise TunnelDown(MISSING)
    with _live_lock(path):
        rec = read_live(path) or {"id": path.stem}
        if not fresh and rec.get("reason") == "stopped":
            raise TunnelDown(f"live prototype {rec['id']} was stopped")
        if tunnel_running(rec):
            detached.stop(*_identity(rec))
        fields = {k: rec[k] for k in ("id", "server") if k in rec} | (
            {"server": server} if server else {}
        )
        new = _start(
            path.parent,
            port,
            StartOptions(
                hostname=hostname,
                token_file=sandbox.token_file if sandbox else "",
                path=path,
                log_name=f"{path.stem}.cloudflared.log",
                fields=fields,
            ),
        )
    valid = (
        hostname_problem(hostname) is None and new["url"] == f"https://{hostname}"
        if sandbox
        else isinstance(new["url"], str) and URL.fullmatch(new["url"]) is not None
    )
    if not valid:
        end_live(path, "failed")
        if sandbox:
            raise TunnelDown(
                "The live tunnel did not return the configured sandbox origin."
            )
        raise TunnelDown(f"{new['url']} is not a trycloudflare.com address")
    return new


def end_live(path, reason):
    if read_live(path) is None:
        return None
    with _live_lock(path):
        rec = read_live(path)
        if rec is None:
            return None
        stopped = []
        if _has_pid(rec) and detached.stop(*_identity(rec)):
            stopped.append("tunnel")
        srv = _server(rec)
        if srv and detached.stop(*srv):
            stopped.append("server")
        if "endedAt" not in rec:
            rec.update(endedAt=time.time(), reason=reason)
            write_live(path, rec)
    return {**rec, "stopped": stopped}


def sweep_live(data_dir, every=False, reason="failed"):
    out = []
    for path, rec in live_records(data_dir):
        if "endedAt" in rec or (
            not every and (tunnel_running(rec) or server_running(rec))
        ):
            continue
        done = end_live(path, reason)
        if done:
            out.append(done)
    return out


def main(argv=None):
    p = argparse.ArgumentParser(description="The shared session's cloudflared tunnel.")
    p.add_argument("cmd", choices=("adopt", "status"))
    p.add_argument("--dir", required=True)
    p.add_argument("--pid", type=int)
    p.add_argument("--url")
    p.add_argument("--port", type=int)
    a = p.parse_args(argv)
    if a.cmd == "status":
        print(json.dumps(alive(a.dir)))
        return 0
    if a.pid is None or not a.url or a.port is None:
        p.error("adopt needs --pid, --url and --port")
    try:
        print(json.dumps(adopt(a.dir, a.pid, a.url, a.port)))
    except TunnelDown as exc:
        print(str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
