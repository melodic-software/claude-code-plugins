"""The shared interview session's server: one process, two 127.0.0.1 listeners. Python 3 stdlib.

Usage: python server.py --dir DATA_DIR [--guest-port P] [--control-port P] [--nonce N]
                        [--defaults-file F]

Start it through `share.sh ensure-running`, which starts it detached and reuses a running one.
No secret travels on this command line: the control token and the owner token come from
`<data_dir>/.shared-secrets.json` (0600), made on the first start.

- Guest listener (`--guest-port`): the page, `/assets/*` and the `/api/*` routes in ROUTES. The
  tunnel's only target. Its own handler: Host and Origin checks, JSON-only POSTs with the body cap
  checked before reading, security headers on every answer, a per-address rate limit, and the
  auth class of each route. Identity is the `X-Owner-Token` or `X-Session-Secret` header, never a
  body field; `/assets/*` also takes the signed cookie each `/api/state` answer sets, since an
  `<img>` or a frame sends no header.
- Control listener (`--control-port`): session_bridge's `LoopbackHandler` with NAME `shared`
  (token header `X-Shared-Token`), for `share.sh`, `watch.sh` and `wake.sh` only, never tunneled.
  It adds `POST /api/ops` (Claude's ops), `GET /api/status` and `POST /api/shutdown`, which
  `share.sh stop` asks first so the server's own shutdown runs on every OS.

The domain rules live in session.py; this file routes, authenticates, caps and renders. It also
watches the tunnel (tunnel.py): when its process exits it starts a new one, allows the new host and
records the new link, so the owner's view says to share it again (a named tunnel comes back at the
same address). After a switch to another address it still allows the retired tunnel's host while
that tunnel runs, and answers a page there with the new address only, so the page can move there
with its identity (core.js). A switch happens only once the new address proves it reaches this
server: share.py asks the control route `POST /api/tunnel-check`, and the server fetches
`<address>/api/tunnel-probe/<nonce>` and expects the answer only it knows.
"""

from __future__ import annotations

import argparse
import collections
import contextlib
import hashlib
import hmac
import http.client
import importlib.util
import ipaddress
import json
import logging
import os
import re
import secrets
import shutil
import signal
import socket
import ssl
import sys
import threading
import time
import traceback
from dataclasses import dataclass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from logging.handlers import RotatingFileHandler
from pathlib import Path
from typing import Any
from urllib.parse import parse_qs, urlparse

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import detached  # noqa: E402  (beside this file; sys.path is set just above)
import liveserve  # noqa: E402
import session  # noqa: E402
import session_bridge  # noqa: E402
import share as share_cli  # noqa: E402  (state() has a local named share)
import tunnel  # noqa: E402
from session import DomainError  # noqa: E402

NAME = "shared"
SECRETS = ".shared-secrets.json"
PORTS = ".shared-ports.json"
OWNER_LINK = ".owner-link"
STATE = "state.json"
DEFAULTS = "defaults.json"
IMPORT_DEFAULTS = ("guestPort", "adoptTunnel")
MIN_OWNER_TOKEN = 16
WEB = HERE / "web"
APP_MODULES = (
    "answers-pane.js",
    "ask-panel.js",
    "attachments.js",
    "cards-composer.js",
    "chat.js",
    "compare-view.js",
    "crypto.js",
    "dom-utils.js",
    "events.js",
    "feedback.js",
    "focus-view.js",
    "format-picks.js",
    "formats.js",
    "header-rail.js",
    "host-view.js",
    "icons.js",
    "inbox-review.js",
    "inbox.js",
    "lightbox.js",
    "people-card.js",
    "person-view.js",
    "proposals-reports.js",
    "qr.js",
    "rich-text.js",
    "settings-popups.js",
    "speech.js",
    "state.js",
    "surfaces.js",
    "thread-discussion.js",
    "tour-empty.js",
    "tree-view.js",
    "uploads.js",
)
STATIC = {
    "/": ("index.html", "text/html"),
    "/core.js": ("core.js", "text/javascript"),
    "/app.js": ("app.js", "text/javascript"),
    "/connect.js": ("connect.js", "text/javascript"),
    "/question-shape.js": ("question-shape.js", "text/javascript"),
    "/core.css": ("core.css", "text/css"),
    "/app.css": ("app.css", "text/css"),
    "/question-shape.css": ("question-shape.css", "text/css"),
    "/proto.js": ("proto.js", "text/javascript"),
    "/web-vitals.attribution.iife.js": (
        "web-vitals.attribution.iife.js",
        "text/javascript",
    ),
    **{f"/app/{name}": (f"app/{name}", "text/javascript") for name in APP_MODULES},
}
PAGE_CSP = "default-src 'self'; img-src 'self' data:; frame-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
TOKENS_FILE = HERE.parent / "reference" / "html-tokens.css"
_BRANDING_PATH = HERE.parent / "lib" / "branding_helper.py"
_BRANDING_SPEC = (
    importlib.util.spec_from_file_location("planning_branding_helper", _BRANDING_PATH)
    if _BRANDING_PATH.is_file()
    else None
)
_BRANDING_MOD = (
    importlib.util.module_from_spec(_BRANDING_SPEC) if _BRANDING_SPEC else None
)
if _BRANDING_SPEC and _BRANDING_SPEC.loader and _BRANDING_MOD is not None:
    _BRANDING_SPEC.loader.exec_module(_BRANDING_MOD)


def _repo_root(data_dir):
    env = os.environ.get("CLAUDE_PROJECT_DIR")
    if env:
        return Path(env)
    start = Path(data_dir).resolve()
    for p in (start, *start.parents):
        if (p / ".git").exists():
            return p
    return None


ASSET_CSP = "sandbox"
HTML_ASSET_CSP = (
    "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src 'self' data:; font-src data:; "
    "connect-src 'none'; frame-ancestors 'self'"
)
PROTO = re.compile(r"/proto/(Q[1-9][0-9]{0,5})")


def pin_helper(text):
    """The pin helper's text, refused when it holds `</script`, `<script` or `<!--`: inside a script element any of
    them could end it early or hide its end from the parser."""
    low = text.lower()
    if any(s in low for s in ("</script", "<script", "<!--")):
        raise RuntimeError(
            "web/proto-pin.js must not contain </script, <script or <!--"
        )
    return text


PIN_HELPER = pin_helper((WEB / "proto-pin.js").read_text(encoding="utf-8"))
SECURITY_HEADERS = {
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
}
ERROR_CODES = {
    400: "bad-request",
    408: "body-timeout",
    414: "uri-too-long",
    431: "headers-too-large",
    501: "not-implemented",
    505: "bad-version",
}
ASSET = re.compile(r"/assets/([0-9a-f]{16}\.(png|jpg|webp|svg|html))")
ASSET_TYPES = {
    "png": "image/png",
    "jpg": "image/jpeg",
    "webp": "image/webp",
    "svg": "image/svg+xml",
    "html": "text/html",
}
CONTROL_CHARS = re.compile(r"[\x00-\x1f\x7f-\x9f\\\u2028\u2029]")


def loggable(text, limit=80):
    """Request-derived text for one log line: cut to `limit`, each CONTROL_CHARS character as \\xNN or \\uNNNN."""
    return CONTROL_CHARS.sub(
        lambda m: (
            f"\\x{ord(m.group(0)):02x}"
            if ord(m.group(0)) < 256
            else f"\\u{ord(m.group(0)):04x}"
        ),
        str(text)[:limit],
    )


def trace():
    """The exception being handled: its last TRACE_LIMIT characters (the exception is at the end)."""
    return traceback.format_exc()[-TRACE_LIMIT:]


def entry(what, /, **fields):
    """One log entry, for requests and client entries alike: `what`, then key=value for each field given (None
    dropped). Each value is cut to its FIELD_LIMITS length and escaped like loggable, a double quote as \\x22 too,
    and quoted when it holds a space, so the entry stays on one line and its leading fields split on spaces."""
    out = [what]
    for k, v in fields.items():
        if v is None:
            continue
        v = (
            loggable(v, FIELD_LIMITS.get(k, 80))
            .replace('"', "\\x22")
            .encode("utf-8", "backslashreplace")
            .decode("utf-8")
        )
        out.append(f'{k}="{v}"' if " " in v else f"{k}={v}")
    return " ".join(out)


TRACE_LIMIT = 8000
CLIENT_MESSAGE_MAX = 500
FIELD_LIMITS = {
    "method": 16,
    "message": CLIENT_MESSAGE_MAX,
    "trace": TRACE_LIMIT,
    "route": 200,
    "source": 200,
}
LOG_BYTES = 1024 * 1024
LOG_KEEP = 3
CLIENT_LOG = "/api/client-log"
CLIENT_LOG_MAX = 4096
CLIENT_FIELDS = {
    "kind": 20,
    "message": CLIENT_MESSAGE_MAX,
    "source": 200,
    "route": 200,
    "code": 60,
    "ua": 60,
    "fp": 16,
}
CLIENT_KINDS = ("error", "rejection", "api", "layout", "summary")
USAGE_KINDS = ("summary",)
IMAGE_PER_MINUTE = 120
CLIENT_PER_MINUTE = 20
SUMMARY_PER_MINUTE = 6
SUMMARY_BATCH_SECONDS = 600
SUMMARY_BATCH_BYTES = 100_000
SUMMARY_MIN_SENDERS = 2
COUNT_PREFIXES = ("rep:", "use:", "rage:", "dead:")
SPIKE_KINDS = ("error", "rejection", "api")
SPIKE_REFUSALS = (501, 505)
SPIKE_THRESHOLD = 3
SPIKE_WINDOW = 300
SPIKE_COOLDOWN = 600
SPIKE_KEPT = 1000
COUNT_TOKEN = re.compile(
    r"((?:use|rage|dead):(?:vf|core)-[a-z-]{1,60})=(\d{1,6})", re.ASCII
)
DEVICES = ("phone", "tablet", "computer")
TUNNEL_POLL = 1.0
TUNNEL_BACKOFF_MAX = 60.0
PRESENCE_TICK = 5
ASSET_COOKIE_SECONDS = 900

ROUTES = {
    "/api/join": ("public", "join"),
    "/api/heartbeat": ("person", "heartbeat"),
    "/api/prefs": ("person", "set_prefs"),
    "/api/notifications/read": ("person", "read_notifications"),
    "/api/inbox/read": ("person", "read_inbox"),
    "/api/rename": ("person", "rename"),
    "/api/color": ("person", "set_color"),
    "/api/about-you": ("person", "set_about_you"),
    "/api/answer": ("person", "answer"),
    "/api/pick": ("person", "pick"),
    "/api/vote": ("person", "vote"),
    "/api/react": ("person", "react"),
    "/api/disagree": ("person", "disagree"),
    "/api/pass": ("person", "pass_"),
    "/api/go-with": ("person", "go_with"),
    "/api/lock": ("moderator", "lock"),
    "/api/unlock": ("moderator", "unlock"),
    "/api/suggest": ("person", "suggest"),
    "/api/suggestion/act": ("moderator", "act_on_suggestion"),
    "/api/lock/edit": ("moderator", "edit_lock"),
    "/api/review/clear": ("moderator", "clear_review"),
    "/api/decision/keep": ("owner", "keep_decision"),
    "/api/propose": ("person", "propose"),
    "/api/proposal/act": ("moderator", "act_on_proposal"),
    "/api/proposal/all": ("owner", "approve_proposals"),
    "/api/chat": ("person", "chat"),
    "/api/chat/propose": ("moderator", "propose_from_chat"),
    "/api/chat/react": ("person", "react_chat"),
    "/api/discussion": ("person", "comment"),
    "/api/discussion/edit": ("person", "edit_comment"),
    "/api/discussion/delete": ("person", "delete_comment"),
    "/api/discussion/hide": ("owner", "hide_comment"),
    "/api/discussion/react": ("person", "react_comment"),
    "/api/discussion/read": ("person", "read_discussion"),
    "/api/card/hide": ("owner", "hide_card"),
    "/api/card/edit": ("owner", "edit_card"),
    "/api/join/act": ("owner", "act_on_join"),
    "/api/session/intro": ("owner", "set_intro"),
    "/api/annotate": ("person", "annotate"),
    "/api/request": ("person", "request"),
    "/api/request/act": ("person", "act_on_request"),
    "/api/result/share": ("person", "share_result"),
    "/api/round/ready": ("moderator", "ready_round"),
    "/api/round/send": ("owner", "send_round"),
    "/api/round/cancel": ("owner", "cancel_round"),
    "/api/round/reset": ("owner", "reset_round"),
    "/api/question/purpose": ("owner", "set_purpose"),
    "/api/question/for": ("owner", "set_for"),
    "/api/question/reference": ("owner", "edit_reference"),
    "/api/person/role": ("owner", "set_role"),
    "/api/person/trust": ("owner", "set_trust"),
    "/api/person/remove": ("owner", "set_removed"),
    "/api/person/merge": ("owner", "merge_people"),
    "/api/merge-request": ("person", "request_merge"),
    "/api/merge-request/act": ("owner", "act_on_merge_request"),
    "/api/claude-proposal/act": ("owner", "act_on_claude_proposal"),
    "/api/session/settings": ("owner", "update_settings"),
    "/api/session/title": ("owner", "set_title"),
    "/api/session/goal": ("owner", "set_goal"),
    "/api/session/end": ("owner", "end_session"),
    "/api/link/guest": ("owner", "rotate_guest_link"),
    "/api/link/owner": ("host", "rotate_owner_link"),
    "/api/owner/pair": ("host", "pair_device"),
    "/api/owner/pair/redeem": ("public", "redeem_pairing"),
    "/api/owner/devices/revoke": ("owner", "revoke_device"),
    "/api/mine/requests/claim": ("person", "claim_my_request"),
    "/api/mine/requests/result": ("person", "post_my_result"),
    "/api/mine/requests/fail": ("person", "fail_my_request"),
    "/api/watcher": ("person", "issue_watcher"),
    "/api/watcher/revoke": ("person", "revoke_watcher"),
    "/api/upload/offer": ("person", "offer_upload"),
    "/api/upload/act": ("person", "act_on_upload"),
    "/api/report": ("person", "report"),
    "/api/report/act": ("owner", "act_on_report"),
    "/api/report/add": ("person", "add_to_report"),
    "/api/live/approve": ("owner", "approve_live"),
    "/api/live/stop": ("owner", "stop_live"),
}
LIVE_ENDERS = {"stop_live", "update_settings", "end_session"}
UPLOAD_CHUNK = "/api/upload/chunk"
UPLOAD_IMAGE = "/api/upload/image"
CHUNK_HEADERS = {
    "id": "X-Upload-Id",
    "index": "X-Chunk-Index",
    "total": "X-Chunk-Total",
    "sha256": "X-Chunk-Sha256",
    "fileSha256": "X-File-Sha256",
}
HEALTH = "/api/owner/health"
GET_ROUTES = {
    "/api/chat": ("person", "chat_page"),
    "/api/mine/requests": ("person", "my_requests"),
    "/api/card/history": ("owner", "card_history"),
    "/api/report/image": ("owner", "report_image"),
    "/api/upload/image": ("person", "upload_image"),
}
WATCHER_ROUTES = {
    "/api/mine/requests",
    "/api/mine/requests/claim",
    "/api/mine/requests/result",
    "/api/mine/requests/fail",
}
BODY_CAPS = {
    "/api/upload/offer": session.OFFER_MAX,
    "/api/report": session.REPORT_SEND_MAX,
    "/api/report/add": session.REPORT_MAX,
    CLIENT_LOG: CLIENT_LOG_MAX,
}
SERVER_ERROR = ("state-invalid", "The server could not do that; nothing was written.")


def batch_json(items):
    """A summary batch's counts or [message, device] pairs as ASCII with no space, so each is one field of its entry."""
    return json.dumps(items, separators=(",", ":")).replace(" ", "\\u0020")


def client_fields(body):
    """A client-log body checked against CLIENT_FIELDS: strings within their limits, a known kind, a message; each
    string with its hidden characters dropped (session._visible), as every text field a guest sends."""
    extra = sorted(set(body) - set(CLIENT_FIELDS))
    if extra:
        raise DomainError(
            400,
            "bad-field",
            f"{extra[0][:40]} is not a client-log field.",
            field=extra[0][:40],
        )
    for k, limit in CLIENT_FIELDS.items():
        v = body.get(k)
        if v is None:
            continue
        if not isinstance(v, str):
            raise DomainError(400, "bad-field", f"{k} must be a string.", field=k)
        if len(v) > limit:
            raise DomainError(
                400,
                "too-long",
                f"{k} allows at most {limit} characters.",
                field=k,
                max=limit,
            )
    out = {
        k: None if body.get(k) is None else session._visible(body[k])
        for k in CLIENT_FIELDS
    }
    if out["kind"] not in CLIENT_KINDS:
        raise DomainError(
            400,
            "bad-field",
            f"kind must be one of {', '.join(CLIENT_KINDS)}.",
            field="kind",
        )
    if not out["message"]:
        raise DomainError(400, "empty", "message is empty.", field="message")
    return out


LIVE_COPIES = "live"
LIVE_RESTARTS = 5
LIVE_BACKOFF = 2.0
LIVE_BACKOFF_MAX = 32.0


def control_listener(port):
    p = session_bridge.ping(port, timeout=1.0)
    return isinstance(p, dict) and "pid" in p and "dataDir" in p


class QuickTunnelStarter:
    """The live starter (ADR 0083): each live prototype the owner approved runs behind its own quick tunnel
    (tunnel.py), never the session's, to a copy of its build folder that liveserve.py serves, or to a port the owner
    runs and attested on Approve. `start(entry)` answers the tunnel's https origin or raises DomainError; `stop(entry)`
    ends what start began and never the owner's own server; `watch()`, once a second, restarts one whose tunnel or
    static server exited, with backoff, and ends it after LIVE_RESTARTS failures in a row; `resume()`, at server start,
    takes back the live prototypes still running from before (a restart) and ends those whose processes are gone (a
    reboot or a crash). App.live_starter holds it; tests hand App their own."""

    def __init__(self, app):
        self.app, self.d = app, app.dir
        self.retry = {}

    def path(self, lid):
        return tunnel.live_path(self.d, lid)

    def check_port(self, port):
        """Refuse a port that is the session's own guest or control port, or another session's control listener: the
        control listener is never tunneled (ADR 0077). Checked on every start and restart, as a port can be taken."""
        if port in (self.app.guest_port, self.app.control_port):
            raise DomainError(
                400,
                "bad-field",
                "A live prototype never runs on the session's own guest or control port.",
                field="port",
            )
        if control_listener(port):
            raise DomainError(
                400,
                "bad-field",
                f"Port {port} answers as a shared session's control listener, which is never tunneled.",
                field="port",
            )

    def serve(self, entry, fresh=True):
        """(port, server fields or None) the tunnel points at: the attested port, checked; or liveserve.py on 127.0.0.1
        serving the entry's copy, made afresh from its build folder with `fresh`, else the copy made at its start."""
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
        if start is None:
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

    def start(self, entry):
        if not tunnel.binary():
            raise DomainError(
                503,
                "live-unavailable",
                f"A live prototype needs cloudflared: {tunnel.MISSING}",
            )
        lid, path = entry["id"], self.path(entry["id"])
        tunnel.end_live(path, "stopped")
        port, srv = self.serve(entry)
        try:
            tunnel.write_live(
                path, {"id": lid, "port": port, **({"server": srv} if srv else {})}
            )
            rec = tunnel.start_live(path, port, fresh=True)
        except (tunnel.TunnelDown, TimeoutError, OSError) as exc:
            if srv:
                detached.stop(srv["pid"], srv["marker"], srv["processStart"])
            self.end(entry, "failed")
            self.app.log.warning(
                "live %s: the tunnel did not start: %s", lid, loggable(str(exc), 300)
            )
            raise DomainError(
                502,
                "live-failed",
                "The live prototype's tunnel did not start; it waits for Approve again.",
            ) from None
        self.retry.pop(lid, None)
        return rec["url"]

    def end(self, entry, reason):
        """End the entry's record and processes; a folder's copy goes too, and a port's server keeps running."""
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

    def stop(self, entry):
        self.retry.pop(entry["id"], None)
        self.end(entry, "stopped")

    def forget(self, lid, entry, reason, *, record=True):
        """Drop a begun entry and end it; with `record`, the session's entry ends too."""
        app = self.app
        with app._live_lock:
            app._live_begun.pop(lid, None)
        self.end(entry, reason)
        if record and app.session.live_ended(lid, reason):
            app.changed()

    def restart(self, entry, rec, server_ok):
        """Bring a running entry back behind a new quick tunnel: a new static server on its copy first when that exited,
        the port checked again for a port; its new url."""
        path = self.path(entry["id"])
        if entry["target"]["kind"] == "port":
            port, _ = self.serve(entry)
        elif server_ok:
            port = rec["server"]["port"]
        else:
            tunnel.end_live(path, "failed")
            port, srv = self.serve(entry, fresh=False)
            try:
                return tunnel.start_live(path, port, server=srv)["url"]
            except BaseException:
                detached.stop(srv["pid"], srv["marker"], srv["processStart"])
                raise
        return tunnel.start_live(path, port)["url"]

    @staticmethod
    def listening(port):
        """True when something accepts connections on 127.0.0.1:<port>."""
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
        app.log.warning(
            "live %s: restart %d of %d failed: %s",
            lid,
            fails,
            LIVE_RESTARTS,
            loggable(str(exc), 300),
        )
        if fails < LIVE_RESTARTS:
            self.retry[lid] = (
                time.monotonic()
                + min(LIVE_BACKOFF_MAX, LIVE_BACKOFF * 2 ** (fails - 1)),
                fails,
            )
            return
        self.retry.pop(lid, None)
        self.forget(lid, entry, "failed")

    def _watch_one(self, lid: str, entry: dict[str, Any]) -> None:
        app = self.app
        rec = tunnel.read_live(self.path(lid)) or {}
        if rec.get("reason") == "stopped":
            self.forget(lid, entry, "stopped")
            return
        if entry["target"]["kind"] == "port" and not self.listening(
            entry["target"]["port"]
        ):
            self.forget(lid, entry, "failed", record=False)
            app.log.info(
                "live %s: nothing listens on port %d any more, so it ended",
                lid,
                entry["target"]["port"],
            )
            if app.session.live_ended(lid, "failed"):
                app.changed()
            return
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
            url = self.restart(entry, rec, server_ok)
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

    def watch(self):
        with self.app._live_lock:
            begun = dict(self.app._live_begun)
        for lid, entry in begun.items():
            self._watch_one(lid, entry)

    def resume(self):
        app = self.app
        for e in app.session.live_entries():
            lid, kind = e["id"], e["status"]["kind"]
            rec = tunnel.read_live(self.path(lid))
            if (
                kind == "running"
                and rec
                and "endedAt" not in rec
                and (tunnel.tunnel_running(rec) or tunnel.server_running(rec))
            ):
                app._live_begun[lid] = e
                continue
            if kind in ("starting", "running"):
                self.end(e, "failed")
                if kind == "starting":
                    app.session.live_start_failed(lid)
                else:
                    app.session.live_ended(
                        lid,
                        "stopped"
                        if (rec or {}).get("reason") == "stopped"
                        else "failed",
                    )
        for path, rec in tunnel.live_records(self.d):
            if "endedAt" not in rec and rec["id"] not in app._live_begun:
                tunnel.end_live(path, "failed")


LIVE_STARTER = None


class StartRefusedError(Exception):
    """The session cannot start: a newer schema, a failed migration, an invalid file (exit 1)."""


StartRefused = StartRefusedError


def plugin_version():
    try:
        return (
            json.loads(
                (HERE.parent / ".claude-plugin" / "plugin.json").read_text(
                    encoding="utf-8"
                )
            ).get("version")
            or ""
        )
    except (OSError, ValueError):
        return ""


def build_hash():
    h = hashlib.sha256()
    for path, name in [
        *sorted((p, n) for p, (n, _) in STATIC.items()),
        ("/proto/", "proto.html"),
        ("?pin=1", "proto-pin.js"),
    ]:
        f = WEB / name
        h.update(path.encode())
        h.update(f.read_bytes() if f.is_file() else b"-")
    return h.hexdigest()[:12]


PROBE_PATH = re.compile(r"/api/tunnel-probe/([0-9a-f]{32})")
PROBE_SECONDS = 30.0


def probe_target(url):
    """(connection, Host header) for fetching through `url`, an https address. SHARED_PROBE_ORIGIN (tests) sends the
    request to a loopback http origin instead, with the same Host."""
    host = urlparse(url).hostname or ""
    origin = urlparse(os.environ.get("SHARED_PROBE_ORIGIN") or "")
    if origin.scheme == "http" and origin.hostname in ("127.0.0.1", "localhost"):
        return http.client.HTTPConnection(
            origin.hostname, origin.port or 80, timeout=5
        ), host
    return http.client.HTTPSConnection(
        host, 443, timeout=5, context=ssl.create_default_context()
    ), host


def tunnel_kind(rec, up):
    if not rec:
        return "off"
    return ("named" if tunnel.config(rec)[0] else "quick") if up else "down"


def read_json(path):
    try:
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return doc if isinstance(doc, dict) else None


def ensure_secrets(d):
    """The control and owner tokens from the 0600 secrets file, making any that is missing, plus
    `ownerAt`, when the owner token was issued: None for a new token or a file that does not say,
    which settle_owner_token decides once the session is open."""
    have = read_json(d / SECRETS) or {}
    least = {"control": 32, "owner": MIN_OWNER_TOKEN}
    out = {
        k: have[k]
        if isinstance(have.get(k), str) and len(have[k]) >= n
        else secrets.token_urlsafe(32)
        for k, n in least.items()
    }
    at = have.get("ownerAt")
    dated = (
        out["owner"] == have.get("owner")
        and isinstance(at, (int, float))
        and not isinstance(at, bool)
    )
    out["ownerAt"] = at if dated else None
    return out


def settle_owner_token(d, s, creds, log):
    """Set a rotation time ahead of the clock to now, date an undated owner token, and write the
    secrets file. A token the file held that is not the session's current one may predate a
    rotation (a restored backup), so it is replaced by a fresh one when its issue time cannot be
    trusted: it has none, the clock was rolled back (the rotation time was ahead of it), which
    makes a dated token's time as doubtful as the rotation's, or its issue time is ahead of the
    clock, which a start that died between the clamp's write and this file's leaves behind."""
    ahead = s.clamp_owner_rotation()
    if ahead is not None:
        log.warning(
            "the owner-link rotation time %.0f was ahead of the clock; set it to now",
            ahead,
        )
    held = (read_json(d / SECRETS) or {}).get("owner") == creds["owner"]
    future = creds["ownerAt"] is not None and creds["ownerAt"] > time.time()
    if (
        held
        and (creds["ownerAt"] is None or ahead is not None or future)
        and not s.is_owner_token(creds["owner"])
    ):
        creds["owner"], creds["ownerAt"] = secrets.token_urlsafe(32), None
        why = (
            "the clock was rolled back"
            if ahead is not None or future
            else "it had no issue time"
        )
        log.warning(
            "the secrets file's owner token is not the current one and %s; issued a fresh owner link",
            why,
        )
    if creds["ownerAt"] is None:
        creds["ownerAt"] = time.time()
    if creds != read_json(d / SECRETS):
        detached.write_private(d / SECRETS, json.dumps(creds) + "\n")


def open_session(d, creds, log, *, defaults_file=None):
    """The session in d/state.json: loaded, or created from defaults.json. The owner token in `creds` (from
    ensure_secrets) becomes the owner's credential unless the session rotated the owner link after it was issued."""
    path = d / STATE
    version = plugin_version()
    try:
        if not path.exists():
            src = Path(defaults_file) if defaults_file else d / DEFAULTS
            defaults = read_json(src) if src.exists() else {}
            if defaults is None or set(defaults) - {
                "settings",
                "title",
                "goal",
                *IMPORT_DEFAULTS,
            }:
                raise StartRefused(
                    f"{src} must be a JSON object with settings (and optionally title and goal)"
                )
            s, _ = session.Session.create(
                path,
                title=defaults.get("title") or "Shared interview",
                goal=defaults.get("goal") or "",
                settings=defaults.get("settings") or {},
                plugin_version=version,
                owner_token=creds["owner"],
            )
        else:
            s = session.Session.load(path, plugin_version=version)
        settle_owner_token(d, s, creds, log)
        s.reset_owner_token(creds["owner"], creds["ownerAt"])
        return s
    except (DomainError, OSError) as exc:
        raise StartRefused(getattr(exc, "message", None) or str(exc)) from exc


class PrivateRotatingHandler(RotatingFileHandler):
    """server.log, rotated at 1 MB with 3 kept, each file created 0600 where the OS has modes."""

    def _open(self):
        fd = os.open(self.baseFilename, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        return os.fdopen(fd, self.mode, encoding=self.encoding)


def make_logger(d):
    log = logging.getLogger(f"shared-server.{d}")
    log.setLevel(logging.INFO)
    log.propagate = False
    for h in list(log.handlers):
        log.removeHandler(h)
        h.close()
    h = PrivateRotatingHandler(
        d / "server.log", maxBytes=LOG_BYTES, backupCount=LOG_KEEP, encoding="utf-8"
    )
    h.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
    log.addHandler(h)
    return log


class Bucket:
    """A token bucket per client address, remembering at most `keys` addresses: the least recently
    seen is forgotten first, which costs nothing once its bucket has refilled."""

    def __init__(self, rate, burst, keys=session.RATE_KEYS):
        self.rate, self.burst, self.keys = rate, burst, keys
        self.lock = threading.Lock()
        self.tokens = collections.OrderedDict()

    def take(self, key):
        now = time.monotonic()
        with self.lock:
            level, last = self.tokens.pop(key, (self.burst, now))
            if len(self.tokens) >= self.keys:
                self.tokens.popitem(last=False)
            level = min(self.burst, level + (now - last) * self.rate)
            ok = level >= 1
            self.tokens[key] = (level - 1 if ok else level, now)
            return ok


def client_key(ip):
    """The rate and join key for an address: an IPv6 address by its /64, the block one host holds."""
    try:
        addr = ipaddress.ip_address(ip)
    except ValueError:
        return "invalid"
    if addr.version == 6 and addr.ipv4_mapped:
        addr = addr.ipv4_mapped
    return (
        str(ipaddress.ip_network(f"{addr}/64", strict=False))
        if addr.version == 6
        else str(addr)
    )


class ControlHub(session_bridge.LoopbackWatcher):
    """The session-bridge loopback adapter over the session's event log."""

    name = NAME

    def __init__(self, port, data_dir, app):
        super().__init__(port, data_dir)
        self.app = app
        self.token = app.secrets["control"]

    def read_log(self):
        return self.app.session.log_copy()

    def write_log(self, log):
        self.app.session.mark_delivered(log)

    def unhandled(self, log):
        handled = set(log.get("handled", []))
        return [
            e
            for e in log.get("events", [])
            if e["seq"] not in handled and not e.get("withdrawn")
        ]

    def read_state(self):
        return {"rev": self.app.session.state["rev"]}, False

    def signature(self):
        return self.app.session.state["rev"]

    def identity(self):
        app = self.app
        return {
            "session": app.session.state["session"]["title"],
            "guestPort": app.guest_port,
            "publicUrl": app.public_url,
            "build": app.build,
        }


class ControlHandler(session_bridge.LoopbackHandler):
    max_body = session.OPS_MAX

    def route_get(self, url, query):
        del query
        if url.path != "/api/status":
            return self.send(404, {"error": "not found"})
        if not self.token_ok():
            return self.send(403, {"error": "token required"})
        app = self.hub.app
        rec = tunnel.read(app.dir)
        out = app.session.summary()
        out.update(
            ok=True,
            publicUrl=app.public_url,
            guestPort=app.guest_port,
            tunnel=tunnel_kind(rec, app.tunnel_up),
            lease=self.hub.lease_view(),
            lives=[
                {
                    "id": e["id"],
                    "label": e["label"],
                    "status": e["status"]["kind"],
                    **({"url": e["status"]["url"]} if "url" in e["status"] else {}),
                    **(
                        {"port": e["target"]["port"]}
                        if e["target"]["kind"] == "port"
                        else {}
                    ),
                }
                for e in app.session.live_entries()
            ],
        )
        return self.send(200, out)

    def stop_lives(self, msg):
        """POST /api/live/stop {id?} from share.py: `live-stop <id>` ends one live prototype, `stop` (no id) every one
        not ended; each stops what it ran. Answers the ids ended and, for an owner's server on a port, that port: share.py
        tells the owner it keeps running."""
        app = self.hub.app
        before = {e["id"]: e for e in app.session.live_entries()}
        try:
            if msg.get("id") is None:
                ids = app.session.stop_all_lives()
            else:
                ids = [app.session.stop_live(session.HOST, {"id": msg["id"]})["live"]]
        except DomainError as exc:
            return self.send(exc.http, exc.body())
        app.stop_ended_lives()
        app.changed()
        ports = [
            before[i]["target"]["port"]
            for i in ids
            if before[i]["target"]["kind"] == "port"
        ]
        return self.send(200, {"ok": True, "ended": ids, "keptPorts": ports})

    def route_post(self, path, msg):
        app = self.hub.app
        if path == "/api/tunnel-check":
            url = msg.get("url")
            problem = (
                app.probe_tunnel(url)
                if isinstance(url, str)
                else "url must be a string"
            )
            return self.send(
                200, {"ok": problem is None, **({"error": problem} if problem else {})}
            )
        if path == "/api/live/stop":
            return self.stop_lives(msg)
        if path == "/api/shutdown":
            self.send(200, {"ok": True})
            return app.quit.set()
        if path != "/api/ops":
            return self.send(404, {"error": "not found"})
        try:
            out = app.session.apply(msg)
        except DomainError as exc:
            app.log.info(
                "ops refused: %s %s", exc.code, loggable(exc.details.get("op"))
            )
            return self.send(exc.http, exc.body())
        app.stop_ended_lives()
        app.changed()
        app.log.info("ops applied: %d", len(msg.get("ops", [])))
        return self.send(200, {"ok": True, **out})


def raw_answer(code, reason, body):
    """A whole HTTP/1.1 answer, security headers included, for a connection no handler serves."""
    raw = json.dumps(body).encode("utf-8")
    head = [
        f"HTTP/1.1 {code} {reason}",
        "Content-Type: application/json; charset=utf-8",
        f"Content-Length: {len(raw)}",
        "Connection: close",
    ]
    head += [f"{k}: {v}" for k, v in SECURITY_HEADERS.items()]
    return ("\r\n".join(head) + "\r\n\r\n").encode("ascii") + raw


def linger(sock, seconds, limit, read=None):
    """Half-close `sock` once its answer is sent, then read and drop what the client still sends until it closes, `limit`
    bytes or `seconds` (RFC 9112 9.6). A socket closed with request bytes unread, or that gets more after it closed,
    resets the connection (RFC 9293 3.6.1), and the reset can reach a client before it reads the answer. `read` defaults
    to `sock.recv`; a handler passes its buffered reader's `read1`, which returns the bytes it already took first."""
    read = read or sock.recv
    with contextlib.suppress(OSError, ValueError):
        sock.shutdown(socket.SHUT_WR)
        deadline = time.monotonic() + seconds
        while limit > 0 and (wait := deadline - time.monotonic()) > 0:
            sock.settimeout(wait)
            got = read(min(limit, 65536))
            if not got:
                break
            limit -= len(got)


class GuestServer(ThreadingHTTPServer):
    """At most session.MAX_HANDLERS connections are served at once; one more is answered 503."""

    daemon_threads = True
    request_queue_size = 128
    allow_reuse_address = not detached.WINDOWS
    BUSY_MESSAGE = "The session is busy; try again in a moment."
    BUSY = raw_answer(
        503, "Service Unavailable", {"error": "busy", "message": BUSY_MESSAGE}
    )
    DRAIN_SECONDS = 2.0
    DRAIN_BYTES = 64 * 1024
    DRAINS = 8

    def __init__(self, *args, **kwargs):
        self.slots = threading.BoundedSemaphore(session.MAX_HANDLERS)
        self.drains = threading.BoundedSemaphore(self.DRAINS)
        super().__init__(*args, **kwargs)

    def server_bind(self):
        if detached.WINDOWS and hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        session_bridge.bind_without_lookup(self)

    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            self.app.log.error(
                "%s",
                entry(
                    "request",
                    method="-",
                    route="-",
                    status=503,
                    ms="0.0",
                    code="busy",
                    message=self.BUSY_MESSAGE,
                ),
            )
            self.app.note_fault("request", background=True)
            if self.drains.acquire(blocking=False):
                threading.Thread(
                    target=self.refuse, args=(request,), daemon=True
                ).start()
            else:
                with contextlib.suppress(OSError):
                    request.settimeout(1.0)
                    request.sendall(self.BUSY)
                self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except BaseException:
            self.slots.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.slots.release()

    def refuse(self, request):
        """Answer 503, then linger until the client closes, DRAIN_BYTES or DRAIN_SECONDS: a Windows client that gets a
        reset drops the 503 it already received."""
        try:
            with contextlib.suppress(OSError):
                request.settimeout(1.0)
                request.sendall(self.BUSY)
            linger(request, self.DRAIN_SECONDS, self.DRAIN_BYTES)
        finally:
            self.close_request(request)
            self.drains.release()


class GuestHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "shared-session"
    sys_version = ""
    timeout = 30
    body_left = 0

    def version_string(self):
        return self.server_version

    def parse_request(self):
        if not super().parse_request():
            return False
        self.body_left = max(self.content_length(), 0)
        return True

    def finish(self):
        """Read what is left of a body answered unread before the socket closes, so it closes with no reset. It reads
        through `rfile` before closing it, since the header read can already have buffered the whole body."""
        if self.body_left:
            with contextlib.suppress(OSError, ValueError):
                self.wfile.flush()
            linger(
                self.connection,
                self.server.DRAIN_SECONDS,
                self.body_left,
                self.drain_read,
            )
        super().finish()

    def drain_read(self, n):
        """`rfile.read1`, or the socket once `rfile` refuses reads after a body timeout, when its buffer is empty."""
        try:
            return self.rfile.read1(n)
        except TimeoutError:
            raise
        except OSError:
            return self.connection.recv(n)

    @property
    def app(self):
        return self.server.app

    def log_message(self, format, *args):
        pass

    def send(self, code, body, ctype="application/json", extra=None):
        """The session-bridge headers on every answer, the page CSP on HTML, plus `extra`."""
        raw = (
            body
            if isinstance(body, bytes)
            else json.dumps(body, ensure_ascii=False).encode("utf-8")
        )
        if code >= 400:
            self.close_connection = True
        self.send_response(code)
        text = ctype.startswith("text/") or ctype == "application/json"
        self.send_header("Content-Type", ctype + "; charset=utf-8" if text else ctype)
        if code != 304:
            self.send_header("Content-Length", str(len(raw)))
        extra = dict(extra or {})
        for k, v in SECURITY_HEADERS.items():
            self.send_header(k, extra.pop(k, v))
        self.send_header("X-Shared-Build", self.app.build)
        if ctype == "text/html" and "Content-Security-Policy" not in extra:
            extra["Content-Security-Policy"] = PAGE_CSP
        for k, v in extra.items():
            self.send_header(k, v)
        self.end_headers()
        self.log_request_entry(code)
        if code >= 500 and code not in SPIKE_REFUSALS:
            self.app.note_fault("request")
        if code != 304:
            with contextlib.suppress(*session_bridge.DISCONNECTS):
                self.wfile.write(raw)

    pid = refusal = failure = None
    unlogged = False

    def log_request_entry(self, code):
        """One entry per answer (README "Logs"): INFO for a success, WARNING for a refusal, ERROR with the traceback
        for a server error. Never a header or body value: no credential, request body or upload reaches the log."""
        exc, took = (
            self.refusal,
            (time.monotonic() - getattr(self, "t0", time.monotonic())) * 1000,
        )
        if not self.unlogged:
            line = entry(
                "request",
                method=self.command or "-",
                route=urlparse(getattr(self, "path", "") or "").path or "-",
                status=code,
                ms=f"{took:.1f}",
                pid=self.pid,
                code=exc and exc.code,
                field=exc and exc.details.get("field"),
                message=exc and exc.message,
                trace=self.failure,
            )
            self.app.log.log(
                logging.ERROR
                if code >= 500
                else logging.WARNING
                if code >= 400
                else logging.INFO,
                "%s",
                line,
            )
        self.pid = self.refusal = self.failure = None
        self.unlogged = False

    def send_error(self, code, message=None, explain=None):
        """http.server's own refusals (a request line too long, an unknown method): JSON, same headers."""
        _ = explain
        self.fail(
            DomainError(
                code,
                ERROR_CODES.get(code, "bad-request"),
                message or self.responses.get(code, ("Refused.",))[0],
            )
        )

    def fail(self, exc, failure=None):
        """Answer a refusal; `failure`, the traceback of a server error, goes to the log only. A 5xx DomainError with
        none logs its own traceback, from where the session raised it."""
        if exc.http >= 500 and failure is None:
            failure = "".join(traceback.format_exception(exc))[-TRACE_LIMIT:]
        self.refusal, self.failure = exc, failure
        return self.send(exc.http, exc.body())

    def crash(self):
        """Answer the exception being handled as a server error, its traceback logged."""
        return self.fail(DomainError(500, *SERVER_ERROR), trace())

    def address(self):
        """The client key for limits, from Cloudflare's CF-Connecting-IP only (never X-Forwarded-For)."""
        ip = (self.headers.get("CF-Connecting-IP") or "").strip()
        return client_key(ip[:64]) if ip else "local"

    def refused(self):
        """Host, Origin, body and rate checks shared by every method: True once it has answered an error."""
        self.t0 = time.monotonic()
        if not self.app.host_ok(
            self.headers.get("Host", ""), self.headers.get("Origin")
        ):
            error = DomainError(
                403, "bad-host", "This address does not serve the session."
            )
        elif self.command != "POST" and (
            self.headers.get("Transfer-Encoding")
            or self.headers.get("Content-Length", "0").strip() not in ("", "0")
        ):
            error = DomainError(400, "bad-request", "Only a POST carries a body.")
        elif not self.app.bucket.take(self.address()):
            error = DomainError(429, "slow-down", "Too many requests; wait a moment.")
        else:
            return False
        self.fail(error)
        return True

    def content_length(self):
        """The Content-Length header as a number; -1 when it is missing or not one."""
        try:
            return int(self.headers.get("Content-Length") or "-1")
        except ValueError:
            return -1

    def read_body(self, length, seconds=None):
        """Exactly `length` body bytes, all within `seconds` (session.BODY_SECONDS by default; TimeoutError
        otherwise), or None when the client closed first."""
        deadline = time.monotonic() + (
            session.BODY_SECONDS if seconds is None else seconds
        )
        chunks, left = [], length
        try:
            while left:
                remaining = deadline - time.monotonic()
                if remaining <= 0:
                    raise TimeoutError("the body did not arrive in time")
                self.connection.settimeout(min(remaining, self.timeout))
                chunk = self.rfile.read1(min(left, 65536))
                if not chunk:
                    self.close_connection = True
                    return None
                chunks.append(chunk)
                left -= len(chunk)
                self.body_left -= len(chunk)
        finally:
            self.connection.settimeout(self.timeout)
        return b"".join(chunks)

    def identity(self):
        """The pid the request acts as, None without identity; DomainError for a stale credential. do_GET and do_POST
        have already refused a watcher key off WATCHER_ROUTES."""
        owner = self.headers.get("X-Owner-Token")
        secret = self.headers.get("X-Session-Secret")
        watcher = self.headers.get("X-Watcher-Key")
        if watcher is not None:
            self.pid = self.app.session.resolve(watcher=watcher)
        elif owner or secret:
            self.pid = self.app.session.resolve(secret=secret, owner_token=owner)
        return self.pid

    def watcher_misplaced(self):
        """A watcher key on any other route, or beside another credential: answered 401 before anything else runs."""
        h = self.headers
        return h.get("X-Watcher-Key") is not None and (
            urlparse(self.path).path not in WATCHER_ROUTES
            or bool(h.get("X-Owner-Token") or h.get("X-Session-Secret"))
        )

    def authorize(self, auth):
        if auth == "public":
            return self.identity() if self.headers.get("X-Owner-Token") else None
        if auth in ("owner", "host") and not self.headers.get("X-Owner-Token"):
            raise DomainError(403, "owner-only", "Only the owner can do that.")
        if auth == "host" and not self.app.session.is_owner_token(
            self.headers["X-Owner-Token"]
        ):
            self.identity()
            raise DomainError(
                403,
                "host-device-only",
                "Do that on the device that opened your owner link.",
            )
        pid = self.identity()
        if pid is None:
            raise DomainError(401, "unknown-session", "Join the session first.")
        return pid

    def _dispatch_static_get(self, url: Any) -> tuple[bool, Any]:
        if url.path == "/html-tokens.css":
            return True, self.send(
                200,
                TOKENS_FILE.read_bytes() if TOKENS_FILE.is_file() else b"",
                "text/css",
            )
        if url.path == "/branding.css":
            return True, self.send(
                200, self.app.branding()["css"].encode("utf-8"), "text/css"
            )
        font = self.app.branding().get("fonts", {}).get(url.path)
        if font is not None:
            ctype, raw = font
            return True, self.send(200, raw, ctype)
        if url.path in STATIC:
            return True, self.static(*STATIC[url.path])
        m = ASSET.fullmatch(url.path)
        if m:
            return True, self.asset(m.group(1), m.group(2), pin=url.query == "pin=1")
        m = PROTO.fullmatch(url.path)
        if m and self.app.session.is_prototype(m.group(1)):
            return True, self.static("proto.html", "text/html")
        return False, None

    def _dispatch_api_get(self, url: Any) -> tuple[bool, Any]:
        if url.path == "/api/state":
            return True, self.state()
        if url.path == HEALTH:
            self.authorize("owner")
            return True, self.send(200, {"ok": True, **self.app.health()})
        if url.path in GET_ROUTES:
            auth, method = GET_ROUTES[url.path]
            pid = self.authorize(auth)
            if url.path == UPLOAD_IMAGE and not self.app.image_bucket.take(pid):
                raise DomainError(
                    429,
                    "slow-down",
                    f"At most {IMAGE_PER_MINUTE} pictures a minute.",
                )
            query = {k: v[0] for k, v in parse_qs(url.query).items()}
            return True, self.send(
                200, {"ok": True, **getattr(self.app.session, method)(pid, query)}
            )
        return False, None

    def do_GET(self):
        probe = PROBE_PATH.fullmatch(urlparse(self.path).path)
        if probe:
            answer = self.app.answer_probe(probe.group(1))
            return (
                self.send(200, {"probe": answer})
                if answer
                else self.send(404, {"error": "not-found"})
            )
        if self.refused():
            return None
        url = urlparse(self.path)
        try:
            if self.watcher_misplaced():
                raise DomainError(
                    401,
                    "unknown-session",
                    "A watcher key works only on /api/mine/requests.",
                )
            handled, result = self._dispatch_static_get(url)
            if handled:
                return result
            handled, result = self._dispatch_api_get(url)
            if handled:
                return result
        except DomainError as exc:
            return self.fail(exc)
        except Exception:
            return self.crash()
        return self.fail(DomainError(404, "not-found", "Nothing here."))

    def static(self, name, ctype):
        f = WEB / name
        if not f.is_file():
            return self.fail(DomainError(404, "not-found", "Nothing here."))
        if ctype == "text/html" and name in ("index.html", "proto.html"):
            text = f.read_text(encoding="utf-8").replace(
                "%%BRANDING_LOGO%%", self.app.branding()["slot_html"]
            )
            return self.send(200, text.encode("utf-8"), ctype)
        if name.startswith("app/"):
            self.unlogged = True
        return self.send(200, f.read_bytes(), ctype)

    def asset_cookie(self, pid):
        """The Set-Cookie that lets this browser's <img> and frame requests read /assets/ as `pid` for a while."""
        exp = int(time.time()) + ASSET_COOKIE_SECONDS
        secure = (
            "; Secure" if self.headers.get("Host") in self.app.public_hosts() else ""
        )
        value = f"{pid}.{exp}.{self.app.asset_sign(pid, exp)}"
        return f"{self.app.asset_cookie}={value}; Path=/assets/; Max-Age={ASSET_COOKIE_SECONDS}; HttpOnly; SameSite=Strict{secure}"

    def asset_reader(self):
        """The pid an asset request reads as: a credential header, else an unexpired asset cookie whose person may
        still read (a removed person's cookie reads nothing). DomainError 401 without either."""
        pid = self.identity()
        if pid is None:
            for part in (self.headers.get("Cookie") or "").split(";"):
                name, _, value = part.strip().partition("=")
                who, _, rest = value.partition(".")
                exp, _, sig = rest.partition(".")
                ok_exp = exp.isascii() and exp.isdigit() and len(exp) <= 12
                if (
                    name == self.app.asset_cookie
                    and ok_exp
                    and int(exp) >= time.time()
                    and hmac.compare_digest(
                        sig.encode(), self.app.asset_sign(who, int(exp)).encode()
                    )
                ):
                    pid = self.app.session.check(who)
                    break
        if pid is None:
            raise DomainError(401, "unknown-session", "Join the session first.")
        return pid

    def asset(self, aid, ext, *, pin=False):
        pid = self.asset_reader()
        f = self.app.dir / "assets" / aid
        if not f.is_file() or self.app.session.asset_hidden(pid, aid):
            return self.fail(DomainError(404, "not-found", "No such asset."))
        if ext != "html":
            return self.send(
                200,
                f.read_bytes(),
                ASSET_TYPES[ext],
                {"Content-Security-Policy": ASSET_CSP, "Content-Disposition": "inline"},
            )
        body = f.read_bytes() + (
            f"\n<script>{PIN_HELPER}</script>\n".encode() if pin else b""
        )
        return self.send(
            200,
            body,
            "text/html",
            {
                "Content-Security-Policy": HTML_ASSET_CSP,
                "Content-Disposition": "inline",
                "X-Frame-Options": "SAMEORIGIN",
            },
        )

    def state(self):
        app = self.app
        if app.moved(self.headers.get("Host", "")):
            return self.send(200, {"moved": app.public_url})
        pid = self.identity()
        if pid is None:
            return self.send(200, app.session.anonymous_view())
        tag, sent = app.etag(pid), self.headers.get("If-None-Match") or ""
        extra = {"ETag": tag, "Set-Cookie": self.asset_cookie(pid)}
        if sent == tag:
            return self.send(304, b"", extra=extra)
        if sent.rsplit(".", 2)[0] == tag.rsplit(".", 2)[0]:
            return self.send(
                200,
                {
                    "rev": app.session.state["rev"],
                    "presenceOnly": True,
                    **app.session.presence_view(pid),
                },
                extra=extra,
            )
        snap = app.session.snapshot(pid)
        snap["build"] = app.build
        if snap["me"]["role"] in ("owner", "leader"):
            share = dict(app.session.state["session"]["share"])
            share["tunnel"] = (
                tunnel_kind(tunnel.read(app.dir), True) if app.tunnel_up else "down"
            )
            snap["share"] = share
        return self.send(200, snap, extra=extra)

    def _read_json_post_body(self, path: str) -> dict[str, Any] | None:
        if (
            not self.headers.get("Content-Type", "")
            .lower()
            .startswith("application/json")
        ):
            self.fail(
                DomainError(
                    415,
                    "json-required",
                    "Send JSON with Content-Type: application/json.",
                )
            )
            return None
        cap = BODY_CAPS.get(path, session.BODY_MAX)
        length = self.content_length()
        if length < 0:
            self.fail(
                DomainError(400, "bad-json", "The request needs a Content-Length.")
            )
            return None
        if length > cap:
            self.fail(
                DomainError(
                    413,
                    "body-too-large",
                    f"The body allows at most {cap} bytes.",
                    max=cap,
                )
            )
            return None
        seconds = (
            session.REPORT_SECONDS if path == "/api/report" else session.BODY_SECONDS
        )
        try:
            raw = self.read_body(length, seconds)
        except TimeoutError:
            self.fail(
                DomainError(
                    408, "body-timeout", f"The body must arrive within {seconds:.0f} s."
                )
            )
            return None
        if raw is None:
            return None
        try:
            body = json.loads(raw or b"{}")
        except (ValueError, RecursionError):
            self.fail(DomainError(400, "bad-json", "The body is not JSON."))
            return None
        if not isinstance(body, dict):
            self.fail(DomainError(400, "bad-json", "The body must be a JSON object."))
            return None
        return body

    def _invoke_post_route(self, method: str, pid: Any, body: dict[str, Any]) -> Any:
        app = self.app
        try:
            fn = getattr(app.session, method)
            out = (
                fn(pid, body, address=self.address())
                if method in ("join", "redeem_pairing")
                else fn(pid, body)
            )
        except DomainError as exc:
            return self.fail(exc)
        except Exception:
            return self.crash()
        if method == "rotate_owner_link":
            app.write_owner_link()
        if method in ("rotate_owner_link", "revoke_device", "end_session"):
            app._asset_key = secrets.token_bytes(32)
        if method == "approve_live":
            app.changed()
            try:
                out = app.start_live(out)
            except DomainError as exc:
                app.changed()
                return self.fail(exc)
        if method in LIVE_ENDERS:
            app.stop_ended_lives()
        app.changed()
        return self.send(200, {"ok": True, **out})

    def do_POST(self):
        if self.refused():
            return None
        path = urlparse(self.path).path
        if self.watcher_misplaced():
            return self.fail(
                DomainError(
                    401,
                    "unknown-session",
                    "A watcher key works only on /api/mine/requests.",
                )
            )
        if path == UPLOAD_CHUNK:
            return self.upload_chunk()
        if path not in ROUTES and path != CLIENT_LOG:
            return self.fail(DomainError(404, "not-found", "Nothing here."))
        method = ""
        pid = None
        if path != CLIENT_LOG:
            auth, method = ROUTES[path]
            try:
                pid = self.authorize(auth)
            except DomainError as exc:
                return self.fail(exc)
        body = self._read_json_post_body(path)
        if body is None:
            return None
        if path == CLIENT_LOG:
            return self.client_log(body)
        return self._invoke_post_route(method, pid, body)

    def upload_chunk(self):
        """POST /api/upload/chunk: raw bytes of one chunk (application/octet-stream) with its X-Upload-Id,
        X-Chunk-Index, X-Chunk-Total, X-Chunk-Sha256 and, on the last, X-File-Sha256. Who sends it, which chunk is
        next and its exact length are settled before any of the body is read; a chunk the server holds already is
        answered {received} unread. session.py checks the bytes and writes them under the data folder."""
        app = self.app
        try:
            pid = self.authorize("person")
            if (
                not self.headers.get("Content-Type", "")
                .lower()
                .startswith("application/octet-stream")
            ):
                raise DomainError(
                    415, "bytes-required", "Send the piece as application/octet-stream."
                )
            if self.headers.get("Transfer-Encoding"):
                raise DomainError(
                    400, "bad-request", "Send the piece with a Content-Length."
                )
            length = self.content_length()
            if length < 0:
                raise DomainError(
                    400, "bad-request", "Send the piece with a Content-Length."
                )
            if length > session.CHUNK_SIZE:
                raise DomainError(
                    413,
                    "body-too-large",
                    f"A piece holds at most {session.CHUNK_SIZE} bytes.",
                    max=session.CHUNK_SIZE,
                )
            meta = {k: self.headers.get(h) for k, h in CHUNK_HEADERS.items()}
            plan = app.session.chunk_plan(pid, meta)
            if "received" in plan:
                self.close_connection = True
                return self.send(
                    200, {"ok": True, "received": plan["received"], "repeat": True}
                )
            if length != plan["length"]:
                code = 413 if length > plan["length"] else 400
                raise DomainError(
                    code,
                    "body-too-large" if code == 413 else "bad-field",
                    f"This piece is {plan['length']} bytes.",
                    field="Content-Length",
                    max=plan["length"],
                )
            with app.reading_chunk(pid):
                try:
                    raw = self.read_body(length, session.CHUNK_SECONDS)
                except TimeoutError:
                    raise DomainError(
                        408,
                        "body-timeout",
                        f"A piece must arrive within {session.CHUNK_SECONDS:.0f} s.",
                    ) from None
                except OSError:
                    raw = None
                if raw is None:
                    self.close_connection = True
                    return None
                out = app.session.upload_chunk(pid, meta, raw)
        except DomainError as exc:
            return self.fail(exc)
        except Exception:
            return self.crash()
        app.changed()
        return self.send(200, {"ok": True, **out})

    def client_log(self, body):
        """POST /api/client-log (README "Logs"): one fault a joined person's page saw, appended to server.log as a
        client entry under their pid, or a usage summary, held for the next summary batch with no request entry.
        At most CLIENT_PER_MINUTE faults and SUMMARY_PER_MINUTE summaries a minute per person; it changes no state."""
        try:
            pid = self.authorize("person")
            usage = body.get("kind") in USAGE_KINDS
            if usage:
                self.pid = None
            fields = client_fields(body)
            if not (self.app.summary_bucket if usage else self.app.client_bucket).take(
                pid
            ):
                n, what = (
                    (SUMMARY_PER_MINUTE, "summaries")
                    if usage
                    else (CLIENT_PER_MINUTE, "error reports")
                )
                raise DomainError(429, "slow-down", f"At most {n} {what} a minute.")
        except DomainError as exc:
            return self.fail(exc)
        if usage:
            self.app.hold_summary(
                fields["message"],
                fields["ua"],
                None if self.headers.get("X-Owner-Token") else pid,
            )
            self.unlogged = True
        else:
            self.app.log.warning("%s", entry("client", pid=pid, **fields))
            if fields["kind"] in SPIKE_KINDS:
                self.app.note_fault(fields["kind"])
        return self.send(200, {"ok": True})

    def refuse_method(self):
        if not self.refused():
            self.fail(DomainError(404, "not-found", "Nothing here."))

    def do_PUT(self) -> None:
        self.refuse_method()

    def do_DELETE(self) -> None:
        self.refuse_method()

    def do_PATCH(self) -> None:
        self.refuse_method()

    def do_OPTIONS(self) -> None:
        self.refuse_method()

    def do_HEAD(self) -> None:
        self.refuse_method()


@dataclass(frozen=True)
class AppOptions:
    guest_port: int = 0
    control_port: int = 0
    nonce: str = ""
    defaults_file: object = None
    watch_tunnel: bool = True


class App:
    """Both listeners, the session and the tunnel watch for one data dir."""

    def __init__(
        self,
        data_dir,
        options: AppOptions | None = None,
        *,
        watch_tunnel: bool | None = None,
    ):
        opts = options or AppOptions()
        guest_port = opts.guest_port
        control_port = opts.control_port
        nonce = opts.nonce
        defaults_file = opts.defaults_file
        watch_tunnel = opts.watch_tunnel if watch_tunnel is None else watch_tunnel
        self.dir = Path(data_dir).resolve()
        self._repo_root = _repo_root(self.dir)
        problem = detached.data_dir_problem(self.dir)
        if problem:
            raise StartRefused(problem)
        self.dir.mkdir(parents=True, exist_ok=True)
        detached.make_private_dir(self.dir / session.STAGING)
        self.log = make_logger(self.dir)
        self.secrets = ensure_secrets(self.dir)
        self.session = open_session(
            self.dir, self.secrets, self.log, defaults_file=defaults_file
        )
        self.session.on_owner_token = self.owner_rotated
        swept = self.session.recover_uploads()
        if swept:
            self.log.info("uploads: deleted %d partial or unclaimed files", swept)
        self.build = build_hash()
        self._asset_key = secrets.token_bytes(32)
        self.bucket = Bucket(session.RATE_PER_SECOND, session.RATE_BURST)
        self.client_bucket = Bucket(CLIENT_PER_MINUTE / 60, CLIENT_PER_MINUTE)
        self.image_bucket = Bucket(IMAGE_PER_MINUTE / 60, IMAGE_PER_MINUTE)
        self.summary_bucket = Bucket(SUMMARY_PER_MINUTE / 60, SUMMARY_PER_MINUTE)
        (
            self._summary_lock,
            self._summaries,
            self._counts,
            self._senders,
            self._summary_bytes,
            self._dropped,
        ) = threading.Lock(), [], collections.Counter(), set(), 0, 0
        self._batch_at = time.monotonic() + SUMMARY_BATCH_SECONDS
        self._spike_lock, self._faults, self._spike_quiet_until = (
            threading.Lock(),
            {},
            0.0,
        )
        self.watch_tunnel = watch_tunnel
        self.public_url = ""
        self.tunnel_host = ""
        self.retired_host = ""
        self.tunnel_up = False
        self._next_tunnel_try = 0.0
        self._backoff = 2.0
        self._last_sync = 0.0
        self._sync_lock = threading.Lock()
        self._stop = threading.Event()
        self.quit = threading.Event()
        self._chunk_lock, self._chunk_readers = threading.Lock(), set()
        self._probe_lock, self._probes = threading.Lock(), {}
        self.live_starter = LIVE_STARTER
        self._live_lock, self._live_begun = threading.Lock(), {}
        self.guest = GuestServer(("127.0.0.1", guest_port), GuestHandler)
        self.guest.app = self
        self.guest_port = self.guest.server_address[1]
        self.local_hosts = {
            f"127.0.0.1:{self.guest_port}",
            f"localhost:{self.guest_port}",
        }
        self.asset_cookie = f"shared-assets-{self.guest_port}"
        handler = type("SharedControlHandler", (ControlHandler,), {})
        self.control, self.hub = session_bridge.start(
            handler, lambda port: ControlHub(port, self.dir, self), control_port, nonce
        )
        self.control_port = self.hub.port
        detached.write_private(
            self.dir / PORTS,
            json.dumps({"guest": self.guest_port, "control": self.control_port}) + "\n",
        )
        if self.live_starter is None:
            self.live_starter = QuickTunnelStarter(self)
            self.live_starter.resume()
        self.write_owner_link()
        self.sync_tunnel(restart=False)
        self._branding = self._resolve_branding()
        self.log.info(
            "started: guest %d, control %d, build %s",
            self.guest_port,
            self.control_port,
            self.build,
        )

    def _resolve_branding(self):
        if _BRANDING_MOD is None:
            return {"css": "", "slot_html": "", "fonts": {}, "notices": []}
        res = _BRANDING_MOD.resolve_branding(self._repo_root)
        for n in res.get("notices") or ():
            text = n.get("text") if isinstance(n, dict) else str(n)
            if text:
                self.log.warning("branding: %s", text)
        return res

    def branding(self):
        return self._branding

    def start_live(self, approved):
        """Start the live prototype approve_live marked starting, outside the state lock: the starter answers its https
        origin, which session.py checks before the entry runs. A start that fails, or answers no https origin, stops what
        it began and leaves the entry waiting for Approve again (502); one the owner ended meanwhile is stopped."""
        lid, entry = approved["live"], approved["entry"]
        try:
            url = self.live_starter.start(entry)
        except DomainError:
            self.session.live_start_failed(lid)
            raise
        except Exception:
            self.log.exception("live %s: the start failed", lid)
            self._stop_live(entry)
            self.session.live_start_failed(lid)
            raise DomainError(
                502,
                "live-failed",
                "The live prototype did not start; it waits for Approve again.",
            ) from None
        with self._live_lock:
            try:
                running = self.session.live_started(lid, url)
            except DomainError:
                running = None
            if running:
                self._live_begun[lid] = entry
        if running is None:
            self._stop_live(entry)
            self.session.live_start_failed(lid)
            raise DomainError(
                502,
                "live-failed",
                "The live prototype did not start: its server answered no https address.",
            )
        if not running:
            self._stop_live(entry)
            raise DomainError(
                409,
                "wrong-status",
                f"Live prototype {lid} was stopped while it started.",
                status="ended",
            )
        return {"live": lid, "status": "running"}

    def _stop_live(self, entry):
        try:
            self.live_starter.stop(entry)
        except Exception:
            self.log.exception("live %s: the stop failed", entry["id"])

    def stop_ended_lives(self):
        """Stop each live prototype the starter began whose entry is no longer running (Stop, the live tier turned off,
        the session ended)."""
        with self._live_lock:
            done = {
                lid: e
                for lid, e in self._live_begun.items()
                if self.session.live_status(lid) != "running"
            }
            for lid in done:
                del self._live_begun[lid]
        for entry in done.values():
            self._stop_live(entry)

    @contextlib.contextmanager
    def reading_chunk(self, pid):
        """One upload piece in flight per person, so slow senders hold at most one connection each."""
        with self._chunk_lock:
            if pid in self._chunk_readers:
                raise DomainError(
                    409,
                    "wrong-status",
                    "A piece of your file is on its way already.",
                    status="sending",
                )
            self._chunk_readers.add(pid)
        try:
            yield
        finally:
            with self._chunk_lock:
                self._chunk_readers.discard(pid)

    def health(self):
        """GET /api/owner/health (README "Logs", "Host Health"): what `share.sh logs --summary --json` gives for the whole
        kept log, and the sections its plain text prints."""
        s = share_cli.summarize(share_cli.log_lines(self.dir))
        return {"summary": s, "sections": share_cli.summary_sections(s)}

    def note_fault(self, kind, background=False):
        """Count one fault of `kind` and, once SPIKE_THRESHOLD of it fall within SPIKE_WINDOW seconds outside the
        cooldown, write `fault-spike` from these counts alone. `background` writes it on its own thread, for a caller
        that must not wait on the session lock."""
        now = time.monotonic()
        with self._spike_lock:
            seen = self._faults.setdefault(kind, collections.deque(maxlen=SPIKE_KEPT))
            seen.append(now)
            while seen and seen[0] <= now - SPIKE_WINDOW:
                seen.popleft()
            if len(seen) < SPIKE_THRESHOLD or now < self._spike_quiet_until:
                return
            self._spike_quiet_until = now + SPIKE_COOLDOWN
            count = len(seen)
        if background:
            threading.Thread(
                target=self._write_spike, args=(kind, count), daemon=True
            ).start()
        else:
            self._write_spike(kind, count)

    def _write_spike(self, kind, count):
        try:
            self.session.fault_spike(kind, count, SPIKE_WINDOW, SPIKE_THRESHOLD)
        except Exception:
            self.log.exception("fault-spike: the event was not written")
            with self._spike_lock:
                self._spike_quiet_until = 0.0
            return
        self.changed()

    def hold_summary(self, message, ua, sender=None):
        """Keep a usage summary for the next batch: its count tokens (COUNT_TOKEN) added to the batch's counts, the
        rest as a [message, device] pair; `sender`, a guest's pid (None for the owner), only in memory, to count the
        batch's guests. One past SUMMARY_BATCH_BYTES is only counted, as dropped."""
        words, counts = [], collections.Counter()
        for t in message.split(" "):
            m = COUNT_TOKEN.fullmatch(t)
            if m:
                counts[m[1]] += int(m[2])
            elif not t.startswith(COUNT_PREFIXES):
                words.append(t)
        dev = (ua or "").split(" ")[-1]
        item = [" ".join(words), dev if dev in DEVICES else "unknown"]
        with self._summary_lock:
            size = len(batch_json([item])) + sum(
                len(k) + 10 for k in counts if k not in self._counts
            )
            if self._summary_bytes + size > SUMMARY_BATCH_BYTES:
                self._dropped += 1
            else:
                self._summaries.append(item)
                self._counts.update(counts)
                self._summary_bytes += size
                if sender:
                    self._senders.add(sender)

    def flush_summaries(self, stopping=False):
        """One summary-batch entry (README "Logs") for the summaries held since the last, sorted so their arrival order
        is gone too, and their counts; none when there were none. Summaries from 1 to SUMMARY_MIN_SENDERS - 1 guests
        wait for the next batch, or at shutdown are only counted, as dropped; when only one guest ever joined the
        session (one_guest), that batch's counts are written then, and its pairs, one page view's record each, only
        counted as dropped."""
        one_guest = stopping and self.one_guest()
        with self._summary_lock:
            self._batch_at = time.monotonic() + SUMMARY_BATCH_SECONDS
            few = 0 < len(self._senders) < SUMMARY_MIN_SENDERS
            if few and not stopping:
                return
            items, counts, dropped = (
                sorted(self._summaries),
                dict(sorted(self._counts.items())),
                self._dropped,
            )
            (
                self._summaries,
                self._counts,
                self._senders,
                self._summary_bytes,
                self._dropped,
            ) = [], collections.Counter(), set(), 0, 0
        if few:
            items, counts, dropped = (
                [],
                counts if one_guest else {},
                dropped + len(items),
            )
        if items or counts or dropped:
            self.log.info(
                "summary-batch summaries=%d dropped=%d counts=%s data=%s",
                len(items),
                dropped,
                batch_json(counts),
                batch_json(items),
            )

    def one_guest(self):
        """True when the session's people (kept in state.json across restarts, waiting ones included) hold exactly one
        person besides the owner: one on one. Who sent a summary is no test: another guest's page may never have hidden."""
        with self.session._lock:
            return (
                sum(1 for p in self.session.state["people"] if p != session.HOST) == 1
            )

    def asset_sign(self, pid, exp):
        return hmac.new(
            self._asset_key, f"{pid}.{exp}".encode(), hashlib.sha256
        ).hexdigest()

    @property
    def local_url(self):
        return f"http://127.0.0.1:{self.guest_port}/"

    def write_owner_link(self):
        detached.write_private(
            self.dir / OWNER_LINK, f"{self.local_url}#owner={self.secrets['owner']}\n"
        )

    def owner_rotated(self, token, at):
        """Called inside the rotation, before its hash commits: a crash after this keeps the new token."""
        self.secrets.update(owner=token, ownerAt=at)
        detached.write_private(self.dir / SECRETS, json.dumps(self.secrets) + "\n")

    def public_hosts(self):
        """The tunnel hosts the session answers on: the current one and, after a switch, the retired one."""
        return {h for h in (self.tunnel_host, self.retired_host) if h}

    def host_ok(self, host, origin):
        if not host:
            return False
        public = self.public_hosts()
        if host not in self.local_hosts and host not in public:
            now = time.monotonic()
            if now - self._last_sync > 1.0:
                self._last_sync = now
                self.sync_tunnel(restart=False)
            public = self.public_hosts()
            if host not in public:
                return False
        if origin is None:
            return True
        return origin in {f"http://{h}" for h in self.local_hosts} or origin in {
            f"https://{h}" for h in public
        }

    def answer_probe(self, nonce):
        """The answer to a pending probe nonce, once, else None."""
        with self._probe_lock:
            now = time.monotonic()
            self._probes = {k: v for k, v in self._probes.items() if v[1] > now}
            hit = self._probes.pop(nonce, None)
        return hit[0] if hit else None

    def probe_tunnel(self, url):
        """None once `url` (an https address) reaches this server: a fetch of <url>/api/tunnel-probe/<nonce> gets back the
        answer only this process knows. Else why not, after PROBE_SECONDS of tries."""
        if urlparse(url).scheme != "https" or not urlparse(url).hostname:
            return f"{url!r} is not an https address"
        nonce, answer = secrets.token_hex(16), secrets.token_hex(16)
        seconds = float(os.environ.get("SHARED_PROBE_SECONDS") or PROBE_SECONDS)
        with self._probe_lock:
            self._probes[nonce] = (answer, time.monotonic() + seconds + 5)
        deadline, why = time.monotonic() + seconds, "no answer"
        while True:
            conn, host = probe_target(url)
            try:
                conn.request(
                    "GET", f"/api/tunnel-probe/{nonce}", headers={"Host": host}
                )
                resp = conn.getresponse()
                body = resp.read(4096)
                try:
                    got = json.loads(body).get("probe") if resp.status == 200 else None
                except (ValueError, AttributeError):
                    got = None
                if got == answer:
                    return None
                why = f"HTTP {resp.status}" + (
                    ", and not this server's answer" if resp.status == 200 else ""
                )
            except (OSError, http.client.HTTPException) as exc:
                why = str(exc) or type(exc).__name__
            finally:
                conn.close()
            if time.monotonic() >= deadline:
                with self._probe_lock:
                    self._probes.pop(nonce, None)
                self.log.warning(
                    "tunnel check: %s does not reach this server (%s)",
                    url,
                    loggable(why),
                )
                return f"{url} does not reach this server ({why})"
            time.sleep(1.0)

    def moved(self, host):
        """True when `host` is the retired tunnel's: the session now answers at public_url."""
        return (
            bool(self.retired_host)
            and host == self.retired_host
            and host != self.tunnel_host
            and bool(self.public_url)
        )

    def etag(self, pid):
        tick = int(time.time() // PRESENCE_TICK)
        who = hashlib.sha256(pid.encode()).hexdigest()[:8]
        st = self.session.state
        return f'"{st["rev"]}.{who}.{self.build}.{int(self.tunnel_up)}.{self.session.presence_rev()}.{tick}"'

    def changed(self):
        with self.hub.cond:
            self.hub.cond.notify_all()

    def sync_tunnel(self, restart=True):
        """Follow the tunnel record: allow its host, record its link, restart it when it exited. The watch and request
        threads call it, one at a time, so a record read before a later one is never applied after it."""
        with self._sync_lock:
            self._sync_tunnel(restart)

    def _sync_tunnel(self, restart):
        rec = tunnel.read(self.dir)
        if rec is None:
            self.tunnel_up = False
            self.retired_host = ""
            return
        old = tunnel.retired(self.dir)
        self.retired_host = tunnel.host(old["url"]) if old else ""
        live = tunnel.alive(self.dir)
        if (
            (live is None or live.get("port") != self.guest_port)
            and restart
            and self.watch_tunnel
        ):
            if time.monotonic() < self._next_tunnel_try:
                self.tunnel_up = False
                return
            try:
                live = self.restart_tunnel(rec, live)
                self._backoff = 2.0
                self.log.info("tunnel started: %s", live["url"])
            except (tunnel.TunnelDown, TimeoutError) as exc:
                self._next_tunnel_try = time.monotonic() + self._backoff
                self._backoff = min(TUNNEL_BACKOFF_MAX, self._backoff * 2)
                self.log.warning("tunnel down: %s", exc)
                self.tunnel_up = False
                return
        self.tunnel_up = live is not None
        url = (live or rec)["url"]
        if url != self.public_url:
            self.public_url = url
            self.tunnel_host = tunnel.host(url)
            if self.session.set_share(url):
                self.changed()

    def restart_tunnel(self, rec, live):
        """Bring back the recorded tunnel to the guest port. A named one comes back at its address only through the same
        lease and route as `share.py ensure-running`: another machine that took the link meanwhile, for certain, gets a
        quick tunnel started here instead (guests on the named link then reach that machine, and no page there can learn
        this session's new link); an uncertain answer raises TunnelDown, so the watch retries after its backoff."""
        hostname, token_file = tunnel.config(rec)
        api_file = rec.get("apiTokenFile") or ""
        named = (
            share_cli.NamedTunnel(hostname, token_file, api_file) if hostname else None
        )
        if named:
            own = live if live and tunnel.config(live)[0] == hostname else None
            why, sure = share_cli.lease(named, self.guest_port, own, rec)
            if why and not sure:
                raise tunnel.TunnelDown(f"named tunnel {hostname} not restarted: {why}")
            if why:
                self.log.warning(
                    "named tunnel %s: %s; a quick tunnel serves this session instead",
                    hostname,
                    loggable(why),
                )
                return tunnel.ensure(self.dir, self.guest_port)
        live = tunnel.ensure(
            self.dir,
            self.guest_port,
            (hostname, token_file),
            fields={"apiTokenFile": api_file} if hostname else None,
        )
        if named and api_file:
            why, sure = share_cli.confirm(named, self.guest_port, live, rec)
            if why:
                if not sure:
                    detached.stop(live["pid"], live["marker"], live["processStart"])
                    raise tunnel.TunnelDown(f"named tunnel {hostname} stopped: {why}")
                self.log.warning(
                    "named tunnel %s: %s; a quick tunnel serves this session instead",
                    hostname,
                    loggable(why),
                )
                return tunnel.fall_back(self.dir, self.guest_port)
        return live

    def watch_lives(self):
        """Once a second, the live starter's own watch (QuickTunnelStarter.watch), apart from the tunnel's: a restart
        can wait for a new tunnel's address."""
        while not self._stop.wait(TUNNEL_POLL):
            watch = getattr(self.live_starter, "watch", None)
            if watch is None:
                continue
            try:
                watch()
            except Exception:
                self.log.error("%s", entry("live-watch", trace=trace()))

    def watch(self):
        while not self._stop.wait(TUNNEL_POLL):
            try:
                tunnel.sweep(self.dir)
                self.sync_tunnel()
            except Exception:
                self.log.error("%s", entry("tunnel-watch", trace=trace()))
            if time.monotonic() >= self._batch_at:
                try:
                    self.flush_summaries()
                except Exception:
                    self.log.error("%s", entry("summary-batch-failed", trace=trace()))

    def serve(self):
        """Serve both listeners and watch the tunnel in threads; returns at once."""
        loops = (
            lambda: self.guest.serve_forever(poll_interval=0.1),
            lambda: self.control.serve_forever(poll_interval=0.1),
            self.watch,
            self.watch_lives,
        )
        self.threads = [threading.Thread(target=t, daemon=True) for t in loops]
        self._live_thread = self.threads[-1]
        for t in self.threads:
            t.start()

    def shutdown(self):
        self._stop.set()
        serving = getattr(self, "threads", None)
        if serving:
            self.guest.shutdown()
        self.flush_summaries(stopping=True)
        if serving:
            self.control.shutdown()
        self.guest.server_close()
        self.control.server_close()
        live_thread = getattr(self, "_live_thread", None)
        if live_thread is not None:
            live_thread.join(tunnel.START_SECONDS + 10)
        try:
            over = self.session.state["session"]["phase"]["kind"] == "ended"
            for rec in tunnel.sweep_live(
                self.dir, every=over, reason="session-ended" if over else "failed"
            ):
                self.log.info("live %s: ended at shutdown", rec["id"])
        except Exception:
            self.log.error("%s", entry("live-sweep", trace=trace()))
        for h in list(self.log.handlers):
            self.log.removeHandler(h)
            h.close()


def main(argv=None):
    p = argparse.ArgumentParser(
        description="The shared interview session server (127.0.0.1 only)."
    )
    p.add_argument("--dir", required=True, help="the session's data dir")
    p.add_argument(
        "--guest-port",
        type=int,
        default=0,
        help="guest listener port; 0 picks a free one",
    )
    p.add_argument(
        "--control-port",
        type=int,
        default=0,
        help="control listener port; 0 picks a free one",
    )
    p.add_argument(
        "--nonce",
        default="",
        help="echoed into the session files so share.py knows its own start",
    )
    p.add_argument(
        "--defaults-file",
        help="settings for a new session (default <dir>/defaults.json)",
    )
    a = p.parse_args(argv)
    try:
        app = App(
            a.dir,
            AppOptions(
                guest_port=a.guest_port,
                control_port=a.control_port,
                nonce=a.nonce,
                defaults_file=a.defaults_file,
            ),
        )
    except StartRefused as exc:
        print(f"refused: {exc}", file=sys.stderr)
        return 1
    except OSError as exc:
        print(f"cannot start: {exc}", file=sys.stderr)
        return 2
    app.serve()
    with contextlib.suppress(ValueError):
        signal.signal(signal.SIGTERM, lambda *_: app.quit.set())
    try:
        while not app.quit.wait(1.0):
            pass
    except KeyboardInterrupt:
        pass
    app.shutdown()
    return 0


if __name__ == "__main__":
    sys.exit(main())
