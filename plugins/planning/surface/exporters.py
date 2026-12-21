"""Exporters and the ledger importer for the interview surface. Python 3 stdlib.

Each exporter reads only questions.json and responses.json from a data dir and returns text:
  export_ledger  the interview ledger: a decision-tree checklist, then the open-question register in
                 the row shape scripts/check-open-questions.sh grades, then the deferred questions;
                 given a ledger's text it merges into that ledger's register (merged_register)
                 and keeps its `- gap |` lines, in range order, each right before
                 the first row numbered past its range (after the last row when none is);
                 it refuses a gap line the gate would read as malformed, and writes
                 `- gap | Q<a>-Q<b> | never assigned` for ids nothing held (never_assigned);
                 it writes the ledger's `## Problems` above the register, then after
                 the deferred questions its `## Owner session` (moved there from the top, where
                 round.py init writes it), `## Self-answered facts`, `## Assumption sweep`,
                 `## Glossary lookup`, `## ADR outcomes`, `## Round counts` and
                 `## Reopened answers`, each present one (carried_section)
  sync_ledger    a ledger's text with only its register rows and gap lines replaced by the
                 merged rows and those gap lines, placed as export_ledger places them; it
                 refuses a malformed gap line and writes never-assigned lines as export_ledger does
  export_brief   the PLAN.md `## Brief` sections and an empty `## Plan`; given a ledger's text it
                 numbers as that ledger and carries its ledger-only rows. Problem, Goal, Work size,
                 Constraints, Acceptance criteria and Out-of-scope come from the newest confirmed
                 restatement rev (without one, each Problem field reads `unknown` and each Work
                 size field `not assessed`; with no confirmed Constraints it lists the page's
                 recorded constraints and the ledger's `## Constraint ledger` rows), as do an
                 ADR verdicts section from its adrVerdicts bullets, a
                 Decisions section from its decisions recap (a line taken while unticked
                 commitments held its row open reads `answered` once they are ticked), the
                 Deferred questions entries
                 from its deferred and planningOwned bullets and the TLDR's opening scope
                 bullets from its tldr. Intent, above Goal, holds its intent paragraph (else
                 `none stated`), then the user's own words: each live ask, note and own event's
                 text and each note typed on an accept, alternative or hedged choice, in
                 event order, under its Q<N>. An answered row that took the
                 recommendation adds its question basis as a `why:` line to its Constraints
                 entry, or under the restated line that carries it. Captured assumptions holds each
                 unconfirmed commitment as a named risk and a Notes question the user left
                 unanswered; a confirmed
                 commitment stays on its decision's line, or on a TLDR `confirmed so far` line
                 for a row the Brief lists nowhere else. The TLDR's `Restatement:` line
                 stamps it confirmed or UNCONFIRMED (`UNCONFIRMED (no restatement posted)` with
                 no rev) beside a `Page title:` line, the Goal's fallback without a confirmed
                 goal; the --brief gate reads both. An answered row's own Constraints line is
                 left out when a restated constraints or decisions line names its Q<N> and
                 holds its whole current answer; a row a newer question in the register
                 superseded stays in the ledger, out of Out-of-scope and Captured assumptions,
                 and the decisions line its replacement leads ends `; replaces Q<N>`
  merge_brief    a PLAN.md's text with only its `## Brief` section replaced by export_brief's
  export_report  one self-contained HTML file (no external resources; everything escaped); it
                 also inlines each file visual that resolves inside the data dir
import_ledger seeds an empty questions document from a ledger's register rows.
round.py exposes them as export-ledger, export-brief (merge_brief behind its --into),
export-report, import-ledger and sync-ledger.

A row's round cell is read as the N of a leading `round <N>` (any case), else its first integer,
else 1; import warns, naming the row, when the leading form is missing, and keeps each cell that
is not the bare `round <N>` in meta.seededFrom.roundCells, which export writes back while the
question's round still equals the cell's number, so an imported ledger round-trips byte for byte.

A resolution may end, before `stale::`, in a tail of register tags (TAG_NAMES: `kind:: discovery`,
`problem:: P<n>`, `depends:: Q<a>[, ...]`, `reopened:: round <N>`, `recheck:: Q<a>[, ...]`,
`topic:: <plain words>` with no `;`, `|` or backslash),
peeled from the right (split_tags) before any field is parsed. Import keeps each row's tail in
meta.seededFrom.tags and export writes it back; a merge into a ledger keeps the ledger's tail.

Register ids are never renumbered: a row the ledger merged into already holds keeps its number,
a Q<N> id new to that ledger keeps N unless a row has it or a declared gap covers it, and any
other id takes the next number after the highest, in natural id order (letters, then number).
With no ledger every Q<N> id keeps N. A row whose number is not its own id leads its
resolution with `[<id>]`, which import_ledger reads back so a re-export numbers the same way.

Every row export_ledger writes has one resolution grammar: named fields in this fixed order, each
present only when it has a value, each value escaped on its own (esc_field), joined with `; `:
  hold:: claude|user E(waitsOn)   the hold, by Claude (waits on) or the user (awaiting user)
  proposal:: E(new)               a plan's proposal and the answer it displaced; always a pair,
  was[ plain|answer|named]:: E(old)  written on every row whose question the plan superseded;
                                  `plain`, `answer` or `named` names the form the displaced
                                  resolution had (a plain cell, an `answer` field alone, or
                                  several named fields, which `was` then holds whole), so
                                  restoring the row gives that form back; a bare `was::`, as
                                  older ledgers and a reconfirmed row hold it, records no form
  answer:: E(answer)              the decision that counts, on any status: `accepted: <rec>`,
                                  `hedged: <rec>`, `alt <key>: <text>` (`alt <key>` for a key the
                                  question does not list), `free-text: <text>`,
                                  `deferred[: <text>]`, and on a withdrawn row `archived: <why>`
                                  or `superseded by <id>`
  note:: E(note)                  an accept's or an alternative's note; a hedged answer's
                                  condition, which it always has; on a deferred or blocked
                                  row, or a held row, whose answer is a bare `deferred`, the
                                  row's text as a ledger seeded it (written even when empty);
                                  on an open or superseded-by-plan row with no proposal, the
                                  seeded text, but not beside a held row's accept, hedged answer or
                                  alternative, whose note it is; beside a counted free-text answer
                                  (not a set-aside or superseded-by-plan row's), the user's words
                                  when the question's resolution is the answer (reply --resolution)
  aside:: E(aside)                the newest decision a user hold set aside, when none counts,
                                  and on an open row with no hold, an accept or hedged accept a
                                  recommendation revision set aside, named as of the text it
                                  accepted; import restores it still set aside
  commitments:: M(c1)[; M(c2)...] every commitment in order, M() being `+` (confirmed) or `-`
                                  (unconfirmed) then E(text)
An accepted or hedged decision with an unconfirmed commitment exports `open`, keeping its answer,
note and commitments; import restores that decision with those commitments unconfirmed.
A superseded-by-plan row keeps that status under a defer, whose answer carries it. A deferred row
seeded from a ledger keeps that ledger's arbiter (ARBITER_USER when its text says USER-RESERVED,
else ARBITER_DESIGN when it names DESIGN_ROUTE, else ARBITER_PLAN); a deferral made on the page
is ARBITER_USER. A held row keeps a seeded superseded-by-plan status and a seeded deferral. It
does not keep a seeded blocked status (a held row reads open, so it comes back deferred, still
USER-RESERVED), nor the seeded text of a row
whose held accept or alternative is set aside, because that decision's note is in note.

Import reads these fields by name and refuses, naming the field, an unknown field (a leading one
too, when a named field follows it), a field out of order or repeated, an unmarked commitment, and
a contradictory pair: answer with aside, proposal without was, hold or aside on a row the status
settles, aside with no hold beside anything but an open row's accept or hedged accept, an answer
the status contradicts, and a note no field above gives a meaning.

Every older grammar still imports, read as it always was: a held row
`[plan proposes: E(new); was: E(old); ]waits on:: ...` or `awaiting user:: ...` with `answer:`,
`aside:`, `note:` and `confirmed:` fields; `confirmed:: ...`, `plan proposes:: ...` and
`answer:: ...` rows (an `answer::` row is the older grammar when a later field is a single-colon
`note:` or `arbiter: USER-RESERVED`, or a `; confirmed::` tail ends it); plain resolutions with
a `; confirmed:: ...` tail; and the unescaped `waits on: ...`, `confirmed: ...` and settled
`; confirmed: ...` rows.
"""

from __future__ import annotations

import base64
import html
import json
import re
import sys
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from interview_server import (
    EMPTY_RESPONSES,
    IMAGE_TYPES,
    MAX_VISUAL_FILE,
    load_json,
    proposal_answer,
    read_visual_file,
    release_user_holds,
    unchecked_constraints,
)

ARBITER_USER = "**arbiter: USER-RESERVED**"
ARBITER_PLAN = "**arbiter: /planning:plan**"
ARBITER_DESIGN = "**arbiter: /planning:design**"
DESIGN_ROUTE = ARBITER_DESIGN.removeprefix("**arbiter: ").removesuffix("**")
SEED_NOTE = "Seeded from ledger"
PENDING_NOTE = "pending agent validation"
ROW = re.compile(r"^\s*-\s+[Qq]([0-9]+)\s*\|(.*)$")
GAP_LINE = re.compile(
    r"^\s*-\s+[Gg]ap\s*\|\s*[Qq]([1-9][0-9]*)\s*-\s*[Qq]([1-9][0-9]*)\s*\|\s*\S"
)
GAP_CANDIDATE = re.compile(r"^\s*-\s+[Gg]ap\s*\|")
LEAD = re.compile(r"^\[([^\]\s]+)\]\s*(.*)$")
FENCE = re.compile(r"^\s*(```|~~~)")
MID_SENTENCE = re.compile(r"[.!?)\"'`\]]$")
QN = re.compile(r"^Q[1-9][0-9]*$")
ROUND_CELL = re.compile(r"^\s*round\s+([0-9]+)", re.IGNORECASE)
ADDED = re.compile(r"\(added in round\s+([0-9]+)\)", re.IGNORECASE)
UNSETTLED = ("open", "superseded-by-plan")
SETTLED = ("answered", "deferred", "withdrawn", "blocked")
PROBLEM_FIELDS = ("Gap", "Who / how many", "Frequency", "Trend", "Cost", "Evidence")
WORK_SIZE_FIELDS = ("Appetite", "Size", "Uncertainty", "Split signals")
PROPOSES = re.compile(r"^plan proposes:\s*(.*?);\s*was:\s*(.*)$", re.IGNORECASE)
HELD = re.compile(
    r"^(waits on|awaiting user): (.*?)(?:; answer: (.*)|; confirmed: (.*))?$"
)
ESCAPES = {"\\": "\\\\", ";": "\\;", "|": "\\|", "\n": "\\n", "\t": "\\t", "\r": "\\r"}
UNESCAPES = {"n": "\n", "t": "\t", "r": "\r"}
UNESCAPE = re.compile(r"\\(?:([\\;|])|([ntr])|u([0-9a-fA-F]{4}))")
HOLD_MARK = re.compile(r"^(waits on|awaiting user)::(?: |$)(.*)$", re.DOTALL)
HOLD_FIELD = re.compile(r"^(answer|aside|note|confirmed):(?: |$)(.*)$", re.DOTALL)
PROPOSAL_MARK = re.compile(r"^plan proposes::(?: |$)(.*)$", re.DOTALL)
WAS = re.compile(r"^was:(?: |$)(.*)$", re.DOTALL)
CONFIRMED = re.compile(r"^(?:; )?confirmed:(:?)(?: |$)(.*)$", re.DOTALL)
TAIL = re.compile(r"; confirmed::(?=[ ;]|$)")
ANSWER_MARK = re.compile(r"^answer::(?: |$)(.*)$", re.DOTALL)
FIELDS = ("hold", "proposal", "was", "answer", "note", "aside", "commitments")
WAS_FORMS = ("plain", "answer", "named")
NAMED = re.compile(
    rf"^({'|'.join(FIELDS)})(?: ({'|'.join(WAS_FORMS)}))?::(?: |$)(.*)$", re.DOTALL
)
UNKNOWN_LEAD = re.compile(r"^([^:;]+)::(?: |$)")
ALT = re.compile(r"^alt (\S+?)(?:: (.*))?$", re.DOTALL)
STALE_LIST = r"stale:: C[0-9]+(?:, C[0-9]+)*$"
STALE_TAIL = re.compile(
    rf"(?:(?<=\] )|^){STALE_LIST}|((?:^|[^\\])(?:\\\\)*); {STALE_LIST}"
)
TAG_NAMES = ("kind", "problem", "depends", "reopened", "recheck", "topic")
QLIST = r"Q[1-9][0-9]*(?:, Q[1-9][0-9]*)*"
TOPIC = r"[^;|\\\s](?:[^;|\\]*[^;|\\\s])?"
TAG = (
    rf"(?:kind:: discovery|problem:: P[1-9][0-9]*|depends:: {QLIST}"
    rf"|reopened:: round [1-9][0-9]*|recheck:: {QLIST}|topic:: {TOPIC})"
)
TAG_LIST = rf"{TAG}(?:; {TAG})*$"
TAG_TAIL = re.compile(rf"^({TAG_LIST})|((?:^|[^\\])(?:\\\\)*); ({TAG_LIST})")


def drop_stale(res):
    """A row's resolution without its derived stale mark."""
    return STALE_TAIL.sub(lambda m: m.group(1) or "", res).rstrip()


def split_tags(res):
    """(resolution, tag tail) of a stale-free register resolution, its `[<id>]` lead kept on the
    resolution; the tail is "" when no tag ends it."""
    lead, body = split_lead(res)
    m = TAG_TAIL.search(body)
    if not m:
        return res, ""
    if m.group(1) is not None:
        return lead.rstrip(), m.group(1)
    return lead + body[: m.start()] + m.group(2), m.group(3)


def join_tags(res, tail):
    """`res` with the tag tail `tail` after it, as split_tags reads it back."""
    if not tail:
        return res
    lead, body = split_lead(res)
    if body:
        return f"{res}; {tail}"
    return f"{lead.rstrip()} {tail}" if lead else tail


def parse_tags(tail, row, where):
    """{tag name: value} of the register row `row`'s tag tail; refuses a tag written twice."""
    tags = {}
    for part in split_fields(tail) if tail else ():
        name, _, value = part.partition(":: ")
        if name in tags:
            refuse(f"{row}: tag {name + '::'!r} repeated", where)
        tags[name] = value
    return tags


def format_tags(tags):
    """The tag tail of {tag name: value}, in TAG_NAMES order, empty values left out."""
    return "; ".join(f"{n}:: {tags[n]}" for n in TAG_NAMES if tags.get(n))


def clean(s):
    """One line with no register separators: pipes become slashes, all whitespace one space."""
    return " ".join(str(s or "").replace("|", "/").split())


def para(s):
    """A plain paragraph that cannot turn into a heading, a list item or a fence."""
    s = clean(s)
    return "\\" + s if s[:1] in "#`~->*+" and s else s


def esc_field(s):
    s = str(s)
    body = s.rstrip(" ")
    out = "".join(
        ESCAPES.get(c) or (f"\\u{ord(c):04x}" if c.isspace() and c != " " else c)
        for c in body
    )
    return out + "\\u0020" * (len(s) - len(body))


def unesc_field(s):
    def one(m):
        if m.group(1):
            return m.group(1)
        if m.group(2):
            return UNESCAPES[m.group(2)]
        return chr(int(m.group(3), 16))

    return UNESCAPE.sub(one, s)


def split_tail(res):
    """(resolution, confirmed commitments) of a settled row; (res, None) when no tail ends it."""
    marks = list(TAIL.finditer(res))
    body = res[marks[-1].end() :] if marks else None
    if body == ";":
        return res[: marks[-1].start()], []
    if body is None or body[:1] not in ("", " "):
        return res, None
    return res[: marks[-1].start()], [unesc_field(c) for c in split_fields(body[1:])]


def split_fields(s):
    """Split on each `; ` no backslash escapes; a final bare `;` also splits, since the row's
    strip took the space before an empty last field."""
    fields, cur, i = [], [], 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s):
            cur.append(s[i : i + 2])
            i += 2
        elif s[i] == ";" and s[i + 1 : i + 2] in (" ", ""):
            fields.append("".join(cur))
            cur = []
            i += 2
        else:
            cur.append(s[i])
            i += 1
    fields.append("".join(cur))
    return fields


def decision_fields(q, rec, resolve=True):
    """(answer, note): the decision in the resolution vocabulary, and the note an accept, a hedged
    accept (its condition) or an alternative carries. An alternative whose key the question does
    not list is `alt <key>`. An `own` answer the question resolved (and `resolve` allows: the held
    row's note slot is free) is the resolution, with the user's words as its note."""
    decision, text = rec.get("decision"), rec.get("text") or ""
    if decision in ("accept", "hedged"):
        word = "accepted" if decision == "accept" else "hedged"
        accepted = aside_rec(q, rec) or q.get("recommendation") or "the recommendation"
        return f"{word}: {accepted}", text
    if decision == "alt":
        key = rec.get("alt") or ""
        alt = next(
            (
                a.get("text", "")
                for a in q.get("alternatives") or []
                if a.get("key") == key
            ),
            None,
        )
        return f"alt {key}" + ("" if alt is None else f": {alt}"), text
    if decision == "own":
        if resolve and resolves(q.get("resolution"), rec):
            return f"free-text: {q['resolution']['text']}", text
        return f"free-text: {text}", ""
    return "deferred" + (f": {text}" if text else ""), ""


def resolves(resolution, rec):
    """True when `resolution` (a question's accepted reading) was written for the decision `rec`."""
    return bool(
        resolution
        and resolution.get("decidedAt") == rec.get("updatedAt")
        and resolution.get("seq") == rec.get("seq")
    )


def aside_rec(q, rec):
    """The recommendation the accept or hedged accept `rec` was given against, when a later
    recommendation revision set it aside; else None."""
    aside = q.get("asideRecommendation")
    return aside["text"] if resolves(aside, rec) else None


def seed_proposal(seed):
    """(new, old) of a superseded-by-plan seeded row: its `proposal` pair, else its resolution
    parsed; None for any other row."""
    if not seed or seed.get("status") != "superseded-by-plan":
        return None
    if seed.get("proposal"):
        return tuple(seed["proposal"])
    m = PROPOSES.match(seed.get("resolution", ""))
    return m.groups() if m else None


def seed_text(seed):
    """The text a seeded open or superseded-by-plan row carries beyond its proposal and its
    commitments, or None."""
    if not seed or seed.get("status") not in UNSETTLED or seed_proposal(seed):
        return None
    res = seed.get("resolution") or ""
    if seed.get("status") == "open" and CONFIRMED.match(res):
        return None
    return res or None


def plain_decision(status, res):
    """The terminal decision import_ledger restores from a plain answered, deferred or blocked
    resolution: (decision, alt, text, recommendation)."""
    if status == "answered":
        return seeded_decision(res)
    return "defer", None, res, None


def parse_answer(status, res, where):
    """(answer, note) of an escaped `answer:: ...` answered or deferred resolution, or None."""
    if status not in ("answered", "deferred") or not ANSWER_MARK.match(res):
        return None
    fields = split_fields(res)
    arbiter = fields[-1] == "arbiter: USER-RESERVED"
    fields = fields[:-1] if arbiter else fields
    note = HOLD_FIELD.match(fields[1]) if len(fields) == 2 else None
    if (
        len(fields) > 2
        or (len(fields) == 2 and not (note and note.group(1) == "note"))
        or arbiter != (status == "deferred")
    ):
        raise SystemExit(f"refused: unreadable answer {res!r} in {where}")
    answer = ANSWER_MARK.match(fields[0]).group(1)
    return unesc_field(answer), unesc_field(note.group(2)) if note else ""


def parse_proposal(res, where):
    """(new, old, confirmed) of an escaped `plan proposes:: ...` resolution, or None for any
    other."""
    mark = PROPOSAL_MARK.match(res)
    if not mark:
        return None
    fields = split_fields(res)
    was = WAS.match(fields[1]) if len(fields) > 1 else None
    listed = HOLD_FIELD.match(fields[2]) if len(fields) > 2 else None
    if not was or (len(fields) > 2 and not (listed and listed.group(1) == "confirmed")):
        raise SystemExit(f"refused: unreadable plan proposal {res!r} in {where}")
    confirmed = [listed.group(2), *fields[3:]] if listed else []
    new = PROPOSAL_MARK.match(fields[0]).group(1)
    return (
        unesc_field(new),
        unesc_field(was.group(1)),
        list(map(unesc_field, confirmed)),
    )


def parse_hold(res, where):
    """The fields of an escaped held resolution as a dict, or None for any other resolution."""
    fields = split_fields(res)
    hold = {}
    if (
        len(fields) > 2
        and fields[0].startswith("plan proposes: ")
        and fields[1].startswith("was: ")
    ):
        hold["proposal"] = (
            unesc_field(fields[0][len("plan proposes: ") :]),
            unesc_field(fields[1][len("was: ") :]),
        )
        fields = fields[2:]
    m = HOLD_MARK.match(fields[0])
    if not m:
        return None
    hold["user"], hold["waitsOn"] = (
        m.group(1) == "awaiting user",
        unesc_field(m.group(2)),
    )
    rest = fields[1:]
    for i, field in enumerate(rest):
        f = HOLD_FIELD.match(field)
        if not f or (f.group(1) in hold and f.group(1) != "confirmed"):
            raise SystemExit(f"refused: unreadable held row field {field!r} in {where}")
        if f.group(1) == "confirmed":
            hold["confirmed"] = list(map(unesc_field, [f.group(2), *rest[i + 1 :]]))
            break
        hold[f.group(1)] = unesc_field(f.group(2))
    if "answer" in hold and "aside" in hold:
        raise SystemExit(
            f"refused: held row with both an answer and an aside in {where}"
        )
    return hold


def encode(fields, marked):
    """A row's resolution in the named-field grammar (module docstring); a field whose value is
    None is left out, and `wasForm` names the `was` field's form."""
    form = fields.get("wasForm")
    parts = [
        (f"was {form}" if k == "was" and form else k)
        + "::"
        + (f" {esc_field(fields[k])}" if fields[k] else "")
        for k in FIELDS
        if fields.get(k) is not None
    ]
    if marked:
        items = "; ".join(("+" if ok else "-") + esc_field(c) for ok, c in marked)
        parts.append(f"commitments:: {items}")
    return "; ".join(parts)


def readable(status, fields, marked):
    """A row's resolution as a reader sees it: the fields unescaped on one line. The Brief and the
    report show it; the ledger keeps the escaped row."""
    parts = []
    if fields.get("proposal") is not None:
        parts += [f"plan proposes: {fields['proposal']}", f"was: {fields['was']}"]
    if fields.get("hold"):
        who, _, waits = fields["hold"].partition(" ")
        parts.append(f"{'awaiting user' if who == 'user' else 'waits on'}: {waits}")
    if fields.get("answer"):
        parts.append(("answer: " if fields.get("hold") else "") + fields["answer"])
    if fields.get("aside"):
        parts.append(f"aside: {fields['aside']}")
    decided = fields.get("answer") or fields.get("aside") or ""
    if fields.get("note"):
        noted = (
            decided.startswith(("accepted: ", "hedged: "))
            or ALT.match(decided)
            or (fields.get("answer") and decided.startswith("free-text: "))
        )
        parts.append(("note: " if noted else "") + fields["note"])
    if status == "deferred" and fields.get("note") is None:
        parts.append("arbiter: USER-RESERVED")
    confirmed = [c for ok, c in marked if ok]
    if confirmed:
        parts.append("confirmed: " + "; ".join(confirmed))
    return clean("; ".join(parts))


def held_terminal(q, answer, note, at):
    """The terminal record a held row's answer restores; an alternative's text and an accept's
    recommendation go back on the question so a re-export writes the same answer."""
    alt = re.match(r"^alt (\S+): (.*)$", answer, re.DOTALL)
    if answer == "deferred" or answer.startswith("deferred: "):
        decision, key, text = "defer", None, answer[len("deferred: ") :]
    elif answer.startswith("free-text: "):
        decision, key, text = "own", None, answer[len("free-text: ") :]
        if note:
            q["resolution"] = {"text": text, "at": at, "decidedAt": at}
            text = note
    elif alt:
        decision, key, text = "alt", alt.group(1), note
        if not any(a.get("key") == key for a in q["alternatives"]):
            q["alternatives"].append({"key": key, "text": alt.group(2)})
    elif answer.startswith(("accepted: ", "hedged: ")):
        word, _, rec = answer.partition(": ")
        decision, key, text = ("accept" if word == "accepted" else word), None, note
        q["recommendation"] = rec
    else:
        decision, key, text = "own", None, answer
    return {"decision": decision, "alt": key, "text": text, "updatedAt": at}


def natural(qid):
    m = re.match(r"^([A-Za-z]*)([0-9]*)(.*)$", qid)
    return (m.group(1), int(m.group(2) or 0), m.group(3))


DECLINED = "the user declined Claude's proposal"


def read(d):
    """(doc, responses) as the exports see them. A proposed question the user has not answered
    is left out, so it writes no register row, Brief line or report card, and its id is listed
    in `pendingProposals` so the register numbers the rest as if it were there; a declined one
    reads as archived, a withdrawn row."""
    d = Path(d)
    doc = load_json(d / "questions.json", {"questions": []})
    resp = load_json(d / "responses.json", EMPTY_RESPONSES)
    release_user_holds(doc, resp)
    events, kept, pending = resp.get("events") or [], [], []
    for q in doc.get("questions") or []:
        answer = proposal_answer(q, events)
        if answer == "pending":
            pending.append(q["id"])
            continue
        if answer == "decline" and not q.get("archived"):
            ats = [
                e.get("at") or ""
                for e in events
                if e.get("id") == q["id"] and e.get("kind") == "proposal"
            ]
            q["archived"] = {"why": DECLINED, "at": max(ats, default="")}
        kept.append(q)
    doc["questions"], doc["pendingProposals"] = kept, pending
    return doc, resp


def hold_label(q):
    return "awaiting user" if q.get("waitingBy") == "user" else "waits on"


def set_aside(q, x):
    """A `wait` with `by: user` sets aside a page decision (it has a seq) up to the question's
    setAsideSeq, a terminal one with a rev up to its setAsideRev, and an older terminal one
    stamped no later than its setAsideAt."""
    if "seq" in x and q.get("setAsideSeq") is not None:
        return x["seq"] <= q["setAsideSeq"]
    if "rev" in x and q.get("setAsideRev") is not None:
        return x["rev"] <= q["setAsideRev"]
    return x["updatedAt"] <= (q.get("setAsideAt") or "")


def newest_decision(q, responses, aside):
    """The newer of the page answer and the terminal answer that a user hold set aside (aside
    True) or did not (aside False), or None."""
    cands = [
        x
        for x in (responses.get(q["id"]), q.get("terminal"))
        if x and x.get("updatedAt") and set_aside(q, x) == aside
    ]
    return max(cands, key=lambda x: x["updatedAt"]) if cands else None


def latest_decision(q, responses):
    """The decision that counts, or None; a set-aside one does not count."""
    return newest_decision(q, responses, aside=False)


def pending_validation(rec, events):
    """rec, carrying the pending-validation note when it is the accept an accept-audit made:
    the page decision it came from is an accept event with `auditSeq`. Any later decision, or a
    terminal answer, carries another seq (or none) and reads as its own."""
    src = next((e for e in events if e.get("seq") == rec.get("seq")), None)
    if rec.get("decision") == "accept" and src and "auditSeq" in src:
        return {**rec, "text": PENDING_NOTE}
    return rec


def marked_commits(q, events):
    """Every commitment in order as (confirmed, text); a live `confirm` event ticks one by index,
    and so does a `commitsConfirmed` record from the confirm-commitments op. A confirm event at
    or below `commitsSinceSeq` was made against an earlier commitment list and does not tick."""
    ticked = {c.get("index") for c in q.get("commitsConfirmed") or []}
    since = q.get("commitsSinceSeq")
    for e in events:
        if (
            e.get("id") == q["id"]
            and e.get("kind") == "confirm"
            and not e.get("withdrawn")
            and (since is None or (e.get("seq") or 0) > since)
        ):
            try:
                ticked.add(int(e.get("alt")))
            except (TypeError, ValueError):
                continue
    return [(i in ticked, c) for i, c in enumerate(q.get("commits") or [])]


CARRIES = ("accept", "hedged")


def commitments(q, events):
    """(confirmed, unconfirmed) commitment texts."""
    marked = marked_commits(q, events)
    return [c for ok, c in marked if ok], [c for ok, c in marked if not ok]


def _settle_waiting(
    q: dict[str, Any],
    responses: dict[str, Any],
    seed: dict[str, Any],
    rec: dict[str, Any] | None,
    fields: dict[str, Any],
) -> tuple[str, dict[str, Any], str, bool]:
    status = seed.get("status")
    who = "user" if q.get("waitingBy") == "user" else "claude"
    fields["hold"] = f"{who} {q.get('waitsOn') or 'a lookup'}"
    kind = "answer" if rec else "aside"
    rec = rec or newest_decision(q, responses, aside=True)
    said = (rec or {}).get("decision")
    if (
        kind == "answer"
        and rec is not None
        and rec.get("seeded")
        and status == "deferred"
    ):
        fields.update(answer="deferred", note=rec.get("text") or "")
    elif said:
        fields[kind], note = decision_fields(
            q, rec, kind == "answer" and status != "superseded-by-plan"
        )
        fields["note"] = note or None
    if (
        said not in ("accept", "hedged", "alt")
        and fields.get("note") is None
        and (kind == "aside" or status == "superseded-by-plan")
    ):
        fields["note"] = seed_text(seed)
    return status if status == "superseded-by-plan" else "open", fields, "", False


def settle(q, responses, events, seed_rows):
    """(status, fields, note, user_deferred) for one question: its row's named fields, from the
    question's state alone; a seeded row adds only its proposal, its status when blocked or
    deferred and the text of a row nothing decided since."""
    seed = seed_rows.get(q["id"]) or {}
    proposal = seed_proposal(seed)
    fields = dict(zip(("proposal", "was"), proposal, strict=True)) if proposal else {}
    if proposal and seed.get("wasForm"):
        fields["wasForm"] = seed["wasForm"]
    rec = latest_decision(q, responses)
    decision = (rec or {}).get("decision")
    status = seed.get("status")
    if q.get("archived"):
        fields["answer"] = f"archived: {q['archived'].get('why', '')}"
        return "withdrawn", fields, "", False
    if q.get("supersededBy"):
        fields["answer"] = f"superseded by {q['supersededBy']}"
        return "withdrawn", fields, "", False
    if q.get("waiting"):
        return _settle_waiting(q, responses, seed, rec, fields)
    if decision == "defer" and rec.get("seeded") and status in ("deferred", "blocked"):
        text = rec.get("text") or ""
        fields.update(answer="deferred", note=text)
        return status, fields, "", status == "blocked" or "USER-RESERVED" in text
    if decision:
        text = rec.get("text") or ""
        fields["answer"], note = decision_fields(q, pending_validation(rec, events))
        fields["note"] = note or None
        if decision == "defer" and status == "superseded-by-plan":
            fields["note"] = seed_text(seed)
            return status, fields, clean(text), False
        status = "deferred" if decision == "defer" else "answered"
        if decision in ("accept", "hedged") and commitments(q, events)[1]:
            status = "open"
        return status, fields, clean(text), decision == "defer"
    aside = newest_decision(q, responses, aside=True)
    if status != "superseded-by-plan" and aside and aside_rec(q, aside) is not None:
        fields["aside"], note = decision_fields(q, aside)
        fields["note"] = note or None
        return "open", fields, "", False
    fields["note"] = seed_text(seed)
    return status if status == "superseded-by-plan" else "open", fields, "", False


def numbering(ids, held=None, gaps=()):
    """{id: register number}, never reusing or changing a number, so a record citing one still
    names the same question. An id `held` ({id: number} of the ledger being written) keeps its
    ledger number. A Q<N> id new to the ledger keeps N unless a ledger row has that number or
    one of the ledger's declared `gaps` ((low, high) ranges) covers it. Every other id, in
    natural id order, takes the next number after the highest held, kept or declared. With no
    ledger every Q<N> id keeps N and the rest number after the highest of them."""
    held = held or {}
    pos = {i: held[i] for i in ids if i in held}
    taken = set(held.values())
    for i in ids:
        n = int(i[1:]) if QN.match(i) else None
        if (
            i not in pos
            and n
            and n not in taken
            and not any(a <= n <= b for a, b in gaps)
        ):
            pos[i] = n
            taken.add(n)
    top = max([*taken, *(b for _, b in gaps)], default=0)
    for i in sorted({i for i in ids if i not in pos}, key=natural):
        top += 1
        pos[i] = top
    return pos


def page_numbering(doc, extra=(), text=None):
    """numbering() of the page's question ids, its pending proposals and the ledger-only `extra`
    ids, against the row numbers and declared gaps of the ledger `text`; with no ledger, against
    the numbers an import recorded for rows whose number is not their own id."""
    ids = [q["id"] for q in doc.get("questions") or []]
    ids += [*(doc.get("pendingProposals") or []), *extra]
    if text is None:
        seeded = (doc.get("meta") or {}).get("seededFrom") or {}
        return numbering(ids, seeded.get("numbers") or {})
    return numbering(ids, ledger_numbers(text), accepted_gaps(text))


def accepted_gaps(text):
    """(low, high) of each gap line the gate accepts: one that covers no register row."""
    nums = [n for n, *_ in parse_register(text)]
    return [
        (a, b) for a, b, _, _ in gap_lines(text) if not any(a <= n <= b for n in nums)
    ]


def lead_of(qid, n):
    """The `[<id>] ` a register row leads with when its number is not its own id."""
    return "" if f"Q{n}" == qid else f"[{clean(qid)}] "


def register(doc, resp, pos=None, tails=None):
    """One dict per question, in register order, with its Q<N> and settled status; `pos` is the
    page_numbering() the caller already made, else the page's own. Each row carries its tag tail
    from `tails` ({id: tail}), else the one its import kept."""
    qs = sorted(doc.get("questions") or [], key=lambda q: natural(q["id"]))
    pos = pos or page_numbering(doc)
    events = resp.get("events") or []
    responses = resp.get("responses") or {}
    seeded = (doc.get("meta") or {}).get("seededFrom") or {}
    seed_rows = seeded.get("rows") or {}
    tails = {**(seeded.get("tags") or {}), **(tails or {})}
    unchecked = unchecked_constraints(doc)
    rows = []
    for q in qs:
        status, fields, note, reserved = settle(q, responses, events, seed_rows)
        marked = marked_commits(q, events)
        lead = lead_of(q["id"], pos[q["id"]])
        res = join_tags(encode(fields, marked), tails.get(q["id"]))
        if q["id"] in unchecked:
            stale = f"stale:: {', '.join(unchecked[q['id']])}"
            res = f"{res}; {stale}" if res else stale
        res = lead + res
        decided = latest_decision(q, responses) or {}
        briefed = [] if decided.get("decision") == "own" else marked
        shown = readable(status, fields, briefed)
        rows.append(
            {
                "n": f"Q{pos[q['id']]}",
                "q": q,
                "status": status,
                "resolution": res.rstrip(),
                "display": clean(lead + shown),
                "readable": shown,
                "note": note,
                "reserved": reserved,
                "design": DESIGN_ROUTE in res,
                "confirmed": [c for ok, c in briefed if ok],
                "unconfirmed": [c for ok, c in briefed if not ok],
                "carries": decided.get("decision") in CARRIES,
                "decision": decided.get("decision"),
            }
        )
    return rows


def row_line(r):
    line = f"- {r['n']} | {r['status']} | {r['round']} | {r['title']} | {r['resolution']}".rstrip()
    if len(line.splitlines()) != 1:
        raise ValueError(f"register row {r['n']} would span lines: {line!r}")
    return line


def round_cell(rnd, cell, added=None):
    """A row's round cell: `cell` (a ledger's own text, label and all) while it still names round
    `rnd`, else `round <rnd>`, followed by `(added in round <added>)` for a question asked after
    a later round was posted, unless the cell already carries that note."""
    note = f" (added in round {added})" if added else ""
    if cell and round_of(cell)[0] == rnd:
        return cell if not note or ADDED.search(cell) else cell + note
    return f"round {rnd}{note}"


def ledger_register(text):
    """{question id: (status, round cell, title, resolution)} of a ledger's register rows, in
    file order; the id is a row's `[<id>]` lead, else its Q<N>."""
    rows = {}
    for n, status, _, title, res, cell in parse_register(text):
        rows[row_id(n, res)] = (status, cell, title, res)
    return rows


def row_id(n, res):
    """A register row's question id: its `[<id>]` lead, else its Q<N>."""
    lead = LEAD.match(res)
    return lead.group(1) if lead else f"Q{n}"


def ledger_numbers(text):
    """{question id: register number} of a ledger's rows; empty with no ledger."""
    return {row_id(n, res): n for n, _, _, _, res, _ in parse_register(text or "")}


def _merge_notes(
    rows: list[dict[str, Any]], old: dict[str, Any], text: str | None
) -> list[tuple[str, str]]:
    notes: list[tuple[str, str]] = []
    if text is None:
        return notes
    if list(old) != [r["id"] for r in rows if r["id"] in old]:
        notes.append(("change", "register: rows rewritten in id order"))
    for r in rows:
        n, was, page = r["n"], old.get(r["id"]), r.get("page")
        if not page:
            notes.append(("kept", f"{n}: only in the ledger; kept"))
        elif not was:
            notes.append(("change", f"{n}: new row from the page"))
        if not (page and was):
            continue
        for col, before in zip(COLUMNS, was, strict=True):
            if before != r[col]:
                notes.append(("change", f"{n} {col}: {before!r} -> {r[col]!r}"))
            elif before != page[col] and col == "status" and r.get("reopen"):
                notes.append(
                    (
                        "kept",
                        f"{n} status: kept the ledger's reopened {before!r} (page: "
                        f"{page[col]!r}, the answer it reopened)",
                    )
                )
            elif before != page[col] and col == "status":
                notes.append(
                    (
                        "conflict",
                        f"{n} status: conflict, kept the ledger's {before!r} and its "
                        f"resolution (page: {page[col]!r})",
                    )
                )
            elif before != page[col] and col in ("round", "title"):
                notes.append(
                    ("kept", f"{n} {col}: kept {before!r} (page: {page[col]!r})")
                )
    return notes


COLUMNS = ("status", "round", "title", "resolution")


def merged_register(d, text=None):
    """(doc, rows, notes) of the register export_ledger writes, in id order. Each row is a dict
    of n, status, round, title, resolution and short. With a ledger's text the page's rows merge
    into its register: a row only the ledger has is kept as it stands; a page row keeps the
    ledger's title and its round cell while that cell still names the page's round; and a row
    the ledger settled that the page shows otherwise, with no decision of the page's own since
    any import, keeps the ledger's status and resolution, a conflict (a page decision since
    then is newer than the ledger row and is written over it). A row `reopen` set back to open
    stays open while the page still holds the answer it reopened, unless the page answered it
    after the round that asks it again was posted. A row the ledger holds keeps the
    ledger's tag tail, so a tag the terminal lane wrote after an import survives the merge.
    notes are (kind, line) pairs, one per difference between the ledger
    and the merge or the page: kind `change` (the merge rewrites the ledger), `conflict` or
    `kept` (the merge keeps the ledger's text the page lacks)."""
    doc, resp = read(d)
    old = ledger_register(text) if text is not None else {}
    page_ids = {q["id"] for q in doc.get("questions") or []}
    extra = [i for i in old if i not in page_ids]
    pos = page_numbering(doc, extra, text)
    seeded = (doc.get("meta") or {}).get("seededFrom") or {}
    cells = seeded.get("roundCells") or {}
    responses = resp.get("responses") or {}

    def page_decided(q):
        stamps = [
            x.get("updatedAt") for x in (responses.get(q["id"]), q.get("terminal")) if x
        ]
        stamps.append((q.get("archived") or {}).get("at"))
        stamps.append(q.get("waiting") and q.get("waitingSince"))
        return any(s and s > seeded.get("at", "") for s in stamps) or bool(
            q.get("supersededBy")
        )

    reopened = {n: (rnd, was) for n, rnd, was, _ in reopened_entries(text or "")}
    numbers = ledger_numbers(text)

    def held_open(q, status, res, page_res):
        entry = reopened.get(f"Q{numbers[q['id']]}")
        tags = parse_tags(split_tags(res)[1], q["id"], "the ledger")
        if status != "open" or not entry or "reopened" not in tags:
            return False
        rnd, was = entry
        posted = [
            r["at"]
            for r in doc.get("rounds") or []
            if r.get("at") and (r.get("round") or 0) >= rnd
        ]
        stamps = [
            x.get("updatedAt") for x in (responses.get(q["id"]), q.get("terminal")) if x
        ]
        if posted and any(s and s > min(posted) for s in stamps):
            return False
        return split_lead(split_tags(drop_stale(page_res))[0])[1] == was

    rows = []
    tails = {i: split_tags(res)[1] for i, (_, _, _, res) in old.items()}
    for r in register(doc, resp, pos, tails):
        q = r["q"]
        rnd, added = q.get("round") or 1, q.get("addedInRound")
        page = {
            "status": r["status"],
            "round": round_cell(rnd, cells.get(q["id"]), added),
            "title": clean(q.get("title")),
            "resolution": r["resolution"],
        }
        row = dict(page, n=r["n"], id=q["id"], short=clean(q.get("short")), page=page)
        row["readable"] = r["display"]
        if q["id"] in old:
            status, cell, title, res = old[q["id"]]
            row.update(round=round_cell(rnd, cell, added), title=title or page["title"])
            if (
                status not in UNSETTLED
                and status != page["status"]
                and not page_decided(q)
            ):
                row.update(status=status, resolution=res, readable=None)
            elif held_open(q, status, res, page["resolution"]):
                row.update(status=status, resolution=res, readable=None, reopen=True)
        rows.append(row)
    for i in extra:
        status, cell, title, res = old[i]
        rows.append(
            {
                "n": f"Q{pos[i]}",
                "id": i,
                "status": status,
                "round": cell,
                "title": title,
                "resolution": res,
                "short": title,
            }
        )
    rows.sort(key=lambda r: int(r["n"][1:]))
    return doc, rows, _merge_notes(rows, old, text)


def register_lines(rows, gaps):
    """The register's lines: each row's, with each declared gap line (gap_lines' tuples) right
    before the first row numbered past its range, in range order, and after the last row when
    none is."""
    gaps = sorted(gaps, key=lambda g: (g[1], g[2]))
    out = []
    for r in rows:
        while gaps and gaps[0][1] < int(r["n"][1:]):
            out.append(gaps.pop(0)[3])
        out.append(row_line(r))
    return out + [g[3] for g in gaps]


def page_held(d):
    """Every Q<N> number the data dir has recorded: its questions and the ids they name, every
    event, every round's restate lists, the import's rows and the last ledger check's rows."""
    doc = load_json(Path(d) / "questions.json", {"questions": []})
    resp = load_json(Path(d) / "responses.json", EMPTY_RESPONSES)
    seeded = (doc.get("meta") or {}).get("seededFrom") or {}
    ids = [e.get("id") for e in resp.get("events") or []]
    for q in doc.get("questions") or []:
        ids += [
            q.get("id"),
            q.get("supersedes"),
            q.get("followUpOf"),
            *(q.get("dependsOn") or []),
        ]
    for r in doc.get("rounds") or []:
        restate = r.get("restate") or {}
        ids += [*(restate.get("decided") or []), *(restate.get("open") or [])]
    for key in ("rows", "roundCells", "tags"):
        ids += list(seeded.get(key) or {})
    ids += ((doc.get("meta") or {}).get("ledgerSync") or {}).get("rows") or []
    return {int(i[1:]) for i in ids if isinstance(i, str) and QN.match(i)}


def never_assigned(d, rows, gaps, text):
    """`- gap | Q<a>-Q<b> | never assigned` lines for each run of numbers below the highest row
    that no row, no gap line and nothing the data dir recorded (page_held) holds, and that is
    above the highest number the ledger's current text holds (highest_id). A row dropped from
    below that floor still fails the gate; a row the ledger once held above it, deleted before
    this export with no record in the data dir, is declared."""
    nums = {int(r["n"][1:]) for r in rows}
    floor = highest_id(text) if text else 0
    held = nums | page_held(d)
    missing = [
        n
        for n in range(floor + 1, max(nums, default=0))
        if n not in held and not any(a <= n <= b for a, b, _, _ in gaps)
    ]
    runs = []
    for n in missing:
        if runs and runs[-1][1] == n - 1:
            runs[-1][1] = n
        else:
            runs.append([n, n])
    return [(a, b, None, f"- gap | Q{a}-Q{b} | never assigned") for a, b in runs]


def export_ledger(d, text=None, where="the ledger"):
    gaps = gap_lines(text or "", where)
    doc, rows, _ = merged_register(d, text)
    gaps += never_assigned(d, rows, gaps, text)
    title = (doc.get("meta") or {}).get("title")
    out = ["# Interview ledger", ""]
    if title:
        out += [para(title), ""]
    out += ["**Decision tree:**", ""]
    for r in rows:
        mark = " " if r["status"] in UNSETTLED else "x"
        out.append(f"- [{mark}] {r['n']} {r['short']}: {r['status']}")
    out += ["", *carried_section(text, "problems"), "## Open-question register", ""]
    out += register_lines(rows, gaps)
    out += ["", "### Deferred questions", ""]
    retired = [r for r in rows if r["status"] in ("deferred", "blocked")]
    out += [f"- {r['n']}: {r['title']}" for r in retired] or ["- none"]
    tail = [line for name in CARRIED for line in carried_section(text, name)]
    return "\n".join(out + (["", *tail[:-1]] if tail else [])) + "\n"


CARRIED = (
    "owner session",
    "self-answered facts",
    "assumption sweep",
    "glossary lookup",
    "adr outcomes",
    "round counts",
    "reopened answers",
)


def carried_section(text, name):
    """The lines of the ledger section headed `name` (the first one outside fences), heading
    through its last non-blank line, then one blank line; [] with no such section. export_ledger
    writes the ledger's `## Problems` and each CARRIED section back with it, as sync-ledger
    leaves them."""
    lines = (text or "").splitlines()
    heads = headings(lines)
    own = [h for h, _, t in heads if t == name]
    if not own:
        return []
    start, end = section_span(heads, own[0], len(lines))
    body = lines[start:end]
    while body and not body[-1].strip():
        body.pop()
    return [*body, ""]


RECAP_ANSWER_STEPS = (240, 120, 60, 30)


def clip(text, n):
    return text if len(text) <= n else text[: max(n - 1, 0)].rstrip() + "…"


def recap_answer(r):
    """A row's answer as the recap shows it: its readable form, else its named-field resolution
    read back through parse_named into readable(), else its resolution as the ledger wrote it."""
    if r.get("readable"):
        return r["readable"]
    body = split_tags(r["resolution"])[0]
    try:
        named = parse_named(LEAD.sub(r"\2", body, count=1), "the ledger")
    except SystemExit:
        named = None
    return readable(r["status"], *named) if named else clean(body)


def recap_rows(d, text=None):
    """The register rows a recap reads: merged_register's, or with no data dir (d None, the
    terminal lane) the ledger text's own rows, each with n, status, title and resolution."""
    if d is not None:
        return merged_register(d, text)[1]
    rows = [
        {"n": f"Q{n}", "status": status, "title": title, "resolution": res}
        for n, status, _, title, res, _ in parse_register(text or "")
    ]
    return sorted(rows, key=lambda r: int(r["n"][1:]))


def recap_state(rows):
    """{Q<N>: `<status>: <question> (<answer>)`, uncut} of recap_rows' rows: what a recap saves
    beside the ledger, so the next `changed` recap can tell which rows changed since."""
    return {r["n"]: f"{r['status']}: {r['title']} ({recap_answer(r)})" for r in rows}


def first_recap_state(saved, rows):
    """The recap state to save for the terminal lane: each row as the user first saw it, that
    is its `saved` value (an earlier first_recap_state, or an older ledger's last recap) when
    it has one, else its recap_state now, so Changed after you first saw it keeps comparing
    against the first recap."""
    return {**recap_state(rows), **(saved or {})}


def confirmation_recap(d, cap, text=None, since=None, ledger=None):
    """(recap, fits): the confirmation gate's recap and whether it fits `cap` characters. With
    no data dir (the terminal lane) it is plain_recap of the ledger text, never cut. With one
    (the page lane, whose Brief reads its Decisions from this recap) it is one
    `Q<N> <status>: <question> (<answer>)` line per live question, with every withdrawn row
    collapsed into one closing line and the answer length stepped down until the recap fits;
    with `since` (the recap_state an earlier recap saved) it lists only the rows whose status,
    question or answer changed since then, and closes with one `Unchanged since the last recap
    (N): <count> <status>, ...` line for the rest."""
    if d is None:
        out = plain_recap(text, since, ledger)
        return out, len(out) <= cap
    rows = recap_rows(d, text)
    state = recap_state(rows)
    kept = {
        n for n, line in state.items() if since is not None and since.get(n) == line
    }
    same = [r for r in rows if r["n"] in kept]
    shown = [r for r in rows if r["n"] not in kept]
    live = [r for r in shown if r["status"] != "withdrawn"]
    gone = [r["n"] for r in shown if r["status"] == "withdrawn"]
    counts = Counter(r["status"] for r in same)
    out = ""
    for n in RECAP_ANSWER_STEPS:
        lines = [
            f"{r['n']} {r['status']}: {clip(r['title'], n)} "
            f"({clip(recap_answer(r), n)})"
            for r in live
        ]
        if gone:
            lines.append(f"Withdrawn ({len(gone)}): {', '.join(gone)}")
        if same:
            tally = ", ".join(f"{c} {s}" for s, c in sorted(counts.items()))
            lines.append(f"Unchanged since the last recap ({len(same)}): {tally}")
        out = "\n".join(lines) + "\n"
        if len(out) <= cap:
            return out, True
    return out, False


LOOSE_TAGS = re.compile(rf"\s+((?:{TAG})(?:(?:;\s*|\s+)(?:{TAG}))*)$")
CITES = re.compile(
    r"^(?:answered through|merged into|folded into|superseded by|see) (Q[1-9][0-9]*)\b[:;,]?\s*",
    re.IGNORECASE,
)
PART_OF = re.compile(r"\s*\(part of (Q[1-9][0-9]*)\)")
EVIDENCE = re.compile(r"^answered-from-[a-z-]+:\s*")
ARBITER_TEXT = re.compile(r"\**arbiter: ([^*;]+?)\**(?=;|$)")
NO_ANSWER = "no answer yet"


def row_tags(res):
    """(resolution, {tag name: value}) of a register resolution, its tags peeled whether a `; `
    or, as hand-written ledgers have it, a space sets them off."""
    body, tail = split_tags(drop_stale(res))
    if not tail:
        m = LOOSE_TAGS.search(body)
        body, tail = (body[: m.start()], m.group(1)) if m else (body, "")
    tags = {}
    for m in re.finditer(TAG, tail):
        name, _, value = m.group(0).partition(":: ")
        tags[name] = value
    return body, tags


def decision_words(answer):
    """An answer without the word naming its kind: `accepted: X` is X, `alt b: X` is X."""
    alt = ALT.match(answer)
    if alt:
        return alt.group(2) or f"option {alt.group(1)}"
    word, sep, rest = answer.partition(": ")
    if sep and word in (
        "accepted",
        "hedged",
        "free-text",
        "deferred",
        "auto-resolved (unattended)",
    ):
        return rest
    return "" if answer == "deferred" else answer


def arbiter_words(m):
    who = m.group(1).strip()
    return (
        "left for you to decide later" if who == "USER-RESERVED" else f"left to {who}"
    )


def plain_answer(r, body):
    """(a row's answer in plain words, its unconfirmed commitments): no status word, field
    name, escape or tag; a confirmed commitment folds in as `also:`."""
    try:
        named = parse_named(body, "the ledger")
    except SystemExit:
        named = None
    if not named:
        text = ARBITER_TEXT.sub(arbiter_words, clean(EVIDENCE.sub("", body)))
        return decision_words(text), []
    fields, marked = named
    answer, note = fields.get("answer") or "", fields.get("note")
    parts = []
    if fields.get("proposal") is not None:
        parts.append(
            f"the plan proposes {fields['proposal']} in place of {fields['was']}"
        )
    who, _, waits = (fields.get("hold") or "").partition(" ")
    if waits:
        parts.append(
            f"waiting for you: {waits}" if who == "user" else f"waiting on {waits}"
        )
    parts.append(decision_words(answer))
    if note:
        parts.append(
            f"your condition: {note}" if answer.startswith("hedged: ") else note
        )
    if r["status"] == "deferred" and note is None:
        parts.append("left for you to decide later")
    confirmed = [c for ok, c in marked if ok]
    unconfirmed = [c for ok, c in marked if not ok]
    if confirmed:
        parts.append("also: " + "; ".join(confirmed))
    if unconfirmed:
        parts.append("not yet confirmed: " + "; ".join(unconfirmed))
    return clean("; ".join(p for p in parts if p)), unconfirmed


def plain_title(title):
    return PART_OF.sub("", clean(title)).rstrip().rstrip("?").rstrip()


def section_body(text, name):
    """The lines under the ledger's first section headed `name` (lowercase), blank ones left
    out; [] with no such section."""
    lines = (text or "").splitlines()
    heads = headings(lines)
    own = [h for h, _, t in heads if t == name]
    if not own:
        return []
    start, end = section_span(heads, own[0], len(lines))
    return [x.strip() for x in lines[start + 1 : end] if x.strip()]


def terms_and_adrs(text):
    """`<term>: <definition>` for each agreed Terminology matrix row, then `<decision>:
    <outcome>` for each `## ADR outcomes` entry, or one `ADRs: none recorded` line when no entry
    carries a `record:` verdict."""
    out = []
    for line in section_body(text, "terminology matrix"):
        cells = [c.strip() for c in line.strip("|").split("|")]
        if line.startswith("|") and len(cells) >= 4 and cells[-1].lower() == "agreed":
            out.append(f"{cells[0]}: {cells[1]}")
    adrs = []
    for line in section_body(text, "adr outcomes"):
        if not line.startswith("- "):
            continue
        left, sep, right = line[2:].partition(" | ")
        if not sep:
            adrs.append(left)
            continue
        named = re.search(r"\(([^()]*)\)", left)
        name = (
            named.group(1) if named else re.sub(r"\bQ[0-9]+\b[/,\s]*", "", left).strip()
        )
        adrs.append(f"{name}: {right}" if name else right)
    if adrs and not any(": record: " in f": {x}" for x in adrs):
        adrs = ["ADRs: none recorded"]
    return out + adrs


def fact_count(text):
    """How many `## Self-answered facts` rows the ledger holds."""
    return sum(
        bool(re.match(r"^-\s+F[0-9]+\s*\|", line))
        for line in section_body(text, "self-answered facts")
    )


AGENT_MARK = re.compile(r"[;\s]*\bdecided-by::? agent\b")
TOPIC_WORDS = 8
PROVENANCE = re.compile(
    r"\s*\((?:[^()]*\bround [0-9]+\b|accepted with Q[0-9]+)[^()]*\)"
)


def title_words(title):
    """The topic of a row with no tag: its title up to the first comma, colon or question mark
    within TOPIC_WORDS words, else its first TOPIC_WORDS words."""
    words = plain_title(title).split()[:TOPIC_WORDS]
    for i, word in enumerate(words):
        if word[-1] in ",:?":
            return " ".join([*words[:i], word[:-1]])
    return " ".join(words)


def bare_answer(answer, n=None):
    """An answer without who said it when, the user's quotes or a closing `(Q<N>)` naming its
    own row: the confirmation shows the outcome only."""
    text = (
        PROVENANCE.sub("", answer)
        .replace('"', "")
        .replace("\u201c", "")
        .replace("\u201d", "")
    )
    if n:
        text = re.sub(rf"\s*\({n}\)$", "", text.rstrip())
    return re.sub(r"\s+([;,.])", r"\1", re.sub(r"\s{2,}", " ", text)).strip()


def first_seen_answer(saved, r):
    """The answer in plain words that a saved recap_state line holds for row r: the text after
    its current title, else, when the title changed, the line's trailing parenthesized group;
    None when neither can be read, so no question text stands in for the answer."""
    rest = saved.partition(": ")[2]
    head = f"{r['title']} ("
    if rest.startswith(head) and rest.endswith(")"):
        was = rest[len(head) : -1]
    else:
        tail = re.search(r"\(((?:[^()]|\([^()]*\))*)\)$", rest)
        if not tail:
            return None
        was = tail.group(1)
    return bare_answer(decision_words(was), r["n"]) or NO_ANSWER


def plain_recap(text, since=None, ledger=None):
    """The terminal lane's confirmation recap of a ledger, each part only when it has a line:
    Needs your eye (open, blocked, hedged, reopened and user-reserved deferred rows, unconfirmed
    commitments, then the ledger's `## Captured assumptions`), Decided (`<topic>: <answer>
    (Q<N>)` per other answered row, `decided-by: agent` rows included, then one count line
    for self-answered facts naming `ledger`), Deferred (`<topic> -> <arbiter>`), Changed after you first saw it, and Terms and ADRs. A
    row's topic is its `topic::` tag, else title_words of its title; no line holds its question
    text, and bare_answer drops each answer's provenance and quotes. A commitment part
    (`(part of Q<N>)`) and a row whose answer opens by citing Q<N> (`answered through Q<N>:
    ...`) join Q<N>'s line, withdrawn rows are left out, and no answer is cut. With `since`
    (first_recap_state's saved rows) a line holding a row whose recap_state differs from its
    saved one moves to Changed after you first saw it, as `Q<N> <topic>: <now> (changed from
    <was>)`, the clause left out when the saved line cannot be read. Each line appears in one
    part only, and two rows with the same topic and answer keep a line each."""
    rows = recap_rows(None, text)
    by_n = {r["n"]: r for r in rows if r["status"] != "withdrawn"}
    was = {}
    for n, _, before, _ in reopened_entries(text or ""):
        was[n] = bare_answer(decision_words(row_tags(before)[0].strip()), n)
    state = recap_state(rows)
    since = since or {}

    lines = {}
    for r in by_n.values():
        lines[r["n"]] = {"n": r["n"], "parts": [], "topic": "", "eye": False}
        lines[r["n"]].update(arbiter=None, changed=False, was=None)
    for r in by_n.values():
        body, tags = row_tags(r["resolution"])
        body = split_lead(body)[1]
        part = PART_OF.search(r["title"])
        cited = CITES.match(body)
        key = (part or cited) and (part or cited).group(1)
        own = key not in lines or key == r["n"]
        key = r["n"] if own else key
        answer, unconfirmed = plain_answer(
            r, body[cited.end() :] if cited and not own else body
        )
        answer = bare_answer(AGENT_MARK.sub("", answer), key)
        unsettled = r["status"] in (*UNSETTLED, "discussing")
        reopened = "reopened" in tags or r["n"] in was
        if reopened:
            before = was.get(r["n"])
            answer += (
                f" (changed from {before} after a new finding)"
                if before
                else (" (answered again after a new finding)")
            )
        said = answer or (NO_ANSWER if unsettled else "")
        line = lines[key]
        if own:
            line["parts"].insert(0, said)
            line["topic"] = tags.get("topic") or title_words(r["title"])
            arbiter = ARBITER_TEXT.search(body)
            if r["status"] == "deferred" and arbiter:
                who = arbiter.group(1).strip()
                line["arbiter"] = None if who == "USER-RESERVED" else who
        elif part:
            line["parts"].append(f"{title_words(r['title'])}: {said}" if said else "")
        elif said:
            line["parts"].append(said)
        line["eye"] |= bool(
            unsettled
            or r["status"] == "blocked"
            or (r["status"] == "deferred" and not line["arbiter"])
            or (body.startswith(("hedged: ", "answer:: hedged: ")))
            or reopened
            or unconfirmed
        )
        moved = r["n"] in since and since[r["n"]] != state[r["n"]]
        line["changed"] |= moved
        if moved and own:
            line["was"] = first_seen_answer(since[r["n"]], r)
    shown = []
    for x in (x for x in lines.values() if x["topic"]):
        said = "; ".join(p for p in x["parts"] if p)
        x["said"] = f"{x['topic']}: {said}" if said else x["topic"]
        shown.append(x)
    changed = [
        f"{x['n']} {x['said']}" + (f" (changed from {x['was']})" if x["was"] else "")
        for x in shown
        if x["changed"]
    ]
    eye = [f"{x['n']} {x['said']}" for x in shown if x["eye"] and not x["changed"]]
    eye += [
        x[2:] if x.startswith("- ") else x
        for x in section_body(text, "captured assumptions")
    ]
    deferred = [
        f"{x['topic']} -> {x['arbiter']}"
        for x in shown
        if x["arbiter"] and not (x["eye"] or x["changed"])
    ]
    decided = [
        f"{x['said']} ({x['n']})"
        for x in shown
        if not (x["eye"] or x["changed"] or x["arbiter"])
    ]
    where = ledger or "the ledger"
    facts = fact_count(text)
    if facts:
        decided.append(f"Self-answered facts: {facts}, listed in {where}")
    blocks = [
        [label, *said]
        for label, said in (
            ("Needs your eye", eye),
            ("Decided", decided),
            ("Deferred", deferred),
            ("Changed after you first saw it", changed),
            ("Terms and ADRs", terms_and_adrs(text)),
        )
        if said
    ]
    return "".join(
        "\n".join([f"**{b[0]}**", *(f"- {x}" for x in b[1:])]) + "\n\n" for b in blocks
    )[:-1]


def check_ledger(text, where):
    """(heads, rows) of scan_register over the ledger's lines, or the refusal sync_ledger makes
    on the ledger text: a register heading count other than one."""
    heads, found = scan_register([line.rstrip("\r\n") for line in text.splitlines()])
    if len(heads) != 1:
        refuse(f"{len(heads)} open-question register headings, not one", where)
    return heads, found


def sync_ledger(d, text, where):
    """(text, notes): the ledger's text with its live register rows and declared gap lines, and
    nothing else, replaced by merged_register's rows and those gap lines placed as register_lines
    places them, written where the first of them stood. A register with no rows yet gets
    them under its heading, with a blank line before any text that follows, which would otherwise
    read as part of the last row's list item."""
    lines = text.splitlines(keepends=True)
    heads, found = check_ledger(text, where)
    gaps = gap_lines(text, where)
    _, rows, notes = merged_register(d, text)
    drop = {i for i, _ in found} | {g[2] for g in gaps}
    at = min(drop) if drop else heads[0] + 1
    if not drop and at < len(lines) and not lines[at].strip():
        at += 1
    eol = "\r\n" if lines and lines[0].endswith("\r\n") else "\n"
    gaps = gaps + never_assigned(d, rows, gaps, text)
    new = [line + eol for line in register_lines(rows, gaps)]
    if new and not drop and at < len(lines) and lines[at].strip():
        new.append(eol)
    keep = [line for i, line in enumerate(lines) if i not in drop]
    return "".join(keep[:at] + new + keep[at:]), notes


def held_open(r):
    """True for a row the unticked-commitment gate holds open: a decision that carries its
    commitments, no hold, and a commitment still unconfirmed."""
    return (
        r["status"] == "open"
        and r["carries"]
        and bool(r["unconfirmed"])
        and not r["q"].get("waiting")
    )


def named_risks(rows):
    """(row, commitment) for each unconfirmed commitment an answered or gated row carries."""
    return [
        (r, c)
        for r in rows
        if (r["status"] == "answered" and r["carries"]) or held_open(r)
        for c in r["unconfirmed"]
    ]


def restatement_revs(doc):
    """Every restatement, oldest first: `restatements`, plus the mirrored `restatement` of a file
    written before that list existed."""
    kept = list(doc.get("restatements") or [])
    latest = doc.get("restatement")
    if latest and not any(r.get("rev") == latest.get("rev") for r in kept):
        kept.append(latest)
    return kept


def confirmed_restatement(doc, events):
    """(latest rev, newest confirmed restatement, its Confirm event); a rev counts as confirmed
    when its newest live confirm-understanding verdict is a Confirm. Each is None when absent."""

    def confirm(r):
        live = [
            e
            for e in events
            if e.get("kind") == "confirm-understanding"
            and not e.get("withdrawn")
            and e.get("contentRev") == r["rev"]
        ]
        return live[-1] if live and live[-1].get("alt") == "confirm" else None

    revs = restatement_revs(doc)
    found = next(((r, confirm(r)) for r in reversed(revs) if confirm(r)), (None, None))
    return (revs[-1]["rev"] if revs else None), *found


def bullets(text):
    """A restated section as plain bullets that cannot turn into a heading or a fence."""
    return [
        "- " + para(re.sub(r"^(?:[-*+]\s+)?(?:\[[ xX]\]\s*)?", "", line.strip()))
        for line in str(text or "").splitlines()
        if line.strip()
    ]


LIST_ITEM = re.compile(r"^\s*[-*+]\s")
FINISH_LINE_ITEM = re.compile(r"^[-*+]\s+Finish line:", re.IGNORECASE)


def goal_lines(text):
    """The restated goal: its other lines as one paragraph, then its list items as bullets, so
    the Goal's Intent, Vision, tiebreak and Finish line lines stay separate bullets under the
    outcome."""
    lines = str(text or "").splitlines()
    prose = para(" ".join(x for x in lines if not LIST_ITEM.match(x)))
    items = bullets("\n".join(x for x in lines if LIST_ITEM.match(x)))
    return ([prose] if prose else []) + items


def goal_block(lines):
    """The Goal lines with `- Finish line: not settled yet` added when none is a Finish line item,
    and a blank line between the outcome paragraph and its list."""
    lines = list(lines)
    if not any(FINISH_LINE_ITEM.match(x) for x in lines):
        lines.append("- Finish line: not settled yet")
    first = next(i for i, x in enumerate(lines) if LIST_ITEM.match(x))
    if first:
        lines.insert(first, "")
    return lines


LEAD_QN = re.compile(r"^[\\\[(*_]*[Qq]([1-9][0-9]*)\b")
NONE_BULLET = re.compile(r"^- none\.?$", re.IGNORECASE)


def arbiter_for(user, design):
    return ARBITER_USER if user else ARBITER_DESIGN if design else ARBITER_PLAN


def restated_deferred(sections, rows):
    """The restated `deferred`, then `planningOwned`, bullets as Deferred questions entries, each
    as written (the restatement leads one with its source Q<N> where it has one) and tagged
    ARBITER_PLAN, or ARBITER_USER when its lead Q<N> is a user-reserved row or it says
    USER-RESERVED itself, else ARBITER_DESIGN when that row or the bullet names DESIGN_ROUTE.
    A bullet that only says `none` is no entry."""
    reserved = {r["n"] for r in rows if r["reserved"]}
    design = {r["n"] for r in rows if r.get("design")}
    out = []
    for b in bullets(sections.get("deferred")) + bullets(sections.get("planningOwned")):
        if NONE_BULLET.match(b):
            continue
        lead = LEAD_QN.match(b[2:])
        n = lead and f"Q{lead.group(1)}"
        user = n in reserved or "USER-RESERVED" in b
        out.append(f"{b}; {arbiter_for(user, n in design or DESIGN_ROUTE in b)}")
    return out


QN_REF = re.compile(r"(?<![A-Za-z0-9])[Qq]([1-9][0-9]*)\b")
SUPERSEDED = re.compile(r"^superseded by ([^\s;]+)")


def carried_rows(sections, rows):
    """The Q<N> of each row a restated constraints or decisions line names and holds the whole
    current answer of; its own Constraints line would say it twice. A recap line cut short, or
    written before the answer changed, carries nothing."""
    lines = bullets(sections.get("constraints")) + bullets(sections.get("decisions"))
    return {r["n"] for r in rows if any(carries(b, r) for b in lines)}


def carries(line, r):
    """True when a restated line names row r's Q<N> and holds its whole current answer."""
    named = {f"Q{m.group(1)}" for m in QN_REF.finditer(line)}
    return bool(r["readable"]) and r["n"] in named and r["readable"] in line


def why_of(r):
    """The question's basis for a row that took the recommendation, else ''."""
    took = r.get("decision") in ("accept", "hedged")
    return clean(r["q"].get("basis")) if took else ""


def with_whys(lines, rows, given):
    """Each restated line, followed by a `why:` sub-bullet for each row it carries that has a
    why_of, once per row across calls; `given` collects the rows that have one."""
    whys = [(r, why_of(r)) for r in rows]
    out = []
    for b in lines:
        out.append(b)
        for r, basis in whys:
            if basis and r["n"] not in given and carries(b, r):
                given.add(r["n"])
                out.append(f"  - {brief_label(r)} why: {basis}")
    return out


def replacements(rows):
    """{Q<N>: the Q<N> that replaced it} for each row whose question a newer one in the register
    superseded (its supersededBy, or a ledger-only row's `superseded by <id>` answer). Such a row
    stays in the ledger and out of the Brief."""
    by_id = {r["q"]["id"]: r["n"] for r in rows}
    out = {}
    for r in rows:
        new = r["q"].get("supersededBy")
        if not new and r["status"] == "withdrawn":
            m = SUPERSEDED.match(r["readable"])
            new = m.group(1) if m else None
        if new in by_id:
            out[r["n"]] = by_id[new]
    return out


OPEN_RECAP = re.compile(r"^(?:[-*+]\s+)?(Q[1-9][0-9]*) open: (.*)\)$")


def recap_head(said, answer):
    """The question part of a recap line's `<question> (<answer>` text, through the `(` and any
    `[id] ` lead, when the answer it shows is `answer` as it read before its commitments were
    ticked, or that answer cut short; else None."""
    base = answer.rpartition("; confirmed: ")[0]
    for m in re.finditer(r"\((\[[^\]\s]+\] )?", said) if base else ():
        shown = said[m.end() :]
        whole = shown == base or shown.startswith(base + "; confirmed: ")
        cut = (
            shown.endswith("…") and shown[:-1].strip() and answer.startswith(shown[:-1])
        )
        if whole or cut:
            return said[: m.end()]
    return None


def ticked_recap(text, rows):
    """The restated decisions recap, each line written while unticked commitments held its row
    open rewritten as `answered` with the row's whole answer once they are ticked, as "Tick
    these and confirm" does after the recap was taken. A line whose answer changed is kept."""
    by_n = {r["n"]: r for r in rows}
    out = []
    for line in str(text or "").splitlines():
        m = OPEN_RECAP.match(line.strip())
        r = by_n.get(m.group(1)) if m else None
        ticked = r and r["status"] == "answered" and r["carries"] and r["confirmed"]
        head = recap_head(m.group(2), r["readable"]) if ticked else None
        if head is not None:
            line = f"{m.group(1)} answered: {head}{r['readable']})"
        out.append(line)
    return "\n".join(out)


def marked_decisions(sections, replaced):
    """The restated decisions recap, each line a replacing row leads ending `; replaces Q<N>`
    with the rows it superseded, unless the line already says so."""
    olds_of = {}
    for old, new in replaced.items():
        olds_of.setdefault(new, []).append(old)
    out = []
    for b in bullets(sections.get("decisions")):
        lead = LEAD_QN.match(b[2:])
        said = re.search(r"\breplaces\b(.*)$", b, re.IGNORECASE)
        olds = [
            n
            for n in olds_of.get(f"Q{lead.group(1)}" if lead else "", [])
            if not (said and re.search(rf"\b{n}\b", said.group(1), re.IGNORECASE))
        ]
        out.append(f"{b}; replaces {', '.join(olds)}" if olds else b)
    return out


CONSTRAINT_ROW = re.compile(r"^\s*[-*+]\s+(C[0-9]+)\s*\|(.*)$")


def ledger_constraints(text):
    """(id, bullet) for each `- C<N> | status | constraint | source` row under a ledger's
    `## Constraint ledger` heading, outside fenced blocks; none when the section is absent."""
    out, fenced, inside = [], False, False
    for line in (text or "").splitlines():
        if FENCE.match(line):
            fenced = not fenced
            continue
        if fenced:
            continue
        if re.match(r"^#+\s", line):
            inside = "constraint ledger" in line.lower()
            continue
        m = CONSTRAINT_ROW.match(line) if inside else None
        if not m:
            continue
        cells = [c.strip() for c in m.group(2).split("|")]
        status, rest = cells[0], [c for c in cells[1:] if c]
        body = rest[0] if rest else status
        source = f" ({'; '.join(rest[1:])})" if len(rest) > 1 else ""
        label = f" ({status})" if rest and status else ""
        out.append((m.group(1), f"- {m.group(1)}{label}: {para(body + source)}"))
    return out


def ledger_row(n, qid, status, title, res):
    """A brief row for a question only the ledger has, in the shape register() gives a page one."""
    lead = LEAD.match(res)
    text = split_tags(lead.group(2) if lead else res)[0]
    body = note = clean(text)
    try:
        named = parse_named(text, f"ledger row {n}")
    except SystemExit:
        named = None
    if named:
        fields, marked = named
        body = clean(readable(status, fields, marked))
        answer = fields.get("answer") or ""
        note = clean(
            answer.removeprefix("deferred: ")
            if answer.startswith("deferred: ")
            else fields.get("note") or body
        )
    return {
        "n": n,
        "q": {"id": qid, "short": clean(title), "title": clean(title)},
        "status": status,
        "readable": body,
        "note": note,
        "reserved": "USER-RESERVED" in body,
        "design": DESIGN_ROUTE in body,
        "confirmed": [],
        "unconfirmed": [],
        "carries": False,
    }


def unanswered_asks(doc, events):
    """Each Notes line Claude posted with needsAnswer that no live note from the user answers.
    Each user note answers the oldest ask still open at or before it, so two asks need two
    notes; the page pins the same asks as loose ends."""
    notes = doc.get("notes") or []
    thread = sorted(
        [
            (str(n.get("at") or ""), 0, i)
            for i, n in enumerate(notes)
            if n.get("needsAnswer")
        ]
        + [
            (str(e.get("at") or ""), 1, 0)
            for e in events
            if e.get("kind") == "note" and not e.get("withdrawn")
        ]
    )
    waiting = []
    for _, by_user, i in thread:
        if by_user:
            waiting = waiting[1:]
        else:
            waiting.append(notes[i])
    return waiting


def brief_label(r):
    """A row's Q<N>, with its own id beside it when the register numbers it differently."""
    qid = r["q"]["id"]
    return r["n"] if r["n"] == qid else f"{r['n']} [{clean(qid)}]"


USER_WORDS = {
    "ask": "asked",
    "note": "note",
    "own": "own answer",
    "accept": "accepted with note",
    "alt": "chose ({alt}) with note",
    "hedged": "accepted on condition",
}
CHOICE_WORDS = ("accept", "alt", "hedged")


def user_words(rows, events, intent):
    """One Intent bullet per live ask, note, own event and choice typed with a note, in event
    order: its question's Q<N> (a note names none) and its text as typed, whitespace runs one
    space. An undone or withdrawn event is left out, and so are a choice repeating a line already
    listed and the note that gave the intent paragraph; a repeated ask, note or own answer is
    listed again."""
    labels = {r["q"]["id"]: brief_label(r) for r in rows}
    undone = {e.get("undoSeq") for e in events if e.get("kind") == "undo"}
    said = " ".join(str(intent or "").split())
    out = []
    for e in sorted(events, key=lambda e: e.get("seq") or 0):
        kind, text = e.get("kind"), " ".join(str(e.get("text") or "").split())
        if kind not in USER_WORDS or not text:
            continue
        if e.get("withdrawn") or e.get("seq") in undone:
            continue
        if kind == "note" and text == said:
            continue
        qid = e.get("id")
        where = f"{labels.get(qid) or clean(qid)} " if qid else ""
        label = USER_WORDS[kind].format(alt=clean(e.get("alt")))
        line = f"- {where}{label}: {text}"
        if kind in CHOICE_WORDS and line in out:
            continue
        out.append(line)
    return out


def constraint_lines(r, carried):
    """An answered row's Constraints line, then, when the row took the recommendation, its
    `why:` line from the question's basis. A row a restated line carries has neither here:
    with_whys puts its `why:` under that line."""
    if r["n"] in carried:
        return []
    basis = why_of(r)
    line = f"- {brief_label(r)} {clean(r['q'].get('short'))}: {r['readable']}"
    return [line, f"  - why: {basis}"] if basis else [line]


def export_brief(d, text=None):
    """The Brief. With a ledger's text it numbers the questions as that ledger's register does
    and carries the rows only the ledger has, so each Q<N> is the one the gate reads there."""
    doc, resp = read(d)
    old = ledger_register(text) if text is not None else {}
    page_ids = {q["id"] for q in doc.get("questions") or []}
    extra = [i for i in old if i not in page_ids]
    pos = page_numbering(doc, extra, text)
    rows = register(doc, resp, pos)
    for i in extra:
        status, _, title, res = old[i]
        rows.append(ledger_row(f"Q{pos[i]}", i, status, title, res))
    rows.sort(key=lambda r: int(r["n"][1:]))
    latest, restated, sign = confirmed_restatement(doc, resp.get("events") or [])
    sections = (restated or {}).get("sections") or {}
    if sections.get("decisions"):
        sections = dict(sections, decisions=ticked_recap(sections["decisions"], rows))
    count = {
        s: sum(1 for r in rows if r["status"] == s) for s in (*SETTLED, *UNSETTLED)
    }
    answered = [r for r in rows if r["status"] == "answered"]
    replaced = replacements(rows)
    confirmed = [(r, c) for r in rows if r["n"] not in replaced for c in r["confirmed"]]
    risks = named_risks(rows)
    gated = [brief_label(r) for r in rows if held_open(r)]
    superseded = count["superseded-by-plan"]
    out = ["## Brief", "", "### TLDR", "", *bullets(sections.get("tldr"))]
    out.append(
        f"- {len(rows)} question{'' if len(rows) == 1 else 's'}: {count['answered']} answered, {count['deferred']} deferred, "
        f"{count['blocked']} blocked, {count['withdrawn']} withdrawn, {count['open']} open"
        + (f", {superseded} superseded-by-plan" if superseded else "")
    )
    out.append(
        f"- {len(confirmed)} commitment{'' if len(confirmed) == 1 else 's'} confirmed; {len(risks)} unconfirmed, carried as named risks"
    )
    if gated:
        out.append(
            f"- {', '.join(gated)}: decided, open until its commitments are confirmed"
        )
    out += [
        f"- {brief_label(r)} confirmed so far: {'; '.join(clean(c) for c in r['confirmed'])}"
        for r in rows
        if r["confirmed"] and r["status"] not in ("answered", "withdrawn")
    ]
    if latest is None:
        stamp = "UNCONFIRMED (no restatement posted)"
    elif restated and restated["rev"] == latest:
        stamp = f"confirmed at rev {latest}, {sign.get('at', '')}".rstrip(", ")
    elif restated:
        stamp = (
            f"UNCONFIRMED (latest rev {latest}); the sections below are from "
            f"confirmed rev {restated['rev']}"
        )
    else:
        stamp = f"UNCONFIRMED (latest rev {latest}); no rev was confirmed"
    out.append(f"- Restatement: {stamp}")
    title = (doc.get("meta") or {}).get("title") or "Interview decisions"
    out.append(f"- Page title: {para(title)}")
    unset_problem = [f"- {f}: unknown" for f in PROBLEM_FIELDS]
    out += ["", "### Problem", "", *(bullets(sections.get("problem")) or unset_problem)]
    out += ["", "### Intent", "", para(sections.get("intent")) or "none stated"]
    words = user_words(rows, resp.get("events") or [], sections.get("intent"))
    out += ["", *words] if words else []
    out += [
        "",
        "### Goal",
        "",
        *goal_block(goal_lines(sections.get("goal")) or [para(title)]),
        "",
    ]
    out += [
        "### Work size",
        "",
        *(
            bullets(sections.get("workSize"))
            or [f"- {f}: not assessed" for f in WORK_SIZE_FIELDS]
        ),
    ]
    out += ["", "### Constraints", ""]
    recorded = []
    if not bullets(sections.get("constraints")):
        page = doc.get("constraints") or []
        recorded = [f"- {c['id']}: {para(c['text'])}" for c in page]
        seen = {c["id"] for c in page}
        recorded += [b for i, b in ledger_constraints(text) if i not in seen]
    carried = carried_rows(sections, answered)
    given = set()
    out += [
        *with_whys(bullets(sections.get("constraints")), answered, given),
        *recorded,
        *(line for r in answered for line in constraint_lines(r, carried)),
    ] or ["- none recorded"]
    decisions = with_whys(marked_decisions(sections, replaced), answered, given)
    if decisions:
        out += ["", "### Decisions", "", *decisions]
    criteria = bullets(sections.get("acceptance"))
    out += ["", "### Acceptance criteria", ""]
    out += (
        [*criteria, ""]
        if criteria
        else ["- none recorded in the interview surface", ""]
    )
    out += ["### Captured assumptions", ""]
    lines = [
        f"- risk: {clean(c)} (unconfirmed); from {brief_label(r)}" for r, c in risks
    ]
    lines += [
        f"- asked in Notes, not answered: {clean(n.get('text'))}"
        for n in unanswered_asks(doc, resp.get("events") or [])
    ]
    out += lines or ["- none"]
    out += ["", "### Out-of-scope", ""]
    archived = [
        r for r in rows if r["status"] == "withdrawn" and r["n"] not in replaced
    ]
    out += [
        *bullets(sections.get("outOfScope")),
        *(
            f"- {brief_label(r)} {clean(r['q'].get('title'))}: {r['readable']}"
            for r in archived
        ),
    ] or ["- none"]
    verdicts = [
        b for b in bullets(sections.get("adrVerdicts")) if not NONE_BULLET.match(b)
    ]
    if verdicts:
        out += ["", "### ADR verdicts", "", *verdicts]
    out += ["", "### Deferred questions", ""]
    retired = [r for r in rows if r["status"] in ("deferred", "blocked")]
    for r in retired:
        until = r["note"] or "the user revisits it"
        arbiter = arbiter_for(r["reserved"], r.get("design"))
        out.append(
            f"- {brief_label(r)}: {clean(r['q'].get('title'))}, defer until {until}; {arbiter}"
        )
    restated_rows = restated_deferred(sections, rows)
    out += restated_rows
    if not retired and not restated_rows:
        out.append("- none")
    out += ["", "## Plan", ""]
    return "\n".join(out)


BRIEF_HEADING = re.compile(r"^##\s+brief\s*$", re.IGNORECASE)
HEADING = re.compile(r"^(#{1,6})\s")
FENCE_RUN = re.compile(r"^\s*(`{3,}|~{3,})(.*)$")


def merge_brief(plan, brief, where):
    """PLAN.md's text with its `## Brief` section replaced by export_brief's. The section runs from
    the `## Brief` heading to the next `#` or `##` heading outside a fenced block, or to the end.
    Text between that heading and the section's first subheading, such as a start-fresh
    scope-change note, stays as written, as does every byte outside the section; the new lines take
    the file's line ending. A fence closes as the register gate closes one: on a run of its own
    character at least as long, with nothing after it. Refuses a file with no `## Brief` heading,
    more than one, or a fence that never closes, which would hide the headings after it."""
    section = brief[: brief.rindex("\n## Plan\n")].rstrip("\n").split("\n")
    lines = [x for x in re.split(r"(?<=\n)", plan) if x]
    heads, fence = [], None
    for i, line in enumerate(lines):
        bare = line.rstrip("\r\n")
        run = FENCE_RUN.match(bare)
        if run and fence is None:
            fence = (run.group(1)[0], len(run.group(1)))
            continue
        if fence is not None:
            if (
                run
                and run.group(1)[0] == fence[0]
                and len(run.group(1)) >= fence[1]
                and not run.group(2).strip()
            ):
                fence = None
            continue
        m = HEADING.match(bare)
        if m:
            heads.append((i, len(m.group(1)), bare))
    if fence is not None:
        refuse(
            "a fenced block that never closes (it hides every heading after it)", where
        )
    starts = [i for i, _, text in heads if BRIEF_HEADING.match(text)]
    if not starts:
        refuse("no `## Brief` heading outside a fenced block", where)
    if len(starts) > 1:
        refuse(
            f"{len(starts)} `## Brief` headings (lines {', '.join(str(i + 1) for i in starts)})",
            where,
        )
    start = starts[0]
    after = [(i, level) for i, level, _ in heads if i > start]
    stop = next((i for i, level in after if level <= 2), len(lines))
    first = min([i for i, _ in after] + [stop])
    nl = "\r\n" if "\r\n" in plan else "\n"
    keep = lines[start + 1 : first]
    if any(x.strip() for x in keep):
        keep[-1] = keep[-1] if keep[-1].endswith("\n") else keep[-1] + nl
        if keep[-1].strip():
            keep.append(nl)
        head = section[0] + nl + "".join(keep)
        section = section[2:]
    else:
        head = ""
    block = head + nl.join(section) + nl + (nl if stop < len(lines) else "")
    return "".join(lines[:start]) + block + "".join(lines[stop:])


def esc(s):
    return html.escape(str(s if s is not None else ""), quote=True)


def render_visual(v, d):
    """One visual as HTML; a file visual inside data dir d is inlined like inline content."""
    fmt = v.get("format") or v.get("kind") or ""
    name = esc(v.get("title") or v.get("id"))
    head = f"<h4>{name} <small>({esc(fmt)})</small></h4>"
    content = v.get("content")
    if "file" in v:
        file = v["file"]
        raw = read_visual_file(d, file)
        itype = IMAGE_TYPES.get(Path(str(file)).suffix.lower())
        if raw is None or len(raw) > MAX_VISUAL_FILE or (fmt == "image" and not itype):
            return head + (
                f"<p>File <code>{esc(file)}</code> in the data dir, not inlined: it is outside "
                f"the data dir, missing, over {MAX_VISUAL_FILE // 2**20} MB, or not an image type.</p>"
            )
        head += f"<p class=muted>File <code>{esc(file)}</code></p>"
        content = (
            f"data:image/{itype};base64,{base64.b64encode(raw).decode('ascii')}"
            if fmt == "image"
            else raw.decode("utf-8", "replace")
        )
    if not isinstance(content, str):
        content = json.dumps(content, indent=2, ensure_ascii=False)
    if fmt in ("svg", "html"):
        if fmt == "html" and SCRIPT_TAG.search(content):
            head += "<p class=muted>This visual needs JavaScript, which the report does not run.</p>"
        return (
            head
            + f'<iframe sandbox="" title="{name}" srcdoc="{esc(content)}"></iframe>'
        )
    if fmt == "image" and content.startswith("data:image/"):
        return head + f'<img alt="{name}" src="{esc(content)}">'
    body = head + f"<pre>{esc(content)}</pre>"
    if fmt == "mermaid":
        body += "<p class=muted>Mermaid rendering is not available; the source is shown.</p>"
    return body


def visuals_for(doc, q):
    by_id = {v.get("id"): v for v in doc.get("visuals") or []}
    listed = [by_id.get(v) if isinstance(v, str) else v for v in q.get("visuals") or []]
    scoped = [
        v for v in doc.get("visuals") or [] if v.get("scope") == f"question:{q['id']}"
    ]
    return [v for v in listed + scoped if v and not v.get("archived")]


def thread(q, resp):
    lines = [dict(h) for h in q.get("history") or []]
    lines += [dict(h) for h in (resp.get("history") or {}).get(q["id"], [])]
    lines.sort(key=lambda h: h.get("at") or "")
    items = []
    for h in lines:
        what = " ".join(x for x in (h.get("kind") or "", h.get("alt") or "") if x)
        cls = ' class="withdrawn"' if h.get("withdrawn") else ""
        items.append(
            f"<li{cls}><b>{esc(h.get('by'))}</b> <time>{esc(h.get('at'))}</time> "
            f"{esc(what)} {esc(h.get('text'))}</li>"
        )
    return "<ol class=thread>" + "".join(items) + "</ol>" if items else ""


def loose_ends(rows, doc, resp):
    ends = [
        f"{r['n']} ({r['q']['id']}) is {r['status']}: {clean(r['q'].get('title'))}"
        for r in rows
        if r["status"] in (*UNSETTLED, "deferred", "blocked")
    ]
    replied = {
        h.get("replyTo")
        for q in doc.get("questions") or []
        for h in q.get("history") or []
    }
    replied |= {h.get("replyTo") for h in doc.get("notes") or []}
    for e in resp.get("events") or []:
        text = (e.get("text") or "").strip()
        if e.get("withdrawn"):
            continue
        if (
            text
            and not MID_SENTENCE.search(text)
            and e.get("kind")
            in ("own", "note", "ask", "accept", "hedged", "alt", "defer")
        ):
            ends.append(
                f"#{e['seq']} {e.get('id') or 'note'} ends mid-sentence: {clean(text)}"
            )
        if e.get("kind") in ("ask", "rephrase", "note") and e["seq"] not in replied:
            ends.append(
                f"#{e['seq']} {e.get('id') or 'note'} {e['kind']} has no reply from Claude"
            )
    return ends


STYLE = """
body{font:15px/1.5 system-ui,sans-serif;margin:24px;color:#1d2433;background:#fff}
table{border-collapse:collapse;width:100%}th,td{border:1px solid #ccd;padding:4px 8px;text-align:left;vertical-align:top}
section{border-top:1px solid #ccd;margin-top:16px}iframe{width:100%;height:320px;border:1px solid #ccd}
pre{white-space:pre-wrap;background:#f4f5f8;padding:8px}.muted{color:#667}.withdrawn{text-decoration:line-through}
"""
REPORT_CSP = "default-src 'none'; img-src data:; style-src 'unsafe-inline'"
SCRIPT_TAG = re.compile(r"<script\b", re.IGNORECASE)


def export_report(d):
    doc, resp = read(d)
    rows = register(doc, resp)
    title = (doc.get("meta") or {}).get("title") or "Interview report"
    out = [
        "<!doctype html>",
        '<html lang="en"><head><meta charset="utf-8">',
        f'<meta http-equiv="Content-Security-Policy" content="{REPORT_CSP}">',
        f"<title>{esc(title)}</title><style>{STYLE}</style></head><body>",
        f"<h1>{esc(title)}</h1>",
        "<h2>Decisions</h2>",
        "<table><thead><tr><th>Register</th><th>Id</th><th>Question</th><th>Status</th>"
        "<th>Resolution</th></tr></thead><tbody>",
    ]
    for r in rows:
        q = r["q"]
        out.append(
            f'<tr><td>{esc(r["n"])}</td><td><a href="#q-{esc(q["id"])}">{esc(q["id"])}</a></td>'
            f"<td>{esc(q.get('title'))}</td><td>{esc(r['status'])}</td><td>{esc(r['display'])}</td></tr>"
        )
    out.append("</tbody></table>")
    out.append("<h2>Questions</h2>")
    for r in rows:
        q = r["q"]
        out.append(
            f'<section id="q-{esc(q["id"])}"><h3>{esc(q["id"])} {esc(q.get("short"))}</h3>'
        )
        out.append(f"<p>{esc(q.get('title'))}</p>")
        if q.get("recommendation"):
            out.append(f"<p><b>Recommendation:</b> {esc(q['recommendation'])}</p>")
        if q.get("basis"):
            out.append(f"<p class=muted>{esc(q['basis'])}</p>")
        commits = [(c, "confirmed") for c in r["confirmed"]] + [
            (c, "unconfirmed") for c in r["unconfirmed"]
        ]
        if commits:
            out.append(
                "<ul>"
                + "".join(f"<li>{esc(c)} ({s})</li>" for c, s in commits)
                + "</ul>"
            )
        out.append(thread(q, resp))
        out += [render_visual(v, d) for v in visuals_for(doc, q)]
        out.append("</section>")
    scoped = {
        v.get("id") for q in doc.get("questions") or [] for v in visuals_for(doc, q)
    }
    others = [
        v
        for v in doc.get("visuals") or []
        if v.get("id") not in scoped and not v.get("archived")
    ]
    if others:
        out.append("<h2>Visuals</h2>")
        out += [render_visual(v, d) for v in others]
    notes = [e for e in resp.get("events") or [] if e.get("kind") == "note"]
    if notes or doc.get("notes"):
        out.append("<h2>Notes</h2><ol>")
        out += [
            f"<li>#{e['seq']} <time>{esc(e.get('at'))}</time> {esc(e.get('text'))}</li>"
            for e in notes
        ]
        out += [
            f"<li><b>claude</b> <time>{esc(n.get('at'))}</time> {esc(n.get('text'))}</li>"
            for n in doc.get("notes") or []
        ]
        out.append("</ol>")
    out.append("<h2>Loose ends</h2><ul>")
    out += [f"<li>{esc(x)}</li>" for x in loose_ends(rows, doc, resp)] or [
        "<li>none</li>"
    ]
    out.append("</ul><h2>Named risks</h2><ul>")
    risks = named_risks(rows)
    out += [f"<li>{esc(r['n'])}: {esc(c)} (unconfirmed)</li>" for r, c in risks] or [
        "<li>none</li>"
    ]
    out.append("</ul></body></html>")
    return "\n".join(out) + "\n"


def round_of(cell):
    """(round, anchored) of a register round cell: the N of a leading `round <N>`, else the
    cell's first integer, else 1; anchored is False unless the leading form matched."""
    m = ROUND_CELL.match(cell)
    if m:
        return int(m.group(1)), True
    m = re.search(r"[0-9]+", cell)
    return (int(m.group()) if m else 1), False


def round_drift(doc):
    """[(id, stored round, round its seeded ledger cell reads as, cell)] for each seeded question
    whose round differs from its meta.seededFrom.roundCells entry read with round_of."""
    cells = ((doc.get("meta") or {}).get("seededFrom") or {}).get("roundCells") or {}
    return [
        (q["id"], q.get("round", 1), round_of(cells[q["id"]])[0], cells[q["id"]])
        for q in doc.get("questions") or []
        if q["id"] in cells and q.get("round", 1) != round_of(cells[q["id"]])[0]
    ]


def scan_register(lines, row=ROW):
    """(heads, rows) over a ledger's lines outside fenced blocks: the index of every heading
    naming the open-question register, and (index, `row` match) for each row under the first."""
    heads, rows, fenced, inside = [], [], False, False
    for i, line in enumerate(lines):
        if FENCE.match(line):
            fenced = not fenced
            continue
        if fenced:
            continue
        if re.match(r"^#+\s", line):
            inside = "open-question register" in line.lower()
            if inside:
                heads.append(i)
            continue
        m = row.match(line) if inside and len(heads) == 1 else None
        if m:
            rows.append((i, m))
    return heads, rows


def parse_gap(line):
    """(low, high) of a `- gap | Q<a>-Q<b> | <why>` line in the grammar check-open-questions.sh
    accepts (no leading zero, a <= b, a reason), else None."""
    m = GAP_LINE.match(line)
    ends = (int(m.group(1)), int(m.group(2))) if m else None
    return ends if ends and ends[0] <= ends[1] else None


def gap_lines(text, where=None):
    """[(low, high, line index, line)] of each well-formed `- gap |` line in a ledger's register
    section outside fenced blocks, in file order. With `where` (a writer's), a gap line the gate
    would read as malformed is refused instead of skipped."""
    lines = text.splitlines()
    found = [
        (parse_gap(lines[i]), i) for i, _ in scan_register(lines, GAP_CANDIDATE)[1]
    ]
    for ends, i in found:
        if where and not ends:
            refuse(
                f"malformed gap line {lines[i].strip()!r} (expected "
                "'- gap | Q<a>-Q<b> | <why these ids have no row>')",
                where,
            )
    return [(*ends, i, lines[i].strip()) for ends, i in found if ends]


def highest_id(text, d=None):
    """The highest question number a ledger holds: its register rows' Q<N>, each `[Q<N>]` lead
    and the high end of each `- gap |` line the gate accepts (accepted_gaps: one past the last
    row counts, one covering a row does not); with a data dir also every number its merged export
    writes, every page question's own Q<N> and every pending proposal's. 0 for none."""
    ids = []
    for n, _, _, _, res, _ in parse_register(text):
        ids += [f"Q{n}", row_id(n, res)]
    nums = [b for _, b in accepted_gaps(text)]
    if d is not None:
        doc, rows, _ = merged_register(d, text)
        nums += [int(r["n"][1:]) for r in rows]
        ids += [q["id"] for q in doc["questions"]] + doc["pendingProposals"]
    return max(nums + [int(i[1:]) for i in ids if QN.match(i)], default=0)


def parse_register(text):
    """Register rows as (n, status, round, title, resolution, round cell), skipping fenced
    blocks."""
    rows = []
    for _, m in scan_register(text.splitlines())[1]:
        parts = [p.strip() for p in m.group(2).split("|", 3)]
        parts += [""] * (4 - len(parts))
        status, cell, title, res = parts
        res = drop_stale(res)
        rows.append(
            (int(m.group(1)), status.lower(), round_of(cell)[0], title, res, cell)
        )
    return rows


REGISTER_LEAD = re.compile(r"^(\[[^\]\s]+\]\s*)(.*)$", re.DOTALL)


def locate_row(lines, qid, where):
    """(line index, prefix, status cell, resolution cell, lead id) of the register row `qid` names
    (`Q<N>` or the `[<id>]` a renumbered row leads with); refuses a missing or ambiguous row.
    `lines` carry no line ending."""
    found = []
    for i, m in scan_register(lines)[1]:
        cells = m.group(2).split("|", 3)
        if len(cells) < 4:
            continue
        lead = REGISTER_LEAD.match(cells[3].strip())
        ids = {f"Q{int(m.group(1))}", lead.group(1).strip()[1:-1] if lead else ""}
        if qid.upper() in {x.upper() for x in ids if x}:
            found.append((i, lines[i][: m.start(2)], cells[0], drop_stale(cells[3])))
    if len(found) != 1:
        refuse(
            f"{len(found)} register rows match {qid!r}"
            if found
            else f"no register row {qid!r}",
            where,
        )
    return found[0]


def edit_row(text, qid, where, change):
    """`text` with the register row `qid` rewritten by rewrite_row."""
    lines = text.splitlines(keepends=True)
    i, prefix, _, _ = locate_row([x.rstrip("\r\n") for x in lines], qid, where)
    rewrite_row(lines, i, len(prefix), change)
    return "".join(lines)


def rewrite_row(lines, i, start, change, retag=None):
    """Rewrite the register row lines[i], whose status cell starts at `start`: change(status,
    resolution) returns the new (status, resolution) from the row's stripped cells, its tag tail
    peeled off. With retag, retag(tail) is the new tail and the row's `stale::` mark stays after
    it; without, the tail stays and the stale mark is dropped, as supersede and resolve always
    did. Each cell keeps its own surrounding whitespace and the line keeps its ending, so nothing
    else in the ledger moves. The status is passed as written, so only the lowercase statuses
    the exporter writes match: restore could not give back another case."""
    bare = lines[i].rstrip("\r\n")
    cells = bare[start:].split("|", 3)
    whole = cells[3].strip()
    fresh = drop_stale(whole)
    res, tail = split_tags(fresh)
    new_status, new_res = change(cells[0].strip(), res)
    new_res = join_tags(new_res, retag(tail) if retag else tail)
    if retag and fresh != whole:
        new_res = join_tags(new_res, re.search(STALE_LIST, whole).group())

    def put(cell, value):
        core = cell.strip()
        at = cell.index(core) if core else len(cell)
        return cell[:at] + value + cell[at + len(core) :]

    cells[0], cells[3] = put(cells[0], new_status), put(cells[3], new_res)
    lines[i] = bare[:start] + "|".join(cells) + lines[i][len(bare) :]


def split_lead(res):
    """(`[<id>] ` lead or "", the rest) of a register resolution."""
    m = REGISTER_LEAD.match(res)
    return (m.group(1), m.group(2)) if m else ("", res)


ANSWER_FIELD = re.compile(r"\b(?:hold|answer|note|aside|commitments)::")


def displaced_answer(old, qid, where):
    """(what a superseded row's `was` holds, as export_ledger writes it, and its form): `old`
    itself and `plain` for a plain resolution, the `answer` field and `answer` for a row of that
    field alone, `old` whole and `named` for a row carrying more (a note, an earlier
    reconfirm's proposal and `was`)."""
    del qid
    named = parse_named(old, where)
    if not named:
        return old, "plain"
    fields, marked = named
    if set(fields) != {"answer"} or marked:
        return old, "named"
    return fields["answer"], "answer"


def decision_shaped(old):
    """True when `old` reads as an answer field's value (module docstring)."""
    return old.startswith(
        ("accepted: ", "hedged: ", "free-text: ", "deferred")
    ) or bool(ALT.match(old))


def append_register_rows(text, rows, where):
    """`text` with `rows` (whole register lines) after the register's last row or gap line, or
    under its heading when it has none; refuses a ledger with no register heading."""
    lines = text.splitlines(keepends=True)
    bare = [x.rstrip("\r\n") for x in lines]
    heads, found = scan_register(bare)
    if not heads:
        refuse("no '## Open-question register' heading", where)
    last = [i for i, _ in found] + [i for _, _, i, _ in gap_lines(text)]
    at = max(last) + 1 if last else heads[0] + 1
    if not last and at < len(bare) and not bare[at].strip():
        at += 1
    eol = "\r\n" if "\r\n" in text else "\n"
    if at > 0 and not lines[at - 1].endswith(("\n", "\r")):
        lines[at - 1] += eol
    lines[at:at] = [r + eol for r in rows]
    return "".join(lines)


def supersede_row(text, qid, proposes, where):
    """`text` with the answered row `qid` set to superseded-by-plan, `proposal:: E(proposes);
    was <form>:: E(its answer)`, escaped as export_ledger escapes a superseded row. `was` keeps
    only the answer and names the form it had, so resolve_row restore rebuilds that form."""
    if not proposes.strip():
        raise SystemExit("refused: the proposal (--proposes-file) is empty")

    def change(status, res):
        if status != "answered":
            raise SystemExit(
                f"refused: {qid} is {status or 'blank'}, and only an answered row can be "
                f"superseded, in {where}"
            )
        lead, old = split_lead(res)
        old, form = displaced_answer(old, qid, where)
        fields = {"proposal": proposes, "was": old, "wasForm": form}
        return "superseded-by-plan", lead + encode(fields, None)

    return edit_row(text, qid, where, change)


def _parse_superseded_pair(
    rest: str, qid: str, where: str
) -> tuple[str, str, str | None]:
    named = parse_named(rest, where)
    if named:
        fields = named[0]
        form = fields.pop("wasForm", None)
        if set(fields) != {"proposal", "was"} or named[1]:
            refuse(
                f"{qid} carries more than a plan proposal and the answer it "
                "displaced; edit it by hand",
                where,
            )
        return fields["proposal"], fields["was"], form
    older = PROPOSES.match(rest)
    if older is None:
        refuse(f"unreadable plan proposal {rest!r}", where)
    return older.group(1), older.group(2), None


def resolve_row(text, qid, how, note, where):
    """`text` with the superseded-by-plan row `qid` cleared: `reconfirm` writes the answered
    `proposal:: ...; was:: ...; answer:: accepted: ...` row, `restore` the resolution the row had
    before supersede_row, character for character, in the form its `was` names. A `was` that
    names no form, as older ledgers wrote it, is guessed: a ledger already in the named grammar
    (an `answer::`, `hold::`, `note::`, `aside::` or `commitments::` field in a row beside this
    one) gets the named `answer:: E(was)` form back for an answer-shaped `was`; any other ledger
    gets the plain cell."""
    if how not in ("reconfirm", "restore"):
        raise SystemExit(f"refused: unknown resolution {how!r} (reconfirm or restore)")
    if note and how == "restore":
        raise SystemExit("refused: --note-file belongs to reconfirm")

    def change(status, res):
        if status != "superseded-by-plan":
            raise SystemExit(
                f"refused: {qid} is {status or 'blank'}, not superseded-by-plan, in {where}"
            )
        lead, rest = split_lead(res)
        new, old, form = _parse_superseded_pair(rest, qid, where)
        if how == "restore":
            if form is None:
                guessed = decision_shaped(old) and len(
                    ANSWER_FIELD.findall(text)
                ) > len(ANSWER_FIELD.findall(res))
                form = "answer" if guessed else "plain"
            if form == "answer":
                return "answered", lead + encode({"answer": old}, None)
            return "answered", lead + old
        marked, kept = None, note
        if form == "named":
            held = parse_named(old, where)
            if held:
                old, marked = held[0].get("answer", old), held[1]
                kept = kept or held[0].get("note")
        fields = {
            "proposal": new,
            "was": old,
            "answer": f"accepted: {new}",
            "note": kept or None,
        }
        return "answered", lead + encode(fields, marked)

    return edit_row(text, qid, where, change)


def headings(lines):
    """[(index, level, text lowercased, #s dropped)] of each heading outside fenced blocks."""
    out, fenced = [], False
    for i, line in enumerate(lines):
        if FENCE.match(line):
            fenced = not fenced
        elif not fenced and re.match(r"^#+\s", line):
            text = line.lstrip("#")
            out.append((i, len(line) - len(text), text.strip().lower()))
    return out


def section_span(heads, start, total):
    """(start, end) of the section headed at line `start`: up to the next heading at its level
    or above (a sub-heading stays inside it), else the end of the file."""
    level = next(lv for h, lv, _ in heads if h == start)
    return start, next((h for h, lv, _ in heads if h > start and lv <= level), total)


REOPENED_ENTRY = re.compile(
    r"^- (Q[1-9][0-9]*) \| round ([1-9][0-9]*) \| was: (.*) \| fact: (.*)$"
)


def reopened_entry(qid, rnd, was, fact):
    """One `## Reopened answers` entry, the line REOPENED_ENTRY reads back."""
    return f"- {qid} | round {rnd} | was: {was} | fact: {fact}"


def reopened_entries(text):
    """[(Q<N>, round, was, fact)] of each entry under the ledger's `## Reopened answers`."""
    bare = text.splitlines()
    heads = headings(bare)
    out = []
    for h, _, title in heads:
        if title == "reopened answers":
            start, end = section_span(heads, h, len(bare))
            for line in bare[start + 1 : end]:
                m = REOPENED_ENTRY.match(line)
                if m:
                    out.append((m.group(1), int(m.group(2)), m.group(3), m.group(4)))
    return out


def add_reopened(lines, entry):
    """Append `entry` to the ledger's `## Reopened answers` section. A ledger with none gets it
    where the checklist template puts it: after the register's whole level-2 section, its
    `### Deferred questions` included. `lines` keep their endings."""
    eol = "\r\n" if lines and lines[0].endswith("\r\n") else "\n"
    bare = [x.rstrip("\r\n") for x in lines]
    heads = headings(bare)
    own = [h for h, _, t in heads if t == "reopened answers"]
    start, at = section_span(
        heads, own[0] if own else scan_register(bare)[0][0], len(lines)
    )
    last = max([i for i in range(start + 1, at) if lines[i].strip()], default=None)
    new = [entry + eol]
    if not own:
        new = [eol, "## Reopened answers" + eol, eol, *new]
    elif last is None:
        last, new = start, [eol, *new]
    elif not lines[last].lstrip().startswith("- "):
        new = [eol, *new]
    if not lines[last].endswith("\n"):
        lines[last] += eol
    if last + 1 == at and at < len(lines):
        new.append(eol)
    lines[last + 1 : last + 1] = new


def _reachable_dependents(rows: list[Any], root_id: str, where: str) -> set[str]:
    dependents: dict[str, set[str]] = {}
    for _, m in rows:
        cells = m.group(2).split("|", 3)
        row = f"Q{int(m.group(1))}"
        tail = split_tags(drop_stale(cells[3]).strip())[1] if len(cells) == 4 else ""
        for dep in (parse_tags(tail, row, where).get("depends") or "").split(", "):
            dependents.setdefault(dep, set()).add(row)
    marked: set[str] = set()
    todo = [root_id]
    while todo:
        for dep in dependents.get(todo.pop(), ()):
            if dep != root_id and dep not in marked:
                marked.add(dep)
                todo.append(dep)
    return marked


def reopen_row(text, qid, rnd, fact, where):
    """(text, marked): the answered row `qid` set back to open with `reopened:: round <rnd>`, its
    answer and `fact` added to `## Reopened answers` as `- Q<N> | round <rnd> | was: <answer> |
    fact: <fact>`, and `recheck:: Q<N>` added to every row whose `depends::` reaches it at any
    depth; marked is those rows' Q<N> in register order."""
    fact = clean(fact)
    if not fact:
        raise SystemExit("refused: the fact (--fact-file) is empty")
    lines = text.splitlines(keepends=True)
    bare = [x.rstrip("\r\n") for x in lines]
    i, prefix, _, _ = locate_row(bare, qid, where)
    n = f"Q{int(ROW.match(bare[i]).group(1))}"
    was = []

    def change(status, res):
        if status != "answered":
            raise SystemExit(
                f"refused: {qid} is {status or 'blank'}, and only an answered row can be "
                f"reopened, in {where}"
            )
        lead, answer = split_lead(res)
        was.append(answer)
        return "open", lead.rstrip()

    def reopened(tail):
        return format_tags({**parse_tags(tail, n, where), "reopened": f"round {rnd}"})

    rewrite_row(lines, i, len(prefix), change, reopened)
    rows = scan_register(bare)[1]
    marked = _reachable_dependents(rows, n, where)

    def recheck(row):
        def add(tail):
            tags = parse_tags(tail, row, where)
            ids = [x for x in (tags.get("recheck") or "").split(", ") if x]
            return format_tags(
                {**tags, "recheck": ", ".join(ids + [n] * (n not in ids))}
            )

        return add

    order = []
    for j, m in rows:
        row = f"Q{int(m.group(1))}"
        if row in marked:
            rewrite_row(lines, j, m.start(2), lambda s, r: (s, r), recheck(row))
            order.append(row)
    add_reopened(lines, reopened_entry(n, rnd, was[0], fact))
    return "".join(lines), order


def clear_recheck(text, qids, where):
    """`text` with `recheck::` removed from each named row; refuses a row that carries none."""
    lines = text.splitlines(keepends=True)
    for qid in qids:
        i, prefix, _, _ = locate_row([x.rstrip("\r\n") for x in lines], qid, where)

        def cleared(tail, qid=qid):
            tags = parse_tags(tail, qid, where)
            if not tags.pop("recheck", None):
                refuse(f"{qid} carries no recheck::", where)
            return format_tags(tags)

        rewrite_row(lines, i, len(prefix), lambda s, r: (s, r), cleared)
    return "".join(lines)


def seeded_decision(res):
    """The terminal decision an `answered` resolution records: (decision, alt, text, recommendation)."""
    if res.startswith("free-text:"):
        return "own", None, res[len("free-text:") :].strip(), None
    m = re.match(r"^alt (\S+): (.*)$", res)
    if m:
        return "alt", m.group(1), m.group(2), None
    if res.startswith("accepted:"):
        return "accept", None, "", res[len("accepted:") :].strip()
    return "own", None, res, None


def seeded_question(qid, title, rnd, commits):
    """The fields every imported question starts with."""
    return {
        "id": qid,
        "short": title if len(title) <= 60 else title[:57] + "...",
        "title": title,
        "round": rnd,
        "stage": "interview",
        "commits": commits,
        "alternatives": [],
    }


def seed_confirms(indices, at):
    """The commitsConfirmed records an import ticks each of these commitment indexes with."""
    return [{"index": i, "reason": SEED_NOTE, "at": at} for i in indices]


def seed_superseded(q, seeded, rnd, new, old):
    """Put the plan proposal `new` and the answer `old` it displaced on q, and record its
    superseded-by-plan seeded row."""
    q["recommendation"] = new
    q["alternatives"] = [{"key": "was", "text": old}]
    seeded[q["id"]] = {
        "status": "superseded-by-plan",
        "round": rnd,
        "resolution": f"plan proposes: {new}; was: {old}",
        "proposal": [new, old],
    }


@dataclass(frozen=True)
class LedgerRow:
    qid: str
    title: str
    rnd: int
    status: str = ""


@dataclass(frozen=True)
class ImportContext:
    seeded: dict
    at: str
    rev: int
    where: str = ""


def import_hold(row: LedgerRow, hold, ctx: ImportContext):
    """The question an escaped held row restores: the hold, the answer or the set-aside decision
    (stamped set aside as of `at` and `rev`, the rev the import writes), the confirmed
    commitments, and for a superseded-by-plan row the seeded proposal. Any other held row gets no
    seeded row, so it settles from this state alone once the hold is cleared."""
    qid, title, rnd = row.qid, row.title, row.rnd
    seeded, at, rev = ctx.seeded, ctx.at, ctx.rev
    q = seeded_question(qid, title, rnd, hold.get("confirmed") or [])
    q.update(waiting=True, waitsOn=hold["waitsOn"], waitingSince=at)
    if hold["user"]:
        q["waitingBy"] = "user"
    status = "open"
    if "proposal" in hold:
        status = "superseded-by-plan"
        seed_superseded(q, seeded, rnd, *hold["proposal"])
    if "answer" in hold:
        q["terminal"] = held_terminal(q, hold["answer"], hold.get("note", ""), at)
    if "aside" in hold:
        q["terminal"] = held_terminal(q, hold["aside"], hold.get("note", ""), at)
        q.update(setAsideAt=at, setAsideSeq=0, setAsideRev=rev)
    if q["commits"]:
        q["commitsConfirmed"] = seed_confirms(range(len(q["commits"])), at)
    q["history"] = [
        {
            "at": at,
            "by": "claude",
            "kind": "seed",
            "text": f"{SEED_NOTE}: {status}, held.",
        }
    ]
    return q


def refuse(what, where):
    raise SystemExit(f"refused: {what} in {where}")


def parse_named(res, where):
    """(fields, marked commitments) of a named-field resolution, or None for an older grammar's
    (module docstring). A leading `word::` that is no field is refused when a named field
    follows it, which no older grammar wrote; alone it is older free text."""
    parts = split_fields(res)
    first = NAMED.match(parts[0])
    if not first:
        unknown = UNKNOWN_LEAD.match(parts[0])
        if unknown and any(NAMED.match(p) for p in parts[1:]):
            refuse(f"unknown field {unknown.group(1)!r}", where)
        return None
    older = any(
        p.startswith(("note: ", "confirmed::")) or p == "arbiter: USER-RESERVED"
        for p in parts[1:]
    )
    if first.group(1) == "answer" and older:
        return None
    fields, marked, last = {}, None, -1
    for part in parts:
        m = NAMED.match(part) if marked is None else None
        if marked is None and not m:
            refuse(f"unknown field {part.partition(':')[0]!r}", where)
        if m:
            name, form, part = m.groups()
            if form and name != "was":
                refuse(f"unknown field {name + ' ' + form!r}", where)
            if form:
                fields["wasForm"] = form
            if FIELDS.index(name) <= last:
                refuse(f"field {name!r} repeated or out of order", where)
            last = FIELDS.index(name)
            if name != "commitments":
                fields[name] = unesc_field(part)
                continue
            marked = []
        if part[:1] not in ("+", "-"):
            refuse(f"unmarked commitment {part!r} in field 'commitments'", where)
        marked.append((part[0] == "+", unesc_field(part[1:])))
    return fields, marked or []


def answer_kind(answer, where):
    """What a named-field answer records: defer, withdraw or decide; None for no answer."""
    if answer is None:
        return None
    if answer == "deferred" or answer.startswith("deferred: "):
        return "defer"
    if answer.startswith(("archived: ", "superseded by ")):
        return "withdraw"
    if answer.startswith(("accepted: ", "hedged: ", "free-text: ")) or ALT.match(
        answer
    ):
        return "decide"
    return refuse(f"unreadable field 'answer' {answer!r}", where)


def _validate_named_shape(
    row: LedgerRow, fields: dict[str, Any], marked: list[Any], where: str
) -> tuple[str | None, bool, str, str]:
    status = row.status
    hold, answer = fields.get("hold"), fields.get("answer")
    kind = answer_kind(answer, where)
    if answer is not None and "aside" in fields:
        refuse("contradictory fields 'answer' and 'aside'", where)
    if ("proposal" in fields) != ("was" in fields):
        refuse("contradictory fields 'proposal' and 'was'", where)
    if hold is not None and status not in UNSETTLED:
        refuse(f"contradictory fields 'hold' and 'status {status}'", where)
    revised_aside = (
        "aside" in fields
        and hold is None
        and status == "open"
        and fields["aside"].startswith(("accepted: ", "hedged: "))
    )
    if "aside" in fields and hold is None and not revised_aside:
        refuse("contradictory fields 'aside' and 'hold'", where)
    who, sep, waits = (hold or "").partition(" ")
    if hold is not None and (who not in ("claude", "user") or not sep):
        refuse(f"unreadable field 'hold' {hold!r}", where)
    if "proposal" in fields and (
        status in ("deferred", "blocked") or (status == "open" and kind != "decide")
    ):
        refuse(f"contradictory fields 'proposal' and 'status {status}'", where)
    fits = {
        "open": kind is None
        or (hold is not None and kind != "withdraw")
        or (
            kind == "decide"
            and answer is not None
            and answer.startswith(("accepted: ", "hedged: "))
            and any(not ok for ok, _ in marked)
        ),
        "superseded-by-plan": kind in (None, "defer")
        or (hold is not None and kind == "decide"),
        "answered": kind == "decide",
        "deferred": kind == "defer",
        "blocked": answer == "deferred",
        "withdrawn": kind == "withdraw",
    }
    if not fits[status]:
        refuse(f"contradictory fields 'answer' and 'status {status}'", where)
    return kind, revised_aside, who, waits


def _validate_named_note(
    status: str, fields: dict[str, Any], where: str
) -> tuple[bool, bool, bool]:
    answer, note = fields.get("answer"), fields.get("note")
    decided = answer if answer is not None else fields.get("aside")
    seeded_defer = answer == "deferred" and (
        status == "blocked" or (note is not None and status in ("deferred", "open"))
    )
    own_noted = answer is not None and status != "superseded-by-plan"
    noted = decided is not None and (
        decided.startswith(("accepted: ", "hedged: "))
        or bool(ALT.match(decided))
        or (own_noted and decided.startswith("free-text: "))
    )
    if decided is not None and decided.startswith("hedged: ") and not note:
        refuse("a hedged answer with no condition in field 'note'", where)
    residual = (
        status in UNSETTLED
        and "proposal" not in fields
        and not noted
        and (answer is None or status == "superseded-by-plan")
    )
    if note is not None and not (noted or seeded_defer or residual):
        refuse(
            f"contradictory fields '{'answer' if answer is not None else 'hold'}' and 'note'",
            where,
        )
    return seeded_defer, noted, residual


def _apply_named_decision(
    q: dict[str, Any],
    row: LedgerRow,
    fields: dict[str, Any],
    ctx: ImportContext,
    flags: tuple[str | None, bool, bool, bool],
) -> None:
    kind, revised_aside, seeded_defer, noted = flags
    answer, note = fields.get("answer"), fields.get("note")
    decided = answer if answer is not None else fields.get("aside")
    if kind == "withdraw" and answer is not None and answer.startswith("archived: "):
        q["archived"] = {
            "why": answer[len("archived: ") :],
            "at": ctx.at,
            "seeded": True,
        }
    elif kind == "withdraw" and answer is not None:
        q["supersededBy"] = answer[len("superseded by ") :]
    elif seeded_defer:
        q["terminal"] = {
            "decision": "defer",
            "alt": None,
            "text": note or "",
            "updatedAt": ctx.at,
            "seeded": True,
        }
        ctx.seeded[row.qid] = {
            "status": "deferred" if row.status == "open" else row.status,
            "round": row.rnd,
            "resolution": note or "",
        }
    elif decided is not None:
        bare = ALT.match(decided)
        if bare and bare.group(2) is None:
            q["terminal"] = {
                "decision": "alt",
                "alt": bare.group(1),
                "text": note or "",
                "updatedAt": ctx.at,
            }
        else:
            q["terminal"] = held_terminal(q, decided, (noted and note) or "", ctx.at)
        if "aside" in fields:
            q.update(setAsideAt=ctx.at, setAsideSeq=0, setAsideRev=ctx.rev)
        if revised_aside:
            q["asideRecommendation"] = {
                "text": q["recommendation"],
                "decidedAt": ctx.at,
            }


def import_named(row: LedgerRow, fields, marked, ctx: ImportContext):
    """The question a named-field row restores (module docstring); a set-aside decision is
    stamped set aside as of `at` and `rev`, the rev the import writes."""
    qid, title, rnd, status = row.qid, row.title, row.rnd, row.status
    seeded, at, where = ctx.seeded, ctx.at, ctx.where
    hold, note = fields.get("hold"), fields.get("note")
    kind, revised_aside, who, waits = _validate_named_shape(row, fields, marked, where)
    seeded_defer, noted, residual = _validate_named_note(status, fields, where)
    q = seeded_question(qid, title, rnd, [c for _, c in marked])
    ticked = [i for i, (ok, _) in enumerate(marked) if ok]
    if ticked:
        q["commitsConfirmed"] = seed_confirms(ticked, at)
    if hold is not None:
        q.update(waiting=True, waitsOn=waits, waitingSince=at)
        if who == "user":
            q["waitingBy"] = "user"
    if "proposal" in fields:
        seed_superseded(q, seeded, rnd, fields["proposal"], fields["was"])
        if "wasForm" in fields:
            seeded[qid]["wasForm"] = fields["wasForm"]
    elif status == "superseded-by-plan" or (residual and note is not None):
        seeded[qid] = {
            "status": status,
            "round": rnd,
            "resolution": "" if noted else note or "",
        }
    _apply_named_decision(
        q, row, fields, ctx, (kind, revised_aside, seeded_defer, noted)
    )
    by = "claude" if status in UNSETTLED else "user-terminal"
    line = f"{SEED_NOTE}: {status}" + (", held." if hold is not None else ".")
    if hold is None and status == "superseded-by-plan" and seeded[qid]["resolution"]:
        line += " " + seeded[qid]["resolution"]
    q["history"] = [{"at": at, "by": by, "kind": "seed", "text": line}]
    return q


def _apply_plain_decision(
    q: dict[str, Any],
    status: str,
    res: str,
    answer: Any,
    ctx: ImportContext,
) -> None:
    if answer:
        q["terminal"] = held_terminal(q, *answer, ctx.at)
        if (q["terminal"]["decision"] == "defer") != (status == "deferred"):
            refuse(f"{status} row with answer {res!r}", ctx.where)
    elif status in ("answered", "deferred", "blocked"):
        decision, alt, dtext, recommendation = plain_decision(status, res)
        if recommendation:
            q["recommendation"] = recommendation
        q["terminal"] = {
            "decision": decision,
            "alt": alt,
            "text": dtext,
            "updatedAt": ctx.at,
            "seeded": True,
        }
    elif status == "withdrawn":
        why = res[len("archived:") :].strip() if res.startswith("archived:") else res
        q["archived"] = {"why": why or "withdrawn", "at": ctx.at, "seeded": True}


def _resolve_plain_commits(
    q: dict[str, Any], listed: re.Match[str] | None, commits: list[str] | None, at: str
) -> None:
    if listed:
        body = listed.group(2)
        commits = (
            [unesc_field(c) for c in split_fields(body)]
            if listed.group(1)
            else body.split("; ")
        )
    if commits:
        q["commits"] = commits
        q["commitsConfirmed"] = seed_confirms(range(len(commits)), at)


def _import_plain_row(row: LedgerRow, res: str, ctx: ImportContext) -> dict[str, Any]:
    qid, title, rnd, status = row.qid, row.title, row.rnd, row.status
    held = HELD.match(res) if status == "open" else None
    commits = held.group(4).split("; ") if held and held.group(4) else None
    if held:
        if held.group(3):
            status, res = "answered", held.group(3)
        else:
            res = f"confirmed: {held.group(4)}" if held.group(4) else ""
    elif status not in UNSETTLED or (
        status == "superseded-by-plan"
        and not (PROPOSAL_MARK.match(res) or PROPOSES.match(res))
    ):
        res, commits = split_tail(res)
    answer = parse_answer(status, res, ctx.where)
    listed = CONFIRMED.match(res) if status == "open" and not held else None
    proposal = (
        parse_proposal(res, ctx.where) if status == "superseded-by-plan" else None
    )
    if not (listed and listed.group(1)) and not answer:
        ctx.seeded[qid] = {"status": status, "round": rnd, "resolution": res}
    if proposal:
        new, old, commits = proposal
        ctx.seeded[qid].update(
            resolution=f"plan proposes: {new}; was: {old}", proposal=[new, old]
        )
    pair = seed_proposal(ctx.seeded.get(qid))
    q = seeded_question(qid, title, rnd, [])
    if answer or status in ("answered", "deferred", "blocked", "withdrawn"):
        _apply_plain_decision(q, status, res, answer, ctx)
    elif status == "superseded-by-plan" and pair:
        q["recommendation"] = pair[0]
        q["alternatives"] = [{"key": "was", "text": pair[1]}]
    _resolve_plain_commits(q, listed, commits, ctx.at)
    if held:
        q.update(waiting=True, waitsOn=held.group(2), waitingSince=ctx.at)
        if held.group(1) == "awaiting user":
            q["waitingBy"] = "user"
    by = "claude" if status in UNSETTLED else "user-terminal"
    note = f"{SEED_NOTE}: {status}."
    if status == "superseded-by-plan" and res:
        note += f" {res}"
    q["history"] = [{"at": ctx.at, "by": by, "kind": "seed", "text": note}]
    return q


def _import_register_row(
    row: LedgerRow,
    res: str,
    ctx: ImportContext,
) -> dict[str, Any]:
    if row.status not in (*UNSETTLED, *SETTLED):
        refuse(f"unknown status {row.status!r} for {row.qid}", ctx.where)
    named = parse_named(res, ctx.where)
    if named:
        return import_named(row, named[0], named[1], ctx)
    hold = parse_hold(res, ctx.where) if row.status in UNSETTLED else None
    if hold:
        return import_hold(row, hold, ctx)
    return _import_plain_row(row, res, ctx)


def _finalize_seeded_meta(
    doc: dict[str, Any],
    ledger: str,
    at: str,
    seeded: dict[str, Any],
    extras: tuple[dict[str, str], dict[str, str], dict[str, int], dict[str, int]],
) -> None:
    cells, tags, numbers, added_in = extras
    for q in doc["questions"]:
        if q["id"] in added_in:
            q["addedInRound"] = added_in[q["id"]]
    meta = doc.setdefault("meta", {})
    meta.setdefault("title", f"Seeded from {Path(ledger).name}")
    meta["seededFrom"] = {"ledger": ledger, "at": at, "rows": seeded}
    if cells:
        meta["seededFrom"]["roundCells"] = cells
    if tags:
        meta["seededFrom"]["tags"] = tags
    if numbers:
        meta["seededFrom"]["numbers"] = numbers


def import_ledger(doc, text, ledger, at):
    """Fill an empty questions document from a ledger: settled rows keep their decision, open rows stay open."""
    rows = parse_register(text)
    if not rows:
        refuse("no open-question register rows", ledger)
    seeded, seen, cells, added_in, tags, numbers = {}, set(), {}, {}, {}, {}
    for n, status, rnd, title, res, cell in rows:
        lead = LEAD.match(res)
        qid, res = (lead.group(1), lead.group(2)) if lead else (f"Q{n}", res)
        if lead:
            numbers[qid] = n
        res, tail = split_tags(res)
        if tail:
            tags[qid] = tail
        if qid in seen:
            raise SystemExit(f"refused: duplicate question id in {ledger}: {qid}")
        seen.add(qid)
        if not round_of(cell)[1]:
            print(
                f"warning: {qid} round cell {cell!r} does not start with 'round <N>'; "
                f"read as round {rnd}",
                file=sys.stderr,
            )
        if cell != f"round {rnd}":
            cells[qid] = cell
        added = ADDED.search(cell)
        if added and int(added.group(1)) > rnd:
            added_in[qid] = int(added.group(1))
        if status not in (*UNSETTLED, *SETTLED):
            refuse(f"unknown status {status!r} for Q{n}", ledger)
        ctx = ImportContext(seeded, at, doc.get("rev", 0) + 1, ledger)
        doc["questions"].append(
            _import_register_row(LedgerRow(qid, title, rnd, status), res, ctx)
        )
    _finalize_seeded_meta(doc, ledger, at, seeded, (cells, tags, numbers, added_in))
    return doc
