"""The shared interview session's control script: what `share.sh` runs. Python 3 stdlib.

  share.py --dir DATA_DIR ensure-running [--open] [--defaults-file F] [--guest-port N]
                                         [--adopt-tunnel PID URL]
                                         [--tunnel-hostname H --tunnel-token-file F [--tunnel-api-token-file F]]
  share.py --dir DATA_DIR stop [--keep-tunnel]
  share.py --dir DATA_DIR live-stop ID
  share.py --dir DATA_DIR restart
  share.py --dir DATA_DIR status
  share.py --dir DATA_DIR url [--owner]
  share.py --dir DATA_DIR apply --file F
  share.py --dir DATA_DIR lease [--release]
  share.py --dir DATA_DIR logs [--errors] [--since MINUTES] [--summary [--json]]
  share.py list --root MEMORY_DIR

Each command prints one JSON line on stdout (`logs --summary` plain text, unless --json) and diagnostics on stderr. Exit codes: 0 done;
1 refused (bad arguments, a state file that does not load); 2 a prerequisite is missing or the
server cannot start or be reached; 3 no tunnel address in time (the server keeps running on
localUrl and the output says `tunnel: "down"`). User text never goes on a command line: it
reaches the session through `apply`. The owner link is a credential: only `url --owner` prints it.
On Windows `python share.py ...` runs without bash.
"""

from __future__ import annotations

import base64
import binascii
import contextlib
import html
import http.client
import io
import json
import os
import re
import secrets
import shlex
import shutil
import ssl
import subprocess
import sys
import time
import urllib.parse
import webbrowser
from dataclasses import dataclass
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import cfdns  # noqa: E402  (beside this file; sys.path is set just above)
import detached  # noqa: E402
import session_bridge as bridge  # noqa: E402
import share_summary  # noqa: E402
import tunnel  # noqa: E402
from share_summary import LOG as LOG  # noqa: E402
from share_summary import LOG_TAIL as LOG_TAIL  # noqa: E402
from share_summary import Parser as Parser  # noqa: E402
from share_summary import browser as browser  # noqa: E402
from share_summary import bucket_rank as bucket_rank  # noqa: E402
from share_summary import cmd_logs as cmd_logs  # noqa: E402
from share_summary import device as device  # noqa: E402
from share_summary import entry_of as entry_of  # noqa: E402
from share_summary import is_error as is_error  # noqa: E402
from share_summary import log_lines as log_lines  # noqa: E402
from share_summary import logged_at as logged_at  # noqa: E402
from share_summary import rank as rank  # noqa: E402
from share_summary import summarize as summarize  # noqa: E402
from share_summary import summary_sections as summary_sections  # noqa: E402
from share_summary import summary_text as summary_text  # noqa: E402
from share_summary import tokens as tokens  # noqa: E402

NAME = "shared"
SECRETS = ".shared-secrets.json"
PORTS = ".shared-ports.json"
OWNER_LINK = ".owner-link"
REPORTED = ".shared-reported"
SERVER_ERR = ".shared-server.err"
LOCK = ".shared.lock"
OPS_MAX = 1024 * 1024
START_SECONDS = float(os.environ.get("SHARED_START_SECONDS") or 15.0)
NAMED_PORT = 8765
LEASE_SECONDS = 5.0
SYNC_SECONDS = 5.0
PORT_FREE_SECONDS = float(os.environ.get("SHARED_PORT_FREE_SECONDS") or 5.0)
SERVER_MARKER = "python" if detached.WINDOWS else "server.py"
OPEN_PAGE = ".owner-open-{}.html"
OPEN_SECONDS = 30.0
FORGET_PAGE = "import contextlib, os, sys, time\ntime.sleep(float(sys.argv[2]))\nwith contextlib.suppress(OSError):\n    os.unlink(sys.argv[1])\n"


class RefusedError(Exception):
    def __init__(self, code, message, payload=None):
        super().__init__(message)
        self.code, self.message, self.payload = code, message, payload


Refused = RefusedError


def _digits(v):
    """Whether v is ASCII digits only: str.isdigit also takes "²", which int() refuses."""
    return v.isascii() and v.isdigit()


def emit(obj):
    """One JSON line; U+2028 and U+2029 escaped, since a reader splitting with str.splitlines() ends a line there."""
    print(
        json.dumps(obj, ensure_ascii=False)
        .replace("\u2028", "\\u2028")
        .replace("\u2029", "\\u2029"),
        flush=True,
    )


def read_json(path):
    try:
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return doc if isinstance(doc, dict) else None


def live(d):
    s = bridge.read_session(d, NAME)
    return s if s and bridge.running(d, s) else None


def call(s, method, path, body=None, timeout=30):
    conn = http.client.HTTPConnection("127.0.0.1", int(s["port"]), timeout=timeout)
    try:
        headers = {bridge.token_header(NAME): s["token"]}
        raw = None
        if body is not None:
            raw = body if isinstance(body, bytes) else json.dumps(body).encode("utf-8")
            headers["Content-Type"] = "application/json"
        conn.request(method, path, body=raw, headers=headers)
        resp = conn.getresponse()
        data = resp.read()
        try:
            return resp.status, json.loads(data)
        except ValueError:
            return resp.status, {"error": data.decode("utf-8", "replace")[:200]}
    except OSError as exc:
        raise Refused(2, f"the server did not answer: {exc}") from exc
    finally:
        conn.close()


def status_of(s):
    code, body = call(s, "GET", "/api/status")
    if code != 200:
        raise Refused(2, f"status refused: HTTP {code} {body.get('error', '')}")
    return body


def guest_url(public, key):
    if not public:
        return ""
    return public.rstrip("/") + "/" + (f"#join={key}" if key else "")


def local_url(port):
    return f"http://127.0.0.1:{port}/"


def watch_command(d):
    return f"bash {shlex.quote(str(HERE / 'watch.sh'))} {shlex.quote(str(d))}"


def start_server(d, guest, control, *, defaults_file=None):
    nonce = secrets.token_hex(8)
    cmd = detached.python(
        str(HERE / "server.py"),
        "--dir",
        str(d),
        "--guest-port",
        str(guest),
        "--control-port",
        str(control),
        "--nonce",
        nonce,
    )
    if defaults_file:
        cmd += ["--defaults-file", str(Path(defaults_file).resolve())]
    proc = detached.spawn(cmd, log=d / SERVER_ERR, env=tunnel.child_env(), cwd=d)
    s = bridge.wait_started(d, NAME, nonce, proc, START_SECONDS)
    if s is not None:
        detached.release(proc)
        return s
    if proc.poll() is None:
        proc.kill()
        proc.wait()
        raise Refused(
            2, f"the server did not start within {START_SECONDS:.0f} s (data dir {d})"
        )
    try:
        why = (
            (d / SERVER_ERR)
            .read_text(encoding="utf-8", errors="replace")
            .strip()
            .splitlines()[-1]
        )
    except (OSError, IndexError):
        why = f"exit {proc.returncode}"
    raise Refused(1 if proc.returncode == 1 else 2, f"the server did not start: {why}")


def stop_server(d, s):
    """End the server process s names (only when its ping still matches); True when it stopped. It asks the server to
    shut down first (POST /api/shutdown), so its shutdown writes the usage summaries it holds (README "Logs") on every
    OS; a server that refuses, or still runs START_SECONDS later, is ended (TerminateProcess on Windows, which skips
    that shutdown)."""
    if not bridge.running(d, s):
        return False
    pid = int(s["pid"])
    try:
        asked = call(s, "POST", "/api/shutdown", {}, timeout=5)[0] == 200
    except Refused:
        asked = False
    deadline = time.monotonic() + START_SECONDS
    while asked and time.monotonic() < deadline and detached.alive(pid, SERVER_MARKER):
        time.sleep(0.05)
    detached.stop(pid, SERVER_MARKER)
    deadline = time.monotonic() + START_SECONDS
    while time.monotonic() < deadline and bridge.ping(s["port"], timeout=0.5):
        time.sleep(0.05)
    return True


def wait_ports_free(*ports, seconds=None):
    """Wait until each non-zero port is free, or refuse naming the port still busy."""
    wanted = list(dict.fromkeys(p for p in ports if p))
    if not wanted:
        return
    timeout = PORT_FREE_SECONDS if seconds is None else seconds
    deadline = time.monotonic() + timeout
    while True:
        busy = [p for p in wanted if not bridge.port_free(p)]
        if not busy:
            return
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            break
        time.sleep(min(0.05, remaining))
    if len(busy) == 1:
        raise Refused(
            2,
            f"port {busy[0]} is still busy after {timeout:g} s: the server cannot restart there",
        )
    names = ", ".join(str(p) for p in busy)
    raise Refused(
        2,
        f"ports {names} are still busy after {timeout:g} s: the server cannot restart there",
    )


def wait_public(s, want, seconds=SYNC_SECONDS):
    deadline = time.monotonic() + seconds
    p = bridge.ping(s["port"]) or {}
    while p.get("publicUrl") != want and time.monotonic() < deadline:
        time.sleep(0.1)
        p = bridge.ping(s["port"]) or {}
    return p


def open_link(d, url):
    """Open the owner's link in the default browser without putting it on a command line: the
    browser gets a 0600 page in the data folder that redirects to `url`, and a detached helper
    deletes the page OPEN_SECONDS after the browser is handed it. SHARED_BROWSER names another
    opener (tests stub it)."""
    now = time.time()
    for old in d.glob(OPEN_PAGE.format("*")):
        with contextlib.suppress(OSError):
            if now - old.stat().st_mtime > OPEN_SECONDS:
                old.unlink()
    page = d / OPEN_PAGE.format(secrets.token_hex(8))
    script = json.dumps(url).replace("<", "\\u003c")
    detached.write_private(
        page,
        '<!doctype html>\n<meta charset="utf-8">\n<meta name="referrer" content="no-referrer">\n<title>Opening the shared session</title>\n'
        f'<script>location.replace({script})</script>\n<meta http-equiv="refresh" content="0;url={html.escape(url, quote=True)}">\n',
    )
    opener = os.environ.get("SHARED_BROWSER")
    try:
        if opener:
            return (
                subprocess.run(  # noqa: S603
                    [opener, page.as_uri()],
                    check=False,
                    timeout=30,
                    stdout=subprocess.DEVNULL,
                ).returncode
                == 0
            )
        return webbrowser.open(page.as_uri())
    finally:
        seconds = os.environ.get("SHARED_OPEN_SECONDS") or str(OPEN_SECONDS)
        detached.release(
            detached.spawn(
                detached.python("-c", FORGET_PAGE, str(page), seconds), cwd=d
            )
        )


def report(d, s, rec, resumed, *, opened=None):
    st = status_of(s)
    url = guest_url(rec["url"] if rec else "", st.get("guestKey"))
    before = (
        (d / REPORTED).read_text(encoding="utf-8").strip()
        if (d / REPORTED).exists()
        else ""
    )
    if url:
        detached.write_private(d / REPORTED, url + "\n")
    out = {
        "ok": True,
        "guestUrl": url,
        "localUrl": local_url(st["guestPort"]),
        "ownerLinkFile": str(d / OWNER_LINK),
        "shareChanged": bool(before and url and before != url),
        "resumed": resumed,
        "tunnel": kind(rec) if rec else "down",
        "watch": watch_command(d),
    }
    if opened is not None:
        out["opened"] = opened
    return out


def tunnel_check(s, url):
    code, body = call(
        s,
        "POST",
        "/api/tunnel-check",
        {"url": url},
        timeout=float(os.environ.get("SHARED_PROBE_SECONDS") or 30) + 30,
    )
    if code != 200:
        return f"the tunnel check was refused: HTTP {code} {body.get('error', '')}"
    return None if body.get("ok") else body.get("error") or "the tunnel check failed"


def kind(rec):
    """named or quick: which tunnel a record runs."""
    return "named" if tunnel.config(rec)[0] else "quick"


def named_config(d, a):
    if a.tunnel_hostname is None:
        rec = tunnel.read(d) or {}
        hostname, token_file = tunnel.config(rec)
        api_file = (
            a.tunnel_api_token_file
            if a.tunnel_api_token_file is not None
            else rec.get("apiTokenFile") or ""
        )
    else:
        hostname, token_file, api_file = (
            a.tunnel_hostname.strip().lower(),
            a.tunnel_token_file or "",
            a.tunnel_api_token_file or "",
        )
    if not hostname:
        return "", "", "", None
    problem = tunnel.hostname_problem(hostname)
    if problem:
        raise Refused(1, f"refused: {problem}")
    if a.adopt_tunnel:
        raise Refused(
            1,
            "--adopt-tunnel records a quick tunnel; leave out --tunnel-hostname with it",
        )
    if api_file.startswith("${user_config."):
        api_file = ""
    token_file, api_file = (
        str(Path(f).expanduser()) if f.startswith("~") else f
        for f in (token_file, api_file)
    )
    why = tunnel.token_file_problem(token_file) or (
        api_file
        and tunnel.token_file_problem(
            api_file, "tunnel API token file", "tunnel_api_token_file"
        )
    )
    return hostname, token_file, api_file, why or None


def lease_target(hostname):
    """The connection the lease probe asks https://<hostname> through. SHARED_LEASE_ORIGIN (tests) sends it to a loopback
    http origin instead, with the same Host."""
    origin = urllib.parse.urlsplit(os.environ.get("SHARED_LEASE_ORIGIN") or "")
    if origin.scheme == "http" and origin.hostname in ("127.0.0.1", "localhost"):
        return http.client.HTTPConnection(
            origin.hostname, origin.port or 80, timeout=LEASE_SECONDS
        )
    return http.client.HTTPSConnection(
        hostname, 443, timeout=LEASE_SECONDS, context=ssl.create_default_context()
    )


NO_CONNECTOR = re.compile(r"\berror(?: code)?:? 1033\b", re.IGNORECASE)


def no_connector(status, body):
    """True when an answer is Cloudflare's no-connector page: HTTP 530 whose text says Error 1033."""
    text = re.sub(r"\s+", " ", re.sub(r"<[^>]*>", " ", body.decode("utf-8", "replace")))
    return status == 530 and bool(NO_CONNECTOR.search(text))


def link_holder(hostname):
    """(why https://<hostname> is not free for this machine to serve, whether that is certain); (None, True) when nothing
    serves it. One request to the tunnel probe route with a nonce no server holds: only Cloudflare's no-connector answer
    (HTTP 530, Error 1033) means free. An interview server's 404 not-found means another session holds it, for certain;
    any other answer, and any failure to ask (DNS, a refused connection, a timeout, TLS), counts as held but uncertain."""
    conn = lease_target(hostname)
    try:
        conn.request(
            "GET",
            f"/api/tunnel-probe/{secrets.token_hex(16)}",
            headers={"Host": hostname},
        )
        resp = conn.getresponse()
        status, body = resp.status, resp.read(65536)
    except (OSError, http.client.HTTPException) as exc:
        return (
            f"whether another machine serves https://{hostname} cannot be told ({str(exc) or type(exc).__name__})",
            False,
        )
    finally:
        conn.close()
    if no_connector(status, body):
        return None, True
    try:
        held = status == 404 and json.loads(body).get("error") == "not-found"
    except (ValueError, AttributeError):
        held = False
    if held:
        return f"another interview session already serves https://{hostname}", True
    return (
        f"https://{hostname} answers HTTP {status}, which does not show the link free",
        False,
    )


def run_token_ids(token_file):
    """(account id, tunnel id) from the tunnel's run token: base64 of JSON {"a": account, "t": tunnel, "s": secret}
    (TunnelToken in cloudflared's connection/connection.go, decoded by ParseToken in cmd/cloudflared/tunnel/subcommands.go,
    as of 2026-10-28; recheck when a cloudflared release changes either). The secret is never kept; errors never quote
    the token."""
    try:
        doc = json.loads(
            base64.b64decode(
                Path(token_file).read_text(encoding="utf-8").strip(), validate=True
            )
        )
    except (OSError, ValueError, binascii.Error):
        doc = None
    account, tunnel_id = (
        (doc.get("a"), doc.get("t")) if isinstance(doc, dict) else (None, None)
    )
    if not (
        isinstance(account, str)
        and cfdns.ID.fullmatch(account)
        and isinstance(tunnel_id, str)
        and cfdns.UUID.fullmatch(tunnel_id)
    ):
        raise cfdns.Refused(
            1,
            f"the tunnel token file {token_file} does not hold a run token naming its account and tunnel",
        )
    return account, tunnel_id


def service(port):
    return f"http://127.0.0.1:{port}"


def routed(config, hostname, port):
    """The tunnel configuration with <hostname>'s rule (one with no path) sending to this port and everything else kept:
    a missing rule goes in before the catch-all, and a catch-all 404 is added when there is none."""
    rules = [dict(r) if isinstance(r, dict) else r for r in config.get("ingress") or []]
    ours = [
        r
        for r in rules
        if isinstance(r, dict)
        and str(r.get("hostname") or "").lower() == hostname
        and not r.get("path")
    ]
    for r in ours:
        r["service"] = service(port)
    if not ours:
        last = rules[-1] if rules else None
        catch_all = (
            isinstance(last, dict) and not last.get("hostname") and not last.get("path")
        )
        rules.insert(
            len(rules) - 1 if catch_all else len(rules),
            {"hostname": hostname, "service": service(port)},
        )
        if not catch_all:
            rules.append({"service": "http_status:404"})
    return {**config, "ingress": rules}


def tunnel_api(token_file, api_file):
    account, tunnel_id = run_token_ids(token_file)
    return cfdns.api_token(api_file), f"/accounts/{account}/cfd_tunnel/{tunnel_id}"


def others_up(token, base, mine, ours_up):
    """The tunnel's connectors with an open connection that are not this session's: `mine` holds the Connector IDs its
    cloudflared runs, or ran, as (each process logs a new one, so a list that still shows a crashed one of ours is not
    another machine). With none known while ours runs, one connector is taken as ours. Each item's `id` and its conns'
    `client_id` name the connector (the connections list reference, cfdns.py's docstring)."""
    result, _ = cfdns.request(token, "GET", base + "/connections")
    up = [
        c
        for c in result or []
        if isinstance(c, dict)
        and any(isinstance(x, dict) for x in c.get("conns") or [])
    ]
    if mine:
        return [
            c
            for c in up
            if not mine
            & (
                {c.get("id")}
                | {x.get("client_id") for x in c["conns"] if isinstance(x, dict)}
            )
        ]
    return up[1:] if ours_up else up


def crowded(n):
    return f"another machine runs its tunnel ({n} other connector{'s' if n > 1 else ''} connected)"


def remote_config(token, base):
    current, _ = cfdns.request(token, "GET", base + "/configurations")
    config = current.get("config") if isinstance(current, dict) else None
    return config if isinstance(config, dict) else {}


def ours(*recs):
    """The Connector IDs these records of this session's tunnel name."""
    return {r["connector"] for r in recs if r and r.get("connector")}


@dataclass(frozen=True)
class NamedTunnel:
    hostname: str
    token_file: str
    api_file: str = ""


def route(named: NamedTunnel, port, own=None, before=None):
    """Before this machine runs the named tunnel: refuse when another machine's connector is connected, then point
    <hostname>'s ingress rule at this guest port, keeping the rest of the tunnel's configuration (GET, merge, and a PUT
    only on a change). `own`: this session's running cloudflared record for the tunnel; `before`: its last record for
    it, running or not. (why not, certain) or (None, True); an API failure is uncertain."""
    try:
        token, base = tunnel_api(named.token_file, named.api_file)
        others = others_up(token, base, ours(own, before), bool(own))
        if others:
            return crowded(len(others)), True
        config = remote_config(token, base)
        merged = routed(config, named.hostname, port)
        if merged != config:
            cfdns.request(
                token, "PUT", base + "/configurations", body={"config": merged}
            )
    except cfdns.Refused as exc:
        return f"its route could not be set to port {port}: {exc}", False
    return None, True


def confirm(named: NamedTunnel, port, rec, before=None):
    """After this machine started the named tunnel (`rec`): no other connector came up meanwhile and <hostname>'s rule
    still names this port, so of two machines that started together neither keeps serving on the other's route.
    (why not, certain) or (None, True). With no Connector ID in its log, any connector listed could be another
    machine's, so the answer is uncertain. A machine that connects or writes the route after this check is not seen
    (README "The lease")."""
    try:
        token, base = tunnel_api(named.token_file, named.api_file)
        mine = ours(rec, before)
        if not mine and others_up(token, base, mine, False):
            return (
                "its cloudflared logged no Connector ID, so another machine's connector cannot be told from its own",
                False,
            )
        others = others_up(token, base, mine, True)
        if others:
            return f"{crowded(len(others))} as it started here", True
        rules = [
            r
            for r in remote_config(token, base).get("ingress") or []
            if isinstance(r, dict)
            and str(r.get("hostname") or "").lower() == named.hostname
            and not r.get("path")
        ]
        if [r.get("service") for r in rules] != [service(port)]:
            names = ", ".join(str(r.get("service")) for r in rules) or "nothing"
            return (
                f"its route names {names}, not port {port}: another machine set it",
                True,
            )
    except cfdns.Refused as exc:
        return f"its connectors and route could not be checked: {exc}", False
    return None, True


def lease(named: NamedTunnel, port, own=None, before=None):
    """Whether this machine may start the named tunnel to `port` now: the link probe (skipped while `own`, this session's
    cloudflared record for it, still runs), then with an API token file the connectors and the route. (why not,
    certain) or (None, True)."""
    if not own:
        why, sure = link_holder(named.hostname)
        if why:
            return why, sure
    return route(named, port, own, before) if named.api_file else (None, True)


def creation(d, a, resumed):
    """(guest port, (pid, url) to adopt) from the command line, else from defaults.json,
    whose keys apply only when the session is created. Refuses what cannot apply (exit 1)."""
    if resumed:
        if a.adopt_tunnel:
            raise Refused(1, "--adopt-tunnel applies only when a session is created")
        return a.guest_port, None
    src = Path(a.defaults_file) if a.defaults_file else d / "defaults.json"
    defaults = (read_json(src) or {}) if src.exists() else {}
    port = a.guest_port if a.guest_port is not None else defaults.get("guestPort")
    adopt = a.adopt_tunnel or (
        [defaults["adoptTunnel"].get("pid"), defaults["adoptTunnel"].get("url")]
        if isinstance(defaults.get("adoptTunnel"), dict)
        else None
    )
    if port is not None and (
        isinstance(port, bool) or not isinstance(port, int) or not 0 < port < 65536
    ):
        raise Refused(1, f"the guest port must be a port number, got {port!r}")
    if adopt is None:
        return port, None
    try:
        pid, url = int(adopt[0]), str(adopt[1]).rstrip("/")
    except (TypeError, ValueError) as exc:
        raise Refused(
            1, f"--adopt-tunnel takes a process id and a URL, got {adopt!r}"
        ) from exc
    if port is None:
        raise Refused(
            1, "--adopt-tunnel needs --guest-port, the port that cloudflared points at"
        )
    if not tunnel.URL.fullmatch(url):
        raise Refused(1, f"--adopt-tunnel: {url} is not a trycloudflare.com address")
    why = tunnel.adoptable(pid, port)
    if why:
        raise Refused(1, f"--adopt-tunnel: {why}")
    return port, (pid, url)


def ended_session(d):
    return (
        ((read_json(d / "state.json") or {}).get("session") or {}).get("phase") or {}
    ).get("kind") == "ended"


def kept_notice(ports):
    for port in sorted(set(ports)):
        print(
            f"the server on port {port} that a live prototype showed keeps running: it is yours, so stop it yourself when you are done",
            file=sys.stderr,
        )


def end_lives(d, s, lid=None):
    ended, ports = [], []
    if s is not None:
        code, body = call(
            s, "POST", "/api/live/stop", {} if lid is None else {"id": lid}
        )
        if code == 200:
            ended, ports = body.get("ended", []), body.get("keptPorts", [])
        elif lid is not None:
            raise Refused(
                1,
                f"live-stop refused: {body.get('error', '')}: {body.get('message', '')}",
                {"ok": False, **body},
            )
    records = tunnel.live_records(d)
    for path, rec in records:
        if (lid is None or rec["id"] == lid) and "endedAt" not in rec:
            tunnel.end_live(path, "stopped")
            ended.append(rec["id"])
            if "server" not in rec and isinstance(rec.get("port"), int):
                ports.append(rec["port"])
    if (
        lid is not None
        and s is None
        and not any(rec["id"] == lid for _, rec in records)
    ):
        raise Refused(1, f"no live prototype {lid} in this session")
    return sorted(set(ended)), ports


def _resolve_tunnel_plan(d, a):
    hostname, token_file, api_file, fallback = named_config(d, a)
    before = tunnel.read(d) if hostname else None
    before = before if before and tunnel.config(before)[0] == hostname else None
    own = tunnel.alive(d) if before else None
    settled = bool(own and fallback)
    if settled:
        print(
            f"named tunnel {hostname}: {fallback}; its running tunnel keeps serving this session",
            file=sys.stderr,
        )
        hostname, token_file = tunnel.config(own)
        api_file, fallback = own.get("apiTokenFile") or "", None
    if hostname and not fallback and not own:
        fallback = link_holder(hostname)[0]
    requested = hostname
    if fallback:
        hostname, token_file, api_file = "", "", ""
    nt = NamedTunnel(hostname, token_file, api_file)
    return nt, fallback, requested, (settled, own, before)


def _start_missing_server(d, ports, wanted, fixed):
    over = ended_session(d)
    for rec in tunnel.sweep_live(
        d, every=over, reason="session-ended" if over else "failed"
    ):
        print(
            f"live prototype {rec['id']}: nothing of it was running any more, so it has ended",
            file=sys.stderr,
        )
    if wanted is not None and not bridge.port_free(wanted):
        raise Refused(
            2, f"port {wanted} is busy: the guest listener cannot start there"
        )
    guest = wanted if wanted is not None else ports.get("guest") or 0
    if wanted is None and guest and not bridge.port_free(guest):
        if fixed:
            raise Refused(
                2,
                f"port {guest} is busy: the named tunnel's ingress rule points there, so the guest listener cannot move",
            )
        print(
            f"port {guest} is busy: the guest link moves to a new port", file=sys.stderr
        )
        guest = 0
    control = ports.get("control") or bridge.kept_port(d, NAME) or 0
    return guest, 0 if (control and not bridge.port_free(control)) else control


def _ensure_bring_up_server(d, a, resumed, fixed):
    wanted, adopt = creation(d, a, resumed)
    ports = read_json(d / PORTS) or {}
    if fixed and wanted is None and not ports.get("guest"):
        wanted = NAMED_PORT
    if wanted is not None and resumed and ports.get("guest") not in (None, wanted):
        raise Refused(
            1,
            f"this session's guest port is {ports['guest']}; --guest-port applies only when a session is created",
        )
    s = live(d)
    stale = s and bridge.stale_build(s)
    if stale:
        stop_server(d, s)
        s = start_server(d, ports.get("guest", 0), ports.get("control", s["port"]))
        print(f"restarted the {NAME} server: {stale}", file=sys.stderr)
    if s is None:
        guest, control = _start_missing_server(d, ports, wanted, fixed)
        if adopt:
            try:
                tunnel.adopt(d, adopt[0], adopt[1], guest)
            except tunnel.TunnelDown as exc:
                raise Refused(1, f"--adopt-tunnel: {exc}") from exc
        try:
            s = start_server(d, guest, control, defaults_file=a.defaults_file)
        except BaseException:
            if adopt:
                (d / tunnel.RECORD).unlink(missing_ok=True)
            raise
    return s


def _ensure_bring_up_tunnel(d, s, port, plan):
    nt, fallback, _req, (settled, own, before) = plan
    hostname, token_file, api_file = nt.hostname, nt.token_file, nt.api_file
    if api_file and not settled and not (own and own.get("port") == port):
        fallback = route(nt, port, own, before)[0]
        if fallback:
            hostname, token_file = "", ""
    rec, down, kept = None, None, None
    try:
        rec = tunnel.ensure(
            d,
            port,
            (hostname, token_file),
            verify=lambda url: tunnel_check(s, url),
            fields={"apiTokenFile": api_file} if hostname else None,
        )
        if (
            hostname
            and api_file
            and not settled
            and not (own and own.get("pid") == rec["pid"])
        ):
            fallback = confirm(nt, port, rec, before)[0]
            if fallback:
                hostname, rec = "", tunnel.fall_back(d, port)
    except (tunnel.TunnelDown, TimeoutError) as exc:
        down, rec = str(exc), tunnel.alive(d)
        kept = rec
    return rec, down, kept, fallback, hostname


def bring_up(d, a):
    problem = detached.data_dir_problem(d)
    if problem:
        raise Refused(1, f"refused: {problem}")
    if not shutil.which("curl"):
        raise Refused(2, "missing prerequisite: curl (watch.sh needs it on PATH)")
    if not tunnel.binary():
        raise Refused(2, tunnel.MISSING)
    d.mkdir(parents=True, exist_ok=True)
    with detached.locked(d / LOCK):
        resumed = (d / "state.json").exists()
        plan = _resolve_tunnel_plan(d, a)
        nt, _, requested, _ = plan
        fixed = bool(nt.hostname and not nt.api_file)
        s = _ensure_bring_up_server(d, a, resumed, fixed)
        port = (bridge.ping(s["port"]) or {}).get("guestPort")
        if type(port) is not int:
            raise Refused(
                2, "the server did not name its guest port; run ensure-running again"
            )
        rec, down, kept, fallback, hostname = _ensure_bring_up_tunnel(d, s, port, plan)
        if fallback:
            print(
                f"named tunnel {requested}: {fallback}; a quick tunnel serves this session instead",
                file=sys.stderr,
            )
        if fixed and hostname:
            print(
                f"named tunnel {hostname}: its ingress rule must name http://127.0.0.1:{port}; set tunnel_api_token_file to have it set for you",
                file=sys.stderr,
            )
        if rec:
            wait_public(s, rec["url"])
        bridge.set_wait_timeout(d, NAME, bridge.WAIT_DEFAULT)
        opened = (
            open_link(d, (d / OWNER_LINK).read_text(encoding="utf-8").strip())
            if a.open
            else None
        )
        out = report(d, s, rec, resumed, opened=opened)
        if fallback:
            out["tunnelFallback"] = fallback
    if kept:
        raise Refused(1, f"refused: {down}", out)
    if down:
        raise Refused(3, f"no tunnel: {down}", out)
    return out


def cmd_ensure_running(d, a):
    return bring_up(d, a)


def cmd_stop(d, a):
    stopped = []
    with detached.locked(d / LOCK):
        s = bridge.read_session(d, NAME)
        lives, ports = end_lives(d, s if s and bridge.running(d, s) else None)
        if lives:
            stopped.append("lives")
        if s and bridge.running(d, s):
            watcher = (bridge.watcher_lease(d, NAME) or {}).get("pid")
            if watcher:
                bridge.end_watcher(d, watcher)
                stopped.append("watcher")
            if stop_server(d, s):
                stopped.append("server")
        bridge.clear_session(d, NAME)
        keep = read_json(d / SECRETS) or {}
        if "control" in keep:
            keep.pop("control")
            detached.write_private(d / SECRETS, json.dumps(keep) + "\n")
        adopted = (tunnel.read(d) or {}).get("adopted") and tunnel.alive(d)
        if not a.keep_tunnel and tunnel.stop(d):
            stopped.append("tunnel")
        if adopted and not a.keep_tunnel:
            print(
                f"the adopted cloudflared (pid {adopted['pid']}) keeps running; end that process yourself to close its link",
                file=sys.stderr,
            )
    kept_notice(ports)
    return {"ok": True, "stopped": stopped, **({"lives": lives} if lives else {})}


def cmd_live_stop(d, a):
    """End one live prototype: its tunnel and the static server the plugin started; a server the owner runs keeps
    running, and this says so."""
    if not session_live_id(a.id):
        raise Refused(1, f"a live prototype's id looks like L1, got {a.id!r}")
    with detached.locked(d / LOCK):
        ended, ports = end_lives(d, live(d), a.id)
    kept_notice(ports)
    return {"ok": True, "ended": ended}


def session_live_id(v):
    return bool(re.fullmatch(r"L[1-9][0-9]{0,5}", v or ""))


def cmd_restart(d, _a):
    """Restart the server only, on its ports, keeping the tunnel, the state and the control token."""
    with detached.locked(d / LOCK):
        s = live(d)
        if s is None:
            raise Refused(1, "not running: run ensure-running")
        ports = read_json(d / PORTS) or {}
        guest, control = ports.get("guest") or 0, ports.get("control") or s["port"]
        stop_server(d, s)
        wait_ports_free(guest, control)
        s = start_server(d, guest, control)
        rec = tunnel.alive(d)
        if rec:
            wait_public(s, rec["url"])
        out = report(d, s, rec, True)
    out["restarted"] = True
    return out


def cmd_status(d, _a):
    s = live(d)
    rec = tunnel.alive(d)
    if s is None:
        doc = read_json(d / "state.json") or {}
        session = doc.get("session") or {}
        rounds = doc.get("rounds") or []
        last = rounds[-1] if rounds else None
        return {
            "ok": True,
            "running": False,
            "tunnel": kind(rec) if rec else ("down" if tunnel.read(d) else "off"),
            "guestUrl": guest_url(rec["url"] if rec else "", session.get("guestKey")),
            "round": {"n": last["n"], "status": last["status"]["kind"]}
            if last
            else None,
            "intro": bool(session.get("intro")),
            **dict.fromkeys(("people", "queue", "unhandled", "lease")),
            "lives": stopped_lives(d, doc),
        }
    st = status_of(s)
    return {
        "ok": True,
        "running": True,
        "tunnel": st["tunnel"],
        "guestUrl": guest_url(st["publicUrl"], st["guestKey"]),
        **{
            k: st[k]
            for k in ("round", "intro", "people", "queue", "unhandled", "lease")
        },
        "lives": st.get("lives", []),
    }


def stopped_lives(d, doc):
    records = {rec["id"]: rec for _, rec in tunnel.live_records(d)}
    out = []
    for e in doc.get("lives") or []:
        rec = records.get(e.get("id")) or {}
        running = "endedAt" not in rec and (
            tunnel.tunnel_running(rec) or tunnel.server_running(rec)
        )
        out.append(
            {
                "id": e.get("id"),
                "label": e.get("label"),
                "status": (e.get("status") or {}).get("kind"),
                "processes": "running" if running else "stopped",
            }
        )
    return out


def cmd_url(d, a):
    if a.owner:
        try:
            return {"ownerUrl": (d / OWNER_LINK).read_text(encoding="utf-8").strip()}
        except OSError as exc:
            raise Refused(1, "no owner link yet: run ensure-running") from exc
    return {"guestUrl": cmd_status(d, a)["guestUrl"]}


def cmd_list(root, _a):
    out = []
    for state in sorted(Path(root).rglob("state.json")):
        if state.parent.parent.name != "shared":
            continue
        d = state.parent
        doc = read_json(state) or {}
        session = doc.get("session") or {}
        s = live(d)
        rounds = doc.get("rounds") or []
        url = ""
        if s:
            try:
                st = status_of(s)
                url = guest_url(st["publicUrl"], st["guestKey"])
            except Refused:
                pass
        out.append(
            {
                "dir": str(d),
                "title": session.get("title", ""),
                "running": s is not None,
                "guestUrl": url,
                "round": rounds[-1]["n"] if rounds else None,
                "ended": (session.get("phase") or {}).get("kind") == "ended",
            }
        )
    return {"sessions": out}


def cmd_apply(d, a):
    f = Path(a.file)
    if not f.exists():
        return {"ok": True, "results": [], "applied": False}
    s = live(d)
    if s is None:
        raise Refused(2, "not running: run ensure-running, then apply again")
    raw = f.read_bytes()
    if len(raw) > OPS_MAX:
        raise Refused(1, f"{f} is over {OPS_MAX} bytes")
    try:
        doc = json.loads(raw)
    except ValueError as exc:
        raise Refused(1, f"{f} is not JSON: {exc}") from exc
    code, body = call(
        s, "POST", "/api/ops", json.dumps(doc).encode("utf-8"), timeout=60
    )
    if code != 200:
        raise Refused(
            1,
            f"apply refused: {body.get('error')}: {body.get('message', '')}",
            {"ok": False, **body},
        )
    f.unlink(missing_ok=True)
    return {"ok": True, "results": body.get("results", [])}


def cmd_lease(d, a):
    s = live(d)
    if s is None:
        raise Refused(2, "not running")
    if a.release:
        code = bridge.release_lease(s, NAME)
        if code != 200:
            raise Refused(1, f"release refused: HTTP {code}")
    return {"lease": bridge.watcher_lease(d, NAME)}


def parser():
    return share_summary.build_parser(
        __doc__,
        {
            "ensure-running": cmd_ensure_running,
            "stop": cmd_stop,
            "live-stop": cmd_live_stop,
            "restart": cmd_restart,
            "status": cmd_status,
            "url": cmd_url,
            "list": cmd_list,
            "apply": cmd_apply,
            "lease": cmd_lease,
            "logs": cmd_logs,
        },
    )


def main(argv=None):
    for stream in (sys.stdout, sys.stderr):
        if isinstance(stream, io.TextIOWrapper):
            stream.reconfigure(encoding="utf-8", errors=stream.errors)
    p = parser()
    a = p.parse_args(argv)
    if a.cmd == "list":
        target = Path(a.root)
    elif not a.dir:
        p.print_usage(sys.stderr)
        print("share.py: --dir is required", file=sys.stderr)
        return 1
    else:
        target = Path(a.dir).resolve()
    if a.cmd not in ("ensure-running", "list") and not target.is_dir():
        print(f"no such data dir: {target}", file=sys.stderr)
        return 1
    try:
        out = a.fn(target, a)
        if isinstance(out, str):
            print(out, flush=True)
        else:
            emit(out)
    except Refused as exc:
        if exc.payload is not None:
            emit(exc.payload)
        print(exc.message, file=sys.stderr)
        return exc.code
    except TimeoutError as exc:
        print(str(exc), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
