"""Domain constants, caps, patterns, and base types for shared sessions."""

from __future__ import annotations

import os
import re
import secrets

from session_lib.runtime import facade

HOST = "host"
CLAUDE = object()
STAGING = "staging"

MAX_TEXT = 2000
MAX_NOTE = 200
MAX_TITLE = 80
MAX_GOAL = 200
MAX_INTRO = 600
MAX_NAME = 40
MAX_PEOPLE = 200
MAX_EXCERPT = 140
MAX_SUMMARY = 4000
MAX_REPORT = 60000
MAX_SOURCES = 30
MAX_REFERENCES = 8
MAX_ROUND = 8
MAX_CITES = 5
MAX_MENTIONS = 10
MAX_PENDING_REQUESTS = 10
MAX_MY_RESULTS = 5
MAX_MY_ROUND_RESULTS = 10
MAX_RESULTS = 500
MAX_DIGEST_RESULTS = 30
MAX_MY_PROPOSALS = 10
MAX_PROPOSALS = 200
MAX_DIGEST_PROPOSALS = 30
MAX_DIGEST_CHARS = 30000
MAX_CLAUDE_PROPOSALS = 200
MAX_OPEN_UPLOADS = 10
MAX_RUN_IDS = 100
NOTIFY_CAP = 500
MAX_INBOX_READ = 100
INBOX_MARKS = (
    "waiting",
    "running",
    "answered",
    "unshared",
    "shared",
    "declined",
    "failed",
    "open",
)
INBOX_STATUS = {
    "pending": "waiting",
    "running": "running",
    "declined": "declined",
    "failed": "failed",
}
NOT_SHARED = "The owner did not share the result."
MERGED_NOTE = (
    "The owner joined your two identities: your earlier answers are yours again."
)
NOTIFY_SHOWN = 100
POPUP_KINDS = (
    "join",
    "run",
    "report",
    "share",
    "merge",
    "fail",
    "upload",
    "request",
    "mention",
    "round",
)
MAX_COMMENTS = 200
MAX_ALL_COMMENTS = 2000
MAX_MY_COMMENTS = 30
MAX_DIGEST_COMMENTS = 50
MAX_DIGEST_COMMENT = 500
MAX_DIGEST_DISCUSSION_CHARS = 30000
ASK_CLAUDE = re.compile(r"(?<![\w@])@claude(?![\w])", re.IGNORECASE)
TAKEN_DOWN = "Taken down by the host."
GENERAL = "session"
COMMENT_ID = re.compile(r"D[1-9][0-9]{0,8}")
OFFLINE_AFTER = 90.0
IDLE_AFTER = 300.0
TYPING_TTL = 5.0
WRITE_INTERVAL = 1.0
CHAT_REACT_ANY = 0.3
HEARTBEAT_INTERVAL = 1.0
MAX_TABS = 8
TAB_ID = re.compile(r"[A-Za-z0-9_-]{1,32}")
JOIN_WINDOW = 60.0
JOINS_PER_WINDOW = 30
JOIN_KEY_WINDOW = 600.0
JOINS_PER_KEY = 60
PAIR_ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
PAIR_LENGTH = 8
PAIR_SECONDS = 120.0
PAIR_MISSES = 5
MAX_DEVICES = 10
MAX_CHAT = 2000
CHAT_WINDOW = 50
CHAT_PAGE_MAX = 100
MAX_ANNOTATIONS = 2000
MAX_MY_NOTES = 30
MAX_SELECTOR = 1000
MAX_SUGGESTIONS = 200
MAX_DECISIONS = 1000
DISAGREE_CHURN_WINDOW = 60.0
MAX_HISTORY = 50
MAX_CHAT_EMOJI = 20
MAX_MY_CHAT_EMOJI = 6
MAX_WAITING = 20
RATE_PER_SECOND = 100.0
RATE_BURST = 200.0
RATE_KEYS = 10000
BODY_SECONDS = 10.0
MAX_HANDLERS = 64
VOTE_ROLLUP_WINDOW = 3600.0
BODY_MAX = 32 * 1024
OFFER_MAX = 96 * 1024
OPS_MAX = 1024 * 1024
CHUNK_SIZE = 8 * 1024 * 1024
GUEST_UPLOAD_MAX = 100 * 1024 * 1024
SESSION_UPLOAD_MAX = 5 * 1024 * 1024 * 1024
ASSET_MAX = 10 * 1024 * 1024
CHUNK_SECONDS = 300.0
CHUNK_INTERVAL = WRITE_INTERVAL
MAX_ATTACHMENTS = 4
MAX_FILE_NAME = 200
MAX_THUMB = 64000
PERSON_THUMB_MAX = 4 * MAX_THUMB
SESSION_THUMB_MAX = 1_000_000
REPORT_IMAGE_MAX = 512 * 1024
SHOWN_IMAGE_MAX = REPORT_IMAGE_MAX
MAX_REPORT_IMAGES = 4
REPORT_MAX = BODY_MAX + -(-REPORT_IMAGE_MAX // 3) * 4 + 32
REPORT_SEND_MAX = BODY_MAX + MAX_REPORT_IMAGES * (-(-REPORT_IMAGE_MAX // 3) * 4 + 32)
REPORT_SECONDS = 60.0
REPORT_INTERVAL = 10.0
MAX_OPEN_REPORTS = 5
MAX_REPORTS = 500
MAX_REPORT_ERRORS = 5
MAX_REPORT_ERROR = 300
MAX_REPORT_ADDS = 10
REPORTS_DIR = "reports"
ZIP_UNPACKED_MAX = 1024 * 1024 * 1024
ZIP_RATIO_MAX = 100
ZIP_RATIO_GRACE = 1024 * 1024
ZIP_ENTRIES_MAX = 10_000
ZIP_DIRECTORY_MAX = 4 * 1024 * 1024

COLORS = tuple(f"c{i}" for i in range(1, 11))
ROLES = ("owner", "leader", "guest")
PURPOSES = ("decide", "gather", "poll")
FORMATS = ("text", "choice", "multi", "scale", "rank", "confirm", "prototype")
OPTION_COUNTS = {"choice": (2, 4), "multi": (2, 8), "rank": (3, 6)}
OTHER_OPTION = {"id": "other", "label": "Something else\u2026", "other": True}
OTHER = OTHER_OPTION["id"]
NONE_OPTION = {"id": "none", "label": "None of these", "none": True}
NONE = NONE_OPTION["id"]
NONE_LABELS = ("none of these", "none of the above", "none")
MENTION = re.compile(r"<@([A-Za-z0-9_-]{1,32})>")
VIEWS = ("focus", "compare", "tree", "host", "prototype")
DEVICES = ("phone", "tablet", "computer")
BROWSERS = ("chrome", "safari", "firefox", "edge", "samsung", "in-app", "other")
REACTIONS = ("thumbs", "down", "heart", "idea")
OPPOSITE = {"thumbs": "down", "down": "thumbs"}
ENDORSING = {"thumbs", "heart"}
REQUEST_KINDS = ("ask", "research", "explore", "design", "prototype")
USED_TYPES = ("skill", "workflow", "mcp", "cli")
TECH_COMFORT = ("low", "ok", "high")
NOTIFY_KINDS = (
    "mention",
    "reply",
    "request",
    "proposal",
    "round",
    "merge",
    "role",
    "queue",
    "ready",
    "votes",
    "reaction",
    "report",
    "discussion",
)
CHAT_EMOJI = (
    "\U0001f44d",
    "\U0001f44e",
    "\U0001f602",
    "\u2764\ufe0f",
    "\U0001f389",
    "\U0001f62e",
    "\U0001f600",
    "\U0001f603",
    "\U0001f604",
    "\U0001f601",
    "\U0001f606",
    "\U0001f605",
    "\U0001f923",
    "\U0001f642",
    "\U0001f643",
    "\U0001f609",
    "\U0001f60a",
    "\U0001f607",
    "\U0001f970",
    "\U0001f60d",
    "\U0001f929",
    "\U0001f618",
    "\U0001f60b",
    "\U0001f61b",
    "\U0001f61c",
    "\U0001f92a",
    "\U0001f917",
    "\U0001f92d",
    "\U0001f92b",
    "\U0001f914",
    "\U0001f910",
    "\U0001f928",
    "\U0001f610",
    "\U0001f611",
    "\U0001f636",
    "\U0001f60f",
    "\U0001f612",
    "\U0001f644",
    "\U0001f62c",
    "\U0001f60c",
    "\U0001f614",
    "\U0001f62a",
    "\U0001f634",
    "\U0001f637",
    "\U0001f912",
    "\U0001f92f",
    "\U0001f973",
    "\U0001f60e",
    "\U0001f913",
    "\U0001f9d0",
    "\U0001f615",
    "\U0001f61f",
    "\U0001f641",
    "\U0001f62f",
    "\U0001f632",
    "\U0001f633",
    "\U0001f97a",
    "\U0001f622",
    "\U0001f62d",
    "\U0001f631",
    "\U0001f624",
    "\U0001f621",
    "\U0001f44f",
    "\U0001f64c",
    "\U0001f440",
    "\U0001f64f",
    "\U0001f4aa",
    "\U0001f44b",
    "\U0001f91d",
    "\u2705",
    "\u274c",
    "\U0001f4af",
    "\U0001f525",
    "\u2728",
    "\u2b50",
    "\U0001f4a1",
    "\U0001f680",
    "\U0001f3af",
    "\U0001f4cc",
    "\u26a0\ufe0f",
)
SEQ_KEYS = ("P", "S", "R", "X", "M", "G", "U", "N", "A")
REPORT_STATUS = ("open", "seen", "resolved")
SLUG = re.compile(r"[a-z0-9][a-z0-9-]{0,31}")

QID = re.compile(r"Q[1-9][0-9]{0,5}")
ASSET = re.compile(r"[0-9a-f]{16}\.(png|jpg|webp|svg|html)")
IMAGE_ASSET = re.compile(r"[0-9a-f]{16}\.(png|jpg|webp|svg)")
SVG_ASSET = re.compile(r"[0-9a-f]{16}\.svg")
HTML_ASSET = re.compile(r"[0-9a-f]{16}\.html")
LIVE_ID = re.compile(r"L[1-9][0-9]{0,5}")
LIVE_PATH = re.compile(r"/(?!/)(?:[A-Za-z0-9._~!$&'()*+,;=:@/?-]|%[0-9A-Fa-f]{2})*")
LIVE_URL = re.compile(
    r"https://(?!api\.)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.trycloudflare\.com"
)
LIVE_FOLDER = re.compile(r"staging/[^/.][^/]*(?:/[^/.][^/]*)*")
MAX_LIVE_PATH = 500
MAX_LIVE_URL = 300
MAX_LIVES = 20
PORTS_FILE = ".shared-ports.json"
VARIANT = re.compile(r"v-[1-9][0-9]?")
_SEL_STEP = (
    r"[a-z][a-z0-9]{0,15}(?:-[a-z0-9]{1,15}){0,3}(?::nth-of-type\([1-9][0-9]{0,3}\))?"
)
SELECTOR = re.compile(rf"{_SEL_STEP}(?: > {_SEL_STEP}){{0,31}}")

REPORT_ID = re.compile(r"F[1-9][0-9]{0,8}")
UPLOAD_ID = re.compile(r"U[1-9][0-9]{0,8}-[0-9a-f]{8}")
TMP_NAME = re.compile(r"[0-9a-f]{32}")
STORED_NAME = re.compile(r"[0-9]{8}-U[1-9][0-9]{0,8}-[0-9a-f]{8}(?:\.[a-z0-9]{1,10})?")
STORED_DIR = "uploads/accepted/"
STORED_PATH = re.compile(
    r"uploads/accepted/(?!(?i:con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\..*)?\Z)[A-Za-z0-9][A-Za-z0-9._-]{0,127}"
)
FILE_EXT = re.compile(r"[a-z0-9]{1,10}")
SHA256_HEX = re.compile(r"[0-9a-f]{64}")
THUMB = re.compile(r"data:image/(jpeg|png|webp);base64,([A-Za-z0-9+/]+={0,2})")
UPLOAD_LIVE = ("offered", "accepted", "uploading")
UPLOAD_ACCEPTED = ("accepted", "uploading", "done")
UPLOAD_HELD = (*UPLOAD_LIVE, "done")

URL = re.compile(r"https?://\S+", re.IGNORECASE)
REPO = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{0,38}/(?!\.\.?$)[A-Za-z0-9._-]{1,100}")
COMMIT = re.compile(r"[0-9a-f]{40}")
PREF_ROUND = re.compile(r"all|[1-9][0-9]{0,3}")

STYLES = ("standard", "lightning")
DEFAULT_SETTINGS = {
    "voting": True,
    "signoff": False,
    "chat": True,
    "follow": True,
    "names": "full",
    "digestNames": False,
    "uploads": False,
    "claudeTake": "answerFirst",
    "theme": {"mode": "system", "accent": "teal"},
}
OPTIONAL_SETTINGS = {
    "approveJoins": False,
    "reviewAnswers": True,
    "guestPopups": None,
    "prototypeTiers": None,
    "roundCap": None,
    "style": "standard",
}
GUEST_POPUPS = ("request", "mention", "round")
PROTOTYPE_TIERS = ("screenshot", "snapshot", "live")
DEFAULT_PROTOTYPE_TIERS = ("screenshot", "snapshot")
LAST_SCHEMA_VERSION = 7
SETTING_VALUES = {
    "names": ("full", "initials", "someone"),
    "claudeTake": ("answerFirst", "always"),
    "style": STYLES,
}
THEME_VALUES = {
    "mode": ("system", "light", "dark"),
    "accent": ("teal", "indigo", "violet", "amber"),
    "palette": ("default", "midnight", "slate", "paper", "contrast"),
}


def _is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


PREFS = {
    "claudeTake": lambda v: v in ("answerFirst", "always"),
    "sort": lambda v: v in ("new", "votes", "unanswered"),
    "filter": lambda v: (
        v in ("all", "open", "locked", "review", "mine", "research", "proto")
    ),
    "round": lambda v: isinstance(v, str) and PREF_ROUND.fullmatch(v) is not None,
    "expandedRounds": lambda v: (
        isinstance(v, list)
        and len(v) <= 100
        and all(_is_int(n) and 1 <= n <= 9999 for n in v)
    ),
    "theme": lambda v: v in THEME_VALUES["mode"],
    "accent": lambda v: v in THEME_VALUES["accent"],
    "palette": lambda v: v in THEME_VALUES["palette"],
    "follow": lambda v: isinstance(v, bool),
    "mute": lambda v: (
        isinstance(v, list)
        and len(v) <= len(NOTIFY_KINDS)
        and all(k in NOTIFY_KINDS for k in v)
    ),
    "tour": lambda v: v in ("done", "skipped"),
    "toolbar": lambda v: v in ("simple", "full"),
    "autoAdvance": lambda v: isinstance(v, bool),
    "readAloud": lambda v: isinstance(v, bool),
    "dictate": lambda v: isinstance(v, bool),
    "popups": lambda v: (
        isinstance(v, list)
        and all(isinstance(k, str) and k in POPUP_KINDS for k in v)
        and all(v.count(k) == 1 for k in v)
    ),
}

ROUND_TRANSITIONS = {
    ("open", "ready"): ("moderator", "open"),
    ("open", "send"): ("owner", "sent"),
    ("sent", "cancel"): ("owner", "open"),
    ("sent", "ack"): ("claude", "working"),
    ("working", "open-round"): ("claude", "closed"),
    ("working", "close-round"): ("claude", "closed"),
    ("working", "reset"): ("owner", "open"),
}

PROPOSAL_ACTIONS = {
    "question": ("new", "parked", "not-placed", "later"),
    "park": ("new", "not-placed"),
    "restore": ("parked", "not-placed", "later"),
    "later": ("new", "parked", "not-placed"),
}

ASSET_KINDS = {
    "png": "image",
    "jpg": "image",
    "webp": "image",
    "svg": "svg",
    "html": "html",
}
ASSET_MAGIC = ((b"\x89PNG\r\n\x1a\n", "png"), (b"\xff\xd8\xff", "jpg"))
_WINDOWS = os.name == "nt"
THUMB_KINDS = {"png", "jpg", "jpeg", "gif", "webp"}
IMAGE_KINDS = THUMB_KINDS
AVATAR_KINDS = {"png", "jpg", "jpeg", "webp"}
AVATAR_MAX = 256 * 1024
REPORT_CTX = (
    "view",
    "tab",
    "qid",
    "round",
    "device",
    "browser",
    "viewport",
    "visualViewport",
    "build",
    "errors",
)


class DomainError(Exception):
    """A refusal: HTTP status, stable error code, one-sentence message, details."""

    def __init__(self, http, code, message, **details):
        super().__init__(message)
        self.http = http
        self.code = code
        self.message = message
        self.details = details

    def body(self):
        return {"error": self.code, "message": self.message, **self.details}


class Ids:
    """The production id source; tests inject a deterministic one with the same two methods."""

    def token(self, nbytes):
        return secrets.token_urlsafe(nbytes)

    def hex(self, nbytes):
        return secrets.token_hex(nbytes)


facade.register(
    {
        name: value
        for name, value in list(globals().items())
        if name.isupper() or name == "_WINDOWS"
    }
)
