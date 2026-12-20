"""Round-file register entries, scope-check, next-id, register, and answer commands."""

from __future__ import annotations

import re
import sys
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import exporters as _exporters  # noqa: E402
from round_ledger import edit_ledger  # noqa: E402
from round_render import (  # noqa: E402
    LIST_ITEM,
    QUESTION_LINE,
    ROUND_LABEL,
    FenceState,
    fence_step,
)
from round_store import read_input  # noqa: E402

exporters: Any = _exporters

QUESTION_TOPIC = re.compile(r"Q[0-9]+ \(([^()]*)\):")
DECIDED_HEAD = re.compile(r"^[^A-Za-z0-9]*Decided\b[^:]*:\s*$")
DECIDED_LINE = re.compile(r"^[ \t]*[-*+][ \t]+(Q[0-9]+),[ \t]+([^:]+?):[ \t]+(.+?)\s*$")
PART_LINE = re.compile(r"^[ \t]*[-*+][ \t]+(Q[0-9]+):[ \t]+([^:]+?)(?::[ \t].*)?\s*$")
ROW_STATUSES = ("open", "discussing", "answered", "deferred", "withdrawn", "blocked")
RETIRED = ("answered", "deferred", "withdrawn", "blocked")

RoundEntry = tuple[str, int, str, str, str, str]


def cell_text(s: str, what: str, where: str | Path, title: bool = False) -> str:
    """`s` as one register cell, refusing an empty or multi-line value. A title goes through
    exporters.clean, as the page export writes titles, since the register parser splits on every
    `|`; a resolution keeps its text with `|` escaped."""
    s = s.strip()
    if not s or "\n" in s or "\r" in s:
        sys.exit(f"refused: {what} must be one non-empty line, in {where}")
    return cast(str, exporters.clean(s)) if title else s.replace("|", "\\|")


def topic_text(s: str, what: str, where: str | Path) -> str:
    """A `topic::` tag value: a cleaned title cell the tag grammar reads back whole."""
    s = cell_text(s, what, where, title=True)
    if not re.fullmatch(exporters.TOPIC, s):
        sys.exit(f"refused: {what} {s!r} cannot hold `;` or a backslash, in {where}")
    return s


def _parse_question_line(line: str, no: int, where: str | Path) -> list[Any] | None:
    m = QUESTION_LINE.match(line)
    if not m or LIST_ITEM.match(line):
        return None
    qid = m.group(1)
    topic_match = QUESTION_TOPIC.search(line)
    if not topic_match or not topic_match.group(1).strip():
        sys.exit(
            f"refused: {qid} (line {no}) names no (<topic>) in its title, in {where}"
        )
    topic = topic_text(topic_match.group(1), f"{qid} topic", where)
    title = re.sub(r"\*\*|__", "", line[m.end() :])
    return [
        qid,
        no,
        cell_text(title, f"{qid} title", where, title=True),
        f"topic:: {topic}",
        topic,
    ]


def _parse_decided_line(line: str, no: int, where: str | Path) -> RoundEntry | None:
    m = DECIDED_LINE.match(line)
    if not m:
        return None
    qid, raw_topic, answer = m.groups()
    topic = topic_text(raw_topic, f"{qid} topic", where)
    res = f"{cell_text(answer, f'{qid} answer', where)}; decided-by: agent"
    return (qid, no, topic, f"topic:: {topic}", "answered", res)


def round_entries(text: str, where: str | Path) -> list[RoundEntry]:
    """[(qid, round-file line, register title, tag tail, status, answer)] for each question,
    commitment part and decided line of a saved round file, in file order. A question with no
    `(<topic>)` is refused: every register row carries `topic::`."""
    out: list[Any] = []
    fence: FenceState = None
    cur: list[Any] | None = None
    label: str | None = None
    decided = False
    for no, line in enumerate(text.splitlines(), 1):
        fence, fenced = fence_step(fence, line)
        if fenced:
            continue
        if DECIDED_HEAD.match(line):
            decided, cur, label = True, None, None
            continue
        if decided:
            entry = _parse_decided_line(line, no, where)
            if entry is not None:
                out.append(entry)
                continue
            if not line.strip():
                continue
            decided = False
        parsed = _parse_question_line(line, no, where)
        if parsed is not None:
            cur = parsed
            out.append(cur)
            label = None
            continue
        if cur is None:
            continue
        lm = ROUND_LABEL.match(line)
        if lm:
            label = lm.group(1)
            if label in ("Discovery", "No recommendation"):
                cur[3] = f"kind:: discovery; {cur[3]}"
            continue
        pm = PART_LINE.match(line) if label == "Commits you to" else None
        if pm:
            part = cell_text(pm.group(2), f"{pm.group(1)} part", where, title=True)
            out.append(
                (pm.group(1), no, f"(part of {cur[0]}) {part}", f"topic:: {cur[4]}")
            )
    return [
        cast(
            RoundEntry,
            (*e[:4], "open", "") if isinstance(e, list) or len(e) == 4 else e,
        )
        for e in out
    ]


def scope_line(text: str, new: int = 0) -> str:
    """`Scope check: <n> questions asked so far`, n counting the register's rows plus `new`."""
    return f"Scope check: {len(exporters.parse_register(text)) + new} questions asked so far"


def scope_lines(text: str, a: Any, new: int = 0) -> list[str]:
    """The round header's `Scope check:` line for round a.round."""
    if a.round < 1:
        sys.exit(f"refused: --round must be 1 or more, not {a.round}")
    return [scope_line(text, new)]


def cmd_scope_check(_d: Path | None, a: Any) -> None:
    text = read_input(a.ledger, "ledger")
    exporters.check_ledger(text, a.ledger)
    print("\n".join(scope_lines(text, a)))


def cmd_next_id(d: Path | None, a: Any) -> None:
    if a.count < 1:
        sys.exit(f"refused: --count must be 1 or more, not {a.count}")
    text = read_input(a.ledger, "ledger")
    exporters.check_ledger(text, a.ledger)
    scope = [] if a.round is None else scope_lines(text, a, a.count)
    top: int = cast(int, exporters.highest_id(text, d))
    print("\n".join([*(f"Q{top + k}" for k in range(1, a.count + 1)), *scope]))


def cmd_register(_d: Path | None, a: Any) -> None:
    if a.round < 1:
        sys.exit(f"refused: --round must be 1 or more, not {a.round}")
    entries = round_entries(read_input(a.round_file, "round file"), a.round_file)
    text = read_input(a.ledger, "ledger", newline="")
    exporters.check_ledger(text, a.ledger)
    have = {f"Q{n}" for n, *_ in exporters.parse_register(text)}
    old = [e[0] for e in entries if e[0] in have]
    new = sorted((e for e in entries if e[0] not in have), key=lambda e: int(e[0][1:]))
    if old:
        print(f"already registered: {', '.join(old)}")
    if not new:
        print("nothing to register")
        return
    top: int = cast(int, exporters.highest_id(text))
    want = [f"Q{top + k}" for k in range(1, len(new) + 1)]
    got = [e[0] for e in new]
    if got != want:
        first = int(got[0][1:])
        hint = (
            f"; if Q{top + 1}-Q{first - 1} were asked with no row (a legacy ledger, or rounds "
            f"before this session), declare them first with `- gap | Q{top + 1}-Q{first - 1} | "
            f"<why>` in the register"
            if first > top + 1
            else ""
        )
        sys.exit(
            f"refused: new ids {', '.join(got)} do not continue the register from Q{top} "
            f"(expected {', '.join(want)}); take ids from next-id, in {a.round_file}{hint}"
        )
    rows = [
        f"- {q} | {status} | round {a.round} | {title} | "
        + cast(str, exporters.join_tags(res, tail))
        for q, _, title, tail, status, res in new
    ]
    if a.check:
        print("\n".join(rows))
        return
    a.qid = ", ".join(got)
    edit_ledger(
        a,
        lambda body, where: cast(
            str, exporters.append_register_rows(body, rows, where)
        ),
    )


def _parse_answer_changes(
    rows: list[Any], file_path: str | Path
) -> list[tuple[str, str, str | None]]:
    changes: list[tuple[str, str, str | None]] = []
    for raw in rows:
        if not isinstance(raw, dict):
            sys.exit(f"refused: a row without a Q<N> `q`: {raw!r}, in {file_path}")
        r = cast(dict[str, Any], raw)
        if not exporters.QN.match(str(r.get("q", ""))):
            sys.exit(f"refused: a row without a Q<N> `q`: {r!r}, in {file_path}")
        status, answer = r.get("status"), r.get("answer")
        if status not in ROW_STATUSES:
            sys.exit(
                f"refused: {r['q']} status {status!r} is not one of {', '.join(ROW_STATUSES)}"
            )
        cleaned: str | None = None
        if answer is not None:
            cleaned = cell_text(str(answer), f"{r['q']} answer", file_path)
        elif status in RETIRED:
            sys.exit(f"refused: {r['q']} is {status} with no answer, in {file_path}")
        changes.append((str(r["q"]), str(status), cleaned))
    return changes


def cmd_answer(_d: Path | None, a: Any) -> None:
    doc: Any = read_input(a.file, "answer file", as_json=True)
    rows = cast(dict[str, Any], doc).get("rows") if isinstance(doc, dict) else None
    if not isinstance(rows, list) or not rows:
        sys.exit(f'refused: {a.file} holds no {{"rows": [...]}} list')
    changes = _parse_answer_changes(cast(list[Any], rows), a.file)

    def edit(text: str, where: str) -> str:
        for qid, status, answer in changes:

            def change(
                _old: str,
                res: str,
                status: str = status,
                answer: str | None = answer,
            ) -> tuple[str, str]:
                if answer is None:
                    return status, res
                lead, _ = cast(tuple[str, str], exporters.split_lead(res))
                return status, lead + answer

            text = cast(str, exporters.edit_row(text, qid, where, change))
        return text

    a.qid = ", ".join(q for q, _, _ in changes)
    edit_ledger(a, edit)
