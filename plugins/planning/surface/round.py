"""Edit questions.json without hand-editing JSON. Python 3 stdlib; atomic writes.

python round.py --dir DATA_DIR <command> ...   (--dir is required; it may also follow the command)

Page text reaches questions.json only through a file: a question or round JSON file (add,
add-round) or an ops file (apply). No command takes question, reply, note or reason text on its
command line; reply, revise, note-reply, record-terminal, archive, reconfirm and group are apply
ops, and supersede and resolve read their text from a file.

  add             add a question from --file JSON; --id, --group, --stage, --round, --depends,
                  --follow-up-of, --supersedes and --waiting override its fields
  add-round       add several groups, questions and visuals from one JSON file, in one write; a round
                  with questions carries a `restate` ({text: at most 3 sentences, decided: [ids],
                  open: [ids]}) the page pins above its first question; meta.kind "sweep"
                  marks a sweep round, and a question's `reconciles` names the earlier
                  questions whose answers it reconciles;
                  --sync-ledger F then syncs F's register rows, --check writes nothing
  group-order     reorder the groups (every group id once, in the new order)
  handle          mark page events handled with no reply (plain accepts, undo, wrapup)
  apply           run a list of ops from one JSON file, as one atomic write; warns on stderr when no
                  watcher holds the lease. The ops that write text: reply, revise, note-reply,
                  record-terminal, archive, reconfirm, group and the rest in schema/ops.schema.json
  status          open and answered counts per group, plus unhandled page events (--latency: p50/p95)
                  and each seeded question whose round differs from its ledger round cell
  repair-rounds   rewrite those rounds to the ledger cell's round and nothing else
  bump            bump the file rev (and one question's rev with --id)
  validate        check questions.json and responses.json against the shipped schemas
  export-ledger   write the interview ledger (decision tree and open-question register);
                  --ledger F merges into F's register, --diff F prints what that would change;
                  --recap writes the confirmation recap instead (with --ledger F it needs no data
                  dir, saves its rows beside F as first seen and lists rows changed since;
                  with a data dir --changed lists only the rows changed since the last recap)
  export-brief    write the PLAN.md Brief sections; --ledger F numbers as F does and carries its ledger-only deferred rows;
                  --into PLAN replaces PLAN's `## Brief` section in place instead of writing --out
  export-report   write one self-contained HTML report
  import-ledger   seed an empty data dir from an existing ledger
  sync-ledger     rewrite only a ledger's register rows from page state, merged as export-ledger
                  --ledger merges
  ledger-check    compare the page with --ledger F, else the ledger sync-ledger last wrote, else
                  the one it was seeded from, as export-ledger --diff does; records
                  meta.ledgerSync for the page header and logs
                  an Activity line when the rows that disagree change; exit 6 when any does
                  (session-bridge.conf runs it after each apply, AFTER_APPLY)
  init            create --ledger F from the checklist template claimed by --session S, or claim
                  an F with no owner (--takeover replaces another's); needs no data dir. Exit 0
                  created, claimed or already S's; 1 another owner, printing
                  owner=<host>|<session>|<started> same-host=<yes|no> age-min=<n>; 2 a bad
                  --session or a lock or read failure. Leaves a .<F name>.lock sidecar; the claim
                  is advisory (no other writer checks it)
  supersede       set an answered register row of --ledger F to superseded-by-plan with the proposal
                  read from --proposes-file P (needs no data dir): the row's resolution becomes `was`,
                  escaped as the exporter does
  resolve         clear a superseded row of --ledger F: reconfirm (answered, the proposal accepted,
                  with an optional note read from --note-file N) or restore (the row as it was
                  before supersede); both back the ledger up and print the check-open-questions
                  verdict
  reopen          set an answered row of --ledger F back to open with `reopened:: round <n>`
                  (--round n), move its answer and the fact read from --fact-file P to
                  `## Reopened answers`, and add `recheck:: Q<N>` to every row whose `depends::`
                  reaches it at any depth, printing each; --rechecked Q<N>... clears recheck::
                  from those rows. Needs no data dir; backs up and prints the verdict as supersede
  show            print a saved round file at --level full (every line), standard or
                  lightning (each question as a condensed entry), its
                  citation labels per --links plain|vscode|file, its held-back block as the
                  Next round and Later: lines
  scope-check     print a round header's Scope check: line from --ledger F
                  (next-id --round n prints the same after the ids, the new rows counted)
  measures        print rounds, median lines per shown round, reopened rows and those after a
                  lookup, from --ledger F and --rounds-dir D (show, scope-check and measures need no
                  data dir)
  doctor          report what the running version needs and --ledger F or the page lacks (writes nothing;
                  exit 1 on a missing element)
  ensure-running  start the page server for the data dir, or reuse the running one; prints its URL.
                  A running server whose recorded plugin version or source hash differs from this
                  plugin's is restarted on its port (a stderr line says so)
  stop            stop the data dir's server (only the recorded PID), post a finish when none was
                  posted, and clear its session files but the port
  lease           print the watcher holding the server's lease, or `no lease`; --release clears it;
                  --takeover clears it and arms watch.sh for this session

status, lease, doctor and validate take --json: one JSON object on stdout in place of the text lines
(the text output is unchanged without it; exit codes are the same).
  status --json    {groups: [{id, title, total, closed, live, answered, toConfirm[{id, short,
                   commitments[]}], open[], archived[], superseded[], proposed[], waiting[{id, short, hold,
                   waitsOn}]}],
                   upstreamChanged[{id, changedBy[]}], meta: {setInRound, newestRound}|null, roundDrift[], rev, pageSeq,
                   handledSeq, unhandled[]}; with --latency: {latency: {saveToDelivered|saveToReply:
                   {n, p50, p95}}}
  lease --json     {lease: {watcher, since, lastWaitAt, waiting, ...}|null}
  doctor --json    {ok, running, missing[], notes[], notChecked}
  validate --json  {valid: true, files[], rebuildMatches} or, with exit 1, {valid: false, error}

Exit codes, one per outcome, the same for every command:
  0  done
  1  refused: bad arguments, an input or state file that does not load, a refused write or op,
     or a doctor or validate check that found a defect; stderr names the cause
  2  a prerequisite is missing: Python 3 (round.sh) or curl (ensure-running), the code watch.sh
     also exits with when curl is missing
  5  ensure-running started the page server, but it did not answer within 3 s
  6  the page and a ledger disagree: export-ledger --diff finds a change or a conflict,
     ledger-check finds a row out of sync, or export-ledger --ledger, sync-ledger or
     add-round --sync-ledger kept a conflicting ledger row
lease --takeover ends with watch.sh's own exit code (0, 2, 3 or 4), so round.sh uses neither 3 nor 4.

Every write validates questions.json against schema/questions.schema.json and holds the sidecar
lock questions.json.lock (ROUND_LOCK_TIMEOUT seconds, default 10).
New questions need a `commits` key (an explicit empty list is allowed) and at least two
alternatives (exactly one for a yes/no question flagged `"binary": true`, whose alternative may
not repeat or contain the recommendation).
add and add-round warn when a new question omits `dependsOn` (an explicit empty list declares it
independent; `--depends none` on add's flags) or names a question still open in its own round;
with the requireDepends setting on, both refuse.
add, add-round and apply warn when one write supersedes three or more questions one for one, and
point to revise, which keeps a question's id, thread and answer. archive clears any hold.
The reply and revise ops with `rec` need `affects` (ids, or "none"), and refuse when the question
has a live user event newer than `seq` (an undo or a withdrawn event does not count; without
`seq`: any unhandled user event on it), unless `force`. A recommendation change also sets aside
the question's counted `own` answer; a record-terminal op with decision `own` records the resolved
decision. A `rec` needs `alternatives` (the revised ones) or `keepAlternatives` (the current ones
were checked against the new recommendation) and is refused with neither (R-I); `alternatives`
keeps at least two (exactly one on a binary question). A `rec` or `alternatives` is refused when
an alternative, case and trailing punctuation folded, equals or contains (as whole words) the
recommendation or is contained by it; pass revised alternatives in the same op.
The revise op's `commits` replaces the commitment list (an empty list clears it); when the list
changes, the recorded confirmations are dropped and confirm events at or below the question's
commitsSinceSeq no longer count.
The reply op's `handled: N` marks every event with seq at or below N handled, including other
questions' events; prefer `handle` with explicit seqs.
"""

import argparse
import json
import os
import re
import shlex
import sys
import webbrowser  # noqa: F401
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
import exporters  # noqa: E402
import schema  # noqa: E402
import session_bridge as bridge  # noqa: E402
from interview_server import (  # noqa: E402
    EMPTY_RESPONSES,
    LINE_CAP,
    NAME,
    Settings,  # noqa: F401
    chain_end,
    check_alt,
    derive_states,
    is_handled,
    load_json,
    open_prereqs,
    proposal_answer,
    rebuild_responses,  # noqa: F401
    release_user_holds,  # noqa: F401
    repo_root,  # noqa: F401
    save_json,  # noqa: F401
    unchecked_constraints,
)
from question_shape import restates  # noqa: E402
from round_citations import (  # noqa: E402
    CITATION,  # noqa: F401
    LINK_FORMATTERS,  # noqa: F401
    LINK_FORMS,
    LOOKUP,  # noqa: F401
    ROUND_FILE,  # noqa: F401
    cmd_measures,
    cmd_show,
    file_link,  # noqa: F401
    link_citations,  # noqa: F401
    link_path,  # noqa: F401
    plain_link,  # noqa: F401
    repo_top,  # noqa: F401
    shown_rounds,  # noqa: F401
    vscode_link,  # noqa: F401
)
from round_fmt import (  # noqa: E402
    BOLD,  # noqa: F401
    CONNECTIVES,  # noqa: F401
    EMPHASIS_SKIP,  # noqa: F401
    ITALIC,  # noqa: F401
    NAMED_AFTER,  # noqa: F401
    ROUND_CHECK,  # noqa: F401
    ROUND_FIX,  # noqa: F401
    SCOPE_LINE,  # noqa: F401
    cmd_fmt,
    is_named,  # noqa: F401
    name_first_bare,  # noqa: F401
    plain_emphasis,  # noqa: F401
    round_codes,  # noqa: F401
)
from round_inspect import (  # noqa: E402
    cmd_status,
    effective,  # noqa: F401
    newest_round,
    percentile,  # noqa: F401
    print_latency,  # noqa: F401
    seconds,  # noqa: F401
    unhandled_events,
)
from round_ledger import (  # noqa: E402
    cmd_export,
    cmd_export_ledger,
    cmd_import_ledger,
    cmd_ledger_check,
    cmd_reopen,
    cmd_repair_rounds,
    cmd_resolve,
    cmd_supersede,
    cmd_sync_ledger,
    edit_ledger,  # noqa: F401
    last_recap_path,  # noqa: F401
    read_last_recap,  # noqa: F401
    record_ledger_sync,  # noqa: F401
    record_synced_ledger,
    report_notes,
    write_synced_ledger,
)
from round_ledger_init import (  # noqa: E402
    OWNER_HEADING,  # noqa: F401
    OWNER_LINE,  # noqa: F401
    TEMPLATE,  # noqa: F401
    claim_existing,  # noqa: F401
    cmd_init,
    create_exclusive,  # noqa: F401
    create_whole,  # noqa: F401
    ledger_skeleton,  # noqa: F401
    owner_of,  # noqa: F401
    with_owner,  # noqa: F401
)
from round_lint import (  # noqa: E402
    ASKS_USER,  # noqa: F401
    ASKS_USER_LEAD,
    BARE_ISSUE_REF,  # noqa: F401
    BASIS_LABEL,  # noqa: F401
    BASIS_SENTENCES,  # noqa: F401
    BRANCH_SOURCE_LINK,  # noqa: F401
    CHECKED_AGAINST,  # noqa: F401
    CODE_SPAN,  # noqa: F401
    FACTS_REFERENCE,  # noqa: F401
    FACTS_TABLE,  # noqa: F401
    FIELD_INLINE_CONTENT,  # noqa: F401
    FIELD_LINK,  # noqa: F401
    ID_TOKEN,  # noqa: F401
    LOCAL_FILE_REF,  # noqa: F401
    MASS_SUPERSEDE,  # noqa: F401
    REPO_SLUG,  # noqa: F401
    SENTENCE_BREAK,  # noqa: F401
    VISUAL_REF,  # noqa: F401
    basis_label,  # noqa: F401
    lint_questions,
    rec_asks_user,  # noqa: F401
    sentence_count,
    strings,  # noqa: F401
    warn_bare_file_ref,  # noqa: F401
    warn_bare_issue_refs,
    warn_branch_source_links,
    warn_mass_supersede,  # noqa: F401
    warn_rec_asks,
    warn_rec_visual,
    warn_unreferenced_facts,
)
from round_register import (  # noqa: E402
    DECIDED_HEAD,  # noqa: F401
    DECIDED_LINE,  # noqa: F401
    PART_LINE,  # noqa: F401
    QUESTION_TOPIC,  # noqa: F401
    RETIRED,  # noqa: F401
    ROW_STATUSES,  # noqa: F401
    cell_text,  # noqa: F401
    cmd_answer,
    cmd_next_id,
    cmd_register,
    cmd_scope_check,
    round_entries,  # noqa: F401
    scope_line,  # noqa: F401
    scope_lines,  # noqa: F401
    topic_text,  # noqa: F401
)
from round_render import (  # noqa: E402
    ALT_ITEM,  # noqa: F401
    BOLD_ANSWER,  # noqa: F401
    BULLET_LABEL,  # noqa: F401
    BULLET_LABELS,  # noqa: F401
    DROPPED,  # noqa: F401
    HELD_WAITS,  # noqa: F401
    LEVELS,
    LIGHTNING_KEEP,  # noqa: F401
    LIGHTNING_WARN,  # noqa: F401
    LIST_ITEM,  # noqa: F401
    MD_LINK,  # noqa: F401
    PROTECTED,  # noqa: F401
    QUESTION_LINE,  # noqa: F401
    ROUND_FENCE,  # noqa: F401
    ROUND_LABEL,  # noqa: F401
    ROUND_LABELS,  # noqa: F401
    alt_labels,  # noqa: F401
    eol_of,  # noqa: F401
    expand_held_back,  # noqa: F401
    fence_step,  # noqa: F401
    joined,  # noqa: F401
    label_text,  # noqa: F401
    level_arg,
    lightning_entry,  # noqa: F401
    question_id,  # noqa: F401
    read_held_back,  # noqa: F401
    read_round,  # noqa: F401
    render_lightning,  # noqa: F401
    render_round,  # noqa: F401
    round_segments,  # noqa: F401
    write_raw,  # noqa: F401
)
from round_store import (  # noqa: E402
    ACTIVITY_CAP,  # noqa: F401
    CONTEXT_CAP,
    EXIT_LEDGER_DIFFERS,  # noqa: F401
    EXIT_MISSING_PREREQUISITE,  # noqa: F401
    EXIT_REFUSED,
    EXIT_SERVER_DID_NOT_START,  # noqa: F401
    FINISH_SECONDS,  # noqa: F401
    LOCK_NAME,  # noqa: F401
    LOCK_SECONDS,  # noqa: F401
    REC_BUDGET,  # noqa: F401
    START_SECONDS,  # noqa: F401
    TEXT_CAP,
    _lock,  # noqa: F401
    _unlock,  # noqa: F401
    capped_text,  # noqa: F401
    exit_with,  # noqa: F401
    find,
    ledger_lock,  # noqa: F401
    load,
    lock_seconds,  # noqa: F401
    log_activity,
    now,
    plugin_version,  # noqa: F401
    prepare,
    read_input,
    replace_text,  # noqa: F401
    save,
    sidecar_lock,
    warn,
    write_text,  # noqa: F401
)
from round_validate import (  # noqa: E402
    LEDGER_VERSION,  # noqa: F401
    cmd_doctor,
    cmd_validate,
)
from server_lifecycle import (  # noqa: E402
    clear_finished,  # noqa: F401
    cmd_ensure_running,
    cmd_lease,
    cmd_stop,
    emoji_flag,  # noqa: F401
    end_server,  # noqa: F401
    end_watcher,  # noqa: F401
    finish_on_stop,  # noqa: F401
    open_browser,  # noqa: F401
    pacing_value,  # noqa: F401
    read_user_settings,  # noqa: F401
    record_emoji_markers,  # noqa: F401
    record_question_pacing,  # noqa: F401
    start_server,  # noqa: F401
    write_private,  # noqa: F401
)

__all__ = [
    "ACTIVITY_CAP",
    "ALT_ITEM",
    "ASKS_USER",
    "BARE_ISSUE_REF",
    "BASIS_LABEL",
    "BASIS_SENTENCES",
    "BOLD",
    "BOLD_ANSWER",
    "BRANCH_SOURCE_LINK",
    "BULLET_LABEL",
    "BULLET_LABELS",
    "CHECKED_AGAINST",
    "CITATION",
    "CODE_SPAN",
    "CONNECTIVES",
    "DECIDED_HEAD",
    "DECIDED_LINE",
    "DROPPED",
    "EMPHASIS_SKIP",
    "EXIT_LEDGER_DIFFERS",
    "EXIT_MISSING_PREREQUISITE",
    "EXIT_SERVER_DID_NOT_START",
    "FACTS_REFERENCE",
    "FACTS_TABLE",
    "FIELD_INLINE_CONTENT",
    "FIELD_LINK",
    "FINISH_SECONDS",
    "HELD_WAITS",
    "ID_TOKEN",
    "ITALIC",
    "LEDGER_VERSION",
    "LIGHTNING_KEEP",
    "LIGHTNING_WARN",
    "LINK_FORMATTERS",
    "LIST_ITEM",
    "LOCAL_FILE_REF",
    "LOCK_NAME",
    "LOCK_SECONDS",
    "LOOKUP",
    "MASS_SUPERSEDE",
    "MD_LINK",
    "NAMED_AFTER",
    "OWNER_HEADING",
    "OWNER_LINE",
    "PART_LINE",
    "PROTECTED",
    "QUESTION_LINE",
    "QUESTION_TOPIC",
    "REC_BUDGET",
    "REPO_SLUG",
    "RETIRED",
    "ROUND_CHECK",
    "ROUND_FENCE",
    "ROUND_FILE",
    "ROUND_FIX",
    "ROUND_LABEL",
    "ROUND_LABELS",
    "SCOPE_LINE",
    "SENTENCE_BREAK",
    "START_SECONDS",
    "TEMPLATE",
    "VISUAL_REF",
    "_lock",
    "_unlock",
    "alt_labels",
    "basis_label",
    "capped_text",
    "cell_text",
    "claim_existing",
    "clear_finished",
    "create_exclusive",
    "create_whole",
    "edit_ledger",
    "effective",
    "emoji_flag",
    "end_server",
    "end_watcher",
    "eol_of",
    "exit_with",
    "expand_held_back",
    "fence_step",
    "file_link",
    "finish_on_stop",
    "is_named",
    "joined",
    "label_text",
    "last_recap_path",
    "ledger_lock",
    "ledger_skeleton",
    "lightning_entry",
    "link_citations",
    "link_path",
    "lock_seconds",
    "name_first_bare",
    "open_browser",
    "owner_of",
    "pacing_value",
    "percentile",
    "plain_emphasis",
    "plain_link",
    "plugin_version",
    "print_latency",
    "question_id",
    "read_held_back",
    "read_last_recap",
    "read_round",
    "read_user_settings",
    "rebuild_responses",
    "record_emoji_markers",
    "record_ledger_sync",
    "record_question_pacing",
    "render_lightning",
    "render_round",
    "replace_text",
    "repo_top",
    "round_codes",
    "round_entries",
    "round_segments",
    "scope_line",
    "scope_lines",
    "seconds",
    "shown_rounds",
    "start_server",
    "strings",
    "topic_text",
    "vscode_link",
    "warn_bare_file_ref",
    "warn_mass_supersede",
    "with_owner",
    "write_private",
    "write_raw",
]

DECISIONS = ("accept", "alt", "own", "defer", "hedged")
SHORT_SHAPE = {
    "$ref": "https://melodic-software.github.io/claude-code-plugins/planning/shared/question-shape#/$defs/short"
}
REQUIRED_FIELDS = (
    ("id", "the Q<N> id on the session's one counter"),
    ("short", "the one-line label the page lists"),
    ("title", "the full question the card shows"),
)
QUESTION_CAPS = (
    ("title", LINE_CAP),
    ("recommendation", LINE_CAP),
    ("facts", TEXT_CAP),
    ("basis", TEXT_CAP),
)
LOGGED_OPS = {
    "reply",
    "revise",
    "add",
    "add-round",
    "propose",
    "archive",
    "reconfirm",
    "replace-visual",
    "archive-visual",
    "record-terminal",
    "note-reply",
    "wait",
    "confirm-commitments",
    "restate",
    "constraint",
    "finish",
}
RESTATE_SENTENCES = 3
CRITERION_LEAD = re.compile(
    r"^(?:[-*+]\s+|[0-9]+[.)]\s+)?(?:\[[ xX]\]\s*)?(?:AC[0-9]+\s*:\s*)?(?:\[[\w-]+\]\s*)?"
)
GATE_LABEL = re.compile(r"^(?:Restatement|Page title):")
TLDR_BULLETS = 5
COMMIT_SHA = re.compile(r"[0-9a-f]{40}")


def capped(field, text, cap):
    if isinstance(text, str) and len(text) > cap:
        sys.exit(f"refused: {field} is {len(text)} characters; the cap is {cap}")
    return text


def checked_short(qid, short):
    err = schema.first_error(short, SHORT_SHAPE, f"{qid} short")
    if err:
        sys.exit(f"refused: {err}")


def split_alt(s):
    if isinstance(s, dict):
        alt = {"key": str(s.get("key", "")).strip(), "text": str(s.get("text", ""))}
        if s.get("tradeoff"):
            alt["tradeoff"] = str(s["tradeoff"])
        return alt
    key, sep, text = s.partition(":")
    if not sep:
        sys.exit(f"an alternative needs key:text or {{key, text}}, got {s!r}")
    return {"key": key.strip(), "text": text.strip()}


def check_rec_alts(qid, rec, alts, fix):
    for i, alt in enumerate(alts or [], 1):
        key = alt.get("key") if isinstance(alt, dict) else None
        if restates(alt.get("text") if isinstance(alt, dict) else alt, rec):
            sys.exit(
                f"refused: {qid} alternative ({key or i}) repeats or contains the "
                f"recommendation, or the recommendation contains it; {fix}"
            )


def parse_affects(v):
    if v is None:
        return None
    if isinstance(v, list):
        return [str(x).strip() for x in v if str(x).strip()]
    if v.strip().lower() == "none":
        return []
    return [x.strip() for x in v.split(",") if x.strip()]


def mark_handled(doc, seqs):
    done = set(doc.get("handled") or []) | {s for s in seqs if s}
    hs = doc.get("handledSeq") or 0
    while hs + 1 in done:
        hs += 1
    doc["handledSeq"] = hs
    doc["handled"] = sorted(s for s in done if s > hs)


def guard_revision(d, doc, qid, seq, force):
    snapshot = load_json(d / "responses.json", EMPTY_RESPONSES)
    if force:
        return snapshot
    events = [e for e in snapshot.get("events", []) if e.get("id") == qid]
    if seq is None:
        newer = [
            e["seq"]
            for e in events
            if not is_handled(doc, e["seq"])
            and not e.get("withdrawn")
            and not e.get("autoHandled")
        ]
        why = "an unhandled user event"
    else:
        newer = [
            e["seq"]
            for e in events
            if e["seq"] > seq and not e.get("withdrawn") and e.get("kind") != "undo"
        ]
        why = f"a user event newer than `seq` {seq}"
    if newer:
        sys.exit(
            f"refused: {qid} has {why} (#{max(newer)}). Read it first, or pass `force: true`."
        )
    return snapshot


def require_affects(qid, affects):
    if affects is None:
        sys.exit(
            f"refused: a recommendation change on {qid} needs `affects`: the ids it "
            'affects, or "none" (R2)'
        )


def require_alt_review(qid, alts, keep):
    if alts is not None and keep:
        sys.exit(f"refused: {qid} takes `alternatives` or `keepAlternatives`, not both")
    if alts is None and not keep:
        sys.exit(
            f"refused: a recommendation change on {qid} needs its alternatives reviewed: pass "
            "revised ones (`alternatives`) or `keepAlternatives: true` after checking the "
            "current ones against it (R-I)"
        )


def min_alts(q):
    return 1 if q.get("binary") is True else 2


def check_alt_count(qid, n, q):
    if min_alts(q) == 2 and n < 2:
        sys.exit(
            f"refused: {qid} has {n} alternatives; every question needs at least 2 genuine "
            "alternatives besides the recommendation, or 1 when it is a yes/no question flagged "
            '"binary": true (R-I)'
        )
    if min_alts(q) == 1 and n != 1:
        sys.exit(
            f"refused: {qid} has {n} alternatives; a binary question has exactly 1, "
            "the other answer (R-I)"
        )


def checked_alts(q, alts):
    alts = [split_alt(s) for s in alts]
    for alt in alts:
        capped(f"{q['id']} alternative {alt['key']}", alt["text"], LINE_CAP)
        capped(
            f"{q['id']} alternative {alt['key']} tradeoff",
            alt.get("tradeoff"),
            LINE_CAP,
        )
    check_alt_count(q["id"], len(alts), q)
    return alts


def set_aside_answer(r, doc, q, rec):
    latest = exporters.latest_decision(q, r.get("responses", {}))
    said = (latest or {}).get("decision")
    old = q.get("recommendation") or ""
    if said in exporters.CARRIES and old and old != rec:
        q["asideRecommendation"] = {
            "text": old,
            **({"seq": latest["seq"]} if "seq" in latest else {}),
            "decidedAt": latest["updatedAt"],
        }
    elif said != "own":
        return
    q.update(setAsideAt=now(), setAsideSeq=r.get("seq", 0), setAsideRev=doc["rev"] + 1)


def revise_recommendation(r, doc, q, rec, why):
    set_aside_answer(r, doc, q, rec)
    if q.get("recommendation") or not q.get("proposed"):
        q["previousRecommendation"] = q.get("recommendation", "")
        q["revised"] = why or True
    q["recommendation"] = rec


def checked_list(doc, ids):
    known = {c["id"] for c in doc.get("constraints") or []}
    if not isinstance(ids, list) or not set(map(str, ids)) <= known:
        sys.exit(f"refused: checkedAgainst {ids!r} names no recorded constraint")
    return list(dict.fromkeys(ids))


def add_question(doc, q, repoint=False, latest=None, earlier=None):
    q["checkedAgainst"] = (
        [c["id"] for c in doc.get("constraints") or []]
        if q.get("checkedAgainst") is None
        else checked_list(doc, q["checkedAgainst"])
    )
    for req, gloss in REQUIRED_FIELDS:
        if not q.get(req):
            name = q.get("id") or (
                f"the question titled {q.get('title') or q.get('short')!r}"
                if q.get("title") or q.get("short")
                else "a question"
            )
            sys.exit(f"refused: {name} missing {req} ({gloss})")
    if "commits" not in q:
        sys.exit(
            f"refused: {q['id']} declares no commits; list what accepting commits the user to, "
            'or pass an explicit empty list ("commits": []) (R1)'
        )
    alts = q.get("alternatives") or []
    check_alt_count(q["id"], len(alts), q)
    check_rec_alts(
        q["id"],
        q.get("recommendation"),
        alts,
        "a binary question's one alternative is the other answer"
        if q.get("binary") is True
        else "alternatives exclude the recommendation",
    )
    checked_short(q["id"], q["short"])
    for field, cap in QUESTION_CAPS:
        capped(f"{q['id']} {field}", q.get(field), cap)
    for i, alt in enumerate(alts, 1):
        text = alt.get("text") if isinstance(alt, dict) else alt
        capped(f"{q['id']} alternative {i}", text, LINE_CAP)
        if isinstance(alt, dict):
            capped(f"{q['id']} alternative {i} tradeoff", alt.get("tradeoff"), LINE_CAP)
    for i, c in enumerate(q.get("commits") or [], 1):
        capped(f"{q['id']} commitment {i}", c, LINE_CAP)
    if any(x.get("id") == q["id"] for x in doc["questions"]):
        sys.exit(f"duplicate id: {q['id']} (refused; nothing was written)")
    known = {x["id"] for x in doc["questions"]}
    for ref in [q.get("followUpOf"), q.get("supersedes"), *q.get("dependsOn", [])]:
        if ref and ref not in known:
            sys.exit(f"unknown reference in {q['id']}: {ref}")
    check_reconciles(q, known if earlier is None else earlier)
    if q.get("supersedes"):
        old_short = find(doc, q["supersedes"]).get("short")
        if (
            " ".join(str(old_short or "").split()).casefold()
            == " ".join(str(q.get("short")).split()).casefold()
        ):
            sys.exit(
                f"refused: {q['id']} supersedes {q['supersedes']} but reuses its short "
                f"title {old_short!r}; give the new question its own short title"
            )
    if q.get("group") and q["group"] not in {g["id"] for g in doc["groups"]}:
        sys.exit(f"unknown group in {q['id']}: {q['group']} (add it with a group op)")
    defaulted = "stage" not in q
    if defaulted:
        q["stage"] = newest_stage(doc)
    q.setdefault("round", stage_round(doc, q["stage"]))
    q.pop("addedInRound", None)
    latest = newest_round(doc) if latest is None else latest
    if latest > q["round"]:
        q["addedInRound"] = latest
    if defaulted and doc["questions"]:
        warn(
            f"{q['id']} named no stage; used stage {q['stage']!r}, round {q['round']}, "
            "the newest question's (pass --stage to choose)"
        )
    q.setdefault("history", []).append({"at": now(), "by": "claude", "text": "Asked."})
    touched, notes = [q], []
    if q.get("supersedes"):
        old = find(doc, q["supersedes"])
        old["supersededBy"] = q["id"]
        old.setdefault("history", []).append(
            {"at": now(), "by": "claude", "text": f"Superseded by {q['id']}."}
        )
        touched.append(old)
        notes, moved = repoint_dependents(doc, q, old, repoint)
        touched += moved
    doc["questions"].append(q)
    return touched, notes


def check_reconciles(q, known):
    ids = q.get("reconciles")
    if ids is None:
        return
    if not isinstance(ids, list) or not all(isinstance(i, str) and i for i in ids):
        sys.exit(
            f"refused: {q['id']} reconciles is a list of the earlier question ids it "
            'reconciles, such as ["Q1"]'
        )
    missing = [i for i in dict.fromkeys(ids) if i not in known]
    if missing:
        sys.exit(
            f"refused: {q['id']} reconciles {', '.join(missing)}, not in the register; name "
            "earlier questions only (nothing was written)"
        )


def require_depends(d):
    try:
        s = json.loads((d / bridge.session_files(NAME)[0]).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        s = {}
    user = s.get("userSettings") if isinstance(s, dict) else None
    settings, _ = Settings(repo_root(d)).resolve(
        d, user if isinstance(user, str) else None
    )
    return settings["requireDepends"]["value"]


def check_depends(d, doc, qs):
    strict = require_depends(d)
    r = load_json(d / "responses.json", EMPTY_RESPONSES)
    view = json.loads(json.dumps(doc))
    release_user_holds(view, r)
    rounds = {x.get("id"): x.get("round") for x in view["questions"]}
    for q in qs:
        if "dependsOn" not in q:
            why = (
                f"{q['id']} declares no dependsOn; name its prerequisites, or declare it "
                'independent with "dependsOn": [] (--depends none)'
            )
        else:
            same = [
                p for p in open_prereqs(view, r, q) if rounds.get(p) == q.get("round")
            ]
            if not same:
                continue
            why = (
                f"{q['id']} depends on {', '.join(same)}, open in the same round "
                f"({q.get('round')}); ask it in a later round, after "
                f"{'they are' if len(same) > 1 else 'it is'} answered (R-A)"
            )
        if strict:
            sys.exit(f"refused: {why} (requireDepends)")
        warn(why)


def repoint_dependents(doc, new, old, repoint):
    users = [
        x
        for x in doc["questions"]
        if old["id"] in (x.get("dependsOn") or [])
        and not x.get("archived")
        and not x.get("supersededBy")
    ]
    if not users:
        return [], []
    names = ", ".join(x["id"] for x in users)
    if not repoint:
        return [
            f"{names} still depend on {old['id']}, which {new['id']} supersedes; "
            "--repoint moves them"
        ], []
    by_id = {x["id"]: x for x in doc["questions"]}
    below, todo = set(), list(new.get("dependsOn") or [])
    while todo:
        p = todo.pop()
        if p not in below:
            below.add(p)
            todo += (by_id.get(p) or {}).get("dependsOn") or []
    moved, dropped = [], []
    for x in users:
        cycle = x["id"] in below
        if cycle:
            deps = [p for p in x["dependsOn"] if p != old["id"]]
        else:
            deps = [new["id"] if p == old["id"] else p for p in x["dependsOn"]]
        x["dependsOn"] = list(dict.fromkeys(deps))
        if not x["dependsOn"]:
            del x["dependsOn"]
        (dropped if cycle else moved).append(x)
        x.setdefault("history", []).append(
            {
                "at": now(),
                "by": "claude",
                "kind": "depends",
                "text": f"Dependencies: {old['id']} dropped, {new['id']} depends on this question."
                if cycle
                else f"Dependencies: {old['id']} -> {new['id']}.",
            }
        )
    notes = []
    if moved:
        notes.append(
            f"repointed {', '.join(x['id'] for x in moved)} from {old['id']} to {new['id']}"
        )
    if dropped:
        notes.append(
            f"dropped {old['id']} from {', '.join(x['id'] for x in dropped)} ({new['id']} depends on it)"
        )
    return notes, moved + dropped


def group_members(doc, gid):
    return sorted(q["id"] for q in doc["questions"] if q.get("group") == gid)


def find_group(doc, gid):
    return next((x for x in doc["groups"] if x["id"] == gid), None)


def record_summary_of(doc, gid):
    find_group(doc, gid)["summaryOf"] = group_members(doc, gid)


def warn_stale_summaries(doc, qs):
    for gid in dict.fromkeys(q.get("group") for q in qs):
        g = find_group(doc, gid)
        if g is None or "summaryOf" not in g:
            continue
        added = [i for i in group_members(doc, gid) if i not in g["summaryOf"]]
        if added:
            warn(
                f"group {gid} summary predates {len(added)} question{'' if len(added) == 1 else 's'}; refresh it with "
                f'a group op: {{"op": "group", "id": "{gid}", "summary": ...}}'
            )


def put_group(doc, g):
    capped(f"group {g['id']} title", g.get("title"), LINE_CAP)
    capped(f"group {g['id']} summary", g.get("summary"), TEXT_CAP)
    cur = find_group(doc, g["id"])
    if cur is None:
        cur = {"id": g["id"]}
        doc["groups"].append(cur)
    cur.update({k: v for k, v in g.items() if v is not None})
    if g.get("summary") is not None:
        record_summary_of(doc, g["id"])
    if not cur.get("title"):
        sys.exit(f"a new group needs a title: {g['id']}")
    known = {x["id"] for x in doc["groups"]}
    for ref in cur.get("dependsOn") or []:
        if ref not in known:
            sys.exit(f"unknown group in {g['id']} dependsOn: {ref}")


META_KEYS = ("title", "eyebrow", "stages", "next", "repo", "commit")
ROUND_KINDS = ("sweep",)


def set_meta(doc, m):
    if not isinstance(m, dict):
        sys.exit("refused: meta is an object")
    extra = sorted(set(m) - set(META_KEYS))
    if extra:
        sys.exit(f"refused: unknown meta keys {extra} (known: {', '.join(META_KEYS)})")
    commit = m.get("commit")
    if commit and not (isinstance(commit, str) and COMMIT_SHA.fullmatch(commit)):
        sys.exit(
            f"refused: meta.commit is a full 40-character commit SHA or empty, got {commit!r}"
        )
    doc["meta"].update(m)


def newest_stage(doc):
    return (doc["questions"][-1] if doc["questions"] else {}).get("stage", "interview")


def stage_round(doc, stage):
    return max(
        [x.get("round", 1) for x in doc["questions"] if x.get("stage") == stage] or [1]
    )


def stamp_meta(doc):
    doc["meta"]["setInRound"] = newest_round(doc)


def warn_stale_meta(doc, before):
    now_round = newest_round(doc)
    stamp = doc["meta"].get("setInRound", 0)
    if before and now_round > before and stamp < now_round:
        warn(
            f"meta was last set in round {stamp}, but this adds round {now_round}; the header "
            "(eyebrow) and next still describe the older round; refresh them with "
            "a meta op (apply) or add-round meta"
        )


def op_meta(d, doc, a):
    set_meta(doc, a.set)
    stamp_meta(doc)
    return [], f"meta set {', '.join(sorted(a.set))}"


def op_set_style(d, doc, a):
    doc["meta"]["style"] = a.style
    return [], f"style {a.style}"


def op_add(d, doc, a):
    doc.pop("finished", None)
    before = newest_round(doc)
    touched, notes = add_question(doc, a.question, a.repoint)
    check_depends(d, doc, [a.question])
    warn_stage(doc, [a.question])
    warn_stale_meta(doc, before)
    warn_stale_summaries(doc, [a.question])
    check_primaries(doc)
    return touched, "; ".join([f"added {a.question['id']}", *notes])


def op_propose(d, doc, a):
    """Add a question the user approves before it is asked: `id`, `title`, `short`, optional
    `group` and `fromSeq` (the Ask it answers). It carries no recommendation, alternatives or
    commitments, and `proposed` makes the server derive it `proposed`, so the page offers only
    Accept, Edit and Not this, and the exports leave it out until the user accepts or edits it."""
    q = {
        "id": a.id,
        "short": a.short,
        "title": a.title,
        "checkedAgainst": [c["id"] for c in doc.get("constraints") or []],
    }
    for req, gloss in REQUIRED_FIELDS:
        if not q.get(req):
            sys.exit(f"refused: propose {a.id or 'a question'} missing {req} ({gloss})")
    checked_short(a.id, a.short)
    capped(f"{a.id} title", a.title, LINE_CAP)
    if any(x.get("id") == a.id for x in doc["questions"]):
        sys.exit(f"duplicate id: {a.id} (refused; nothing was written)")
    if a.group is not None:
        if a.group not in {g["id"] for g in doc["groups"]}:
            sys.exit(f"unknown group in {a.id}: {a.group} (add it with a group op)")
        q["group"] = a.group
    if a.fromSeq is not None:
        events = load_json(d / "responses.json", EMPTY_RESPONSES).get("events", [])
        if not any(
            e.get("seq") == a.fromSeq and e.get("kind") == "ask" for e in events
        ):
            sys.exit(f"refused: propose {a.id} fromSeq {a.fromSeq} names no ask event")
    q["stage"] = newest_stage(doc)
    q["round"] = stage_round(doc, q["stage"])
    at = now()
    q["proposed"] = {"at": at, **({} if a.fromSeq is None else {"fromSeq": a.fromSeq})}
    asked = "" if a.fromSeq is None else f" from your ask (#{a.fromSeq})"
    q["history"] = [
        {"at": at, "by": "claude", "kind": "propose", "text": f"Proposed{asked}."}
    ]
    doc.pop("finished", None)
    doc["questions"].append(q)
    return [q], f"proposed {a.id}"


def require_accepted(d, q, what):
    answer = proposal_answer(
        q, load_json(d / "responses.json", EMPTY_RESPONSES).get("events")
    )
    if answer in ("pending", "decline"):
        sys.exit(
            f"refused: {q['id']} is a proposal the user "
            f"{'declined' if answer == 'decline' else 'has not accepted yet'}; {what} waits "
            "on their Accept or Edit"
        )


def require_on_path(doc, q):
    """Refuse an answer on a question off the path, as the server's check_retired answers 409:
    superseded, naming the end of its supersededBy chain (chain_end), wins over archived."""
    if q.get("supersededBy"):
        qs = {x["id"]: x for x in doc["questions"]}
        sys.exit(f"refused: {q['id']} is superseded; answer {chain_end(qs, q)} instead")
    if q.get("archived"):
        sys.exit(f"refused: {q['id']} is archived")


def checked_round_restate(restate):
    if not isinstance(restate, dict):
        sys.exit(
            "refused: a round with questions needs a restate: "
            '{"text": "<=3 sentences: what is decided, which branches are open, what this '
            'round turns on", "decided": [ids], "open": [ids]} (G7)'
        )
    extra = sorted(set(restate) - {"text", "decided", "open"})
    if extra:
        sys.exit(f"refused: unknown restate keys {extra} (known: text, decided, open)")
    text = restate.get("text")
    if not isinstance(text, str) or not text.strip():
        sys.exit("refused: restate needs a non-empty text (G7)")
    text = capped("restate text", text.strip(), TEXT_CAP)
    n = sentence_count(text)
    if n > RESTATE_SENTENCES:
        sys.exit(
            f"refused: restate text has {n} sentences; the limit is {RESTATE_SENTENCES} (G7)"
        )
    out = {"text": text}
    for key in ("decided", "open"):
        ids = restate.get(key)
        if not isinstance(ids, list) or not all(isinstance(i, str) and i for i in ids):
            sys.exit(f"refused: restate {key} is a list of question ids (G7)")
        out[key] = list(dict.fromkeys(ids))
    return out


def round_kind(meta, questions):
    if not isinstance(meta, dict) or "kind" not in meta:
        return meta, None
    kind = meta["kind"]
    if kind not in ROUND_KINDS:
        sys.exit(
            f"refused: meta.kind {kind!r} is not a round kind (known: {', '.join(ROUND_KINDS)})"
        )
    if not questions:
        sys.exit("refused: meta.kind marks a round with questions; this one adds none")
    rest = {k: v for k, v in meta.items() if k != "kind"}
    return rest or None, kind


def store_round_restate(doc, qs, restate, kind=None):
    known = {q["id"] for q in doc["questions"]}
    for key in ("decided", "open"):
        unknown = [i for i in restate[key] if i not in known]
        if unknown:
            sys.exit(
                f"refused: restate {key} names unknown questions: {', '.join(unknown)}"
            )
    first = qs[0]
    entry = {
        "round": first.get("round", 1),
        "stage": first.get("stage", "interview"),
        "at": now(),
        "restate": restate,
    }
    slot = (entry["round"], entry["stage"])
    old = [
        r for r in doc.get("rounds") or [] if (r.get("round"), r.get("stage")) == slot
    ]
    kind = kind or next((r["kind"] for r in old if r.get("kind")), None)
    if kind:
        entry["kind"] = kind
    rounds = [r for r in doc.get("rounds") or [] if r not in old]
    doc["rounds"] = [*rounds, entry]


def op_add_round(d, doc, a):
    """{"meta": {...}, "groups": [...], "questions": [...], "visuals": [...], "restate": {...}}: meta, groups, then questions in file order; a round with questions needs its restate. `meta.kind` ("sweep") is stored on the round, not merged into meta."""
    restate = checked_round_restate(a.restate) if a.questions else None
    doc.pop("finished", None)
    before = newest_round(doc)
    meta, kind = round_kind(a.meta, a.questions)
    if meta is not None:
        old = doc["meta"].get("title")
        if "title" in meta and old and meta["title"] != old and not a.replaceTitle:
            warn(
                f"meta.title {meta['title']!r} differs from the interview title {old!r}; "
                "kept the existing title (pass --replace-title to replace it)"
            )
            meta = {k: v for k, v in meta.items() if k != "title"}
        set_meta(doc, meta)
    for g in a.groups or []:
        if not g.get("id"):
            sys.exit("a group needs an id")
        put_group(doc, g)
    touched, notes = [], []
    earlier = {x["id"] for x in doc["questions"]}
    for q in a.questions or []:
        if a.round is not None:
            q.setdefault("round", a.round)
        t, n = add_question(doc, q, a.repoint, before, earlier)
        touched += t
        notes += n
    check_depends(d, doc, a.questions or [])
    for g in a.groups or []:
        if g.get("summary") is not None:
            record_summary_of(doc, g["id"])
    if restate:
        store_round_restate(doc, a.questions, restate, kind)
        a.needsAnswer = True
    warn_stale_summaries(doc, a.questions or [])
    warn_stage(doc, a.questions or [])
    if meta is not None:
        stamp_meta(doc)
    warn_stale_meta(doc, before)
    known = {v.get("id") for v in doc["visuals"]}
    for v in a.visuals or []:
        if not v.get("id"):
            sys.exit("a visual needs an id")
        if v["id"] in known:
            sys.exit(
                f"refused: visual {v['id']} already exists; replace-visual swaps in a new version"
            )
        doc["visuals"].append(v)
        known.add(v["id"])
    check_primaries(doc)
    ids = ", ".join(q["id"] for q in a.questions or [])
    if not ids:
        return (
            touched,
            f"added {len(a.groups or [])} groups, {len(a.visuals or [])} visuals",
        )
    if getattr(a, "check", False):
        head = (f"round {a.round} " if a.round else "") + f"would add {ids}"
    else:
        head = (f"round {a.round} added: " if a.round else "added ") + ids
    return touched, "; ".join([head, *notes])


def warn_stage(doc, qs):
    labels = doc["meta"].get("stages") or {}
    for st in dict.fromkeys(q.get("stage") for q in qs):
        if st and st not in labels and st != "interview":
            warn(
                f"stage {st!r} has no meta.stages label, so the page splits its tag into words; "
                f'label it with a meta op: {{"stages": {{"{st}": "..."}}}}'
            )


def check_primaries(doc):
    seen = {}
    inline = [
        (f"question:{q['id']}", v)
        for q in doc["questions"]
        for v in q.get("visuals") or []
        if isinstance(v, dict)
    ]
    for scope, v in [(v.get("scope"), v) for v in doc["visuals"]] + inline:
        if v.get("primary") and not v.get("archived"):
            key = (scope, v.get("group"))
            if key in seen:
                sys.exit(
                    f"refused: visuals {seen[key]} and {v['id']} are both primary "
                    f"in group {key[1]!r} of scope {key[0]!r}"
                )
            seen[key] = v["id"]


def find_visual(doc, vid):
    for v in doc["visuals"]:
        if v.get("id") == vid:
            return v
    sys.exit(f"unknown visual: {vid}")


def op_replace_visual(d, doc, a):
    """Swap in a full visual object for the top-level visual with the same id."""
    v = a.visual
    if not isinstance(v, dict) or not v.get("id"):
        sys.exit("refused: replace-visual needs a visual object with an id")
    doc["visuals"][doc["visuals"].index(find_visual(doc, v["id"]))] = v
    check_primaries(doc)
    return [], f"replaced visual {v['id']}"


def op_archive_visual(d, doc, a):
    """Mark visuals archived with a reason; they stay in questions.json and the page hides them."""
    if not (a.why or "").strip():
        sys.exit("archive-visual needs a why")
    capped("archive-visual why", a.why, LINE_CAP)
    vs = [find_visual(doc, vid) for vid in a.ids]
    at = now()
    for v in vs:
        v["archived"] = {"why": a.why, "at": at}
    return [], f"archived visuals {', '.join(a.ids)}"


def op_group(d, doc, a):
    put_group(
        doc,
        {"id": a.id, "title": a.title, "summary": a.summary, "dependsOn": a.dependsOn},
    )
    return [], f"group {a.id} saved"


def op_group_order(d, doc, a):
    """Reorder the groups to the full list of their ids; the rail lists groups in this order."""
    ids, known = list(a.ids or []), [g["id"] for g in doc["groups"]]
    repeated = sorted({i for i in ids if ids.count(i) > 1})
    unknown = [i for i in ids if i not in known]
    missing = [i for i in known if i not in ids]
    if repeated or unknown or missing:
        sys.exit(
            "refused: group-order takes every group id once; "
            + "; ".join(
                f"{label}: {', '.join(v)}"
                for label, v in (
                    ("repeated", repeated),
                    ("unknown", unknown),
                    ("missing", missing),
                )
                if v
            )
        )
    doc["groups"].sort(key=lambda g: ids.index(g["id"]))
    return [], f"group order {', '.join(ids)}"


def set_resolution(d, q, text):
    text = " ".join(text.split())
    if not text:
        sys.exit("refused: a reply `resolution` needs text")
    snapshot = load_json(d / "responses.json", EMPTY_RESPONSES)
    own = exporters.latest_decision(q, snapshot.get("responses", {}))
    if not own or own.get("decision") != "own":
        sys.exit(f"refused: {q['id']} has no counted own answer to resolve")
    q["resolution"] = {
        "text": text,
        "at": now(),
        **({"seq": own["seq"]} if "seq" in own else {}),
        "decidedAt": own["updatedAt"],
    }


def op_reply(d, doc, a):
    q = find(doc, a.id)
    for field, val, cap in (
        ("text", a.text, TEXT_CAP),
        ("rec", a.rec, LINE_CAP),
        ("why", a.why, TEXT_CAP),
        ("resolution", a.resolution, LINE_CAP),
    ):
        capped(f"reply {field}", val, cap)
    if a.resolution is not None:
        if a.rec:
            sys.exit(
                "refused: reply takes `rec` or `resolution`, not both (a revised "
                "recommendation sets the own answer aside)"
            )
        set_resolution(d, q, a.resolution)
    if not a.rec and a.resolution is None:
        latest = exporters.latest_decision(
            q, load_json(d / "responses.json", EMPTY_RESPONSES).get("responses", {})
        )
        if latest and latest.get("decision") == "own":
            print(
                f"hint: {a.id} is answered with the user's own text and this reply sets no "
                "recommendation, so the card still shows the old one; use revise, or "
                "wait --by user to show that Claude waits on the user's pick",
                file=sys.stderr,
            )
    line = {
        "at": now(),
        "by": "claude",
        "kind": a.kind or "reply",
        "text": a.text or "",
    }
    if a.seq is not None:
        line["replyTo"] = a.seq
    if (a.alt is not None or a.keepAlternatives) and not a.rec:
        sys.exit(
            f"refused: reply on {a.id} takes alternatives or keepAlternatives only with "
            "rec; use a revise op with `alternatives`"
        )
    if a.rec:
        require_accepted(d, q, "a recommendation")
        affects = parse_affects(a.affects)
        require_affects(a.id, affects)
        require_alt_review(a.id, a.alt, a.keepAlternatives)
        alts = None if a.alt is None else checked_alts(q, a.alt)
        check_rec_alts(
            a.id,
            a.rec,
            q.get("alternatives") if alts is None else alts,
            "pass revised `alternatives` in the same op",
        )
        snapshot = guard_revision(d, doc, a.id, a.seq, a.force)
        revise_recommendation(snapshot, doc, q, a.rec, a.why)
        q["contentRev"] = (q.get("contentRev") or 0) + 1
        if alts is not None:
            q["alternatives"] = alts
        kept = "kept" if alts is None else "rewritten"
        line["text"] = (
            (a.text + " " if a.text else "")
            + "Revised recommendation: "
            + a.rec
            + f" (alternatives {kept})"
        )
        line["alternatives"] = kept
        line["affects"] = affects
        line["pageSeq"] = snapshot.get("seq", 0)
        line["rev"] = doc["rev"] + 1
    if a.handled:
        doc["handledSeq"] = max(doc.get("handledSeq") or 0, a.handled)
    mark_handled(doc, [a.seq])
    q.setdefault("history", []).append(line)
    q.pop("claudeRevising", None)
    return [q], f"replied on {a.id}"


def checked_depends(doc, qid, deps):
    deps = list(dict.fromkeys([] if deps == ["none"] else deps))
    by_id = {x["id"]: x for x in doc["questions"]}
    unknown = [p for p in deps if p not in by_id]
    if unknown:
        sys.exit(f"unknown reference in {qid}: {', '.join(unknown)}")
    if qid in deps:
        sys.exit(f"refused: {qid} cannot depend on itself")
    for p in deps:
        seen, todo = set(), [p]
        while todo:
            x = todo.pop()
            if x == qid:
                sys.exit(
                    f"refused: {p} already depends on {qid}, so {qid} cannot depend on {p}"
                )
            if x not in seen:
                seen.add(x)
                todo += by_id.get(x, {}).get("dependsOn") or []
    return deps


REVISED_WORDS = {"checkedAgainst": "constraints checked"}


def op_revise(d, doc, a):
    q = find(doc, a.id)
    for field, val, cap in (
        ("title", a.title, LINE_CAP),
        ("rec", a.rec, LINE_CAP),
        ("context", a.context, CONTEXT_CAP),
        ("facts", a.facts, TEXT_CAP),
        ("basis", a.basis, TEXT_CAP),
        ("why", a.why, TEXT_CAP),
        ("text", a.text, TEXT_CAP),
    ):
        capped(f"revise {field}", val, cap)
    if a.short is not None and a.short != q.get("short"):
        checked_short(a.id, a.short)
    commits = a.commit
    if commits is not None:
        for i, c in enumerate(commits, 1):
            capped(f"revise commitment {i}", c, LINE_CAP)
    affects = parse_affects(a.affects)
    if a.rec is not None or a.alt is not None or commits is not None:
        require_accepted(d, q, "a recommendation, alternatives or commitments")
    if a.rec is not None:
        require_affects(a.id, affects)
        require_alt_review(a.id, a.alt, a.keepAlternatives)
    elif a.keepAlternatives:
        sys.exit(f"refused: {a.id} keepAlternatives goes with a rec change")
    deps = None if a.dependsOn is None else checked_depends(doc, a.id, a.dependsOn)
    if a.group is not None and a.group not in {g["id"] for g in doc["groups"]}:
        sys.exit(f"refused: unknown group {a.group!r} for {a.id}")
    alts = None if a.alt is None else checked_alts(q, a.alt)
    if a.rec is not None or alts is not None:
        check_rec_alts(
            a.id,
            q.get("recommendation") if a.rec is None else a.rec,
            q.get("alternatives") if alts is None else alts,
            "pass revised `alternatives` in the same revise op",
        )
    snapshot = guard_revision(d, doc, a.id, a.seq, a.force)
    warn_branch_source_links(a.id, a.facts)
    warn_branch_source_links(a.id, a.context, "context")
    warn_unreferenced_facts(a.id, a.facts)
    warn_unreferenced_facts(a.id, a.context, "context")
    changed = []
    for field, val in (
        ("title", a.title),
        ("short", a.short),
        ("context", a.context),
        ("facts", a.facts),
        ("basis", a.basis),
    ):
        if val is not None:
            q[field] = val
            changed.append(field)
    if a.rec is not None:
        revise_recommendation(snapshot, doc, q, a.rec, a.why)
        changed.append("recommendation")
        warn_rec_asks(a.id, a.rec)
    if alts is not None:
        q["alternatives"] = alts
        changed.append("alternatives")
    if a.checkedAgainst is not None:
        listed = checked_list(doc, a.checkedAgainst)
        if listed != q.get("checkedAgainst"):
            q["checkedAgainst"] = listed
            changed.append("checkedAgainst")
    if commits is not None and commits != (q.get("commits") or []):
        q["commits"] = commits
        q.pop("commitsConfirmed", None)
        q["commitsSinceSeq"] = load_json(d / "responses.json", EMPTY_RESPONSES).get(
            "seq", 0
        )
        changed.append("commitments")
    if a.rec is not None or commits is not None:
        warn_rec_visual(doc, q, q.get("recommendation"), q.get("commits"))
    moved = None
    if deps is not None and deps != (q.get("dependsOn") or []):
        moved = f"{', '.join(q.get('dependsOn') or []) or 'none'} -> {', '.join(deps) or 'none'}"
        if deps:
            q["dependsOn"] = deps
        else:
            q.pop("dependsOn")
    regroup = None
    if a.group is not None and a.group != q.get("group"):
        regroup = f"{q.get('group') or 'none'} -> {a.group}"
        old, q["group"] = q.get("group"), a.group
        for gid in (old, a.group):
            g = find_group(doc, gid)
            if g and "summaryOf" in g and g["summaryOf"] != group_members(doc, gid):
                warn(
                    f"group {gid} summary predates moving {a.id}; refresh it with "
                    f'a group op: {{"op": "group", "id": "{gid}", "summary": ...}}'
                )
    if not changed and not moved and not regroup:
        sys.exit("nothing to revise")
    lines = []
    if changed:
        q["contentRev"] = (q.get("contentRev") or 0) + 1
        kept = a.rec is not None and alts is None
        line = {
            "at": now(),
            "by": "claude",
            "kind": "revise",
            "text": a.text
            or "Revised "
            + ", ".join(REVISED_WORDS.get(f, f) for f in changed)
            + (" (alternatives kept)." if kept else "."),
            "changed": list(changed),
        }
        if affects is not None:
            line["affects"] = affects
        if a.rec is not None:
            line["alternatives"] = "kept" if kept else "rewritten"
            line["pageSeq"] = snapshot.get("seq", 0)
        lines.append(line)
    if moved:
        lines.append(
            {
                "at": now(),
                "by": "claude",
                "kind": "depends",
                "text": f"Dependencies: {moved}.",
            }
        )
        changed.append(f"dependencies ({moved})")
    if regroup:
        lines.append(
            {"at": now(), "by": "claude", "kind": "group", "text": f"Group: {regroup}."}
        )
        changed.append(f"group ({regroup})")
    for line in lines:
        line.update(reviewSeq=snapshot.get("seq", 0), rev=doc["rev"] + 1)
    if a.seq is not None:
        lines[0]["replyTo"] = a.seq
    q.setdefault("history", []).extend(lines)
    q.pop("claudeRevising", None)
    mark_handled(doc, [a.seq])
    return [q], f"revised {a.id}: {', '.join(changed)}"


def op_handle(d, doc, a):
    mark_handled(doc, a.seq)
    return [], f"handled {', '.join(map(str, a.seq))}; handledSeq {doc['handledSeq']}"


def op_note_reply(d, doc, a):
    capped("note-reply text", a.text, TEXT_CAP)
    line = {"at": now(), "by": "claude", "text": a.text}
    if a.seq is not None:
        line["replyTo"] = a.seq
    if a.needsAnswer:
        line["needsAnswer"] = True
    doc.setdefault("notes", []).append(line)
    mark_handled(doc, [a.seq])
    return [], "note reply saved" if a.seq is not None else "Note posted"


def op_record_terminal(d, doc, a):
    q = find(doc, a.id)
    require_accepted(d, q, "an answer")
    require_on_path(doc, q)
    capped("record-terminal text", a.text, TEXT_CAP)
    if a.decision == "hedged":
        if not (a.text or "").strip():
            sys.exit('refused: decision "hedged" needs `text`: the condition')
        capped("record-terminal condition", a.text, LINE_CAP)
    if a.decision == "alt":
        if not a.alt:
            sys.exit('`alt` KEY required with decision "alt"')
        try:
            check_alt(q, "alt", a.alt)
        except ValueError as e:
            sys.exit(f"refused: {a.id}: {e}")
    at = now()
    q["terminal"] = {
        "decision": a.decision,
        "alt": a.alt if a.decision == "alt" else None,
        "text": a.text or "",
        "updatedAt": at,
        "rev": doc["rev"] + 1,
    }
    if q.get("setAsideRev") == doc["rev"] + 1:
        q["setAsideRev"] = doc["rev"]
    q.pop("asideRecommendation", None)
    q["contentRev"] = (q.get("contentRev") or 0) + 1
    label = {
        "accept": "Accepted",
        "alt": f"Chose ({a.alt})",
        "own": "Answered",
        "defer": "Deferred",
        "hedged": "Hedged",
    }[a.decision]
    q.setdefault("history", []).append(
        {
            "at": at,
            "by": "user-terminal",
            "kind": a.decision,
            "alt": q["terminal"]["alt"],
            "text": a.text or "",
            "summary": label,
        }
    )
    return [q], f"recorded terminal answer on {a.id}"


def op_archive(d, doc, a):
    """Record why a question left the path; the server derives its archived state. Any hold on it
    is cleared, as `wait --clear` clears one (the setAside stamps stay), so an archived question
    carries no `waiting` hold (G6)."""
    if not (a.why or "").strip():
        sys.exit("archive needs `why`")
    capped("archive why", a.why, LINE_CAP)
    qs = [find(doc, qid) for qid in a.ids]
    at = now()
    for q in qs:
        held = q.get("waiting")
        label = HOLD_LABELS.get(q.get("waitingBy"), HOLD_LABELS["claude"])
        for key in ("waiting", "waitsOn", "waitingBy", "waitingSince"):
            q.pop(key, None)
        if held:
            q.setdefault("history", []).append(
                {"at": at, "by": "claude", "text": f"No longer {label}."}
            )
        q["archived"] = {"why": a.why, "at": at}
        q.setdefault("history", []).append(
            {"at": at, "by": "claude", "kind": "archive", "text": f"Archived: {a.why}"}
        )
    return qs, f"archived {', '.join(a.ids)}"


def op_reconfirm(d, doc, a):
    """Record that upstream-changed questions stand as asked after the answers they depend on
    changed: a history line with `reviewSeq` (the page's seq now), which the server reads as
    clearing the mark, and for a constraint the question was not checked against, that constraint
    on its `checkedAgainst`. Refuses a question that is not upstream-changed."""
    why = capped("reconfirm why", (a.why or "").strip(), LINE_CAP)
    if not why:
        sys.exit("refused: reconfirm needs a why")
    ids = list(dict.fromkeys(a.ids or []))
    qs = [find(doc, qid) for qid in ids]
    r = load_json(d / "responses.json", EMPTY_RESPONSES)
    by = derive_states(doc, r)[3]
    idle = [qid for qid in ids if qid not in by]
    if idle:
        sys.exit(
            f"refused: {', '.join(idle)} not upstream-changed; nothing to reconfirm"
        )
    at = now()
    unchecked = unchecked_constraints(doc)
    for q in qs:
        if q["id"] in unchecked:
            q["checkedAgainst"] = [*q["checkedAgainst"], *unchecked[q["id"]]]
        q.setdefault("history", []).append(
            {
                "at": at,
                "by": "claude",
                "kind": "reconfirm",
                "text": f"Reconfirmed after {', '.join(by[q['id']])} changed: {why}",
                "reviewSeq": r.get("seq", 0),
                "rev": doc["rev"] + 1,
            }
        )
    return qs, f"reconfirmed {', '.join(ids)}"


def op_bump(d, doc, a):
    return ([find(doc, a.id)] if a.id else []), "bumped"


def op_set_status(d, doc, a):
    text = capped("set-status text", (a.text or "").strip(), LINE_CAP)
    if bool(text) == bool(a.clear):
        sys.exit("refused: set-status takes a non-empty text or clear, not both")
    if a.clear:
        doc.pop("status", None)
        return [], "status cleared"
    doc["status"] = {"text": text, "at": now()}
    return [], "status set"


TERM_CAP = 60
GLOSSARY_MAX = 100


def op_glossary(d, doc, a):
    """Define a coined session term (or redefine it), or remove one with clear. The page lists the
    terms in its Terms panel and shows the definition when the term appears in question text."""
    term = capped("glossary term", (a.term or "").strip(), TERM_CAP)
    if not term:
        sys.exit("refused: glossary needs a term")
    definition = capped("glossary definition", (a.definition or "").strip(), LINE_CAP)
    if bool(definition) == bool(a.clear):
        sys.exit("refused: glossary takes a non-empty definition or clear, not both")
    terms = doc.get("glossary") or []
    if a.clear:
        kept = [t for t in terms if t["term"] != term]
        if len(kept) == len(terms):
            sys.exit(f"refused: glossary has no term {term!r} to clear")
        if kept:
            doc["glossary"] = kept
        else:
            doc.pop("glossary", None)
        return [], f"term {term!r} removed"
    entry = {"term": term, "definition": definition, "at": now()}
    for i, t in enumerate(terms):
        if t["term"] == term:
            terms[i] = entry
            break
    else:
        if len(terms) >= GLOSSARY_MAX:
            sys.exit(f"refused: glossary holds at most {GLOSSARY_MAX} terms")
        terms.append(entry)
    doc["glossary"] = terms
    return [], f"term {term!r} defined"


def op_revising_by_claude(d, doc, a):
    """Declare that Claude is revising questions `ids`, with a reason, or clear the mark (on `ids`,
    else on every question). A `revise` or `reply` of a question clears its own mark. Not the
    server-derived `revising` flag, which marks the user's unhandled answer."""
    why = capped("revising-by-claude why", (a.why or "").strip(), LINE_CAP)
    if bool(why) == bool(a.clear):
        sys.exit(
            "refused: revising-by-claude takes ids with a non-empty why, or clear, not both"
        )
    ids = list(dict.fromkeys(a.ids or []))
    known = {q["id"]: q for q in doc["questions"]}
    unknown = [qid for qid in ids if qid not in known]
    if unknown:
        sys.exit(
            f"refused: unknown question ids in revising-by-claude: {', '.join(unknown)}"
        )
    if a.clear:
        pool = [known[qid] for qid in ids] if ids else doc["questions"]
        marked = [q for q in pool if q.pop("claudeRevising", None)]
        names = ", ".join(q["id"] for q in marked) or "no question"
        return marked, f"revising mark cleared on {names}"
    if not ids:
        sys.exit("refused: revising-by-claude needs ids to mark")
    at = now()
    for qid in ids:
        known[qid]["claudeRevising"] = {"why": why, "at": at}
    return (
        [known[qid] for qid in ids],
        f"{', '.join(ids)} marked as being revised: {why}",
    )


ZONE_CAP = 40


def op_context(d, doc, a):
    handoff = capped("context handoff", (a.handoff or "").strip(), LINE_CAP)
    zone = capped("context zone", (a.zone or "").strip(), ZONE_CAP)
    pct = a.percent
    if a.clear:
        if pct is not None or zone or handoff:
            sys.exit("refused: context clear takes no other field")
        doc.pop("context", None)
        doc.pop("handoff", None)
        return [], "context cleared"
    if (pct is None) != (not zone):
        sys.exit("refused: context percent and zone go together")
    if pct is None and not handoff:
        sys.exit("refused: context needs percent and zone, a handoff, or clear")
    at = now()
    if pct is not None:
        if isinstance(pct, bool) or not isinstance(pct, int) or not 0 <= pct <= 100:
            sys.exit("refused: context percent is an integer from 0 to 100")
        doc["context"] = {"percent": pct, "zone": zone, "at": at}
    if handoff:
        doc["handoff"] = {"text": handoff, "at": at}
    return [], "context set"


def op_finish(d, doc, a):
    """The closing event: the page shows it in a dismissible modal and keeps it once the server is gone."""
    done = {"at": now(), "by": "claude"}
    for key, val, cap in (
        ("brief", a.brief, LINE_CAP),
        ("next", a.next, TEXT_CAP),
        ("text", a.text, LINE_CAP),
    ):
        val = capped(f"finish {key}", (val or "").strip(), cap)
        if val:
            done[key] = val
    doc["finished"] = done
    return [], "interview finished"


HOLD_LABELS = {"claude": "pending research", "user": "needs your answer"}


def op_wait(d, doc, a):
    """Hold a question on Claude's research (by claude) or on the user's answer (by user).
    A user hold stamps setAsideAt, setAsideSeq (the page's seq then) and setAsideRev (the rev this
    write produces), which outlive the hold: decisions up to them stop counting."""
    q = find(doc, a.id)
    waits = capped("waitsOn", (a.waitsOn or "").strip(), LINE_CAP)
    if bool(waits) == bool(a.clear):
        sys.exit(
            f"refused: wait on {a.id} takes a non-empty waitsOn or clear, not both"
        )
    if a.clear and a.by:
        sys.exit(f"refused: wait on {a.id} takes no by with clear")
    if a.clear:
        label = HOLD_LABELS[q.get("waitingBy") or "claude"]
        for key in ("waiting", "waitsOn", "waitingBy", "waitingSince"):
            q.pop(key, None)
        line, msg = f"No longer {label}.", f"{a.id} no longer {label}"
    else:
        by = a.by or "claude"
        q.update(waiting=True, waitsOn=waits, waitingSince=now())
        q.pop("waitingBy", None)
        if by == "user":
            seq = load_json(d / "responses.json", EMPTY_RESPONSES).get("seq", 0)
            q.update(
                waitingBy="user",
                setAsideAt=now(),
                setAsideSeq=seq,
                setAsideRev=doc["rev"] + 1,
            )
        label = HOLD_LABELS[by]
        line, msg = (
            f"{label[0].upper()}{label[1:]}: {waits}",
            f"{a.id} {label}: {waits}",
        )
    q.setdefault("history", []).append({"at": now(), "by": "claude", "text": line})
    return [q], msg


def op_confirm_commitments(d, doc, a):
    """Record commitments the user confirmed outside the page; an index keeps its first record."""
    q = find(doc, a.id)
    reason = capped("confirm-commitments reason", (a.reason or "").strip(), LINE_CAP)
    if not reason:
        sys.exit(f"refused: confirm-commitments on {a.id} needs a reason")
    n = len(q.get("commits") or [])
    if not n:
        sys.exit(f"refused: {a.id} has no commitments to confirm")
    wanted = sorted(set(range(n) if a.indices is None else a.indices))
    bad = [i for i in wanted if not 0 <= i < n]
    if bad or not wanted:
        sys.exit(
            f"refused: {a.id} commitment indices must be 0 to {n - 1}, got {bad or '[]'}"
        )
    at = now()
    kept = {c["index"]: c for c in q.get("commitsConfirmed") or []}
    for i in wanted:
        kept.setdefault(i, {"index": i, "reason": reason, "at": at})
    q["commitsConfirmed"] = [kept[i] for i in sorted(kept)]
    what = f"{len(wanted)} commitment{'s' if len(wanted) != 1 else ''}"
    q.setdefault("history", []).append(
        {"at": at, "by": "claude", "text": f"Confirmed {what}: {reason}"}
    )
    return [q], f"confirmed {what} on {a.id}: {reason}"


RESTATE_SECTIONS = (
    "tldr",
    "problem",
    "intent",
    "goal",
    "workSize",
    "constraints",
    "decisions",
    "acceptance",
    "outOfScope",
    "deferred",
    "planningOwned",
    "adrVerdicts",
)


def restated_lines(s, key):
    text = s.get(key) if isinstance(s.get(key), str) else ""
    return [
        CRITERION_LEAD.sub("", " ".join(x.split()), count=1)
        for x in text.splitlines()
        if x.strip()
    ]


def check_restated_lines(s):
    for line in restated_lines(s, "acceptance"):
        if rec_asks_user(line) or ASKS_USER_LEAD.match(line):
            sys.exit(
                f"refused: restate acceptance line asks the user something ({line!r}); a "
                "criterion states a checkable outcome, so ask the question on the page (the "
                "coverage prompt as a note-reply with needsAnswer) and restate once it is answered"
            )
    tldr = restated_lines(s, "tldr")
    for line in tldr:
        if GATE_LABEL.match(line):
            sys.exit(
                f"refused: restate tldr line {line!r} opens with a label the --brief gate reads "
                "in the TLDR (Restatement:, Page title:); reword it"
            )
    if len(tldr) > TLDR_BULLETS:
        warn(
            f"restate tldr has {len(tldr)} lines; the Brief's TLDR holds at most {TLDR_BULLETS} "
            "scope bullets, so ask the user which items to defer"
        )


def op_restate(d, doc, a):
    """Post a new shared-understanding restatement: it joins `restatements` and is mirrored as
    `restatement`, and its rev increments so an old confirm is stale."""
    s = a.sections
    if not isinstance(s, dict):
        sys.exit("refused: restate needs a sections object")
    extra = sorted(set(s) - set(RESTATE_SECTIONS))
    if extra:
        sys.exit(
            f"refused: unknown restate sections {extra} (known: {', '.join(RESTATE_SECTIONS)})"
        )
    if not any(isinstance(v, str) and v.strip() for v in s.values()):
        sys.exit("refused: restate needs at least one non-empty section")
    for k, v in s.items():
        capped(f"restate section {k}", v if isinstance(v, str) else "", TEXT_CAP)
    check_restated_lines(s)
    kept = exporters.restatement_revs(doc)
    rev = max((r["rev"] for r in kept), default=0) + 1
    doc["restatement"] = {"rev": rev, "at": now(), "sections": dict(s)}
    doc["restatements"] = [*kept, doc["restatement"]]
    return [], "restated the shared understanding"


def op_constraint(d, doc, a):
    """Record one constraint on the page's ledger: a new `C<N>`, or the text of an existing `id`."""
    text = capped("constraint text", (a.text or "").strip(), LINE_CAP)
    if not text or "\n" in text:
        sys.exit("refused: constraint needs one line of text")
    kept = doc.get("constraints") or []
    cid = a.id
    if cid is None:
        nums = [int(c["id"][1:]) for c in kept if re.fullmatch(r"C[0-9]+", c["id"])]
        cid = f"C{max(nums, default=0) + 1}"
    elif not re.fullmatch(r"C[0-9]+", str(cid)):
        sys.exit(f"refused: constraint id {cid!r} is not C<N>")
    entry = {"id": cid, "text": text, "at": now()}
    if any(c["id"] == cid for c in kept):
        doc["constraints"] = [entry if c["id"] == cid else c for c in kept]
        return [], f"revised constraint {cid}"
    doc["constraints"] = [*kept, entry]
    return [], f"recorded constraint {cid}"


def op_activity(d, doc, a):
    text = capped("activity text", (a.text or "").strip(), LINE_CAP)
    if not text:
        sys.exit("refused: activity needs text")
    ids = [find(doc, qid)["id"] for qid in a.ids or []]
    log_activity(doc, text, ids)
    return [], "logged"


def summarize(doc, logged, asks=False):
    if not logged:
        return
    names = {name for name, _, _ in logged}
    text = "; ".join(msg for _, msg, _ in logged)
    ids = []
    for _, _, touched in logged:
        ids += [q["id"] for q in touched if q["id"] not in ids]
    log_activity(
        doc,
        text[0].upper() + text[1:],
        ids,
        notes="note-reply" in names,
        added=bool(names & {"add", "add-round"}),
        revised="revise" in names,
        waits=bool(names & {"reply", "wait"}),
        asks=asks,
        restate=doc["restatement"]["rev"] if "restate" in names else None,
        finished="finish" in names,
    )


def write_op(fn, name):
    def cmd(d, a):
        with sidecar_lock(d):
            doc = load(d)
            touched, msg = fn(d, doc, a)
            if name in LOGGED_OPS:
                summarize(doc, [(name, msg, touched)], getattr(a, "needsAnswer", False))
            save(d, doc, touched)
        print(f"{msg} (rev {doc['rev']})")

    return cmd


def op_add_linted(d, doc, a):
    result = op_add(d, doc, a)
    lint_questions(doc, [a.question])
    return result


def op_add_round_linted(d, doc, a):
    result = op_add_round(d, doc, a)
    lint_questions(doc, a.questions or [])
    return result


def cmd_add(d, a):
    q = read_input(a.file, "question file", as_json=True)
    if not isinstance(q, dict):
        sys.exit(f"refused: the question file {a.file} holds one question object")
    for field in ("id", "group", "stage", "followUpOf", "supersedes"):
        val = getattr(a, field, None)
        if val is not None:
            q[field] = val
    if a.round is not None:
        q["round"] = a.round
    if a.depends:
        q["dependsOn"] = [] if a.depends == ["none"] else a.depends
    if a.waiting:
        q["waiting"] = True
    a.question = q
    write_op(op_add_linted, "add")(d, a)


def cmd_add_round(d, a):
    spec = read_input(a.file, "round file", as_json=True)
    a.meta, a.groups, a.questions, a.visuals, a.restate = (
        spec.get("meta"),
        spec.get("groups"),
        spec.get("questions"),
        spec.get("visuals"),
        spec.get("restate"),
    )
    if a.cap is not None:
        if a.cap < 1:
            sys.exit(f"refused: --cap must be 1 or more, not {a.cap}")
        n = len(a.questions) if isinstance(a.questions, list) else 0
        if n > a.cap:
            sys.exit(
                f"refused: the round has {n} questions; the cap is {a.cap} "
                "(questions_per_round); move the rest to the next round"
            )
    if a.check:
        doc = load(d)
        touched, msg = op_add_round_linted(d, doc, a)
        prepare(doc, touched)
        print(f"check passed, nothing written: {msg}")
        return
    if a.sync_ledger:
        exporters.check_ledger(
            read_input(a.sync_ledger, "ledger", newline=""), a.sync_ledger
        )
    write_op(op_add_round_linted, "add-round")(d, a)
    if not a.sync_ledger:
        return
    try:
        notes = write_synced_ledger(d, a.sync_ledger)
    except (SystemExit, OSError) as e:
        cause = e.code if isinstance(e, SystemExit) else e
        sys.exit(
            f"{f'round {a.round}' if a.round else 'the round'} posted; register not synced "
            f"({cause}); run: round.sh --dir {shlex.quote(str(d))} sync-ledger --ledger "
            f"{shlex.quote(a.sync_ledger)}"
        )
    record_synced_ledger(d, a.sync_ledger)
    report_notes(notes, ("conflict",))


APPLY_ONLY = (
    "group",
    "reply",
    "revise",
    "note-reply",
    "record-terminal",
    "archive",
    "reconfirm",
)

OP_ARGS = {
    "reply": (
        op_reply,
        {
            "id": None,
            "text": "",
            "seq": None,
            "kind": None,
            "rec": None,
            "why": None,
            "resolution": None,
            "affects": None,
            "alternatives": None,
            "keepAlternatives": False,
            "handled": None,
            "force": False,
        },
    ),
    "revise": (
        op_revise,
        {
            "id": None,
            "title": None,
            "short": None,
            "context": None,
            "facts": None,
            "basis": None,
            "rec": None,
            "why": None,
            "text": None,
            "alternatives": None,
            "commits": None,
            "checkedAgainst": None,
            "dependsOn": None,
            "group": None,
            "seq": None,
            "affects": None,
            "keepAlternatives": False,
            "force": False,
        },
    ),
    "add": (op_add, {"question": None, "repoint": False}),
    "propose": (
        op_propose,
        {"id": None, "title": None, "short": None, "group": None, "fromSeq": None},
    ),
    "add-round": (
        op_add_round,
        {
            "round": None,
            "meta": None,
            "groups": None,
            "questions": None,
            "visuals": None,
            "restate": None,
            "needsAnswer": False,
            "repoint": False,
            "replaceTitle": False,
        },
    ),
    "group": (
        op_group,
        {"id": None, "title": None, "summary": None, "dependsOn": None},
    ),
    "group-order": (op_group_order, {"ids": None}),
    "meta": (op_meta, {"set": None}),
    "set-style": (op_set_style, {"style": None}),
    "note-reply": (op_note_reply, {"seq": None, "text": None, "needsAnswer": False}),
    "handle": (op_handle, {"seqs": None}),
    "archive": (op_archive, {"ids": None, "why": None}),
    "reconfirm": (op_reconfirm, {"ids": None, "why": None}),
    "replace-visual": (op_replace_visual, {"visual": None}),
    "archive-visual": (op_archive_visual, {"ids": None, "why": None}),
    "record-terminal": (
        op_record_terminal,
        {"id": None, "decision": None, "alt": None, "text": None},
    ),
    "set-status": (op_set_status, {"text": None, "clear": False}),
    "glossary": (op_glossary, {"term": None, "definition": None, "clear": False}),
    "revising-by-claude": (
        op_revising_by_claude,
        {"ids": None, "why": None, "clear": False},
    ),
    "context": (
        op_context,
        {"percent": None, "zone": None, "handoff": None, "clear": False},
    ),
    "finish": (op_finish, {"brief": None, "next": None, "text": None}),
    "wait": (op_wait, {"id": None, "waitsOn": None, "by": None, "clear": False}),
    "activity": (op_activity, {"text": None, "ids": None}),
    "confirm-commitments": (
        op_confirm_commitments,
        {"id": None, "indices": None, "reason": None},
    ),
    "restate": (op_restate, {"sections": None}),
    "constraint": (op_constraint, {"id": None, "text": None}),
}


def cmd_apply(d, a):
    """Every op against one loaded document, one validated write; any refusal writes nothing.

    Under the lock the ops file is renamed to a claimed name before it is read, so overlapping wakes
    apply one batch once and a batch written meanwhile waits for the next run; a refusal restores it.
    """
    src = Path(a.file)
    claimed = src.with_name(src.name + ".applying")
    with sidecar_lock(d):
        if claimed.exists() and src.exists():
            sys.exit(
                f"refused: {claimed} holds a batch an earlier apply did not finish; "
                f"merge it into {a.file} or delete it, then re-run"
            )
        if claimed.exists():
            os.replace(claimed, src)
        if not src.exists():
            print(f"nothing to apply: no {a.file}")
            return
        os.replace(src, claimed)
        try:
            doc, lines = apply_ops_file(d, a.file, claimed)
        except BaseException:
            if not src.exists():
                os.replace(claimed, src)
            raise
        claimed.unlink(missing_ok=True)
    for line in lines:
        print(line)
    print(f"applied {len(lines)} ops (rev {doc['rev']})")
    if not bridge.watcher_lease(d, NAME):
        r = load_json(d / "responses.json", EMPTY_RESPONSES)
        print(
            f"no watcher armed; {len(unhandled_events(doc, r))} unhandled events",
            file=sys.stderr,
        )


def apply_ops_file(d, name, claimed):
    try:
        spec = json.loads(claimed.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        sys.exit(f"refused: cannot read ops file {name}: {e}")
    ops_schema = schema.load("ops")
    if (
        not isinstance(spec, dict)
        or not isinstance(spec.get("ops"), list)
        or not spec["ops"]
    ):
        sys.exit('refused: an ops file is {"ops": [...]} with at least one op')
    if set(spec) != {"ops"}:
        sys.exit(
            f"refused: unexpected keys in the ops file: {sorted(set(spec) - {'ops'})}"
        )
    for i, op in enumerate(spec["ops"]):
        op_name = op.get("op") if isinstance(op, dict) else None
        if op_name not in OP_ARGS:
            sys.exit(
                f"refused: $.ops[{i}]: unknown op {op_name!r} (known: {', '.join(OP_ARGS)})"
            )
        err = schema.first_error(
            op, ops_schema["$defs"][op_name], f"$.ops[{i}]", ops_schema
        )
        if err:
            sys.exit(f"refused: {err}")
    doc = load(d)
    touched, lines, added, logged, asks = [], [], [], [], False
    for op in spec["ops"]:
        fn, defaults = OP_ARGS[op["op"]]
        args = argparse.Namespace(
            **{**defaults, **{k: v for k, v in op.items() if k != "op"}}
        )
        if op["op"] in ("reply", "revise"):
            args.alt = args.alternatives
        if op["op"] == "revise":
            args.commit = args.commits
        if op["op"] == "handle":
            args.seq = args.seqs
        t, msg = fn(d, doc, args)
        touched += [q for q in t if q not in touched]
        if op["op"] == "add":
            added.append(args.question)
        elif op["op"] == "add-round":
            added += args.questions or []
        lines.append(f"{op['op']}: {msg}")
        if op["op"] in LOGGED_OPS:
            logged.append((op["op"], msg, t))
        asks = asks or (op["op"] in ("note-reply", "add-round") and args.needsAnswer)
    summarize(doc, logged, asks)
    lint_questions(doc, added)
    for op in spec["ops"]:
        if op["op"] not in ("add", "add-round", "meta"):
            warn_bare_issue_refs(doc, f"{op['op']} op", op)
    save(d, doc, touched)
    return doc, lines


def add_dir(s):
    s.add_argument(
        "--dir",
        default=argparse.SUPPRESS,
        help="data dir (same as the top-level --dir)",
    )


def add_json(s):
    s.add_argument(
        "--json",
        action="store_true",
        help="print one JSON object instead of the text lines (shape in the module help)",
    )


EXAMPLES = """examples:
  round.sh --dir .planning/interview ensure-running --open
  round.sh --dir .planning/interview status
  round.sh --dir .planning/interview status --json
  round.sh --dir .planning/interview add-round --file round2.json --round 2
  round.sh --dir .planning/interview apply --file ops.json
  round.sh --dir .planning/interview validate
  round.sh stop --dir .planning/interview
"""


class Parser(argparse.ArgumentParser):
    """argparse exits 2 on a usage error, the code a missing prerequisite takes here, so a usage
    error exits as a refusal instead. Subparsers take this class too."""

    def error(self, message):
        self.print_usage(sys.stderr)
        self.exit(EXIT_REFUSED, f"{self.prog}: error: {message}\n")


def main(argv=None):
    p = Parser(
        description=__doc__,
        epilog=EXAMPLES,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p.add_argument("--dir", help="data dir holding questions.json (required)")
    sub = p.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("add", help="add a question from a JSON file")
    s.add_argument(
        "--file",
        required=True,
        help="question JSON, the only source of its text; the flags below override its fields",
    )
    for f in ("id", "group", "stage"):
        s.add_argument("--" + f)
    s.add_argument("--round", type=int)
    s.add_argument(
        "--depends",
        action="append",
        help="question id, repeatable; `--depends none` alone: depends on nothing",
    )
    s.add_argument("--follow-up-of", dest="followUpOf")
    s.add_argument("--supersedes")
    s.add_argument(
        "--repoint",
        action="store_true",
        help="with --supersedes: move every live question that depends on the superseded one to this one",
    )
    s.add_argument("--waiting", action="store_true")
    s.set_defaults(fn=cmd_add)

    s = sub.add_parser(
        "add-round", help="groups, questions and visuals from one JSON file, one write"
    )
    s.add_argument(
        "--file",
        required=True,
        help='{"meta": {...}, "groups": [...], "questions": [...], "visuals": [...]}',
    )
    s.add_argument("--round", type=int, help="round for questions that do not set one")
    s.add_argument(
        "--cap",
        type=int,
        help="refuse a round with more questions than this (the resolved questions_per_round)",
    )
    s.add_argument(
        "--replace-title",
        dest="replaceTitle",
        action="store_true",
        help="let the file's meta.title replace the interview title (otherwise it is kept)",
    )
    s.add_argument(
        "--repoint",
        action="store_true",
        help="for a question that supersedes another: move the live questions that depend on the superseded one to it",
    )
    x = s.add_mutually_exclusive_group()
    x.add_argument(
        "--check",
        action="store_true",
        help="run every refusal and warning on the round and write nothing",
    )
    x.add_argument(
        "--sync-ledger",
        dest="sync_ledger",
        metavar="LEDGER",
        help="after the write, run sync-ledger on LEDGER, so the round step is one command",
    )
    s.set_defaults(fn=cmd_add_round)

    s = sub.add_parser(
        "group-order", help="reorder the groups: every group id once, in the new order"
    )
    s.add_argument("ids", nargs="+", metavar="id")
    s.set_defaults(fn=write_op(op_group_order, "group-order"))

    s = sub.add_parser("handle", help="mark page events handled with no reply")
    s.add_argument("--seq", type=int, nargs="+", required=True)
    s.set_defaults(fn=write_op(op_handle, "handle"))

    for name in APPLY_ONLY:
        s = sub.add_parser(
            name, help=f"removed: write a {name} op to an ops file and run apply"
        )
        s.set_defaults(fn=None)

    s = sub.add_parser(
        "apply",
        help="run a list of ops from one JSON file, one write",
        description="Run a list of ops from one JSON file, as one atomic write.\n\n"
        f"op names: {', '.join(OP_ARGS)}",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    s.add_argument("--file", required=True, help='{"ops": [{"op": "reply", ...}, ...]}')
    s.set_defaults(fn=cmd_apply)

    s = sub.add_parser("status", help="open and answered per group")
    s.add_argument(
        "--latency",
        action="store_true",
        help="p50/p95 save-to-delivered and save-to-reply",
    )
    add_json(s)
    s.set_defaults(fn=cmd_status)

    s = sub.add_parser("bump", help="bump rev")
    s.add_argument("--id")
    s.set_defaults(fn=write_op(op_bump, "bump"))

    s = sub.add_parser("validate", help="check both files against the shipped schemas")
    add_json(s)
    s.set_defaults(fn=cmd_validate)

    s = sub.add_parser("export-brief", help="write the brief export")
    dest = s.add_mutually_exclusive_group(required=True)
    dest.add_argument("--out", help="output file")
    dest.add_argument(
        "--into",
        metavar="PLAN",
        help="replace this PLAN.md's `## Brief` section in place, up to the next `#` or `##` "
        "heading, and leave every other byte as it was, text above the section's first "
        "subheading included; a missing file gets the whole export",
    )
    s.add_argument(
        "--ledger",
        help="number the questions as this ledger's register does and carry the deferred and "
        "blocked rows only the ledger has",
    )
    s.set_defaults(fn=cmd_export, what="brief")

    s = sub.add_parser("export-report", help="write the report export")
    s.add_argument("--out", required=True, help="output file")
    s.set_defaults(fn=cmd_export, what="report")

    s = sub.add_parser("export-ledger", help="write the ledger export")
    s.add_argument("--out", help="output file")
    s.add_argument(
        "--ledger",
        help="merge into this ledger's register: keep its ledger-only rows, titles and round "
        "labels, and keep (and print) a row it settled that the page shows otherwise with no "
        "decision of its own",
    )
    s.add_argument(
        "--diff",
        metavar="LEDGER",
        help="print each row and column the merge would change in LEDGER, plus status "
        "conflicts and the text it keeps, and write nothing; exit 6 on any change or conflict",
    )
    s.add_argument(
        "--recap",
        action="store_true",
        help="write the confirmation gate's recap instead of the ledger. With a data dir (page "
        "lane): one line per live question, withdrawn rows collapsed into one line, long answers "
        "cut to fit the restate cap. Without one (terminal lane, --ledger alone): Needs your eye, "
        "Decided (one line per answered row, by topic, and one count line each for "
        "self-answered facts and agent-decided rows), Deferred, Changed after you first saw it, "
        "and Terms and ADRs, never cut. Exit 1 when the recap exceeds the restate cap. With --ledger it saves its rows "
        "beside the ledger (<ledger stem>.last-recap.json); a refused recap saves nothing",
    )
    s.add_argument(
        "--changed",
        action="store_true",
        help="with --recap, --ledger and a data dir: list only the rows changed since the last "
        "recap saved beside the ledger, plus one count per status for the rest; every row when "
        "none is saved (the terminal lane always compares against its first saved recap)",
    )
    s.set_defaults(fn=cmd_export_ledger)

    s = sub.add_parser(
        "ledger-check",
        help="compare the page with its ledger as export-ledger --diff does, record the result "
        "for the page header, and log the rows that disagree; exit 6 when any does",
    )
    s.add_argument(
        "--ledger",
        help="the ledger to compare with (default: the one sync-ledger last wrote, else the one "
        "import-ledger seeded the page from)",
    )
    s.set_defaults(fn=cmd_ledger_check)

    s = sub.add_parser(
        "next-id",
        help="print the next question ids, one per line: the highest id the ledger (and the data "
        "dir, when --dir is given) holds plus 1; never a reused or gap-filling id",
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument(
        "--count", type=int, default=1, help="how many ids to print (default 1)"
    )
    s.add_argument(
        "--round",
        type=int,
        help="also print the round's Scope check: line after the ids, as scope-check does "
        "with the --count new rows counted in",
    )
    s.set_defaults(fn=cmd_next_id)

    s = sub.add_parser(
        "show",
        help="print a saved round file at a detail level, its held-back block as the Next "
        "round and Later: lines; full keeps every other line (no data dir needed)",
    )
    s.add_argument(
        "--level",
        required=True,
        type=level_arg,
        choices=LEVELS,
        help="detail level (minimal reads as lightning)",
    )
    s.add_argument(
        "--links",
        choices=LINK_FORMS,
        default="plain",
        help="how a (path:line) label that ends a line prints: plain file.md:48 (default), a "
        "vscode:// link, or a file:// link (the resolved citation_links value)",
    )
    s.add_argument("round_file", metavar="ROUND", help="the saved round-<N>.md")
    s.set_defaults(fn=cmd_show)

    s = sub.add_parser(
        "scope-check",
        help="print the round header's Scope check: line (every register row, as questions "
        "asked so far; no data dir needed)",
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument("--round", type=int, required=True, help="the round being shown")
    s.set_defaults(fn=cmd_scope_check)

    s = sub.add_parser(
        "measures",
        help="print rounds (round-<N>.md files in --rounds-dir), the median lines of those "
        "rounds shown at --level, the entries under the ledger's '## Reopened answers', and "
        "those whose fact names a lookup (a /<plugin>:<skill>, lookup, lookups or looked up); no data dir "
        "needed",
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument(
        "--rounds-dir",
        dest="rounds_dir",
        required=True,
        help="dir holding round-<N>.md",
    )
    s.add_argument(
        "--level",
        required=True,
        type=level_arg,
        choices=LEVELS,
        help="detail level (minimal reads as lightning)",
    )
    s.set_defaults(fn=cmd_measures)

    s = sub.add_parser("import-ledger", help="seed an empty data dir from a ledger")
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.set_defaults(fn=cmd_import_ledger)

    s = sub.add_parser(
        "repair-rounds",
        help="set each seeded question's round to the one its ledger round cell reads as",
    )
    s.set_defaults(fn=cmd_repair_rounds)

    s = sub.add_parser(
        "sync-ledger", help="rewrite only a ledger's register rows from page state"
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.set_defaults(fn=cmd_sync_ledger)

    s = sub.add_parser(
        "supersede",
        help="set an answered register row of a ledger to superseded-by-plan (no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument(
        "qid",
        metavar="Q",
        help="the row: Q<N>, or the [<id>] a renumbered row leads with",
    )
    s.add_argument(
        "--proposes-file",
        dest="proposes_file",
        required=True,
        help="file holding what the plan proposes instead (UTF-8 text; surrounding whitespace dropped)",
    )
    s.set_defaults(fn=cmd_supersede)

    s = sub.add_parser(
        "resolve",
        help="clear a superseded-by-plan register row: reconfirm the proposal or restore the "
        "answer (no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument(
        "qid",
        metavar="Q",
        help="the row: Q<N>, or the [<id>] a renumbered row leads with",
    )
    s.add_argument("how", choices=("reconfirm", "restore"))
    s.add_argument(
        "--note-file",
        dest="note_file",
        help="reconfirm only: file holding the accept's note (UTF-8 text; surrounding whitespace "
        "dropped)",
    )
    s.set_defaults(fn=cmd_resolve)

    s = sub.add_parser(
        "reopen",
        help="set an answered register row back to open under its own number, keep its answer and "
        "the fact in '## Reopened answers', and flag every row built on it with recheck:: "
        "(no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument(
        "qid",
        metavar="Q",
        nargs="?",
        help="the row: Q<N>, or the [<id>] a renumbered row leads with",
    )
    s.add_argument(
        "--round", type=int, help="the round the contradicting fact arrived in"
    )
    s.add_argument(
        "--fact-file",
        dest="fact_file",
        help="file holding the fact and its source (UTF-8 text; whitespace runs made one space)",
    )
    s.add_argument(
        "--rechecked",
        nargs="+",
        metavar="Q",
        help="clear recheck:: from these rows once the user has reconfirmed or changed each",
    )
    s.set_defaults(fn=cmd_reopen)

    s = sub.add_parser(
        "register",
        help="append a saved round file's new questions, commitment parts and decided lines "
        "to a ledger's register: open rows, and answered rows marked decided-by: agent "
        "(no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument("--round", type=int, required=True, help="the round the file shows")
    s.add_argument(
        "--check",
        action="store_true",
        help="print the rows it would append and write nothing",
    )
    s.add_argument("round_file", metavar="ROUND", help="the saved round-<N>.md")
    s.set_defaults(fn=cmd_register)

    s = sub.add_parser(
        "init",
        help="create a topic's ledger claimed by this session, or check its claim: exit 1 "
        "with owner=, same-host= and age-min= when another session holds it, exit 2 on a bad "
        "--session or a lock or read failure (no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument("--session", required=True, help="this session's id")
    s.add_argument(
        "--takeover",
        action="store_true",
        help="replace another session's claim with this one",
    )
    s.set_defaults(fn=cmd_init)

    s = sub.add_parser(
        "answer",
        help="apply one reply's register changes from a file in one write, keeping each row's "
        "tag tail (no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument(
        "--file",
        required=True,
        help='{"rows": [{"q": "Q3", "status": "answered", "answer": "<resolution>"}]}; status '
        f"one of {', '.join(ROW_STATUSES)}; answer required for a retired status",
    )
    s.set_defaults(fn=cmd_answer)

    s = sub.add_parser(
        "fmt",
        help="fix the round-check failures a script can decide (emphasis, the header's Scope "
        "check line, a bare Q<N> the ledger or round names) in place; prints fixed=<line>:<what> "
        "and fixed=<n> (no data dir needed)",
        allow_abbrev=False,
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    s.add_argument("--round", type=int, required=True, help="the round the file shows")
    s.add_argument(
        "--pacing", choices=("round", "single"), help="as check-round-codes.sh --pacing"
    )
    s.add_argument("round_file", metavar="ROUND", help="the saved round-<N>.md")
    s.set_defaults(fn=cmd_fmt)

    s = sub.add_parser(
        "ensure-running",
        help="start the server for the data dir or reuse it; prints the URL",
    )
    s.add_argument(
        "--port",
        type=int,
        help="port to try first (default: the recorded one, then the resolved port setting, else a free one)",
    )
    s.add_argument("--open", action="store_true", help="open the page in a browser")
    s.add_argument(
        "--user-settings", dest="user_settings", help="user settings JSON file"
    )
    s.add_argument(
        "--emoji-markers",
        dest="emoji_markers",
        help="record meta.emojiMarkers in questions.json: false, 0, no or off mean false, "
        "any other value means true; without the flag the recorded value stays, and a new "
        "file records true",
    )
    s.add_argument(
        "--pacing",
        help="record meta.questionPacing in questions.json: single means single, any other "
        "value means round; without the flag the recorded value stays",
    )
    s.set_defaults(fn=cmd_ensure_running)

    s = sub.add_parser("stop", help="stop the data dir's server")
    s.set_defaults(fn=cmd_stop)

    s = sub.add_parser(
        "doctor",
        help="report what the running version needs and a ledger or the page lacks; "
        "writes nothing, exits 1 on any missing element",
    )
    s.add_argument("--ledger", required=True, help="ledger markdown file")
    add_json(s)
    s.set_defaults(fn=cmd_doctor)

    s = sub.add_parser("lease", help="print the watcher holding the lease")
    add_json(s)
    s.add_argument(
        "--release",
        action="store_true",
        help="clear the lease so another watcher can take it",
    )
    s.add_argument(
        "--takeover",
        action="store_true",
        help="clear the lease and arm watch.sh for this session (after /clear)",
    )
    s.set_defaults(fn=cmd_lease)

    for s in sub.choices.values():
        add_dir(s)
    a, extra = p.parse_known_args(argv)
    if a.cmd in APPLY_ONLY:
        sys.exit(
            f"refused: `{a.cmd}` takes no command-line text; write a "
            f'{{"op": "{a.cmd}", ...}} op to an ops file with the Write tool and run '
            f"`round.sh --dir DATA_DIR apply --file OPS` (fields: schema/ops.schema.json)"
        )
    if extra:
        p.error(f"unrecognized arguments: {' '.join(extra)}")
    if a.fn in (
        cmd_supersede,
        cmd_resolve,
        cmd_reopen,
        cmd_register,
        cmd_answer,
        cmd_fmt,
        cmd_init,
        cmd_show,
        cmd_scope_check,
        cmd_measures,
    ) or (a.fn is cmd_next_id and not a.dir):
        a.fn(None, a)
        return
    if (
        a.fn is cmd_export_ledger
        and a.recap
        and a.ledger
        and not a.diff
        and not (a.dir and Path(a.dir).is_dir())
    ):
        a.fn(None, a)
        return
    if not a.dir:
        p.error("--dir DATA_DIR is required (the data dir holding questions.json)")
    d = Path(a.dir).resolve()
    if not d.is_dir() and a.fn not in (cmd_ensure_running, cmd_stop, cmd_doctor):
        sys.exit(f"no such data dir: {d}")
    a.fn(d, a)


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    main()
