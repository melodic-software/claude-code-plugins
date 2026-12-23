from __future__ import annotations

import functools
import os
import re
import sys
from collections.abc import Callable, Iterator
from dataclasses import dataclass, field
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path

from handoff_chain import (
    BULLET_RE,
    MovePointer,
    hop_file_path,
    read_frontmatter,
    section_spans,
)
from save_point_schema import (
    FIRST_HOP_PRIOR,
    TAG_RE,
    TRAILING_SETTLE_RE,
    UNVERIFIED_PRED_RE,
)


def _die(code: int, message: str) -> int:
    print(f"error: {message}", file=sys.stderr)
    return code


def _universal(text: str) -> str:
    """`text` as `Path.read_text` returns it: every `\\r\\n` and lone `\\r` a `\\n`."""
    return text.replace("\r\n", "\n").replace("\r", "\n")


def _text_lines(text: str) -> list[str]:
    return _universal(text).splitlines()


def _line_parts(line: str) -> tuple[str, str]:
    """One `splitlines(keepends=True)` element split into content and terminator."""
    for terminator in ("\r\n", "\n", "\r"):
        if line.endswith(terminator):
            return line[: -len(terminator)], terminator
    return line, ""


def line_term(lines: list[str]) -> str:
    """The first line's terminator, `\\n` when there is none."""
    return (_line_parts(lines[0])[1] if lines else "") or "\n"


def end_last_line(lines: list[str], term: str) -> None:
    if lines and not _line_parts(lines[-1])[1]:
        lines[-1] += term


def _posix(path: Path) -> str:
    return path.resolve().as_posix()


def _norm_resolved(path: Path | str) -> str:
    resolved = Path(path).resolve().as_posix()
    return resolved.lower() if os.name == "nt" else resolved


def _same_file(a: str, b: Path) -> bool:
    return _norm_resolved(a) == _norm_resolved(b)


class _UnparsableShape:
    """Sentinel for a non-integer `handoff_shape` frontmatter value."""

    __slots__ = ()

    def __repr__(self) -> str:
        return "UNPARSABLE_SHAPE"


UNPARSABLE_SHAPE = _UnparsableShape()


@dataclass
class Doc:
    path: Path
    lines: list[str]
    frontmatter: dict[str, str] = field(default_factory=dict)
    chain: list[str] = field(default_factory=list)
    has_frontmatter: bool = False
    body_start: int = 0
    sections: list[tuple[str, int, int]] = field(default_factory=list)
    size: int | None = None

    @property
    def basename(self) -> str:
        return self.path.name

    @property
    def shape(self) -> int | _UnparsableShape | None:
        """None when absent (shape 1); int otherwise; UNPARSABLE_SHAPE if invalid."""
        raw = self.frontmatter.get("handoff_shape")
        if raw is None:
            return None
        try:
            return int(raw)
        except ValueError:
            return UNPARSABLE_SHAPE

    @property
    def titles(self) -> list[str]:
        return [title for title, _, _ in self.sections]

    def section(self, title: str) -> list[str] | None:
        for name, start, end in self.sections:
            if name == title:
                return self.lines[start + 1 : end]
        return None

    def section_start(self, title: str) -> int:
        for name, start, _ in self.sections:
            if name == title:
                return start
        return -1


def parse_doc(path: Path) -> Doc:
    return doc_from_bytes(path, path.read_bytes())


def doc_from_bytes(path: Path, raw: bytes) -> Doc:
    doc = _doc_from_lines(path, _text_lines(raw.decode("utf-8")))
    doc.size = len(raw)
    return doc


def _doc_from_lines(path: Path, lines: list[str]) -> Doc:
    fm = read_frontmatter(lines)
    return Doc(
        path=path,
        lines=lines,
        frontmatter=fm.values,
        chain=fm.chain,
        has_frontmatter=fm.present,
        body_start=fm.body_start,
        sections=section_spans(lines, fm.body_start),
    )


def _content_doc(raw: list[str]) -> Doc:
    return _doc_from_lines(Path(), [_line_parts(line)[0] for line in raw])


def _trim_blank(lines: list[str]) -> list[str]:
    start, end = 0, len(lines)
    while start < end and not lines[start].strip():
        start += 1
    while end > start and not lines[end - 1].strip():
        end -= 1
    return lines[start:end]


def _ends_opening_ask(line: str) -> bool:
    return line.startswith("**") or bool(BULLET_RE.match(line))


def without_ask(body: list[str]) -> Iterator[str]:
    """`body` without its opening-ask and next-action blocks."""
    skip = False
    for line in body:
        if skip and not _ends_opening_ask(line):
            continue
        skip = line.startswith(("Opening ask:", "**Next action serves it by:**"))
        if not skip:
            yield line


def move_pointer(body: list[str], title: str) -> MovePointer | None:
    """The pointer that is all `body` holds, when it moves `title`."""
    held = [line for line in body if line.strip()]
    pointer = MovePointer.parse(held[0]) if len(held) == 1 else None
    return pointer if pointer is not None and pointer.moves(title) else None


def _squash(text: str) -> str:
    return " ".join(text.split())


def _section_lines(doc: Doc, title: str) -> list[str]:
    return _trim_blank(doc.section(title) or [])


def _section_end(doc: Doc, title: str) -> int:
    for name, start, end in doc.sections:
        if name == title:
            while end > start + 1 and not doc.lines[end - 1].strip():
                end -= 1
            return end
    return -1


def _value_lines(value: str) -> list[str]:
    """Split on `\\n` only so lone `\\r` is not treated as a line break."""
    return value.replace("\r\n", "\n").split("\n")


@dataclass
class Entry:
    first_index: int
    lines: list[str]
    superseded: bool

    @property
    def marker(self) -> str:
        m = BULLET_RE.match(self.lines[0])
        return m.group(0) if m else ""

    @property
    def text(self) -> str:
        first = self.lines[0][len(self.marker) :]
        parts = [first] + [line.strip() for line in self.lines[1:]]
        return " ".join(part for part in parts if part).strip()

    @property
    def tag(self) -> int | None:
        m = TAG_RE.match(self.text)
        return int(m.group(1)) if m else None

    @property
    def exempt(self) -> bool:
        text = self.text
        return not text or text.startswith(("None.", "None ("))

    @property
    def normalized(self) -> str:
        text = TAG_RE.sub("", self.text)
        if UNVERIFIED_PRED_RE.match(text):
            text = TRAILING_SETTLE_RE.sub("", UNVERIFIED_PRED_RE.sub("", text))
        return " ".join(text.split())


def parse_entries(body: list[str]) -> list[Entry]:
    entries: list[Entry] = []
    current: Entry | None = None
    superseded = False
    paragraph = False
    for i, line in enumerate(body):
        if not line.strip():
            current = None
            paragraph = False
            continue
        stripped = line.strip()
        if stripped.startswith("Superseded:") and not line.startswith((" ", "\t")):
            superseded = True
            current = None
            rest = stripped[len("Superseded:") :].strip()
            if rest and rest != "None.":
                current = Entry(i, [rest], superseded=True)
                entries.append(current)
                paragraph = True
            continue
        if stripped.startswith("<!--"):
            current = None
            paragraph = False
            continue
        if BULLET_RE.match(line):
            current = Entry(i, [line], superseded)
            entries.append(current)
            paragraph = False
            continue
        if line.startswith((" ", "\t")) and current is not None:
            current.lines.append(line)
            continue
        if paragraph and current is not None:
            current.lines.append(line)
            continue
        current = Entry(i, [line], superseded)
        entries.append(current)
        paragraph = True
    return entries


class CheckKind(Enum):
    SIZE = "size"
    ORDER = "order"
    CARRY = "carry"
    POINTER = "pointer"
    ID_REUSE = "id_reuse"
    UNVERIFIED = "unverified"
    MALFORMED = "malformed"
    TRANSCRIPT = "transcript"
    OVER_CAP_BINDING = "over_cap_binding"
    SLOT_SIZE = "slot_size"


CONTENT_KINDS = frozenset({CheckKind.ORDER, CheckKind.MALFORMED})
SIZE_KINDS = frozenset(
    {CheckKind.SIZE, CheckKind.OVER_CAP_BINDING, CheckKind.SLOT_SIZE}
)


@dataclass(frozen=True)
class Finding:
    level: str
    kind: CheckKind
    text: str


class Findings:
    def __init__(self) -> None:
        self.items: list[Finding] = []
        self.unvalidated = False

    def carry(self, soft: bool) -> Callable[[str], None]:
        """The reporter for a predecessor-derived check: WARN when `soft`."""
        return functools.partial(self.warn if soft else self.fail, kind=CheckKind.CARRY)

    def warn(self, message: str, kind: CheckKind = CheckKind.MALFORMED) -> None:
        self.items.append(Finding("WARN", kind, message))

    def fail(self, message: str, kind: CheckKind = CheckKind.MALFORMED) -> None:
        self.items.append(Finding("FAIL", kind, message))

    @property
    def fails(self) -> list[Finding]:
        return [x for x in self.items if x.level == "FAIL"]

    @property
    def failed(self) -> bool:
        return bool(self.fails)


def _cells(row: str) -> list[str]:
    parts = [c.strip() for c in row.strip().split("|")]
    if parts and parts[0] == "":
        parts = parts[1:]
    if parts and parts[-1] == "":
        parts = parts[:-1]
    return parts


def _parse_prior_rows(body: list[str] | None) -> list[str]:
    if body is None:
        return []
    rows = [line.rstrip() for line in body if line.lstrip().startswith("|")]
    data: list[str] = []
    for row in rows:
        cells = _cells(row)
        if not data and cells and cells[0] == "date":
            continue
        if cells and all(re.fullmatch(r"-+", c) for c in cells):
            continue
        data.append(row.strip())
    return data


def prior_rows(doc: Doc, f: Findings, previous: str | None) -> list[str] | None:
    """The Prior sessions rows after hop 1, or None when there are none to compare."""
    body = doc.section("Prior sessions")
    if body is None:
        return None
    if previous is None:
        if "\n".join(_trim_blank(body)).strip() != FIRST_HOP_PRIOR:
            f.fail(f"Prior sessions: a first hop reads exactly {FIRST_HOP_PRIOR!r}")
        return None
    rows = _parse_prior_rows(body)
    bad = [row for row in rows if len(_cells(row)) != 5]
    if bad:
        f.fail(
            f"Prior sessions: every row carries 5 cells (date · session id · transcript · did/left · file): {bad[0][:60]!r}"
        )
    return rows


def names_another(row: str, pred: Doc, previous: str) -> bool:
    cells = _cells(row)
    return len(cells) == 5 and (
        cells[1].lower() != pred.frontmatter.get("session_id", "").lower()
        or cells[4] != previous
    )


def _fm_int(doc: Doc, key: str) -> int | None:
    try:
        return int(doc.frontmatter.get(key, ""))
    except ValueError:
        return None


def _stem(name: str) -> str:
    return name[: -len(".md")] if name.endswith(".md") else name


def own_hop_path(doc: Doc) -> Path:
    """The archive file of the hop `doc` describes."""
    return hop_file_path(
        doc.path.parent,
        doc.frontmatter.get("chain_root", ""),
        _fm_int(doc, "hop") or 0,
        doc.frontmatter.get("session_id", ""),
    )


def _parse_now(raw: str | None) -> datetime | None:
    if not raw:
        return datetime.now(timezone.utc)
    try:
        parsed = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)
