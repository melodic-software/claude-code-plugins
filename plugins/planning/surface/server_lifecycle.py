"""Server, lease, and browser lifecycle commands for the planning interview surface."""

from __future__ import annotations

import contextlib
import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
import time
import webbrowser
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import interview_server as _server  # noqa: E402
import session_bridge as _bridge  # noqa: E402
from round_store import (  # noqa: E402
    EXIT_MISSING_PREREQUISITE,
    EXIT_SERVER_DID_NOT_START,
    FINISH_SECONDS,
    START_SECONDS,
    exit_with,
    load,
    now,
    save,
    sidecar_lock,
)

_server_mod: Any = _server
bridge: Any = _bridge

NAME: str = cast(str, _server_mod.NAME)
Settings: Any = _server_mod.Settings
repo_root: Any = _server_mod.repo_root
end_watcher: Any = bridge.end_watcher
write_private: Any = bridge.write_private


def start_server(d: Path, port: int, nonce: str) -> Any:
    cmd = [bridge.interpreter(), str(HERE / "interview_server.py"), "--dir", str(d)]
    return bridge.spawn([*cmd, "--port", str(port), "--nonce", nonce])


def read_user_settings(path: str | Path | None) -> dict[str, Any]:
    if not path:
        return {}
    try:
        settings: Any = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        print(f"ignored user settings {path}: {e}", file=sys.stderr)
        return {}
    return cast(dict[str, Any], settings) if isinstance(settings, dict) else {}


def open_browser(url: str, cmd: str | list[str] | None) -> None:
    if cmd:
        argv: Any = [cmd] if isinstance(cmd, str) else cmd
        if not isinstance(argv, list) or not all(
            isinstance(x, str) and x for x in cast(list[Any], argv)
        ):
            sys.exit("browserCommand must be a program or a list of strings")
        args = [str(x) for x in cast(list[str], argv)]
        try:
            subprocess.Popen(  # noqa: S603
                [*args, url],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                creationflags=bridge.NO_WINDOW,
            )
        except OSError as e:
            print(
                f"could not open a browser ({e}); open {url} yourself", file=sys.stderr
            )
        return
    if not webbrowser.open(url):
        print(f"could not open a browser; open {url} yourself", file=sys.stderr)


def emoji_flag(value: str) -> bool:
    return value.strip().lower() not in ("false", "0", "no", "off")


def record_emoji_markers(d: Path, want: bool | None) -> None:
    doc = load(d)
    if not (d / "questions.json").exists():
        want = want is not False
    elif want is None or doc["meta"].get("emojiMarkers") is want:
        return
    doc["meta"]["emojiMarkers"] = want
    save(d, doc)


def pacing_value(value: str) -> str:
    return "single" if value.strip().lower() == "single" else "round"


def record_question_pacing(d: Path, want: str | None) -> None:
    if want is None:
        return
    doc = load(d)
    if doc["meta"].get("questionPacing") == want:
        return
    doc["meta"]["questionPacing"] = want
    save(d, doc)


def _start_or_reuse_server(
    d: Path, a: Any, settings: dict[str, Any], s: dict[str, Any] | None, live: bool
) -> dict[str, Any]:
    stale: Any = live and bridge.stale_build(s)
    if stale and s is not None:
        lease_info: dict[str, Any] = cast(
            dict[str, Any], bridge.watcher_lease(d, NAME) or {}
        )
        end_server(d, s, cast(int | None, lease_info.get("pid")))
        print(
            f"restarted the page server: {stale}; reload the page and re-arm the watcher",
            file=sys.stderr,
        )
        live = False
    if live and s is not None:
        return s
    ports: list[Any] = [a.port, bridge.kept_port(d, NAME)]
    if a.port is None:
        ports.append(settings["port"]["value"])
    port = next((int(p) for p in ports if p and bridge.port_free(p)), 0)
    if not stale:
        clear_finished(d)
    nonce = secrets.token_hex(8)
    proc = start_server(d, port, nonce)
    started: dict[str, Any] | None = cast(
        dict[str, Any] | None,
        bridge.wait_started(d, NAME, nonce, proc, START_SECONDS),
    )
    if started is None:
        if proc.poll() is None:
            proc.kill()
        exit_with(
            EXIT_SERVER_DID_NOT_START,
            f"the server did not start within {START_SECONDS} s (data dir {d})",
        )
    return started


def cmd_ensure_running(d: Path, a: Any) -> None:
    if not shutil.which("curl"):
        exit_with(
            EXIT_MISSING_PREREQUISITE,
            "missing prerequisite: curl (the watcher needs it on PATH)",
        )
    d.mkdir(parents=True, exist_ok=True)
    with sidecar_lock(d):
        record_emoji_markers(
            d, None if a.emoji_markers is None else emoji_flag(a.emoji_markers)
        )
        record_question_pacing(d, None if a.pacing is None else pacing_value(a.pacing))
        s: dict[str, Any] | None = cast(
            dict[str, Any] | None, bridge.read_session(d, NAME)
        )
        live = bool(s and bridge.running(d, s))
        user = str(Path(a.user_settings).resolve()) if a.user_settings else None
        recorded = s.get("userSettings") if (live and s is not None) else None
        layers = user or (recorded if isinstance(recorded, str) else None)
        resolver = Settings(repo_root(d))
        settings: dict[str, Any] = cast(dict[str, Any], resolver.resolve(d, layers)[0])
        resolver.retired_notices(d)
        s = _start_or_reuse_server(d, a, settings, s, live)
        if layers and s.get("userSettings") != layers:
            s["userSettings"] = layers
            write_private(
                d / bridge.session_files(NAME)[0], json.dumps(s, indent=2) + "\n"
            )
        bridge.set_wait_timeout(d, NAME, settings["waitTimeout"]["value"])
    url = f"http://127.0.0.1:{int(s['port'])}/"
    print(url)
    if a.open and settings["openBrowser"]["value"]:
        open_browser(url, read_user_settings(user).get("browserCommand"))


def clear_finished(d: Path) -> None:
    if not (d / "questions.json").exists():
        return
    with contextlib.suppress(SystemExit, OSError, ValueError):
        doc = load(d)
        dropped = [doc.pop(k, None) for k in ("finished", "context", "handoff")]
        if any(dropped):
            save(d, doc)


def finish_on_stop(d: Path) -> None:
    if (d / "questions.json").exists():
        with contextlib.suppress(SystemExit, OSError, ValueError):
            doc = load(d)
            if "finished" not in doc:
                doc["finished"] = {
                    "at": now(),
                    "by": "stop",
                    "text": "The interview server was stopped by Claude.",
                }
                save(d, doc)
    time.sleep(FINISH_SECONDS)


def cmd_stop(d: Path, _a: Any) -> None:
    """Kill the recorded PID only when its port answers with that PID; otherwise just clear the files."""
    if not d.is_dir():
        print("not running")
        return
    with sidecar_lock(d):
        s: dict[str, Any] | None = cast(
            dict[str, Any] | None, bridge.read_session(d, NAME)
        )
        if not (s and bridge.running(d, s)):
            bridge.clear_session(d, NAME)
            print("not running")
            return
        lease_info: dict[str, Any] = cast(
            dict[str, Any], bridge.watcher_lease(d, NAME) or {}
        )
        watcher: int | None = cast(int | None, lease_info.get("pid"))
        finish_on_stop(d)
        end_server(d, s, watcher)
    print(f"stopped {s['pid']}")


def end_server(d: Path, s: dict[str, Any], watcher: int | None) -> None:
    end_watcher(d, watcher)
    os.kill(int(s["pid"]), signal.SIGTERM)
    deadline = time.monotonic() + START_SECONDS
    while time.monotonic() < deadline and bridge.ping(s["port"], timeout=0.5):
        time.sleep(0.05)
    bridge.clear_session(d, NAME)


def cmd_lease(d: Path, a: Any) -> None:
    """Print the watcher holding the lease, or `no lease`; --release clears it first.

    --takeover clears it, then runs watch.sh in its place, so the old holder exits as handed over
    and this session watches."""
    s: dict[str, Any] | None = cast(dict[str, Any] | None, bridge.read_session(d, NAME))
    if not (s and bridge.running(d, s)):
        sys.exit("not running")
    if a.release or a.takeover:
        status = bridge.release_lease(s, NAME)
        if status != 200:
            sys.exit(f"release refused: HTTP {status}")
    if a.takeover:
        bash = shutil.which("bash") or "bash"
        cmd = [bash, str(HERE / "watch.sh"), str(d)]
        if os.name == "posix":
            os.execvp(cmd[0], cmd)  # noqa: S606
        rc = subprocess.call(cmd)  # noqa: S603
        sys.exit(128 - rc if rc < 0 else rc)
    lease: dict[str, Any] | None = cast(
        dict[str, Any] | None, bridge.watcher_lease(d, NAME)
    )
    if a.json:
        print(json.dumps({"lease": lease or None}, indent=2))
        return
    if not lease:
        print("no lease")
        return
    doing = "waiting" if lease["waiting"] else "not waiting"
    print(
        f"lease held by {lease['watcher']} since {lease['since']}, "
        f"last poll {lease['lastWaitAt']}, {doing}"
    )
