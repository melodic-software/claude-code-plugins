"""Local interview surface. 127.0.0.1 only, Python 3 stdlib.

Usage: python interview_server.py --dir DATA_DIR [--port PORT] [--nonce NONCE]
  --dir     data dir (required)
  --port    default 0: a free port; the bound port is what the session files record
  --nonce   echoed into the session files so `round.py ensure-running` knows its own start

Start it through `round.py ensure-running`, which starts it detached and reuses a running one.
questions.json is Claude's file (written by round.py). responses.json is the page's.
Answers arrive by token-guarded POST /api/answer. The transport is session_bridge's loopback
adapter: the page gets state over SSE (/events), and Claude's watcher long-polls GET /api/wait
under a one-watcher lease; responses.json is the event log it delivers.
"""

from __future__ import annotations

import argparse
import contextlib
import hashlib
import html
import importlib.util
import json
import os
import re
import secrets
import subprocess
import sys
import time
from pathlib import Path
from typing import Any
from urllib.parse import quote

from interview_responses import (
    DECISIONS,
    chain_end,
    check_alt,
    content_rev,
    decision_view,
    fold_decisions,
    history_line,
    is_handled,
    open_prereqs,
    proposal_answer,
    rebuild_responses,
    release_user_holds,
    round_complete,
)
from interview_state import (
    answer_order,
    derive_states,
    question_states,
    supersede_chains,
)
from interview_store import (
    EMPTY_RESPONSES,
    IMAGE_TYPES,
    LINE_CAP,
    MAX_VISUAL_FILE,
    SCHEMA_VERSION,
    load_json,
    read_visual_file,
    save_json,
)
from question_shape import restates, withheld
from session_bridge import (
    MAX_STREAMS,
    NO_WINDOW,
    PING_SECONDS,
    READING_WINDOW,
    Conflict,
    LoopbackHandler,
    LoopbackWatcher,
    now_iso,
    plugin_build,
    serve,
    session_files,
)
from yaml_subset import parse as parse_yaml

__all__ = ["MAX_STREAMS", "PING_SECONDS", "rebuild_responses"]

HERE = Path(__file__).resolve().parent
REQUESTS = {"ask", "rephrase", "research", "cancel-research", "confirm-reading"}
FREE = {"note", "wrapup", "confirm-understanding", "accept-audit"}
WITH_ALT = {"alt", "confirm", "confirm-understanding", "accept-audit", "proposal"}
UNDERSTANDING = ("confirm", "off")
PROPOSAL = ("accept", "edit", "decline")
API = 2
MAX_BODY = 64 * 1024
OCTET = "application/octet-stream"
OPEN_SECONDS = 10
PAGE_CSP = (
    "default-src 'self'; script-src 'self' 'unsafe-inline'; "
    "style-src 'self' 'unsafe-inline'; img-src 'self' data:; "
    "connect-src 'self'; frame-src 'self' about:; frame-ancestors 'none'; "
    "form-action 'none'; base-uri 'none'"
)
SHARED_WEB = HERE.parent / "shared" / "web"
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
QUESTION_SHAPE = {
    "/question-shape.js": ("question-shape.js", "text/javascript"),
    "/question-shape.css": ("question-shape.css", "text/css"),
}


def page_build():
    return {k: html.escape(v or "") for k, v in plugin_build(HERE).items()}


QUIET_SECONDS = 10.0
BURST_SECONDS = 30.0
NAME = "interview"
SESSION_JSON = session_files(NAME)[0]
SECTION = "interview_page"
TEAM_FILE, PERSONAL_FILE = "planning.yaml", "planning.local.yaml"
DEFAULT_HOME = "docs/conventions"
HOME_SCRIPT = HERE.parent / "lib" / "resolve-convention-home.sh"
RETIRED_FILE = Path(".claude") / "interview-surface.json"
RETIRED_SEEN = ".retired-notices.json"

DEFAULT_SETTINGS = {
    "port": 0,
    "openBrowser": True,
    "shortcuts": True,
    "undoSeconds": 5,
    "checkpoint": 0,
    "theme": "auto",
    "density": "compact",
    "minText": 14,
    "displayName": "You",
    "waitTimeout": 90,
    "staleDepth": "direct",
    "leaseTimeout": 600,
    "settleQuiet": QUIET_SECONDS,
    "settleBurst": BURST_SECONDS,
    "readingWindow": READING_WINDOW,
    "frontierLock": "confirm",
    "requireDepends": False,
    "orderThreshold": 25,
}
SETTING_RULES = {
    "port": ("int", 0, 65535),
    "openBrowser": ("bool",),
    "shortcuts": ("bool",),
    "undoSeconds": ("int", 0, 60),
    "checkpoint": ("int", 0, 500),
    "theme": ("enum", ("auto", "light", "dark")),
    "density": ("enum", ("compact", "comfortable")),
    "minText": ("int", 10, 32),
    "displayName": ("str",),
    "waitTimeout": ("int", 5, 110),
    "staleDepth": ("enum", ("direct",)),
    "leaseTimeout": ("int", 5, 3600),
    "settleQuiet": ("num", 0.5, 60),
    "settleBurst": ("num", 1, 120),
    "readingWindow": ("int", 5, 600),
    "frontierLock": ("enum", ("confirm", "hard", "off")),
    "requireDepends": ("bool",),
    "orderThreshold": ("int", 0, 1000),
}
TEAM_KEYS = set(DEFAULT_SETTINGS) - {"displayName"}
USER_ONLY = {"browserCommand"}


def setting_error(key, value):
    kind, *rule = SETTING_RULES[key]
    if kind == "bool":
        ok = isinstance(value, bool)
    elif kind in ("int", "num"):
        ok = (
            isinstance(value, int if kind == "int" else (int, float))
            and not isinstance(value, bool)
            and rule[0] <= value <= rule[1]
        )
    elif kind == "enum":
        ok = value in rule[0]
    else:
        ok = isinstance(value, str) and bool(value.strip())
    if ok:
        return None
    if kind in ("int", "num"):
        noun = "an integer" if kind == "int" else "a number"
        want = f"{noun} from {rule[0]} to {rule[1]}"
    elif kind == "enum":
        want = " or ".join(rule[0])
    else:
        want = {"bool": "true or false", "str": "a non-empty string"}[kind]
    return f"{key} must be {want}, got {json.dumps(value)}"


def repo_root(data_dir):
    """CLAUDE_PROJECT_DIR when set, else the data dir's nearest ancestor holding .git, else None."""
    env = os.environ.get("CLAUDE_PROJECT_DIR")
    if env:
        return Path(env)
    start = Path(data_dir).resolve()
    for p in (start, *start.parents):
        if (p / ".git").exists():
            return p
    return None


def run_quiet(cmd):
    try:
        p = subprocess.run(  # noqa: S603
            cmd,
            capture_output=True,
            text=True,
            timeout=10,
            stdin=subprocess.DEVNULL,
            creationflags=NO_WINDOW,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return p.returncode, p.stdout.strip(), p.stderr.strip()


def convention_home(repo):
    """(root, home, why): the git toplevel of repo and the convention home there, per ADR 0075.

    The home is what resolve-convention-home.sh prints; with no pointer bound, or a declined one,
    the default docs/conventions. home is None, so no file layer applies, outside a git work tree,
    at a root that is $HOME or above it, or when the pointer FAILs (why then names the cause).
    """
    top = (
        run_quiet(["git", "-C", str(repo), "rev-parse", "--show-toplevel"])
        if repo
        else None
    )
    if not top or top[0] != 0 or not top[1]:
        return None, None, None
    root = Path(top[1])
    got = run_quiet(["bash", str(HOME_SCRIPT), "--root", str(root)])
    if got is None:
        return (
            root,
            None,
            f"team and personal files skipped: {HOME_SCRIPT.name} did not run",
        )
    code, out, err = got
    if code == 0 and out:
        return root, root / out, None
    if code in (1, 4):
        home = root / DEFAULT_HOME
        if home.resolve() != root.resolve() / DEFAULT_HOME:
            return (
                root,
                None,
                f"team and personal files skipped: {DEFAULT_HOME} is reached through a symlink",
            )
        return root, home, None
    if code == 5:
        return root, None, None
    why = err.splitlines()[-1] if err else f"exit {code}"
    return root, None, f"team and personal files skipped: {why}"


def yaml_section(path, label, note):
    if path is None:
        return {}
    shown = f"{label} file {path}"
    try:
        if path.is_symlink():
            note(
                f"{shown} ignored: a symlink; a repository layer reads only regular files"
            )
            return {}
        doc = parse_yaml(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except (OSError, ValueError, RecursionError) as e:
        note(f"{shown} ignored: {e}")
        return {}
    if doc is None:
        return {}
    if not isinstance(doc, dict):
        note(f"{shown} ignored: the top level must be a mapping")
        return {}
    section = doc.get(SECTION)
    if section is None:
        return {}
    if not isinstance(section, dict):
        note(f"{shown}: {SECTION} ignored (not a mapping)")
        return {}
    return section


class Settings:
    """Resolves each key through the layers and names the layer its value came from.

    Problems (an unreadable file, an unknown or restricted key, an invalid value) are noted on
    stderr once each. An invalid team or personal value drops that layer and the key resolves its
    default, never the team value (the config-cascade contract's invalid-value rule); an invalid user or session
    value leaves the layer below in place.
    """

    def __init__(self, repo):
        self._noted = set()
        self.root = Path(repo) if repo else None
        self.retired_file = Path(repo) / RETIRED_FILE if repo else None
        root, home, why = convention_home(repo)
        if why:
            self.note(why)
        self.home_shown = home.relative_to(root).as_posix() if home else DEFAULT_HOME
        self.team_file = home / TEAM_FILE if home else None
        self.personal_file = home / PERSONAL_FILE if home else None

    def note(self, msg):
        if msg not in self._noted:
            self._noted.add(msg)
            print(f"settings: {msg}", file=sys.stderr, flush=True)

    def read(self, path, label):
        if not path:
            return {}
        try:
            data = json.loads(Path(path).read_text(encoding="utf-8"))
        except FileNotFoundError:
            return {}
        except (OSError, ValueError) as e:
            self.note(f"{label} file {path} ignored: {e}")
            return {}
        if not isinstance(data, dict):
            self.note(f"{label} file {path} ignored: not a JSON object")
            return {}
        return data

    def _note_once(self, data_dir, key, digest, message):
        record = Path(data_dir) / RETIRED_SEEN
        try:
            seen = json.loads(record.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            seen = {}
        seen = seen if isinstance(seen, dict) else {}
        if seen.get(key) == digest:
            return
        self.note(message)
        with contextlib.suppress(OSError):
            record.write_text(
                json.dumps({**seen, key: digest}) + "\n", encoding="utf-8"
            )

    def _apply_layer(
        self,
        layer: str,
        data: dict[str, Any],
        allowed: set[str] | None,
        out: dict[str, Any],
    ) -> None:
        for k, v in data.items():
            if allowed is not None and k not in allowed:
                why = (
                    "not allowed in this layer"
                    if k in DEFAULT_SETTINGS
                    else "unknown key"
                )
                self.note(f"{layer} layer: {k} ignored ({why})")
                continue
            if k not in DEFAULT_SETTINGS:
                continue
            err = setting_error(k, v)
            if err:
                if layer in ("team", "personal"):
                    self.note(f"{layer} layer: {err}; the default applies")
                    out[k] = {"value": DEFAULT_SETTINGS[k], "layer": "default"}
                else:
                    self.note(f"{layer} layer: {err}; the layer below applies")
                continue
            out[k] = {"value": v, "layer": layer}

    def _note_retired_theme(
        self, data_dir: Any, named_layers: tuple[tuple[str, dict[str, Any]], ...]
    ) -> None:
        for layer, data in named_layers:
            if "themeTokens" not in data:
                continue
            digest = hashlib.sha256(
                json.dumps(data["themeTokens"], sort_keys=True, default=str).encode(
                    "utf-8"
                )
            ).hexdigest()
            self._note_once(
                data_dir,
                f"themeTokens:{layer}",
                digest,
                f"{layer} layer: {SECTION}.themeTokens is retired and no longer read; "
                "move overrides to branding in docs/conventions/rendered-views.yaml "
                "(or rendered-views.local.yaml)",
            )
        theme_path = Path(data_dir) / "theme.json"
        try:
            raw_theme = (
                theme_path.read_bytes()
                if not theme_path.is_symlink() and theme_path.is_file()
                else None
            )
        except OSError:
            raw_theme = None
        if raw_theme is not None:
            self._note_once(
                data_dir,
                "theme.json",
                hashlib.sha256(raw_theme).hexdigest(),
                "theme.json is retired and no longer read; "
                "move overrides to branding in docs/conventions/rendered-views.yaml "
                "(or rendered-views.local.yaml)",
            )

    def resolve(self, data_dir, user_file=None):
        """({key: {value, layer}}, {}); retired themeTokens and theme.json emit a one-time notice."""
        out = {k: {"value": v, "layer": "default"} for k, v in DEFAULT_SETTINGS.items()}
        team = yaml_section(self.team_file, "team", self.note)
        personal = yaml_section(self.personal_file, "personal", self.note)
        user = self.read(user_file, "user settings")
        layers = (
            ("team", team, TEAM_KEYS | {"themeTokens"}),
            ("personal", personal, set(DEFAULT_SETTINGS) | {"themeTokens"}),
            ("user", user, set(DEFAULT_SETTINGS) | USER_ONLY | {"themeTokens"}),
            (
                "session",
                self.read(Path(data_dir) / "settings.json", "session settings"),
                None,
            ),
        )
        for layer, data, allowed in layers:
            self._apply_layer(layer, data, allowed, out)
        if out["settleQuiet"]["value"] > out["settleBurst"]["value"]:
            self.note(
                "settleQuiet is greater than settleBurst; the defaults apply to both"
            )
            for k in ("settleQuiet", "settleBurst"):
                out[k] = {"value": DEFAULT_SETTINGS[k], "layer": "default"}
        self._note_retired_theme(
            data_dir, (("team", team), ("personal", personal), ("user", user))
        )
        return out, {}

    def retired_destination(self, key):
        team = f"{self.home_shown}/{TEAM_FILE}"
        if key == "themeTokens":
            return f"branding in {self.home_shown}/rendered-views.yaml"
        if key in TEAM_KEYS:
            return f"{SECTION}.{key} in {team}"
        if key == "displayName":
            return f"{SECTION}.{key} in {self.home_shown}/{PERSONAL_FILE}"
        if key in USER_ONLY:
            return "a --user-settings file"
        if key == "surface":
            return "the planning plugin's surface option"
        return "nowhere: not a setting"

    def retired_notices(self, data_dir):
        """Notes that the retired repo file is not read and where each of its keys goes now; once
        per data dir while the file's bytes are unchanged. Its values never apply."""
        path = self.retired_file
        try:
            regular = path is not None and not path.is_symlink() and path.is_file()
            raw = path.read_bytes() if regular else None
        except OSError:
            raw = None
        if raw is None:
            return
        shown = RETIRED_FILE.as_posix()
        record = Path(data_dir) / RETIRED_SEEN
        digest = hashlib.sha256(raw).hexdigest()
        try:
            seen = json.loads(record.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            seen = {}
        seen = seen if isinstance(seen, dict) else {}
        if seen.get(shown) == digest:
            return
        try:
            data = json.loads(raw.decode("utf-8"))
        except ValueError:
            data = None
        self.note(
            f"{shown} is no longer read, and none of its values apply; move each one:"
        )
        if not isinstance(data, dict):
            self.note(
                f"  it is not a JSON object; its keys go to {SECTION} in {self.home_shown}/{TEAM_FILE}"
            )
            data = {}
        for k in data:
            self.note(f"  {k} goes to {self.retired_destination(k)}")
        with contextlib.suppress(OSError):
            record.write_text(
                json.dumps({**seen, shown: digest}) + "\n", encoding="utf-8"
            )


def find_visual(doc, vid):
    inline = [
        v
        for q in doc.get("questions") or []
        if isinstance(q, dict)
        for v in q.get("visuals") or []
    ]
    for v in (doc.get("visuals") or []) + inline:
        if isinstance(v, dict) and v.get("id") == vid:
            return v
    return None


def visual_format(v):
    return v.get("format") or v.get("kind") or "html"


def open_body(data_dir, v):
    """(status, body, content type) for visual v opened in a tab of its own.

    Content comes inline or through read_visual_file, under its rules. The type follows the
    format, never the file name: html is text/html, svg is image/svg+xml, and markdown, mermaid
    and chart are text/plain. An image file needs an image extension (415 otherwise); inline
    image content that is a data:image/ or http(s) URL is wrapped in an <img> page, as the panel
    shows it, and anything else is text.
    """
    f, c = visual_format(v), v.get("content")
    if c is None:
        c = read_visual_file(data_dir, v.get("file"))
        if c is None:
            return 404, {"error": "not found"}, None
        if len(c) > MAX_VISUAL_FILE:
            limit = f"file is over the {MAX_VISUAL_FILE // 2**20} MB limit"
            return 413, {"error": limit}, None
        if f == "image":
            t = IMAGE_TYPES.get(Path(v["file"]).suffix.lower())
            if not t:
                return (
                    415,
                    {"error": "not an image type (png, jpg, gif, webp or svg)"},
                    None,
                )
            return 200, c, "image/" + t
    elif f == "image" and str(c).lower().startswith(
        ("data:image/", "http://", "https://")
    ):
        return 200, f'<img alt="" src="{html.escape(c)}">'.encode(), "text/html"
    if not isinstance(c, bytes):
        c = c if isinstance(c, str) else json.dumps(c, ensure_ascii=False)
        c = c.encode("utf-8")
    return 200, c, {"html": "text/html", "svg": "image/svg+xml"}.get(f, "text/plain")


def mtime(path):
    """A change stamp for path, 0 when missing. Size and inode ride with the mtime: a coarse file
    clock gives two writes the same time, and each atomic replace is a new inode."""
    try:
        st = path.stat()
    except FileNotFoundError:
        return 0
    return (st.st_mtime_ns, st.st_size, st.st_ino)


def check_proposal(q, alt, text, events):
    answer = proposal_answer(q, events)
    if answer is None:
        raise ValueError("not a proposed question")
    if alt not in PROPOSAL:
        raise ValueError("proposal needs alt: accept, edit or decline")
    if alt == "edit" and not text.strip():
        raise ValueError("text required: the question as you would ask it")
    if alt == "edit" and (len(text) > LINE_CAP or len(text.splitlines()) > 1):
        raise ValueError(f"text must be one line of at most {LINE_CAP} characters")
    if answer != "pending":
        raise Conflict({"error": "proposal answered", "proposal": answer})


def check_retired(qs, q):
    if q.get("supersededBy"):
        raise Conflict({"error": "superseded", "by": chain_end(qs, q)})
    if q.get("archived"):
        raise Conflict({"error": "archived"})


def check_accept_audit(msg):
    if not (isinstance(msg.get("alt"), str) and msg["alt"].strip()):
        raise ValueError("accept-audit needs alt: the round id")
    items = msg.get("items")
    if not isinstance(items, list) or not items:
        raise ValueError(
            "accept-audit needs items: a non-empty list of {id, contentRev}"
        )
    seen = set()
    for it in items:
        if not (
            isinstance(it, dict)
            and set(it) == {"id", "contentRev"}
            and isinstance(it["id"], str)
            and isinstance(it["contentRev"], int)
            and not isinstance(it["contentRev"], bool)
        ):
            raise ValueError("each item must be {id: string, contentRev: integer}")
        if it["id"] in seen:
            raise ValueError(f"items repeats {it['id']}")
        seen.add(it["id"])
    return items


def check_out_of_order(msg):
    ooo = msg.get("outOfOrder")
    if ooo is not None and not (
        isinstance(ooo, list) and all(isinstance(p, str) for p in ooo)
    ):
        raise ValueError("outOfOrder must be a list of question ids")
    return ooo


def split_accept_audit(doc, r, items):
    release_user_holds(doc, r)
    qs = {q.get("id"): q for q in doc.get("questions") or []}
    states = question_states(doc, r)
    seeded = ((doc.get("meta") or {}).get("seededFrom") or {}).get("rows") or {}
    accepted, skipped = [], []
    for it in items:
        q = qs.get(it["id"])
        if q and it["contentRev"] != content_rev(q, r["events"]):
            reason = "changed"
        elif (
            not q
            or states.get(it["id"], ("",))[0] != "open"
            or q.get("supersededBy")
            or not q.get("recommendation")
            or q.get("waiting")
            or (seeded.get(it["id"]) or {}).get("status") == "superseded-by-plan"
            or open_prereqs(doc, r, q)
        ):
            reason = "ineligible"
        else:
            accepted.append(it)
            continue
        skipped.append({"id": it["id"], "reason": reason})
    return accepted, skipped


def check_understanding(doc, alt, text, rev):
    if alt not in UNDERSTANDING:
        raise ValueError("confirm-understanding needs alt: confirm or off")
    if alt == "off" and not text.strip():
        raise ValueError("text required: say what is off")
    current = (doc.get("restatement") or {}).get("rev")
    if not isinstance(current, int):
        raise ValueError("there is no restatement to confirm")
    if rev is None:
        raise ValueError("confirm-understanding needs contentRev: the restatement rev")
    if rev != current:
        raise Conflict({"error": "stale", "contentRev": current})


READ_BACK = re.compile(r"^\s*Understood as:", re.I)


def check_reading(q, response, answer_seq, read_rev):
    if not isinstance(answer_seq, int) or not isinstance(read_rev, int):
        raise ValueError(
            "confirm-reading needs answerSeq and readRev: the read-back it confirms"
        )
    current = (response or {}).get("seq")
    rev = sum(
        1
        for h in q.get("history") or []
        if h.get("by") == "claude"
        and h.get("replyTo") == answer_seq
        and READ_BACK.match(h.get("text") or "")
    )
    if answer_seq != current or read_rev != rev or not rev:
        raise Conflict({"error": "stale", "answerSeq": current, "readRev": rev})


def repeat_of(events, event, since_seq=None):
    kind = event["kind"]
    if kind == "confirm":
        same = [
            e
            for e in events
            if not e.get("withdrawn")
            and (e.get("seq") or 0) > (since_seq or 0)
            and (e.get("kind"), e.get("id"), e.get("alt"))
            == (kind, event["id"], event["alt"])
        ]
    elif kind == "confirm-understanding" and event["alt"] == "confirm":
        same = [
            e
            for e in events
            if e.get("kind") == kind and e.get("contentRev") == event["contentRev"]
        ][-1:]
        same = [e for e in same if e.get("alt") == "confirm"]
    else:
        return None
    return same[0] if same else None


class Hub(LoopbackWatcher):
    """The interview's state on the session-bridge loopback adapter: data paths, answer
    sequencing, page state. responses.json is the event log the bridge delivers."""

    name = NAME

    def __init__(self, port, data_dir):
        super().__init__(port, data_dir)
        self.questions = self.dir / "questions.json"
        self.responses = self.dir / "responses.json"
        self.theme = self.dir / "theme.json"
        self.settings = self.dir / "settings.json"
        self.watch_seq = self.dir / ".watch-seq"
        self.session = hashlib.sha256(str(self.dir).lower().encode()).hexdigest()[:12]
        self.layers = Settings(repo_root(self.dir))
        self._last_state = None
        self.opens = {}
        self._branding = None

    def read_log(self):
        return load_json(self.responses, EMPTY_RESPONSES)

    def write_log(self, log):
        log.setdefault("schemaVersion", SCHEMA_VERSION)
        save_json(self.responses, log)

    def _setting(self, key):
        return self.layers.resolve(self.dir, self.user_settings())[0][key]["value"]

    def settle_window(self):
        got = self.layers.resolve(self.dir, self.user_settings())[0]
        return got["settleQuiet"]["value"], got["settleBurst"]["value"]

    def identity(self):
        return {"session": self.session, "api": API}

    def mint_open(self, vid):
        """A one-time nonce that opens visual vid for OPEN_SECONDS; expired ones are dropped."""
        now, nonce = time.monotonic(), secrets.token_urlsafe(16)
        with self.cond:
            self.opens = {k: o for k, o in self.opens.items() if o[1] > now}
            self.opens[nonce] = (vid, now + OPEN_SECONDS)
        return nonce

    def take_open(self, nonce, vid):
        """True when nonce was minted for vid and is still live; any use spends it."""
        with self.cond:
            got = self.opens.pop(nonce, None)
        return got is not None and got[0] == vid and time.monotonic() < got[1]

    def lease_timeout(self):
        return self._setting("leaseTimeout")

    def reading_window(self):
        return self._setting("readingWindow")

    def frontier_lock(self):
        return self._setting("frontierLock")

    def _resolve_branding(self):
        if _BRANDING_MOD is None:
            return {"css": "", "slot_html": "", "fonts": {}, "notices": []}
        res = _BRANDING_MOD.resolve_branding(self.layers.root)
        for n in res.get("notices") or ():
            text = n.get("text") if isinstance(n, dict) else str(n)
            if text:
                self.layers.note(f"branding: {text}")
        return res

    def branding(self):
        if self._branding is None:
            with self.cond:
                if self._branding is None:
                    self._branding = self._resolve_branding()
        return self._branding

    def user_settings(self):
        """The user settings file `round.py ensure-running --user-settings` recorded, if any."""
        try:
            s = json.loads((self.dir / SESSION_JSON).read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return None
        return s.get("userSettings") if isinstance(s, dict) else None

    def signature(self):
        user = self.user_settings()
        listener = self.listener()
        return (
            mtime(self.questions),
            mtime(self.responses),
            mtime(self.theme),
            mtime(self.settings),
            mtime(self.watch_seq),
            mtime(self.dir / SESSION_JSON),
            mtime(self.layers.team_file) if self.layers.team_file else 0,
            mtime(self.layers.personal_file) if self.layers.personal_file else 0,
            mtime(Path(user)) if user else 0,
            listener["state"],
            listener["waiters"] > 0,
            listener["lease"] is not None,
        )

    def watched(self):
        """The watcher's cursor: every seq up to it was delivered (covers events from before deliveredAt)."""
        try:
            return int(
                "".join(
                    c for c in self.watch_seq.read_text(encoding="utf-8") if c.isdigit()
                )
                or 0
            )
        except OSError:
            return 0

    def state(self):
        return self.read_state()[0]

    @staticmethod
    def _annotate_questions(
        q: dict[str, Any],
        r: dict[str, Any],
        derived_info: tuple[Any, Any, Any, Any],
        chains: dict[str, Any],
    ) -> None:
        from exporters import latest_decision

        derived, changed, waits, changed_by = derived_info
        for x in q.get("questions") or []:
            if not isinstance(x, dict):
                continue
            qid = x.get("id")
            if qid in chains:
                x["supersedesChain"] = chains[qid]
            if qid in derived:
                x["state"], x["revising"] = derived[qid]
                if qid in changed:
                    x["upstreamChanged"] = changed[qid]
                if qid in waits:
                    x["upstreamStale"] = waits[qid]
                if qid in changed_by:
                    x["changedBy"] = changed_by[qid]
                x["answered"] = bool(
                    (latest_decision(x, r.get("responses", {})) or {}).get("decision")
                )
            rec = x.get("recommendation")
            if withheld(rec):
                x["withheld"] = True
            for a in x.get("alternatives") or []:
                if isinstance(a, dict) and restates(a.get("text"), rec):
                    a["restates"] = True

    def read_state(self):
        """(state, stale); stale means the read failed and the last good state was reused."""
        stale = False
        try:
            q = load_json(self.questions, {"questions": []})
            r = load_json(self.responses, EMPTY_RESPONSES)
            settings, theme = self.layers.resolve(self.dir, self.user_settings())
            release_user_holds(q, r)
            derived_info = derive_states(q, r)
            chains = supersede_chains(q)
            self._annotate_questions(q, r, derived_info, chains)
            order = answer_order(
                q.get("questions") or [], settings["orderThreshold"]["value"]
            )
            if order:
                q["answerOrder"] = order
            else:
                q.pop("answerOrder", None)
            self._last_state = {
                "questions": q,
                "responses": r,
                "theme": theme,
                "settings": settings,
                "watchSeq": self.watched(),
            }
        except RuntimeError:
            if self._last_state is None:
                raise
            stale = True
        return {
            **self._last_state,
            "listener": self.listener(),
            "session": self.session,
            "instance": self.instance,
            "api": API,
            **self.build,
        }, stale

    def _parse_record_msg(self, msg: dict[str, Any]) -> dict[str, Any]:
        qid, kind = msg.get("id"), msg.get("kind")
        if not isinstance(kind, str) or not isinstance(qid, (str, type(None))):
            raise ValueError("id and kind must be strings")
        if not isinstance(msg.get("text"), (str, type(None))):
            raise ValueError("text must be a string")
        for key in ("contentRev", "undoSeq"):
            v = msg.get(key)
            if v is not None and (not isinstance(v, int) or isinstance(v, bool)):
                raise ValueError(f"{key} must be an integer")
        text = msg.get("text") or ""
        alt = msg.get("alt")
        if kind not in DECISIONS | REQUESTS | FREE | WITH_ALT | {"undo"}:
            raise ValueError("unknown kind")
        doc = load_json(self.questions, {"questions": []})
        qs = {q.get("id"): q for q in doc.get("questions", [])}
        if kind in FREE:
            qid = None
        elif kind != "undo" and qid not in qs:
            raise ValueError("unknown question")
        if kind in ("own", "ask", "note", "hedged") and not text.strip():
            raise ValueError(
                "text required: say the condition"
                if kind == "hedged"
                else "text required"
            )
        if kind == "hedged" and len(text) > LINE_CAP:
            raise ValueError(f"text too long: at most {LINE_CAP} characters")
        return {
            "msg": msg,
            "qid": qid,
            "kind": kind,
            "text": text,
            "alt": alt,
            "doc": doc,
            "qs": qs,
            "items": check_accept_audit(msg) if kind == "accept-audit" else None,
            "ahead": check_out_of_order(msg),
        }

    def _validate_record_preconditions(
        self, r: dict[str, Any], parsed: dict[str, Any]
    ) -> None:
        qs, qid, kind, alt, text, msg = (
            parsed["qs"],
            parsed["qid"],
            parsed["kind"],
            parsed["alt"],
            parsed["text"],
            parsed["msg"],
        )
        if kind == "confirm-understanding":
            check_understanding(
                load_json(self.questions, {}), alt, text, msg.get("contentRev")
            )
        if kind == "proposal":
            check_proposal(qs[qid], alt, text, r["events"])
        elif kind in DECISIONS and proposal_answer(qs[qid], r["events"]) in (
            "pending",
            "decline",
        ):
            raise ValueError(
                "a proposed question takes no decision: accept or edit the proposal first"
            )
        elif (
            kind in ("accept", "hedged")
            and qs[qid].get("proposed")
            and not qs[qid].get("recommendation")
        ):
            raise ValueError(
                "no recommendation to accept yet: Claude writes it after the proposal's "
                "accept or edit"
            )
        if kind in DECISIONS:
            check_retired(qs, qs[qid])

    def _prepare_record_event(
        self, r: dict[str, Any], event: dict[str, Any], parsed: dict[str, Any]
    ) -> dict[str, Any]:
        doc, qs, qid, kind, msg = (
            parsed["doc"],
            parsed["qs"],
            parsed["qid"],
            parsed["kind"],
            parsed["msg"],
        )
        extra: dict[str, Any] = {}
        if kind == "undo":
            self._undo(r, doc, msg, event)
            parsed["qid"] = qid = event["id"]
        elif kind == "confirm-understanding":
            event["contentRev"] = msg["contentRev"]
        elif kind == "confirm-reading":
            check_reading(
                qs[qid],
                r["responses"].get(qid),
                msg.get("answerSeq"),
                msg.get("readRev"),
            )
            event["answerSeq"], event["readRev"] = msg["answerSeq"], msg["readRev"]
        elif kind == "accept-audit":
            accepted, skipped = split_accept_audit(doc, r, parsed["items"])
            if not accepted:
                raise Conflict({"error": "nothing accepted", "skipped": skipped})
            event["items"] = accepted
            extra = {"accepted": [i["id"] for i in accepted], "skipped": skipped}
        elif (
            kind == "confirm"
            and qid in qs
            and msg.get("contentRev") is not None
            and msg["contentRev"] != (qs[qid].get("contentRev") or 0)
        ):
            raise Conflict(
                {"error": "stale", "contentRev": qs[qid].get("contentRev") or 0}
            )
        elif kind in DECISIONS and msg.get("contentRev") is not None:
            current = content_rev(qs[qid], r["events"])
            event["contentRev"] = current
            if msg.get("contentRev") != current:
                q = qs[qid]
                raise Conflict(
                    {
                        "error": "changed",
                        "id": qid,
                        "contentRev": current,
                        "current": {
                            k: q.get(k)
                            for k in (
                                "title",
                                "short",
                                "recommendation",
                                "alternatives",
                            )
                        },
                        "decision": r["responses"].get(qid),
                    }
                )
        return extra

    def _apply_decision_guards(
        self, r: dict[str, Any], event: dict[str, Any], parsed: dict[str, Any]
    ) -> None:
        doc, qs, qid, kind = (
            parsed["doc"],
            parsed["qs"],
            parsed["qid"],
            parsed["kind"],
        )
        if kind in WITH_ALT and qid and kind != "proposal":
            check_alt(qs[qid], kind, parsed["alt"])
        if kind in DECISIONS - {"reopen"}:
            release_user_holds(doc, r)
            waits, lock = open_prereqs(doc, r, qs[qid]), self.frontier_lock()
            if waits and lock == "hard":
                raise Conflict({"error": "blocked", "waitsOn": waits})
            by = derive_states(doc, r)[3].get(qid) if lock != "off" else None
            if by:
                raise Conflict({"error": "upstream-changed", "changedBy": by})
            ahead = [p for p in waits if p in (parsed["ahead"] or [])]
            if ahead:
                event["outOfOrder"] = ahead

    def _commit_record_event(
        self, r: dict[str, Any], event: dict[str, Any], parsed: dict[str, Any], now: str
    ) -> tuple[Any, Any]:
        doc, qs, qid, kind, text = (
            parsed["doc"],
            parsed["qs"],
            parsed["qid"],
            parsed["kind"],
            parsed["text"],
        )
        r["seq"] = seq = event["seq"]
        prev = r["responses"].get(qid, {}) if qid else {}
        if kind in DECISIONS:
            r["responses"][qid] = decision_view(event, prev.get("text", ""))
        if not text.strip() and (
            kind == "confirm" or (kind == "accept" and not round_complete(doc, r, qid))
        ):
            event["autoHandled"] = True
        r["events"].append(event)
        if qid:
            r["history"].setdefault(qid, []).append(history_line(event))
        for it in event["items"] if kind == "accept-audit" else []:
            r["seq"] += 1
            accept = {
                "seq": r["seq"],
                "id": it["id"],
                "kind": "accept",
                "alt": None,
                "text": "",
                "at": now,
                "auditSeq": seq,
                "contentRev": it["contentRev"],
            }
            r["events"].append(accept)
            r["responses"][it["id"]] = decision_view(accept)
            r["history"].setdefault(it["id"], []).append(history_line(accept))
        save_json(self.responses, r)
        self.cond.notify_all()
        return seq, content_rev(qs[qid], r["events"]) if qid in qs else None

    def record(self, msg):
        """Append one page event. Returns (seq, contentRev or None, extra), where extra is the
        `accepted` and `skipped` an accept-audit adds to its response and {} for any other kind.
        Raises ValueError (400) or Conflict (409)."""
        parsed = self._parse_record_msg(msg)
        now = now_iso()
        with self.cond:
            r = load_json(self.responses, EMPTY_RESPONSES)
            for k, v in EMPTY_RESPONSES.items():
                r.setdefault(k, json.loads(json.dumps(v)))
            self._validate_record_preconditions(r, parsed)
            kind = parsed["kind"]
            event = {
                "seq": r["seq"] + 1,
                "id": parsed["qid"],
                "kind": kind,
                "alt": parsed["alt"] if kind in WITH_ALT else None,
                "text": parsed["text"],
                "at": now,
            }
            extra = self._prepare_record_event(r, event, parsed)
            self._apply_decision_guards(r, event, parsed)
            qid, qs = parsed["qid"], parsed["qs"]
            dup = repeat_of(
                r["events"], event, (qs.get(qid) or {}).get("commitsSinceSeq")
            )
            if dup:
                return (
                    dup["seq"],
                    content_rev(qs[qid], r["events"]) if qid else None,
                    {},
                )
            seq, crev = self._commit_record_event(r, event, parsed, now)
        return seq, crev, extra

    def _undo(self, r, doc, msg, event):
        """Withdraw a decision Claude has not handled yet, restoring the decision before it."""
        try:
            target_seq = int(msg.get("undoSeq"))
        except (TypeError, ValueError):
            raise ValueError("undo needs undoSeq") from None
        target = next((e for e in r["events"] if e.get("seq") == target_seq), None)
        if not target or target.get("kind") not in DECISIONS:
            raise ValueError("undoSeq is not a decision")
        if target.get("withdrawn"):
            raise Conflict({"error": "already undone"})
        if is_handled(doc, target_seq) or (
            target.get("autoHandled")
            and any(
                e.get("seq", 0) > target_seq and is_handled(doc, e.get("seq", 0))
                for e in r["events"]
            )
        ):
            raise Conflict({"error": "Claude already handled it"})
        qid = target["id"]
        live = [
            e
            for e in r["events"]
            if e.get("id") == qid
            and e.get("kind") in DECISIONS
            and not e.get("withdrawn")
        ]
        if live[-1] is not target:
            raise Conflict({"error": "a newer decision exists"})
        target["withdrawn"] = True
        for h in r["history"].get(qid, []):
            if h.get("seq") == target_seq:
                h["withdrawn"] = True
        if len(live) > 1:
            r["responses"][qid] = fold_decisions(live[:-1])
        else:
            r["responses"].pop(qid, None)
        event.update(id=qid, undoSeq=target_seq)

    def unhandled(self, r):
        doc = load_json(self.questions, {})
        return [
            e
            for e in r.get("events", [])
            if not e.get("withdrawn")
            and not e.get("autoHandled")
            and not is_handled(doc, e.get("seq", 0))
        ]


class Handler(LoopbackHandler):
    """The page and its answers; session_bridge serves /events, /api/wait, /api/lease, /api/ping."""

    hub: Hub
    max_body = MAX_BODY
    page_csp = PAGE_CSP

    def _serve_visual_file(self, query: dict[str, list[str]]) -> Any:
        hub = self.hub
        if not self.token_ok():
            return self.send(403, {"error": "token required"})
        v = find_visual(load_json(hub.questions, {}), (query.get("id") or [""])[0])
        raw = read_visual_file(hub.dir, v.get("file")) if v else None
        if raw is None:
            return self.send(404, {"error": "not found"})
        if len(raw) > MAX_VISUAL_FILE:
            return self.send(
                413,
                {"error": f"file is over the {MAX_VISUAL_FILE // 2**20} MB limit"},
            )
        return self.send(200, raw, OCTET)

    def _serve_visual_open(self, query: dict[str, list[str]]) -> Any:
        hub = self.hub
        vid = (query.get("id") or [""])[0]
        if not hub.take_open((query.get("t") or [""])[0], vid):
            return self.send(403, {"error": "open link expired or already used"})
        v = find_visual(load_json(hub.questions, {}), vid)
        if not v or v.get("archived"):
            return self.send(404, {"error": "not found"})
        code, body, ctype = open_body(hub.dir, v)
        if code != 200:
            return self.send(code, body)
        flags = " allow-scripts" if visual_format(v) == "html" else ""
        return self.send(200, body, ctype, f"sandbox{flags}; {PAGE_CSP}")

    def route_get(self, url, query):
        hub = self.hub
        if url.path in ("/", "/index.html"):
            build = page_build()
            br = hub.branding()
            html = (
                (HERE / "index.html")
                .read_text(encoding="utf-8")
                .replace("%%TOKEN%%", hub.token)
                .replace("%%PLUGIN_VERSION%%", build["pluginVersion"])
                .replace("%%SOURCE_HASH%%", build["sourceHash"])
                .replace("%%BRANDING_CSS%%", br["css"])
                .replace("%%BRANDING_LOGO%%", br["slot_html"])
            )
            return self.send(200, html.encode("utf-8"), "text/html")
        if url.path in QUESTION_SHAPE:
            name, ctype = QUESTION_SHAPE[url.path]
            return self.send(200, (SHARED_WEB / name).read_bytes(), ctype)
        font = hub.branding().get("fonts", {}).get(url.path)
        if font is not None:
            ctype, raw = font
            return self.send(200, raw, ctype)
        if url.path == "/api/state":
            return self.send(200, hub.state())
        if url.path == "/api/visual-file":
            return self._serve_visual_file(query)
        if url.path == "/api/visual-open":
            return self._serve_visual_open(query)
        return self.send(404, {"error": "not found"})

    def route_post(self, path, msg):
        if path == "/api/answer":
            try:
                seq, crev, extra = self.hub.record(msg)
            except (ValueError, TypeError) as e:
                return self.send(400, {"error": str(e)})
            except Conflict as e:
                return self.send(409, e.payload)
            return self.send(
                200,
                {
                    "ok": True,
                    "seq": seq,
                    "contentRev": crev,
                    "listener": self.hub.listener(),
                    **extra,
                },
            )
        if path == "/api/visual-open":
            vid = msg.get("id")
            v = find_visual(load_json(self.hub.questions, {}), vid)
            if not isinstance(vid, str) or not v or v.get("archived"):
                return self.send(404, {"error": "not found"})
            t = self.hub.mint_open(vid)
            return self.send(
                200, {"url": f"/api/visual-open?id={quote(vid, safe='')}&t={t}"}
            )
        return self.send(404, {"error": "not found"})


def main(argv=None):
    p = argparse.ArgumentParser(
        description="Local interview surface server (127.0.0.1 only)."
    )
    p.add_argument(
        "--port",
        type=int,
        default=0,
        help="port to bind; 0 picks a free one (default 0)",
    )
    p.add_argument(
        "--dir",
        required=True,
        help="data dir holding questions.json and responses.json",
    )
    p.add_argument("--nonce", default="", help="written into the session files")
    a = p.parse_args(argv)
    data_dir = Path(a.dir)
    data_dir.mkdir(parents=True, exist_ok=True)

    def make_hub(port):
        hub = Hub(port, data_dir)
        if not hub.responses.exists():
            save_json(hub.responses, EMPTY_RESPONSES)
        return hub

    serve(Handler, make_hub, a.port, a.nonce, {"data": data_dir.resolve()})


if __name__ == "__main__":
    main()
