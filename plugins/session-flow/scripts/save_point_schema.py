from __future__ import annotations

import re
from pathlib import Path

from handoff_chain import NEWEST_SHAPE, SHAPES
from handoff_fit import PURPOSE_PREFIX

SCRIPTS_DIR = Path(__file__).resolve().parent
SAVE_POINT_SCRIPT = SCRIPTS_DIR / "save_point.py"

HANDOFF_SHAPE = 5
CHECKS = 3
CONTENT_ONLY_DOWNGRADE_FROM = 2
ID_REUSE_FROM = 3
UNVERIFIED_SETTLE_FROM = 3
SLOT_SIZE_FROM = 3

S3 = SHAPES[3]
ID_SPECS = SHAPES[NEWEST_SHAPE].id_specs
RULES = S3.id_spec("R")
REMINDERS = SHAPES[NEWEST_SHAPE].id_spec("M")
REMINDER_RE = re.compile(
    r"^\[M\d+\] (?:user|agent|peer \S[^·]*?) · (?:at close|at \S+|when [^·]+?) · .+ · added h\d+(?: \d{4}-\d{2}-\d{2})?(?: Rewritten h\d+: \S.*)?$"
)
RETIRED_RULES = RULES.retired_heading
AMENDMENT_RE = re.compile(r"^(?:- )?\*\*Amended.*?:\*\*")
TRAIL_TAG_RE = re.compile(r"^- \[(h\d+(?:-h?\d+)?)\]")
DIRECTION_HOPS_KEPT = 3
FOLD_PREFIX = "- Folded: "
REWRITE_MARK = "Rewritten"
REWRITE_MARK_RE = re.compile(rf"\b{REWRITE_MARK} h(\d+): \S")
DECISION_TAG_RE = re.compile(r"^\[(security|design)\]")
DECISION_FIELDS = ("buys", "surface", "cost")
DECISION_TAG_SHAPE = (
    "a security or design decision is tagged after its id and ends with its rationale, "
    "'- [D<n>] [security|design] <decision> (<reason>) buys: <what it gains>; "
    "surface: <the surface exposed today, or none>; cost: <measured cost so far, or none yet>'"
)
REMINDER_SHAPE = (
    "'- [M<n>] <actor> · <trigger> · <what to do> · added h<k> <YYYY-MM-DD>', "
    "actor 'user', 'agent' or 'peer <session or lane>', trigger 'at <ISO-8601 time with UTC offset>', "
    "'when <condition>' (optionally '; check `<read-only command>`') or 'at close', "
    "a command verbatim in one backtick span"
)
CODIFIED_RE = re.compile(r"\bcodified in \[R(\d+)\]")
POINTED_HEADINGS = (
    *(spec.retired_heading for spec in ID_SPECS if spec != RULES),
    *S3.retired_entry_sections.values(),
)
RETIRE_HEADINGS = (RETIRED_RULES, *POINTED_HEADINGS)
HOP_NAME_RE = re.compile(r"\bh\d+-[0-9a-f]{8}\.md\b")
RETIRE_REF_RE = re.compile(
    rf"^\[(?P<prefix>[{''.join(s.prefix for s in ID_SPECS)}])(?P<n>\d+)\]$"
    r"|^\[(?P<tag>h\d+(?:-h?\d+)?)\](?:#(?P<tag_ord>\d+))?$"
    r"|^amendment#(?P<ord>\d+)$"
)
RETIRE_SHAPES = (
    ", ".join(f"[{s.prefix}<n>]" for s in ID_SPECS) + ", [h<k>]#<i> or amendment#<i>"
)
OPEN_QUESTIONS_TITLES = ("Open questions", "Open questions to investigate")
NEW_HOME_RE = re.compile(
    r"\[R\d+\]|\b(?:promoted|moved|codified) (?:to|in|into)\b|/|\.md\b"
)
FRONTMATTER_KEYS_3 = (
    "type",
    "handoff_shape",
    "checks",
    "date",
    "topic",
    "session_id",
    "transcript",
    "previous_handoff",
    "previous_status",
    "chain_root",
    "hop",
    "archive",
    "archive_from",
    "standing_rules",
    "launch",
    *(spec.floor_key for spec in ID_SPECS),
    "repo",
)
PRIOR_ROWS_KEPT = 3
ARCHIVE_TYPE = "handoff-archive"
HOT_FILE_MAX_BYTES = S3.cap_bytes
READ_CAP_BYTES = 58_500
_GH_REF = r"(?:\bPR\s*#?\d+|#\d+|/(?:pull|issues)/\d+)"
_GH_STATE = (
    r"(?:open|opened|draft|ready|approved|green|red|failing|passing|queued|blocked|"
    r"(?:not|\w+n["
    "\u2019"
    r"']t)(?:\s+(?:yet|been))*\s+(?:closed|merged|reverted))"
)
GITHUB_STATE_CLAIMS: tuple[tuple[re.Pattern[str], str], ...] = (
    (
        re.compile(rf"(?i){_GH_REF}[^\n]{{0,40}}?\b{_GH_STATE}\b"),
        "reference then state",
    ),
    (
        re.compile(rf"(?i)\b{_GH_STATE}\b[^\n]{{0,20}}?{_GH_REF}"),
        "state then reference",
    ),
)

SECTIONS_17 = SHAPES[2].names
SECTIONS_14 = SECTIONS_17[:-3]
CUMULATIVE = (
    "Constraints that must hold",
    "Side effects already applied",
    "Decisions already settled",
    "Approaches tried and abandoned",
    "Findings that cost effort to discover",
)
REWRITTEN = {
    "Resumption brief": (
        "brief",
        "six lines max: when written and against which branch or commit, where the work "
        "stands in one line, the single next concrete action and the section that governs "
        "it; close with the obligation to read Constraints that must hold first",
    ),
    "Completion criteria": (
        "criteria",
        "one line of why the work exists, then each criterion as an observable goal-state "
        "with a met/unmet mark and the command or diff that settles it; process milestones "
        "under a '### Process milestones' sub-heading, never as criteria",
    ),
    "Environment to re-establish": (
        "environment",
        "branch and worktree, services, env vars, background tasks, and the live TaskList "
        "(or the latest TodoWrite list) with literal recreate calls (or, in a session with "
        "neither, a line saying so), or an explicit line that there is nothing to recreate",
    ),
    "File roles in this work": (
        "file-roles",
        "one line per file: path, one role (modified / still to modify / specification to "
        "obey / reference for understanding / test that must pass / generated, do not "
        "hand-edit), why it matters, one clause of change; uncommitted edits say which part "
        "works and which does not",
    ),
    "Remaining actions, in order": (
        "remaining",
        "every action still to take, numbered and sequenced, the whole remainder not just "
        "the next step; an action waiting on a blocker is listed in place and marked waiting",
    ),
    "Open questions to investigate": (
        "open-questions",
        "unknowns this session can resolve itself, one per entry with the probe that "
        "answers it; 'None.' plus a half-line of reason when there are none",
    ),
    "Blockers needing an outside decision": (
        "blockers",
        "what is stuck, who or what unblocks it, what to do meanwhile; 'None.' plus a "
        "half-line of reason when nothing waits on someone else",
    ),
    "Suggested skills": (
        "skills",
        "fully-qualified skills (plugin:skill, 'if enabled') each tied to a concrete "
        "remaining item, or 'None. Remaining work runs inline'",
    ),
}
PURPOSE_SKILLS = "; selected for the Purpose line in Resumption brief, each serving it"

PROMOTED_PREFIX = "Promoted to "
PROMOTED_MIN_QUOTE = 20

CUMULATIVE_SLOT = {
    "Constraints that must hold": "constraints",
    "Side effects already applied": "side-effects",
    "Decisions already settled": "decisions",
    "Approaches tried and abandoned": "abandoned",
    "Findings that cost effort to discover": "findings",
}

RAIL_CHAR = "─"
RAIL = RAIL_CHAR * 58
RAIL_RE = re.compile(r"^─{10,}$")
ASCII_RAIL_RE = re.compile(r"^[-=_]{10,}$")
UUID_RE = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.IGNORECASE
)
SLUG_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$")
TAG_RE = re.compile(r"^\[h(\d+)\]\s*")
MAX_READABLE_LINES = 300
UNVERIFIED_PRED_RE = re.compile(r"^UNVERIFIED \(predecessor failed validation\):\s*")
UNVERIFIED_RE = re.compile(r"\bUNVERIFIED\b")
SETTLE_RE = re.compile(r"\(settle: [^\n]*\S[^\n]*\)")
TRAILING_SETTLE_RE = re.compile(r"\s*\(settle: [^\n]*\)\s*$")
CARRY_SETTLE = "<!-- UNVERIFIED (predecessor failed validation) marks in this section: {settle} -->"
CARRY_SETTLE_RE = re.compile(
    r"^<!-- UNVERIFIED \(predecessor failed validation\) marks in this section: \(settle: .+\) -->$"
)
FILL_MARK = "<!-- FILL"
FILL_SEP = "\u2014"
FILL_SLOT_RE = re.compile(rf"<!-- FILL: (\S+) {FILL_SEP} (.*?) -->")
VERBATIM_SLOTS = frozenset(
    {
        "goal",
        "opening-ask",
        "intent",
        "vision",
        "amended",
        "goal-new",
        "commands",
        "rules",
        "rules-new",
        "preferences",
        "preferences-new",
        "goal-first",
        "goal-after",
        "below-rail",
    }
)
VERBATIM_SECTIONS = frozenset(
    {"Original goal", "Current rules", "Standing preferences", "Pending commands"}
)
COPY_LINE = "`/clear`, then copy everything between the dashed lines:"
LAUNCH_CHECKOUT = "New session checkout: "
LAUNCH_COMMAND = "New session command: "
PROFILE_RELAUNCH_RE = re.compile(
    r"The next phase runs in another plugin profile: exit this session, "
    r"start the next one with `([^`]+)`, then in it:"
)
GOAL_COPY_LINE = (
    "Type `/goal ` (with a trailing space), then paste everything between the dashed "
    "lines. Confirm the `◎ /goal active` indicator appears after you send it; if it "
    "is missing, redo it:"
)
MD_COPY_LINE = "Run `/clear`, then paste this:"
MD_GOAL_LEAD = "Type `/goal ` (with a trailing space), then paste this."
MD_GOAL_CONFIRM = (
    "Confirm the `◎ /goal active` indicator appears after you send it; if it is missing, "
    "redo it"
)
MD_GOAL_COPY_LINE = f"{MD_GOAL_LEAD} {MD_GOAL_CONFIRM}:"
MOBILE_WIDTH = 38
GOAL_CONDITION_MAX = 4000
DIRECTIVE_CLAUSE = "invoke /session-flow:handoff via the Skill tool"
DIRECTIVE_TAIL = (
    "confirm its Original goal still governs the remaining next steps, raise its due "
    "Reminders, then continue them and re-establish its Environment last. For the next "
    "save-point invoke /session-flow:handoff via the Skill tool; never write a handoff "
    "file free-hand."
)
RECURRING_RE = re.compile(r"^- \[(loop|cron|monitor|off-thread)\] ")
LOOP_COUNT_RE = re.compile(r"prompt \((\d+) lines\):$")
RESTORE_MANUAL = "restore: manual"
SINCE_RE = re.compile(r" · since (\S+) ·")
HANDOFF_TS_RE = re.compile(r"^(\d{8}T\d{6}Z)-handoff-")
REDACTED_MARK = "<REDACTED"
RECURRING_SHAPE = (
    "one entry per recurring item: '- [loop] every <interval|self-paced> · since <UTC ISO> · "
    "prompt (<L> lines):' or '- [cron] <expression> · recurring|once · since <UTC ISO> · "
    "prompt (<L> lines):' with the prompt verbatim on the next <L> indented lines, "
    "'- [monitor] <description> · since <UTC ISO> · command: `<cmd>`', and "
    "'- [off-thread] <kind> <name>: <state read this turn> · kept because <why>' or the single "
    "line '- Off-thread work: none recorded.'; a command or prompt that lost text to redaction "
    "ends with '· restore: manual (held a secret; re-create from <source>)'; prefer an "
    "environment-variable reference to a secret in a command"
)
STANDING_THEN = " then @"
STANDING_PAGED = " in pages with the Read tool's offset and limit (over one Read page)"
STANDING_TYPE = "handoff-standing-rules"
POINTER_PREFIX = "- Retired entries: "
INDEX_FILE = "retired-index.md"
INDEX_PREFIX = "- Retired entries index: "
INDEX_TYPE = "handoff-retired-index"
INDEX_NOTE = (
    "Each line names an archive file and the heading in it that lists retired entries, "
    "each with its reason."
)
PRIOR_SESSION_RE = re.compile(r"^Prior session: ([0-9A-Fa-f-]{36})\.$")
THEN_RE = re.compile(r"^Then: /[A-Za-z0-9_:.-]+$")
THIS_SESSION_RE = re.compile(r"^did: .+ · left: .+$")
RESCAN_PREFIX = "Re-scan: "
NEXT_CLOSED = "Next: none (closed)"
PREVIOUS_GONE = ("missing", "unreadable")
NEXT_MAX = 5
OPENING_ASK_CAP = 15
FIRST_HOP_PRIOR = "None (first hop)."
PRIOR_HEADER = "| date | session id | transcript | did/left | file |"
PRIOR_SEPARATOR = "|---|---|---|---|---|"

CORE_NEVER_MOVES = (
    f"the core ({', '.join(S3.binding)}) never moves and no rule leaves to meet the cap"
)
ASK_POINTER = "Opening ask: see "
RETIRE_SHAPE = 'takes a list of {"ref": ..., "reason": ...} objects, each reason one non-empty line'
NO_MEMORY_ROOT = (
    "no project root (cwd has no git top level) and no plugin data dir: "
    "CLAUDE_PLUGIN_DATA is unset and this script is not running from an installed plugin cache"
)

AMEND_KEYS = ("sections", "append", "retire", "next", "floors")
AMEND_NEW_SLOTS = {
    "goal-new": "Original goal",
    "trail-new": "Direction changes",
    "rules-new": "Current rules",
    "preferences-new": "Standing preferences",
}
FLOOR_KEYS = tuple(spec.floor_key for spec in ID_SPECS)
AMENDED_HEADING = "Amended"

SECRET_SHAPES: tuple[tuple[re.Pattern[str], str], ...] = (
    (re.compile(r"-----BEGIN[^-]+PRIVATE KEY-----"), "private key"),
    (re.compile(r"\b(?:sk|rk|pk)-[A-Za-z0-9_-]{16,}"), "API key"),
    (
        re.compile(r"\b(?:ghs_[A-Za-z0-9._-]{36,}|gh[pousr]_[A-Za-z0-9]{20,})"),
        "GitHub token",
    ),
    (re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}"), "Slack token"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "AWS key id"),
    (
        re.compile(
            r"\beyJ[A-Za-z0-9_-]{10,512}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"
        ),
        "JWT",
    ),
    (
        re.compile(r"\beyJ[A-Za-z0-9_-]{513}[A-Za-z0-9_.-]*"),
        "JWT",
    ),
    (
        re.compile(
            r"(?i)\b(?:bearer|token|api[_-]?key|secret|password|passwd|pwd)"
            r"['\"]?\s*[:=]\s*['\"]?[A-Za-z0-9._+/=-]{8,}"
        ),
        "secret",
    ),
    (
        re.compile(r"\b[a-z][a-z0-9+.-]{0,63}://[^\s:@/]+:[^\s:@/]+@[^\s]+"),
        "connection string",
    ),
)


def _fill(name: str, instruction: str) -> str:
    return f"<!-- FILL: {name} {FILL_SEP} {instruction} -->"


def _brief_lines(purpose: str | None, instruction: str) -> list[str]:
    if not purpose:
        return [_fill("brief", instruction)]
    return [
        PURPOSE_PREFIX + purpose,
        _fill(
            "brief",
            "five lines max below the Purpose line, framed from it: "
            + instruction.split(": ", 1)[1],
        ),
    ]
