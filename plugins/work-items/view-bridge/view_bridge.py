# GENERATED from lib/session-bridge/view_bridge.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""view-bridge: the session-bridge app that makes a built view Claude-interactive. Python 3 stdlib."""

import argparse
import json
import os
import re
import secrets
import shlex
import shutil
import signal
import stat
import sys
import threading
import time
from collections.abc import Callable
from pathlib import Path
from typing import Any, NamedTuple

import session_bridge as bridge

HERE = Path(__file__).resolve().parent
NAME = "view"
START_SECONDS = 10
IDLE_SECONDS = bridge.LEASE_TIMEOUT
KEY = re.compile(r"[a-z0-9-]{1,32}")
ROW_ID = re.compile(r"[a-z0-9-]{1,128}")
FIELDS = {"action", "picked", "choices", "notes"}
MAX_PICKED = 500
MAX_KEYED = 20
MAX_NOTE = 4000
MAX_REPLY = 4000
MAX_EVENTS = 1000


def load_json(path, default):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return default


def load_log(path):
    return load_json(path, {"seq": 0, "events": []})


def write_json(path, value):
    bridge.write_private(path, json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def append_event(log: dict[str, Any], fields: dict[str, Any]) -> int:
    log["seq"] += 1
    log["events"].append({"seq": log["seq"], "at": bridge.now_iso(), **fields})
    return log["seq"]


def keyed(value, field, check):
    if not isinstance(value, dict) or len(value) > MAX_KEYED:
        raise ValueError(f"{field} must be an object of at most {MAX_KEYED} entries")
    for k, v in value.items():
        if not KEY.fullmatch(k) or not check(v):
            raise ValueError(f"{field} holds a key or value the page did not build")
    return value


def parse_action(msg):
    extra = sorted(set(msg) - FIELDS)
    if extra:
        raise ValueError(f"unknown field: {extra[0]}")
    action = msg.get("action")
    if not isinstance(action, str) or not KEY.fullmatch(action):
        raise ValueError("action must be a builder key")
    picked = msg.get("picked", [])
    if (
        not isinstance(picked, list)
        or len(picked) > MAX_PICKED
        or not all(isinstance(p, str) and ROW_ID.fullmatch(p) for p in picked)
    ):
        raise ValueError("picked must be a list of builder row ids")
    choices = keyed(
        msg.get("choices", {}),
        "choices",
        lambda v: isinstance(v, str) and bool(KEY.fullmatch(v)),
    )
    notes = keyed(
        msg.get("notes", {}),
        "notes",
        lambda v: isinstance(v, str) and 0 < len(v) <= MAX_NOTE,
    )
    return {
        "action": action,
        "picked": list(dict.fromkeys(picked)),
        "choices": choices,
        "notes": notes,
    }


def mtime(path):
    try:
        return path.stat().st_mtime_ns
    except OSError:
        return 0


class ViewHub(bridge.LoopbackWatcher):
    name = NAME

    def __init__(self, port, data_dir, idle=IDLE_SECONDS):
        super().__init__(port, data_dir)
        self.actions = self.dir / "actions.json"
        self.replies = self.dir / "replies.json"
        self.page = self.dir / "page.html"
        self.idle = idle
        self.watch_token = secrets.token_urlsafe(32)
        self.started = time.time()

    def expired(self):
        with self.cond:
            quiet = time.time() - max(self.last_wait, self.started)
            return self.waiters == 0 and quiet > self.idle

    def read_log(self):
        return load_log(self.actions)

    def write_log(self, log):
        write_json(self.actions, log)

    def read_replies(self):
        r = load_json(self.replies, {})
        return set(r.get("handled", [])), r.get("replies", {})

    def unhandled(self, log):
        handled, _ = self.read_replies()
        return [e for e in log.get("events", []) if e["seq"] not in handled]

    def identity(self):
        return {"app": NAME}

    def signature(self):
        return mtime(self.actions), mtime(self.replies), self.listener()["state"]

    def read_state(self):
        try:
            log = self.read_log()
            handled, replies = self.read_replies()
        except (OSError, ValueError):
            return None, True
        events = [
            {
                "seq": e["seq"],
                "action": e["action"],
                "delivered": bool(e.get("deliveredAt")),
                "handled": e["seq"] in handled,
                "reply": replies.get(str(e["seq"])),
            }
            for e in log.get("events", [])
        ]
        return {
            "instance": self.instance,
            "listening": self.listener()["state"],
            "events": events,
        }, False

    def record(self, msg):
        action = parse_action(msg)
        with self.cond:
            log = self.read_log()
            if len(log["events"]) >= MAX_EVENTS:
                raise ValueError(
                    f"the page has sent {MAX_EVENTS} actions; restart the view"
                )
            return self.commit(log, action)

    def commit(self, log: dict[str, Any], fields: dict[str, Any]) -> int:
        seq = append_event(log, fields)
        self.write_log(log)
        self.cond.notify_all()
        return seq


class ViewHandler(bridge.LoopbackHandler):
    hub: ViewHub
    page_csp = "frame-ancestors 'none'; base-uri 'none'; form-action 'none'"

    def route_get(self, url, _query):
        if url.path in ("/", "/index.html"):
            try:
                raw = self.hub.page.read_bytes()
            except OSError:
                return self.send(404, {"error": "no page.html in the data dir yet"})
            return self.send(200, raw, "text/html")
        if url.path == "/api/token":
            if self.headers.get("Sec-Fetch-Site") != "same-origin":
                return self.send(403, {"error": "same-origin page script only"})
            return self.send(200, {"token": self.hub.token})
        return self.send(404, {"error": "not found"})

    def recorders(self) -> dict[str, Callable[[Any], int]]:
        return {"/api/action": self.hub.record}

    def route_post(self, path, msg):
        record = self.recorders().get(path)
        if record is None:
            return self.send(404, {"error": "not found"})
        try:
            seq = record(msg)
        except ValueError as e:
            return self.send(400, {"error": str(e)})
        return self.send(
            200, {"ok": True, "seq": seq, "listening": self.hub.listener()["state"]}
        )


def parse_ops(raw, seqs):
    if not isinstance(raw, dict) or set(raw) - {"handled", "replies"}:
        raise ValueError("ops must be an object with handled and replies only")
    handled = raw.get("handled", [])
    replies = raw.get("replies", [])
    if not isinstance(handled, list) or not isinstance(replies, list):
        raise ValueError("handled and replies must be lists")
    if not all(type(s) is int for s in handled):
        raise ValueError("handled holds page action seqs")
    out = {}
    for r in replies:
        if not (
            isinstance(r, dict) and set(r) == {"seq", "text"} and type(r["seq"]) is int
        ):
            raise ValueError("each reply is {seq, text}")
        if not isinstance(r["text"], str) or not 0 < len(r["text"]) <= MAX_REPLY:
            raise ValueError(f"a reply's text is 1 to {MAX_REPLY} characters")
        out[r["seq"]] = r["text"]
    done = set(handled) | set(out)
    unknown = sorted(done - seqs)
    if unknown:
        raise ValueError(f"no page action has seq {unknown[0]!r}")
    return done, out


def cmd_apply(d, a):
    f = Path(a.file)
    if not f.exists():
        print("nothing to apply")
        return
    log = load_log(d / "actions.json")
    try:
        done, out = parse_ops(
            json.loads(f.read_text(encoding="utf-8")), {e["seq"] for e in log["events"]}
        )
    except ValueError as e:
        sys.exit(f"apply: {e}")
    current = load_json(d / "replies.json", {})
    handled = set(current.get("handled", [])) | done
    replies = {**current.get("replies", {}), **{str(k): v for k, v in out.items()}}
    write_json(d / "replies.json", {"handled": sorted(handled), "replies": replies})
    f.unlink()
    print(f"applied {len(done)} action(s), {len(out)} reply(ies)")


def page_input(event, record_id):
    at = event.get("at")
    kind = event.get("action")
    locks = event.get("choices", {}) if kind in ("lock", "unlock") else {}
    return [
        {
            "kind": kind,
            "recordId": record_id,
            "choiceId": choice,
            "optionId": option,
            "at": at,
        }
        for choice, option in locks.items()
    ] + [
        {"kind": "comment", "recordId": record_id, "text": text, "at": at}
        for text in event.get("notes", {}).values()
    ]


def cmd_status(d, a):
    if not KEY.fullmatch(a.record_id):
        sys.exit("status: --record-id must be a builder key")
    log = load_log(d / "actions.json")
    handled = set(load_json(d / "replies.json", {}).get("handled", []))
    events = [
        {"seq": e["seq"], "input": page_input(e, a.record_id)}
        for e in log.get("events", [])
        if e["seq"] not in handled
    ]
    print(bridge.dumps_line({"note": bridge.DATA_NOTE, "events": events}))


def cmd_serve(d, a):
    httpd, hub = bridge.start(
        ViewHandler, lambda port: ViewHub(port, d, a.idle_seconds), a.port, a.nonce
    )
    serve_until_idle(d, httpd, hub)


def serve_until_idle(d: Path, httpd: Any, hub: Any) -> None:
    def expire():
        while not hub.expired():
            time.sleep(1)
        httpd.shutdown()

    threading.Thread(target=expire, daemon=True).start()
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
        s = bridge.read_session(d, hub.name)
        if s and s["pid"] == os.getpid():
            bridge.clear_session(d, hub.name)


def private_dir(d):
    d.mkdir(mode=0o700, parents=True, exist_ok=True)
    if os.name != "posix":
        return
    st = d.lstat()
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISDIR(st.st_mode):
        sys.exit(f"refusing data dir {d}: not a plain directory")
    if st.st_uid != os.getuid() or st.st_mode & 0o077:
        sys.exit(f"refusing data dir {d}: it must be owned by you with mode 0700")


class App(NamedTuple):
    name: str
    script: Path
    page: str = "page.html"
    serve_args: tuple[str, ...] = ()
    origin: Callable[[int], str] = lambda port: f"http://127.0.0.1:{int(port)}"
    changed: Callable[[Any], str | None] = lambda _session: None


def cmd_ensure_running(d: Path, a: Any) -> None:
    ensure_running(d, a, App(NAME, HERE / "view_bridge.py"))


def ensure_running(d: Path, a: Any, app: App) -> None:
    if not shutil.which("curl"):
        sys.exit("missing prerequisite: curl (the watcher needs it on PATH)")
    private_dir(d)
    s = bridge.read_session(d, app.name)
    live = bool(s and bridge.running(d, s))
    stale = live and (bridge.stale_build(s) or app.changed(s))
    if stale:
        end_server(d, s, app.name)
        print(f"restarted the {app.name} server: {stale}", file=sys.stderr)
        live = False
    if not live:
        ports = [a.port, bridge.kept_port(d, app.name)]
        port = next((p for p in ports if p and bridge.port_free(p)), 0)
        nonce = secrets.token_hex(8)
        cmd = [bridge.interpreter(), str(app.script), "--dir", str(d)]
        cmd += ["serve", "--port", str(port), "--nonce", nonce]
        cmd += ["--idle-seconds", str(a.idle_seconds), *app.serve_args]
        with bridge.open_server_log(d, app.name) as log:
            proc = bridge.spawn(cmd, stderr=log)
        s = bridge.wait_started(d, app.name, nonce, proc, START_SECONDS)
        if s is None:
            code = proc.poll()
            if code is None:
                proc.kill()
                why = f"the server did not start within {START_SECONDS} s"
            else:
                why = f"the server exited with status {code}"
            tail = bridge.log_tail(bridge.server_log(d, app.name))
            sys.exit(
                f"{why} (data dir {d})"
                + (f"\nserver stderr (last lines):\n{tail}" if tail else "")
            )
    origin = app.origin(s["port"])
    print(
        json.dumps(
            {
                "url": origin + "/",
                "origin": origin,
                "page": str(d / app.page),
                "watch": f"bash {shlex.quote(str(app.script.parent / 'watch.sh'))} {shlex.quote(str(d))}",
            }
        )
    )


def cmd_stop(d: Path, _a: object, name: str = NAME) -> None:
    s = bridge.read_session(d, name) if d.is_dir() else None
    if not (s and bridge.running(d, s)):
        if d.is_dir():
            bridge.clear_session(d, name)
        print("not running")
        return
    end_server(d, s, name)
    print(f"stopped {s['pid']}")


def end_server(d: Path, s: Any, name: str = NAME) -> None:
    bridge.end_watcher(d, (bridge.watcher_lease(d, name) or {}).get("pid"))
    os.kill(s["pid"], signal.SIGTERM)
    deadline = time.monotonic() + START_SECONDS
    while time.monotonic() < deadline and bridge.ping(s["port"], timeout=0.5):
        time.sleep(0.05)
    bridge.clear_session(d, name)


def cmd_lease(d: Path, a: Any, name: str = NAME) -> None:
    s = bridge.read_session(d, name)
    if not (s and bridge.running(d, s)):
        sys.exit("not running")
    if a.release and bridge.release_lease(s, name) != 200:
        sys.exit("release refused")
    lease = bridge.watcher_lease(d, name)
    print(f"lease held by {lease['watcher']}" if lease else "no lease")


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--dir", required=True, help="the view's data dir")
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("ensure-running")
    s.add_argument("--port", type=int, default=None)
    s.add_argument("--idle-seconds", type=float, default=IDLE_SECONDS)
    s = sub.add_parser("serve")
    s.add_argument("--port", type=int, default=0)
    s.add_argument("--nonce", default="")
    s.add_argument("--idle-seconds", type=float, default=IDLE_SECONDS)
    s = sub.add_parser("apply")
    s.add_argument("--file", required=True)
    sub.add_parser("stop")
    s = sub.add_parser("lease")
    s.add_argument("--release", action="store_true")
    s = sub.add_parser("status")
    s.add_argument("--record-id", required=True)
    a = p.parse_args(argv)
    d = Path(a.dir).resolve()
    {
        "ensure-running": cmd_ensure_running,
        "serve": cmd_serve,
        "apply": cmd_apply,
        "stop": cmd_stop,
        "lease": cmd_lease,
        "status": cmd_status,
    }[a.cmd](d, a)


if __name__ == "__main__":
    main()
