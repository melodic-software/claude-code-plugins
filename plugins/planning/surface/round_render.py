"""Saved round-file segmentation, held-back expansion, and level rendering."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any, cast

LEVELS = ("full", "standard", "lightning")
BULLET_LABELS = ("Why", "Gains", "Costs", "Evidence", "Flips if")
ROUND_LABELS = (
    "My recommendation",
    "Strong answer",
    "Withheld",
    "Discovery",
    "No recommendation",
    "Your answer settles",
    "Why",
    "Gains",
    "Costs",
    "Evidence",
    "Departs from",
    "Flips if",
    "Commits you to",
    "Checked against",
    "Alternatives",
    "Context",
    "Source",
    "Origin",
    "Basis",
)
ROUND_LABEL = re.compile(
    rf"^[^ -~]*[ \t]*(?:\*\*|__)?({'|'.join(ROUND_LABELS)})(?:\*\*|__)?:"
)
BULLET_LABEL = re.compile(
    rf"^[ \t]*[-*+][ \t]+(?:\*\*|__)?({'|'.join(BULLET_LABELS)})(?:\*\*|__)?:"
)
LIST_ITEM = re.compile(r"^(?:[ \t]*>)*[ \t]*(?:[-*+]|[0-9]+[.)])[ \t]")
QUESTION_LINE = re.compile(
    r"^[^A-Za-z0-9]*(Q[0-9]+)(?: \([^()]*\):|[:)]|\.(?![A-Za-z0-9]))"
)
PROTECTED = re.compile(
    r"^[^A-Za-z0-9]*(?:flips if|commits you to|withheld|discovery|no recommendation"
    r"|your answer settles|departs from)\b",
    re.IGNORECASE,
)
ROUND_FENCE = re.compile(
    r"^(?:[ \t]*>)*[ \t]*(?:(?:[-*+]|[0-9]+[.)])[ \t]+)?(`{3,}|~{3,})(.*)$"
)
DROPPED: dict[str, tuple[str, ...]] = {
    "full": (),
    "standard": ("Origin", "Basis", "Checked against"),
}
MD_LINK = re.compile(r"\[[^\]]*\]\([^)\s]+\)|<?https?://[^\s)>]+>?")
HELD_WAITS = ("next", "later")
LIGHTNING_KEEP = (
    "Withheld",
    "Discovery",
    "No recommendation",
    "Your answer settles",
    "Strong answer",
)
LIGHTNING_WARN = ("Flips if", "Departs from")
ALT_ITEM = re.compile(r"^[ \t]*[-*+][ \t]+\(([a-z])\)[ \t]*(.*)$")
BOLD_ANSWER = re.compile(
    r"^(?P<lead>.*?)My recommendation:[ \t]*(?P<bold>\*\*.+?\*\*)(?P<rest>.*)$"
)

FenceState = tuple[str, int] | None
Segment = tuple[str, str | None, list[str]]


def level_arg(value: str) -> str:
    """`--level`: the removed `minimal` level reads as `lightning`."""
    return "lightning" if value == "minimal" else value


def fence_step(fence: FenceState, bare: str) -> tuple[FenceState, bool]:
    """(fence, fenced) after the line `bare`, as check-round-codes.sh reads fences: `fence` is
    (character, length) of the open fence or None; a fence opens on a ``` or ~~~ run (after any
    `>` quote and list marker) and closes on a run of its character at least as long with
    nothing after it; fenced is True for every line inside or on a fence."""
    m = ROUND_FENCE.match(bare)
    if fence is None:
        return ((m.group(1)[0], len(m.group(1))), True) if m else (None, False)
    run, rest = (m.group(1), m.group(2)) if m else ("", "x")
    if run[:1] == fence[0] and len(run) >= fence[1] and not rest.strip():
        return None, True
    return fence, True


def question_id(bare: str) -> str | None:
    if LIST_ITEM.match(bare):
        return None
    q = QUESTION_LINE.match(bare)
    return q.group(1) if q else None


def round_segments(lines: list[str]) -> list[Segment]:
    segs: list[Segment] = [("header", None, [])]
    qid: str | None = None
    fence: FenceState = None
    for line in lines:
        bare = line.rstrip("\r\n")
        fence, fenced = fence_step(fence, bare)
        if fenced:
            segs[-1][2].append(line)
            continue
        q = question_id(bare)
        label = ROUND_LABEL.match(bare) or BULLET_LABEL.match(bare)
        if q:
            qid = q
            segs.append(("title", qid, [line]))
        elif segs[-1][0] == "header":
            segs[-1][2].append(line)
        elif not bare.strip():
            segs.append(("blank", qid, [line]))
        elif label:
            segs.append((label.group(1), qid, [line]))
        elif segs[-1][0] == "blank" or PROTECTED.match(bare):
            segs.append(("text", qid, [line]))
        else:
            segs[-1][2].append(line)
    return segs


def eol_of(line: str) -> str:
    return line[len(line.rstrip("\r\n")) :]


def _find_held_back_block(
    lines: list[str],
) -> tuple[int | None, int | None, list[str], list[str]]:
    fence: FenceState = None
    start: int | None = None
    end: int | None = None
    body: list[str] = []
    asked: list[str] = []
    for i, line in enumerate(lines):
        bare = line.rstrip("\r\n")
        opened = fence is None
        fence, fenced = fence_step(fence, bare)
        if fenced:
            m = ROUND_FENCE.match(bare)
            if (
                opened
                and not asked
                and start is None
                and m is not None
                and m.group(2).strip() == "held-back"
            ):
                start = i
            elif start is not None and end is None:
                if fence is None:
                    end = i
                else:
                    body.append(bare)
            continue
        if q := question_id(bare):
            asked.append(q)
    return start, end, body, asked


def _valid_held_back_entries(entries: Any) -> bool:
    if not isinstance(entries, list):
        return False
    for raw in cast(list[Any], entries):
        if not isinstance(raw, dict):
            return False
        item = cast(dict[str, Any], raw)
        if (
            set(item) != {"title", "waits"}
            or not isinstance(item["title"], str)
            or not item["title"].strip()
            or item["waits"] not in HELD_WAITS
        ):
            return False
    return True


def read_held_back(
    text: str, where: str | Path
) -> tuple[list[dict[str, str]] | None, int | None, int | None, list[str]]:
    """(entries, first line, last line, question ids) of a round file: entries is the header's
    held-back list (each {"title", "waits"}), or None when the file has none; the lines are the
    block's fence lines (None without one); the ids are the questions the file asks."""
    lines = text.splitlines(keepends=True)
    start, end, body, asked = _find_held_back_block(lines)
    if start is None:
        return None, None, None, asked
    if end is None:
        sys.exit(f"refused: {where}: the held-back block is never closed")
    try:
        entries: Any = json.loads("\n".join(body))
    except ValueError as e:
        sys.exit(f"refused: {where}: the held-back block is not JSON: {e}")
    if not _valid_held_back_entries(entries):
        sys.exit(
            f"refused: {where}: the held-back block is a JSON list of "
            '{"title": "<question>", "waits": "next" | "later"} entries'
        )
    return cast(list[dict[str, str]], entries), start, end, asked


def expand_held_back(text: str, where: str | Path) -> str:
    """`text` with its held-back block printed as the header's `Next round (over the cap of
    <n>):` and `Later:` lines, <n> being the questions the round asks."""
    entries, start, end, asked = read_held_back(text, where)
    if entries is None or start is None or end is None:
        return text
    lines = text.splitlines(keepends=True)
    eol = eol_of(lines[start]) or "\n"
    shown: list[str] = []
    for waits, label in (
        ("next", f"Next round (over the cap of {len(asked)})"),
        ("later", "Later"),
    ):
        titles = [x["title"].strip() for x in entries if x["waits"] == waits]
        if titles:
            shown.append(f"{label}: {', '.join(titles)}{eol}")
    return "".join(lines[:start] + shown + lines[end + 1 :])


def label_text(line: str, label: str) -> str:
    """The text after `label:` on `line`, any list marker and bold around the label dropped."""
    bare = line.strip()
    bare = re.sub(r"^[-*+][ \t]+", "", bare)
    bare = re.sub(rf"^(?:\*\*|__)?{re.escape(label)}(?:\*\*|__)?:[ \t]*", "", bare)
    return bare.strip()


def joined(seg: list[str]) -> str:
    """A labeled segment as one line: a wrapped value's continuation lines joined by spaces."""
    first, *rest = [line.rstrip("\r\n") for line in seg]
    return " ".join([first.rstrip(), *(line.strip() for line in rest if line.strip())])


def alt_labels(seg: list[str]) -> list[str]:
    """`a <label>` for each `(a) <label>. <tradeoff>` or `(a) <label>: gains ...` alternative
    under an Alternatives: line."""
    out: list[str] = []
    for line in seg[1:]:
        m = ALT_ITEM.match(line.rstrip("\r\n"))
        if m:
            label = (
                re.split(r"\.(?:\s|$)|:\s+gains\b", m.group(2).strip(), maxsplit=1)[0]
                .strip()
                .rstrip(".")
            )
            out.append(f"{m.group(1)} {label}")
    return out


def _lightning_rec_line(parts: dict[str, list[list[str]]], eol: str) -> str | None:
    rec = parts.get("My recommendation")
    if not rec:
        return None
    m = BOLD_ANSWER.match(joined(rec[0]))
    if not m:
        return None
    basis = ""
    if "Evidence" in parts:
        basis = label_text(joined(parts["Evidence"][0]), "Evidence")
    elif m.group("rest").strip(" .:-"):
        basis = m.group("rest").strip(" .:-")
    elif "Why" in parts:
        basis = label_text(joined(parts["Why"][0]), "Why")
    line = f"{m.group('lead')}{m.group('bold')}"
    if basis:
        line += f" - {basis}"
    alts = alt_labels(parts.get("Alternatives", [[]])[0])
    if alts:
        line += f" (or: {', '.join(alts)})"
    return line + eol


def lightning_entry(parts: dict[str, Any], eol: str) -> list[str]:
    """One question's condensed entry from its labeled segments (label -> each segment's
    lines, in order; "protected" holds the protected lines no label claimed)."""
    out: list[str] = list(parts["title"])
    rec_line = _lightning_rec_line(parts, eol)
    if rec_line is not None:
        out.append(rec_line)
    for label in LIGHTNING_KEEP:
        for seg in parts.get(label, []):
            out.extend(seg)
    for label in LIGHTNING_WARN:
        out.extend(
            f"   {label}: {label_text(joined(seg), label)}{eol}"
            for seg in parts.get(label, [])
        )
    for seg in parts.get("protected", []):
        out.extend(seg)
    for seg in parts.get("Commits you to", []):
        out.extend(
            f"   {line.strip()}{eol}"
            for line in [label_text(seg[0], "Commits you to"), *seg[1:]]
            if line.strip()
        )
    return out


def render_lightning(text: str) -> str:
    """Every question as a condensed entry: its title line; the bold answer, its basis after a
    dash and the alternatives' letters; warning and commitment lines when present; the
    `say "more Q<N>"` hint before the round's closing text."""
    segs = round_segments(text.splitlines(keepends=True))
    header = segs[0][2] if segs and segs[0][0] == "header" else []
    eol = eol_of(header[0]) if header else "\n"
    order: list[str] = []
    entries: dict[str, dict[str, Any]] = {}
    closing: list[list[str]] = []
    for label, qid, seg in segs[1:]:
        if label == "title" and qid is not None:
            order.append(qid)
            entries[qid] = {"title": seg}
            closing = []
            continue
        if qid is None or label == "blank":
            continue
        parts = entries[qid]
        if label == "text":
            if seg[0].strip().startswith("---"):
                continue
            if not PROTECTED.match(seg[0].rstrip("\r\n")):
                closing.append(seg)
                continue
            label = "protected"
        closing = []
        parts.setdefault(label, []).append(list(seg))
    out = [line for line in header if line.strip()]
    for qid in order:
        out.append(eol)
        out.extend(lightning_entry(entries[qid], eol))
    out.append(eol)
    out.append(f'say "more Q<N>" for the full block.{eol}')
    for seg in closing:
        out.extend(seg)
    return "".join(out)


def _format_standard_segment(label: str, seg: list[str], eol: str) -> list[str]:
    if label == "Source":
        links = MD_LINK.findall("".join(seg))
        return [f"Source: {', '.join(links)}{eol}"] if links else []
    if label == "Alternatives":
        items: list[str] = []
        for line in seg[1:]:
            if line[:1].isspace() and items:
                items[-1] += " " + line.strip()
            else:
                items.append(line.rstrip("\r\n"))
        if items:
            return [seg[0], *(item + eol for item in items)]
    return seg


def render_round(text: str, level: str, where: str | Path = "round file") -> str:
    text = expand_held_back(text, where)
    if level == "full":
        return text
    if level == "lightning":
        return render_lightning(text)
    out: list[str] = []
    for label, _, seg in round_segments(text.splitlines(keepends=True)):
        eol = eol_of(seg[0])
        if label in DROPPED[level]:
            continue
        for line in _format_standard_segment(label, seg, eol):
            if not line.strip() and out and not out[-1].strip():
                continue
            out.append(line)
    return "".join(out)


def read_round(path: str | Path) -> str:
    try:
        return Path(path).read_bytes().decode("utf-8")
    except (OSError, UnicodeDecodeError) as e:
        sys.exit(f"refused: cannot read round file {path}: {e}")


def write_raw(text: str) -> None:
    sys.stdout.flush()
    sys.stdout.buffer.write(text.encode("utf-8"))
    sys.stdout.buffer.flush()
