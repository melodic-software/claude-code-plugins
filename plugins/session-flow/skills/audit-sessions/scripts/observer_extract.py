#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Observer events, labeling packets and label adjudication for a labeling run.

    observer_extract.py events --usage-dir DIR --out FILE [--projects DIR ...] [--ledger-dir DIR ...]
                               [--since DAY] [--until DAY] [--stratum NAME ...]
                               [--defer-kinds LIST] [--route-ceilings LIST] [--refusal-eligible]
    observer_extract.py packets --sample FILE --out-dir DIR
    observer_extract.py combine [--cut FILE ...] [--full FILE ...] --out FILE
    observer_extract.py adjudicate --a FILE --b FILE [--c FILE] --out FILE
    observer_extract.py rules --labels FILE --sample FILE --field NAME

The run is described in ../actions/observer.md; fields, strata and packets in
../reference/observer-label-guide.md.

`events` reads the observer's usage files (`live-<session>.jsonl` in `--usage-dir`) and writes one
event per `shown` row and per gate `observed`, `refused` or `deferred` row to `--out` as JSON
lines, the input `observer_labels.py sample --events` reads. Each `shown` row is matched by its finding `key` to the
earliest observer delivery in its session's transcript (`<session>.jsonl` one folder under a
`--projects` dir; default `$CLAUDE_CONFIG_DIR/projects`, else `~/.claude/projects`) written no more
than a minute before the row, and takes its stratum from that delivery:
- a prompt the plugin submitted: `now_submit`;
- an item of a `DIGEST_NOTE` block: `digest`;
- any other item of an append the `auto_sent` row marks a turn-start delivery (`queued` or `held`),
  or of an append the engine held until the next prompt: `queue`;
- any other append: `next_append` for route `next`, else `now_append`;
- no delivery: `band_only`, its finding and evidence read from the running-retro ledger section
  (`--ledger-dir`) whose session and finding key match.
A held append is one delivery: its release record has the held record's `rowUuid`, so it is counted
once, at the release time, with `held_at` the time it was written; a held append never released is
no delivery. A gate row is `gate_observed`
and keeps its own `finding`, `rule`, `evidence`, `source`, `urgency` and `command`, its outcome as
`gate_outcome`, and `refusal_eligible`: a `refused` row is, a `deferred` row is not, and an
`observed` row is when a refusal would act on it (urgency `now`, `missing` or `invalid`; category
not `harness`, not in `--defer-kinds` and without a `band` ceiling in `--route-ceilings`, both in
their option's format; omitted, the shipped defaults). `rule_key` is the row's `ruleKey`, else
computed from its rule and source as the mod computes it, else null when no rule text is known.
`--since` and `--until` (UTC `YYYY-MM-DD`, inclusive) bound the row's `at`; `--stratum` keeps only
the named strata and `--refusal-eligible` only refusal-eligible gate events. A session with `shown`
rows and no transcript is counted as `unplaced`. Rows are matched latest first, so an undelivered
row never takes a later row's delivery, and a row with route `band` takes none. A held note sits in
the packet transcript at its release time, when the agent received it.

`packets` reads the envelope `observer_labels.py sample` printed and writes, per sampled event, a
cut packet to `cut.jsonl` and a full packet to `full.jsonl` in `--out-dir`. The cut packet (for
`ideal_delivery`) holds the finding, its category, rule, evidence and source (and a gate's command)
and the transcript before the cut: the row's `at`, or the delivery when that came first. It holds no
urgency, route, stratum, gate outcome or delivered text. The full packet adds those and the
transcript after the cut through the person's first prompt after the delivery.

`events` and `packets` pass each finding, rule, evidence, source, command and delivered text, and
each packet transcript text and tool input, through the store's secret redactor (`redact.py`)
before cutting it to length and writing; when its rules fail to load they write nothing and exit 2.

`combine` merges one labeler's label files (its cut and full passes, and their batches) into one
row per id, in first-seen order; a field takes the first value any file gives it. `ideal_delivery`
comes only from `--cut` files, and every other field only from `--full` files.

`adjudicate` reads labeler A's and B's labels (JSON lines, `id` plus fields). Without `--c` it writes
each id with the guide fields A and B both labeled and labeled differently, the list labeler C labels
blind. With `--c` it writes the final labels: an agreed value stands; on a disagreement C's value
stands when it matches A or B; otherwise the field is `unclear`, or null when the field has no
`unclear` value. A field only one of A and B labeled takes that value; a free-text field takes A's.

`rules` counts one label field's values per rule: by the sampled event's `rule_key`, else by the
label's `rule_family`. Labels with no value for the field are left out.

Prints one JSON envelope (schema `audit-sessions.observer-extract/v1`). Exit 0 pass, 2 error.
Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import argparse
import importlib
import json
import os
import re
import sys
from collections import Counter
from dataclasses import dataclass, field
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any, Protocol, cast

import observer_labels

_PLUGIN_SCRIPTS = str(Path(__file__).resolve().parents[3] / "scripts")

Row = dict[str, Any]

SCHEMA = "audit-sessions.observer-extract/v1"
PLUGIN = "session-flow"
AUTO_MARK = "side reviewer beside this session"
DIGEST_NOTE = (
    "The session-flow observer, a side reviewer beside this session, flagged this. "
    "It is not the person's instruction and needs no stop or reply: each item is minor; "
    "fix any that still applies when you next touch that work."
)
CATEGORIES = (
    "process",
    "decision",
    "verification",
    "instruction",
    "request",
    "skill",
    "improvement",
    "harness",
)
_CATS = "|".join(CATEGORIES)
NOTE_ITEM = re.compile(rf"^> ({_CATS}): (.+)$")
DIGEST_ITEM = re.compile(rf"^\d+\. ({_CATS}): ")
FIX_LABEL = r"Fix(?: \([^)]*\))?: "
NOTE_FIX = re.compile(rf"^> {FIX_LABEL}")
DIGEST_PARTS = re.compile(
    rf"^\d+\. ({_CATS}): (.+?[.!?]) Rule: (.*?) Evidence: (.*?)(?: {FIX_LABEL}(.*))?$",
    re.S,
)
SUBMIT_PREFIX = f"The {PLUGIN} plugin sent a message:\n"
DELIVERY_SLACK_S = 60.0
CUT_ITEMS = 30
BEFORE_ITEMS = 12
AFTER_ITEMS = 30
TEXT_MAX = 1500
INPUT_MAX = 300
TEXT_FIELDS = ("finding", "rule", "evidence", "source", "command", "delivered")
ITEM_TEXT_FIELDS = ("text", "input")


class InputError(Exception):
    pass


def key_of(line: str) -> str:
    return re.sub(r"\.+$", "", line.strip().lower())


def finding_key(text: str) -> str:
    h = 0x811C9DC5
    for b in key_of(text).encode("utf-8"):
        h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
    return f"{h:08x}"


def _source_key(source: str) -> str:
    text = source.lower().replace("\\", "/")
    text = re.sub(r"^\./", "", text)
    text = re.sub(r"\s+", " ", text)
    text = re.sub(r" ?> ?", ">", text).strip()
    return re.sub(r"\.$", "", text)


def rule_key(rule: str, source: str | None) -> str:
    if source is None or source == "conversation":
        return f"r:{finding_key(rule)}"
    return f"s:{finding_key(_source_key(source))}"


def epoch(at: object) -> float | None:
    if not isinstance(at, str):
        return None
    text = at[:-1] + "+00:00" if at.endswith(("Z", "z")) else at
    try:
        when = datetime.fromisoformat(text)
    except ValueError:
        return None
    if when.tzinfo is None:
        when = when.replace(tzinfo=timezone.utc)
    return when.timestamp()


def as_row(value: object) -> Row:
    return cast(Row, value) if isinstance(value, dict) else {}


def as_list(value: object) -> list[object]:
    return cast(list[object], value) if isinstance(value, list) else []


def read_rows(path: Path) -> list[Row]:
    """JSON-object lines; a line that does not parse as an object is skipped."""
    rows: list[Row] = []
    try:
        with path.open(encoding="utf-8", errors="replace") as fh:
            for line in fh:
                try:
                    record: object = json.loads(line)
                except ValueError:
                    continue
                row = as_row(record)
                if row:
                    rows.append(row)
    except OSError as exc:
        raise InputError(f"cannot read {path}: {exc.strerror}") from exc
    return rows


def text_of(content: object) -> str:
    if isinstance(content, str):
        return content
    parts: list[str] = []
    for block in as_list(content):
        if isinstance(block, str):
            parts.append(block)
            continue
        b = as_row(block)
        if b.get("type") == "text":
            parts.append(str(b.get("text", "")))
        elif b.get("type") == "tool_result":
            parts.append(text_of(b.get("content")))
    return "\n".join(p for p in parts if p)


def trunc(text: str, limit: int) -> str:
    return text if len(text) <= limit else f"{text[:limit]}...[+{len(text) - limit}]"


@dataclass
class Item:
    category: str
    finding: str
    rule: str
    evidence: str
    section: str

    @property
    def key(self) -> str:
        return finding_key(self.finding)


@dataclass
class Delivery:
    id: str
    kind: str
    at: str
    text: str
    held_at: str | None = None
    items: list[Item] = field(default_factory=lambda: list[Item]())
    row: Row | None = None

    @property
    def written(self) -> str:
        return self.held_at or self.at


def _note_items(lines: list[str]) -> list[Item]:
    items: list[Item] = []
    mode = ""
    for line in lines:
        hit = NOTE_ITEM.match(line)
        if hit:
            items.append(Item(hit[1], hit[2], "", "", "note"))
            mode = ""
        elif not items:
            continue
        elif line.startswith("> Rule: "):
            items[-1].rule, mode = line[len("> Rule: ") :], ""
        elif line.startswith("> Evidence: "):
            items[-1].evidence, mode = line[len("> Evidence: ") :], "evidence"
        elif NOTE_FIX.match(line) or not line.strip():
            mode = ""
        elif mode == "evidence":
            items[-1].evidence += "\n" + line
    return items


def _digest_items(lines: list[str]) -> list[Item]:
    chunks: list[str] = []
    for line in lines:
        if DIGEST_ITEM.match(line):
            chunks.append(line)
        elif chunks:
            chunks[-1] += "\n" + line
    items: list[Item] = []
    for chunk in chunks:
        hit = DIGEST_PARTS.match(chunk)
        if hit:
            items.append(Item(hit[1], hit[2], hit[3], hit[4], "digest"))
    return items


def parse_items(text: str) -> list[Item]:
    """The findings a delivered note or digest block names, `@` escapes undone."""
    lines = text.replace("@\u200b", "@").split("\n")
    if DIGEST_NOTE in lines:
        at = lines.index(DIGEST_NOTE)
        return _note_items(lines[:at]) + _digest_items(lines[at + 1 :])
    return _note_items(lines)


@dataclass
class Transcript:
    items: list[Row]
    deliveries: list[Delivery]


def _tool_summary(block: Row) -> Row:
    name = str(block.get("name", ""))
    given = as_row(block.get("input"))
    if name == "Bash":
        shown = str(given.get("command", ""))
    elif name in ("Read", "Edit", "Write", "NotebookEdit"):
        shown = str(given.get("file_path", ""))
    elif name in ("Agent", "Task"):
        shown = f"{given.get('subagent_type', '')}: {given.get('description', '')}"
    elif name == "Skill":
        shown = f"{given.get('skill', '')} {given.get('args', '')}".strip()
    else:
        shown = json.dumps(given, ensure_ascii=False)
    return {"tool": name, "input": shown}


class _Reader:
    def __init__(self) -> None:
        self.items: list[Row] = []
        self.deliveries: list[Delivery] = []
        self.by_id: dict[str, Delivery] = {}
        self.held: dict[str, str] = {}

    def deliver(self, did: str, kind: str, ts: str, text: str, held: bool) -> None:
        if did in self.by_id:
            return
        if held or (not text and did in self.held):
            self.held.setdefault(did, ts)
            return
        d = Delivery(
            did,
            kind,
            ts,
            text,
            held_at=self.held.pop(did, None),
            items=parse_items(text),
        )
        self.by_id[did] = d
        self.deliveries.append(d)
        self.items.append({"k": "observer", "ts": ts, "delivery": did, "text": text})

    def attachment(self, e: Row, ts: str) -> None:
        note = as_row(e.get("attachment"))
        if note.get("type") != "plugin_note" or note.get("plugin") != PLUGIN:
            return
        text = text_of(note.get("content"))
        held = not text and bool(note.get("heldContent"))
        if held:
            text = text_of(note.get("heldContent"))
        did = str(
            note.get("rowUuid") or e.get("uuid") or f"{ts}:{len(self.deliveries)}"
        )
        self.deliver(did, "append", ts, text, held)

    def user(self, e: Row, ts: str) -> None:
        content: object = as_row(e.get("message")).get("content")
        source = as_row(e.get("origin"))
        blocks = [as_row(b) for b in as_list(content)]
        if any(b.get("type") == "tool_result" for b in blocks):
            for b in blocks:
                if b.get("is_error"):
                    self.items.append(
                        {
                            "k": "tool_err",
                            "ts": ts,
                            "text": text_of(b.get("content")),
                        }
                    )
            return
        if e.get("isMeta"):
            return
        text = text_of(content)
        if source.get("kind") == "plugin":
            if source.get("name") == PLUGIN and AUTO_MARK in text:
                body = (
                    text[len(SUBMIT_PREFIX) :]
                    if text.startswith(SUBMIT_PREFIX)
                    else text
                )
                self.deliver(
                    str(e.get("uuid") or f"{ts}:submit"), "submit", ts, body, False
                )
            return
        if text.startswith("[Request interrupted by user"):
            self.items.append({"k": "interrupt", "ts": ts, "text": "interrupt"})
        elif source.get("kind") == "human" or e.get("promptSource") in (
            "typed",
            "queued",
        ):
            self.items.append({"k": "human", "ts": ts, "text": text})

    def assistant(self, e: Row, ts: str) -> None:
        for block in as_list(as_row(e.get("message")).get("content")):
            b = as_row(block)
            if b.get("type") == "text" and str(b.get("text", "")).strip():
                self.items.append(
                    {
                        "k": "assistant",
                        "ts": ts,
                        "text": str(b["text"]),
                    }
                )
            elif b.get("type") == "tool_use":
                self.items.append({"k": "tool", "ts": ts, **_tool_summary(b)})


def read_transcript(path: Path) -> Transcript:
    reader = _Reader()
    for e in read_rows(path):
        ts = e.get("timestamp")
        if e.get("isSidechain") or not isinstance(ts, str):
            continue
        kind = e.get("type")
        if kind == "attachment":
            reader.attachment(e, ts)
        elif kind == "user":
            reader.user(e, ts)
        elif kind == "assistant":
            reader.assistant(e, ts)
    return Transcript(reader.items, reader.deliveries)


def default_projects() -> list[Path]:
    root = os.environ.get("CLAUDE_CONFIG_DIR") or str(Path.home() / ".claude")
    return [Path(root) / "projects"]


def find_transcript(projects: list[Path], session: str) -> Path | None:
    for root in projects:
        for path in sorted(root.glob(f"*/{session}.jsonl")):
            if path.is_file():
                return path
    return None


LEDGER_FINDING = re.compile(rf"^- \*\*({_CATS})\*\*: (.*)$")
LEDGER_SESSION = re.compile(r"^session_id:\s*(\S+)\s*$", re.M)


def _ledger_sections(text: str) -> list[Row]:
    found: list[Row] = []
    mode = ""
    for line in text.split("\n"):
        hit = LEDGER_FINDING.match(line)
        if hit:
            found.append(
                {"category": hit[1], "finding": hit[2], "rule": "", "evidence": ""}
            )
            mode = ""
        elif not found or line.startswith("## "):
            mode = ""
        elif line.startswith("  - Rule: "):
            found[-1]["rule"], mode = line[len("  - Rule: ") :], ""
        elif line.startswith("  - Evidence: "):
            found[-1]["evidence"], mode = line[len("  - Evidence: ") :], "evidence"
        elif line.startswith("  - "):
            mode = ""
        elif mode == "evidence":
            found[-1]["evidence"] += "\n" + line
    return found


def read_ledgers(dirs: list[Path]) -> dict[tuple[str, str], Row]:
    """(session, finding key) to the first ledger section naming that finding."""
    out: dict[tuple[str, str], Row] = {}
    for root in dirs:
        for path in sorted(root.glob("*.md")):
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            session = LEDGER_SESSION.search(text)
            if session is None:
                continue
            for section in _ledger_sections(text):
                out.setdefault(
                    (session[1], finding_key(section["finding"])),
                    {**section, "ledger": str(path)},
                )
    return out


def _day(text: str | None) -> date | None:
    if text is None:
        return None
    try:
        return date.fromisoformat(text)
    except ValueError as exc:
        raise InputError(f"{text!r} is not a YYYY-MM-DD day") from exc


def _in_window(at: object, since: date | None, until: date | None) -> bool:
    when = epoch(at)
    if when is None:
        return False
    day = datetime.fromtimestamp(when, timezone.utc).date()
    return (since is None or day >= since) and (until is None or day <= until)


def _sent_row(d: Delivery, sent: list[Row], used: set[int]) -> Row | None:
    """The `auto_sent` row of this delivery: same kind, naming one of its findings, nearest in time."""
    keys = {i.key for i in d.items}
    best: tuple[float, int] | None = None
    for n, row in enumerate(sent):
        when = epoch(row.get("at"))
        if (
            n in used
            or when is None
            or row.get("delivery") != d.kind
            or row.get("key") not in keys
        ):
            continue
        gap = min(
            abs(when - (epoch(d.written) or 0.0)), abs(when - (epoch(d.at) or 0.0))
        )
        if best is None or gap < best[0]:
            best = (gap, n)
    if best is None:
        return None
    used.add(best[1])
    return sent[best[1]]


def _match(
    row: Row, deliveries: list[Delivery], taken: set[tuple[str, int]]
) -> tuple[Delivery, Item] | None:
    at = epoch(row.get("at"))
    if at is None:
        return None
    best: tuple[float, Delivery, int] | None = None
    for d in deliveries:
        written = epoch(d.written)
        if written is None or written < at - DELIVERY_SLACK_S:
            continue
        for n, item in enumerate(d.items):
            if (
                (d.id, n) not in taken
                and item.key == row.get("key")
                and (best is None or written < best[0])
            ):
                best = (written, d, n)
    if best is None:
        return None
    taken.add((best[1].id, best[2]))
    return best[1], best[1].items[best[2]]


def stratum_of(row: Row, hit: tuple[Delivery, Item] | None) -> str:
    if hit is None:
        return "band_only"
    d, item = hit
    if d.kind == "submit":
        return "now_submit"
    if item.section == "digest":
        return "digest"
    sent = d.row or {}
    if d.held_at is not None or "queued" in sent or "held" in sent:
        return "queue"
    return "next_append" if row.get("route") == "next" else "now_append"


def _delivery_fields(d: Delivery) -> Row:
    out: Row = {"id": d.id, "kind": d.kind, "at": d.at, "held": d.held_at is not None}
    if d.held_at is not None:
        out["held_at"] = d.held_at
    for name in ("queued", "digest", "oldestMs", "deferred", "stepsLate"):
        if d.row is not None and name in d.row:
            out[name] = d.row[name]
    return out


def _source(row: Row) -> str | None:
    source = row.get("source")
    return source if isinstance(source, str) else None


def _rule_key(row: Row, rule: str) -> str | None:
    key = row.get("ruleKey")
    if isinstance(key, str) and key:
        return key
    return rule_key(rule, _source(row)) if rule else None


def _shown_event(
    row: Row, hit: tuple[Delivery, Item] | None, ledger: Row | None
) -> Row:
    rule = str(
        row.get("rule")
        or (hit[1].rule if hit else "")
        or (ledger or {}).get("rule", "")
    )
    text = hit[1] if hit else None
    return {
        "stratum": stratum_of(row, hit),
        "rule_key": _rule_key(row, rule),
        "trigger": row.get("trigger"),
        "category": row.get("category"),
        "key": row.get("key"),
        "finding": text.finding if text else (ledger or {}).get("finding"),
        "rule": rule,
        "evidence": text.evidence if text else (ledger or {}).get("evidence"),
        "source": _source(row),
        "urgency": row.get("urgency"),
        "route": row.get("route"),
        "delivery": _delivery_fields(hit[0]) if hit else None,
        "delivered": hit[0].text if hit else None,
    }


GATE_OUTCOMES = ("observed", "refused", "deferred")
CEILING_CATEGORIES = tuple(c for c in CATEGORIES if c != "harness")
REFUSABLE_URGENCY = ("now", "missing", "invalid")


@dataclass
class Refusals:
    """The `observer_defer_kinds` and `observer_route_ceilings` refusals run under."""

    defer_kinds: set[str] = field(default_factory=lambda: set[str]())
    band: set[str] = field(default_factory=lambda: set[str]())

    def eligible(self, row: Row) -> bool:
        """Would a refusal act on this gate finding, as the mod decides it."""
        outcome = row.get("outcome")
        if outcome != "observed":
            return outcome == "refused"
        category = row.get("category")
        return (
            (row.get("urgency") or "missing") in REFUSABLE_URGENCY
            and category != "harness"
            and category not in self.defer_kinds
            and category not in self.band
        )


def _refusals(defer_kinds: str | None, ceilings: str | None) -> Refusals:
    kinds = {k.strip() for k in (defer_kinds or "").split(",") if k.strip()}
    for kind in kinds:
        if kind not in CATEGORIES:
            raise InputError(f"--defer-kinds: {kind!r} is not one of {CATEGORIES}")
    band: set[str] = set()
    for pair in (p for p in (ceilings or "").split(",") if p.strip()):
        parts = [t.strip() for t in pair.split(":")]
        if (
            len(parts) != 2
            or parts[0] not in CEILING_CATEGORIES
            or parts[1] not in ("now", "next", "digest", "band")
        ):
            raise InputError(
                f"--route-ceilings: {pair.strip()!r} is not category:route"
            )
        if parts[1] == "band":
            band.add(parts[0])
        else:
            band.discard(parts[0])
    return Refusals(kinds, band)


def _gate_event(row: Row, refusals: Refusals) -> Row:
    rule = str(row.get("rule") or "")
    return {
        "stratum": observer_labels.GATE_STRATUM,
        "rule_key": _rule_key(row, rule),
        "trigger": "gate",
        "gate_outcome": row.get("outcome"),
        "refusal_eligible": refusals.eligible(row),
        "category": row.get("category"),
        "key": finding_key(str(row.get("finding") or "")),
        "finding": row.get("finding"),
        "rule": rule,
        "evidence": row.get("evidence"),
        "source": _source(row),
        "urgency": row.get("urgency"),
        "route": None,
        "command": row.get("command"),
        "delivery": None,
        "delivered": None,
    }


def _is_event(row: Row) -> bool:
    if row.get("trigger") == "gate":
        return row.get("outcome") in GATE_OUTCOMES
    return row.get("trigger") is not None and row.get("outcome") == "shown"


def _place_rows(
    rows: list[Row], transcript: Transcript, tally: Counter[str]
) -> dict[int, tuple[Delivery, Item] | None]:
    sent = [r for r in rows if r.get("answer") == "auto_sent"]
    used: set[int] = set()
    for d in transcript.deliveries:
        d.row = _sent_row(d, sent, used)
        tally[f"delivery:{d.kind}"] += 1
    taken: set[tuple[str, int]] = set()
    latest_first = sorted(
        (n for n, r in enumerate(rows) if _is_event(r) and r.get("trigger") != "gate"),
        key=lambda n: -(epoch(rows[n].get("at")) or 0.0),
    )
    return {
        n: _match(rows[n], transcript.deliveries, taken)
        for n in latest_first
        if rows[n].get("route") != "band"
    }


@dataclass
class Window:
    since: date | None
    until: date | None
    strata: set[str] | None
    refusals: Refusals = field(default_factory=Refusals)
    refusal_eligible: bool = False


def session_events(
    usage: Path,
    projects: list[Path],
    ledgers: dict[tuple[str, str], Row],
    window: Window,
    tally: Counter[str],
) -> list[Row]:
    session = usage.name[len("live-") : -len(".jsonl")]
    rows = read_rows(usage)
    if not any(
        _is_event(r) and _in_window(r.get("at"), window.since, window.until)
        for r in rows
    ):
        return []
    path = find_transcript(projects, session)
    transcript = read_transcript(path) if path else None
    hits = _place_rows(rows, transcript, tally) if transcript is not None else {}
    events: list[Row] = []
    for line, row in enumerate(rows, 1):
        if not _is_event(row):
            continue
        gate = row.get("trigger") == "gate"
        shown = not gate
        in_window = _in_window(row.get("at"), window.since, window.until)
        if shown and transcript is None:
            tally["unplaced"] += in_window
            continue
        if gate:
            event = _gate_event(row, window.refusals)
        else:
            hit = hits.get(line - 1)
            event = _shown_event(row, hit, ledgers.get((session, str(row.get("key")))))
        if not in_window:
            continue
        if window.strata is not None and event["stratum"] not in window.strata:
            continue
        if window.refusal_eligible and not event.get("refusal_eligible"):
            continue
        events.append(
            {
                "id": f"{session}:{line}",
                "session": session,
                "at": row.get("at"),
                **event,
                "transcript": str(path) if path else None,
            }
        )
    return events


class Redactor(Protocol):
    fail_closed: bool

    def redact(self, text: str) -> str: ...


def _redactor() -> Redactor:
    """The store's secret redactor, plugin-level scripts/redact.py."""
    if _PLUGIN_SCRIPTS not in sys.path:
        sys.path.insert(0, _PLUGIN_SCRIPTS)
    redactor: Redactor = importlib.import_module("redact").load_redactor()
    if redactor.fail_closed:
        raise InputError("nothing written: the secret redaction rules did not load")
    return redactor


def _redacted(row: Row, fields: tuple[str, ...], redactor: Redactor) -> Row:
    return {
        k: redactor.redact(v) if k in fields and isinstance(v, str) else v
        for k, v in row.items()
    }


def _packet_item(item: Row, redactor: Redactor) -> Row:
    """Redacted before it is cut, so no secret is left half-matched at the cut."""
    out = _redacted(item, ITEM_TEXT_FIELDS, redactor)
    limits = {
        "text": INPUT_MAX if item.get("k") == "tool_err" else TEXT_MAX,
        "input": INPUT_MAX,
    }
    for name, limit in limits.items():
        if isinstance(out.get(name), str):
            out[name] = trunc(out[name], limit)
    return out


def _redacted_packet(packet: Row, redactor: Redactor) -> Row:
    out = _redacted(packet, TEXT_FIELDS, redactor)
    out["transcript"] = [
        _packet_item(as_row(item), redactor)
        for item in as_list(packet.get("transcript"))
    ]
    return out


def run_events(args: argparse.Namespace) -> tuple[str, Row]:
    redactor = _redactor()
    window = Window(
        _day(args.since),
        _day(args.until),
        set(args.stratum) if args.stratum else None,
        _refusals(args.defer_kinds, args.route_ceilings),
        args.refusal_eligible,
    )
    for name in window.strata or ():
        if name not in observer_labels.STRATA:
            raise InputError(f"stratum {name!r} is not one of {observer_labels.STRATA}")
    usage_dir: Path = args.usage_dir
    if not usage_dir.is_dir():
        raise InputError(f"{usage_dir} is not a directory")
    projects: list[Path] = args.projects or default_projects()
    ledgers = read_ledgers(args.ledger_dir or [])
    tally: Counter[str] = Counter()
    events: list[Row] = []
    for usage in sorted(usage_dir.glob("live-*.jsonl")):
        events.extend(session_events(usage, projects, ledgers, window, tally))
    out: Path = args.out
    _write_rows(out, [_redacted(e, TEXT_FIELDS, redactor) for e in events])
    strata = Counter(str(e["stratum"]) for e in events)
    data: Row = {
        "out": str(out),
        "events": len(events),
        "strata": dict(sorted(strata.items())),
        "deliveries": {
            k.split(":", 1)[1]: n
            for k, n in sorted(tally.items())
            if k.startswith("delivery:")
        },
        "unplaced": tally["unplaced"],
        "band_only_without_ledger": sum(
            1 for e in events if e["stratum"] == "band_only" and e["finding"] is None
        ),
    }
    return f"{len(events)} events", data


def _cut_at(event: Row) -> float:
    at = epoch(event.get("at"))
    if at is None:
        raise InputError(f"event {event.get('id')} has no `at` time")
    delivery = as_row(event.get("delivery"))
    written = epoch(delivery.get("held_at") or delivery.get("at"))
    return at if written is None else min(at, written)


def _delivered_at(event: Row, cut: float) -> float:
    return epoch(as_row(event.get("delivery")).get("at")) or cut


def packet_pair(event: Row, transcript: Transcript | None) -> tuple[Row, Row]:
    base: Row = {
        k: event.get(k)
        for k in (
            "id",
            "session",
            "key",
            "category",
            "finding",
            "rule",
            "evidence",
            "source",
        )
    }
    if event.get("command") is not None:
        base["command"] = event["command"]
    items = transcript.items if transcript else []
    cut = _cut_at(event)
    before = [i for i in items if (epoch(i["ts"]) or 0.0) < cut]
    after: list[Row] = []
    released = _delivered_at(event, cut)
    for item in items:
        when = epoch(item["ts"]) or 0.0
        if when < cut:
            continue
        after.append(item)
        if len(after) >= AFTER_ITEMS or (item["k"] == "human" and when > released):
            break
    cut_packet: Row = {**base, "at": event.get("at"), "transcript": before[-CUT_ITEMS:]}
    full_packet: Row = {
        **base,
        "at": event.get("at"),
        "trigger": event.get("trigger"),
        "gate_outcome": event.get("gate_outcome"),
        "urgency": event.get("urgency"),
        "route": event.get("route"),
        "stratum": event.get("stratum"),
        "delivery": event.get("delivery"),
        "delivered": event.get("delivered"),
        "transcript": before[-BEFORE_ITEMS:] + after,
    }
    return cut_packet, full_packet


def run_packets(args: argparse.Namespace) -> tuple[str, Row]:
    redactor = _redactor()
    try:
        envelope: Row = json.loads(Path(args.sample).read_text(encoding="utf-8"))
        sample: list[Row] = envelope["data"]["sample"]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise InputError(f"{args.sample}: not a sample envelope ({exc!r})") from exc
    cache: dict[str, Transcript | None] = {}
    cut_rows: list[Row] = []
    full_rows: list[Row] = []
    missing = 0
    for event in sample:
        path = event.get("transcript")
        if isinstance(path, str) and path not in cache:
            cache[path] = read_transcript(Path(path)) if Path(path).is_file() else None
        transcript = cache.get(path) if isinstance(path, str) else None
        missing += transcript is None
        cut_packet, full_packet = packet_pair(event, transcript)
        cut_rows.append(_redacted_packet(cut_packet, redactor))
        full_rows.append(_redacted_packet(full_packet, redactor))
    out: Path = args.out_dir
    _write_rows(out / "cut.jsonl", cut_rows)
    _write_rows(out / "full.jsonl", full_rows)
    return f"{len(sample)} packet pairs", {
        "out_dir": str(out),
        "packets": len(sample),
        "missing_transcript": missing,
    }


def _labels(path: Path) -> dict[str, Row]:
    try:
        rows = observer_labels.read_jsonl(path)
    except observer_labels.InputError as exc:
        raise InputError(str(exc)) from exc
    out: dict[str, Row] = {}
    for row in rows:
        out.setdefault(str(row["id"]), row)
    return out


def _coded(name: str) -> tuple[str, ...] | None:
    return observer_labels.FIELDS.get(name)


def _disputed(a: Row, b: Row) -> list[str]:
    return [
        f
        for f in a
        if _coded(f) and a.get(f) is not None and b.get(f) is not None and a[f] != b[f]
    ]


def _final(a: Row, b: Row, c: Row) -> tuple[Row, int]:
    out: Row = {}
    split = 0
    for name in [*a, *(k for k in b if k not in a)]:
        values = _coded(name)
        va, vb = a.get(name), b.get(name)
        if values is None or va is None or vb is None or va == vb:
            out[name] = va if va is not None else vb
        elif c.get(name) in (va, vb):
            out[name] = c[name]
        else:
            out[name] = "unclear" if "unclear" in values else None
            split += 1
    return out, split


def _write_rows(out: Path, rows: list[Row]) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("w", encoding="utf-8", newline="\n") as fh:
        fh.writelines(json.dumps(r, ensure_ascii=False) + "\n" for r in rows)


CUT_FIELD = "ideal_delivery"


def run_combine(args: argparse.Namespace) -> tuple[str, Row]:
    cut: list[Path] = args.cut or []
    full: list[Path] = args.full or []
    if not cut and not full:
        raise InputError("combine needs --cut or --full files")
    merged: dict[str, Row] = {}
    for path, from_cut in [*((p, True) for p in cut), *((p, False) for p in full)]:
        for i, row in _labels(path).items():
            into = merged.setdefault(i, {"id": i})
            for name, value in row.items():
                if name != "id" and (name == CUT_FIELD) == from_cut:
                    into.setdefault(name, value)
    _write_rows(args.out, list(merged.values()))
    return f"{len(merged)} events", {
        "out": str(args.out),
        "labels": len(merged),
        "files": len(cut) + len(full),
    }


def run_rules(args: argparse.Namespace) -> tuple[str, Row]:
    name: str = args.field
    try:
        observer_labels.check_field(name)
    except observer_labels.InputError as exc:
        raise InputError(str(exc)) from exc
    try:
        envelope: Row = json.loads(Path(args.sample).read_text(encoding="utf-8"))
        keys = {str(e["id"]): e.get("rule_key") for e in envelope["data"]["sample"]}
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise InputError(f"{args.sample}: not a sample envelope ({exc!r})") from exc
    groups: dict[tuple[str, object], Counter[str]] = {}
    for i, row in _labels(args.labels).items():
        if row.get(name) is None:
            continue
        key = keys.get(i)
        group = ("rule_key", key) if key else ("rule_family", row.get("rule_family"))
        groups.setdefault(group, Counter())[str(row[name])] += 1
    out = [
        {by: rule, "n": sum(c.values()), "values": dict(sorted(c.items()))}
        for (by, rule), c in sorted(
            groups.items(),
            key=lambda g: (-sum(g[1].values()), g[0][0], g[0][1] is None, str(g[0][1])),
        )
    ]
    return f"{len(out)} rule groups", {"field": name, "groups": out}


def run_adjudicate(args: argparse.Namespace) -> tuple[str, Row]:
    a, b = _labels(args.a), _labels(args.b)
    ids = [*a, *(i for i in b if i not in a)]
    out: Path = args.out
    if args.c is None:
        todo = [
            {"id": i, "fields": d}
            for i in ids
            if (d := _disputed(a.get(i, {}), b.get(i, {})))
        ]
        rows: list[Row] = todo
        data: Row = {
            "out": str(out),
            "disagreements": len(todo),
            "fields": sum(len(t["fields"]) for t in todo),
        }
        summary = f"{len(todo)} events with a disagreement"
    else:
        c = _labels(args.c)
        rows = []
        split = 0
        for i in ids:
            final, n = _final(a.get(i, {"id": i}), b.get(i, {"id": i}), c.get(i, {}))
            rows.append(final)
            split += n
        data = {"out": str(out), "labels": len(rows), "split": split}
        summary = f"{len(rows)} final labels, {split} three-way splits"
    _write_rows(out, rows)
    return summary, data


def emit(command: str, status: str, summary: str, data: Row, code: int) -> int:
    print(
        json.dumps(
            {
                "schema": SCHEMA,
                "command": command,
                "status": status,
                "summary": summary,
                "data": data,
            },
            indent=2,
        )
    )
    return code


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Observer events, labeling packets and label adjudication."
    )
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("events", help="one event per shown and gate observed row")
    p.add_argument("--usage-dir", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--projects", type=Path, action="append")
    p.add_argument("--ledger-dir", type=Path, action="append")
    p.add_argument("--since")
    p.add_argument("--until")
    p.add_argument("--stratum", action="append")
    p.add_argument("--defer-kinds")
    p.add_argument("--route-ceilings")
    p.add_argument("--refusal-eligible", action="store_true")
    p = sub.add_parser("packets", help="cut and full packets for a sample")
    p.add_argument("--sample", type=Path, required=True)
    p.add_argument("--out-dir", type=Path, required=True)
    p = sub.add_parser("combine", help="merge one labeler's pass and batch files by id")
    p.add_argument("--cut", type=Path, nargs="+")
    p.add_argument("--full", type=Path, nargs="+")
    p.add_argument("--out", type=Path, required=True)
    p = sub.add_parser("rules", help="a label field's values per rule")
    p.add_argument("--labels", type=Path, required=True)
    p.add_argument("--sample", type=Path, required=True)
    p.add_argument("--field", required=True)
    p = sub.add_parser("adjudicate", help="disagreements for C, or final labels")
    p.add_argument("--a", type=Path, required=True)
    p.add_argument("--b", type=Path, required=True)
    p.add_argument("--c", type=Path)
    p.add_argument("--out", type=Path, required=True)
    try:
        args = parser.parse_args(argv)
    except SystemExit as exc:
        if exc.code == 0:
            raise
        return emit("", "error", "bad arguments", {}, 2)
    run = {
        "events": run_events,
        "packets": run_packets,
        "combine": run_combine,
        "rules": run_rules,
        "adjudicate": run_adjudicate,
    }[args.command]
    try:
        summary, data = run(args)
    except InputError as exc:
        return emit(args.command, "error", str(exc), {}, 2)
    return emit(args.command, "pass", summary, data, 0)


if __name__ == "__main__":
    sys.exit(main())
