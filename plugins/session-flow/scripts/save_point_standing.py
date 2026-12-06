from __future__ import annotations

from dataclasses import replace
from pathlib import Path

from handoff_chain import (
    ARCHIVE_DIR,
    HOP_FILE_SHAPES,
    STANDING_INLINE_OK,
    STANDING_PREFIX,
    STANDING_SECTIONS,
    hop_file_path,
    section_of,
    section_spans,
    standing_pointer,
    standing_rel,
    standing_rels,
)
from save_point_chain import _sibling, _successor
from save_point_doc import (
    CheckKind,
    Doc,
    Findings,
    _content_doc,
    _die,
    _doc_from_lines,
    _ends_opening_ask,
    _fm_int,
    _line_parts,
    _same_file,
    _section_end,
    _section_lines,
    _stem,
    _trim_blank,
    parse_doc,
)
from save_point_schema import (
    ASK_POINTER,
    HOP_NAME_RE,
    INDEX_FILE,
    INDEX_NOTE,
    INDEX_PREFIX,
    INDEX_TYPE,
    POINTER_PREFIX,
    READ_CAP_BYTES,
    RETIRE_HEADINGS,
    STANDING_PAGED,
    STANDING_THEN,
    STANDING_TYPE,
)


def _directive_paths(directive: str) -> tuple[str | None, str]:
    head = directive[len("Read @") :].split(",", 1)[0].strip()
    if STANDING_THEN not in head:
        return None, head
    first, hot = head.split(STANDING_THEN, 1)
    return first.removesuffix(STANDING_PAGED).strip(), hot.strip()


def _check_standing_directive(doc: Doc, f: Findings, standing: str | None) -> None:
    held = doc.frontmatter.get("standing_rules")
    if held and standing is None:
        f.fail(
            f"Resume prompt: standing_rules is set, so the 'Read @' directive loads {held} first ('Read @<standing-rules file>{STANDING_THEN}<this file>, …')"
        )
    elif standing is not None and not held:
        f.fail(
            "Resume prompt: the 'Read @' directive loads a standing-rules file, but no standing_rules frontmatter key names one"
        )
    elif standing is not None and not _same_file(standing, doc.path.parent / held):
        if standing.endswith("/" + held):
            f.warn(
                f"Resume prompt: 'Read @' standing-rules path {standing!r} is under another directory (relocated chain; emit substitutes the real path)"
            )
        else:
            f.fail(
                f"Resume prompt: 'Read @' standing-rules path {standing!r} does not name this chain's {held}"
            )


def _verbatim_ask(root: Doc) -> list[str] | None:
    body = root.section("Original goal") or []
    at = next(
        (i for i, line in enumerate(body) if line.startswith("Opening ask:")), None
    )
    if at is None:
        return None
    inline = body[at][len("Opening ask:") :].strip()
    if inline.startswith("see "):
        return None
    block = [body[at]]
    for line in body[at + 1 :]:
        if _ends_opening_ask(line):
            break
        block.append(line)
    block = _trim_blank(block)
    return block if inline or len(block) > 1 else None


def _dereferenced_goal(pred: Doc, root: str) -> list[str]:
    lines = [
        line
        for line in _section_lines(pred, "Original goal")
        if not line.startswith("**Next action serves it by:**")
    ]
    lines = _trim_blank(lines)
    at = next((i for i, line in enumerate(lines) if line.startswith(ASK_POINTER)), None)
    if at is not None:
        root_doc = _sibling(
            pred.path.parent, lines[at][len(ASK_POINTER) :].split(" ", 1)[0]
        )
        ask = _verbatim_ask(root_doc) if root_doc is not None else None
        if ask:
            lines[at : at + 1] = ask
    elif not any(line.startswith("Opening ask:") for line in lines):
        lines += [
            "",
            f"{ASK_POINTER}{root} § Original goal (shape-1 root, no verbatim ask recorded)",
        ]
    return lines


def _standing_pointed(doc: Doc) -> dict[str, tuple[str, str]]:
    found: dict[str, tuple[str, str]] = {}
    for title, start, end in doc.sections:
        if title not in STANDING_SECTIONS:
            continue
        pointer = standing_pointer(doc.lines[start + 1 : end])
        if pointer is not None:
            found[title] = pointer
    return found


def _standing_doc(doc: Doc, text: str) -> Doc | None:
    pointed = _standing_pointed(doc)
    if not pointed:
        return doc
    lines = list(doc.lines)
    for title, start, end in sorted(doc.sections, key=lambda s: -s[1]):
        if title not in pointed:
            continue
        held = section_of(text, title)
        if held is None:
            return None
        lines[start + 1 : end] = ["", *_trim_blank(held), ""]
    return replace(_doc_from_lines(doc.path, lines), size=doc.size)


def _standing_text(doc: Doc) -> tuple[str | None, str]:
    handoffs = doc.path.parent
    successor = _successor(doc.path)
    nxt = None
    if successor is not None:
        try:
            nxt = parse_doc(successor)
        except (OSError, UnicodeDecodeError):
            nxt = None
    if nxt is not None and nxt.shape in HOP_FILE_SHAPES:
        source = hop_file_path(
            handoffs,
            nxt.frontmatter.get("chain_root", ""),
            _fm_int(nxt, "hop") or 0,
            nxt.frontmatter.get("session_id", ""),
        )
    else:
        source = handoffs / doc.frontmatter.get("standing_rules", "")
    rel = source.relative_to(handoffs).as_posix()
    try:
        return source.read_text(encoding="utf-8"), rel
    except (OSError, UnicodeDecodeError):
        return None, rel


def _standing_header(doc: Doc) -> list[str]:
    fm = doc.frontmatter
    return [
        "---",
        f"type: {STANDING_TYPE}",
        f"chain_root: {fm.get('chain_root', '')}",
        f"hop: {fm.get('hop', '')}",
        f"written_by: {doc.basename}",
        "---",
    ]


def _split_standing(
    hot: list[str], rel: str, term: str, header: list[str]
) -> tuple[list[str], str]:
    content = [_line_parts(line)[0] for line in hot]
    out = list(hot)
    held: dict[str, list[str]] = {}
    for title, at, end in sorted(section_spans(content, 0), key=lambda s: -s[1]):
        if title not in STANDING_SECTIONS:
            continue
        held[title] = _trim_blank(content[at + 1 : end])
        out[at + 1 : end] = [term, f"{STANDING_PREFIX}{rel}#{title}{term}", term]
    text = list(header)
    for title in STANDING_SECTIONS:
        text += ["", f"## {title}", "", *held.get(title, [])]
    return out, "\n".join(text) + "\n"


def _join_standing(hot: list[str], text: str, term: str) -> list[str] | None:
    content = [_line_parts(line)[0] for line in hot]
    out = list(hot)
    for title, at, end in sorted(section_spans(content, 0), key=lambda s: -s[1]):
        if title not in STANDING_SECTIONS:
            continue
        if standing_pointer(content[at + 1 : end]) is None:
            continue
        held = section_of(text, title)
        if held is None:
            return None
        out[at + 1 : end] = [
            term,
            *(line + term for line in _trim_blank(held)),
            term,
        ]
    return out


def _page_standing(hot: list[str], held: int) -> list[str]:
    content = [_line_parts(line)[0] for line in hot]
    span = next(
        (
            (at, end)
            for name, at, end in section_spans(content, 0)
            if name == "Resume prompt"
        ),
        None,
    )
    if span is None:
        return hot
    out = list(hot)
    for i in range(span[0] + 1, span[1]):
        line = content[i]
        if not line.startswith("Read @") or STANDING_THEN not in line:
            continue
        line = line.replace(STANDING_PAGED + STANDING_THEN, STANDING_THEN, 1)
        if held > READ_CAP_BYTES:
            line = line.replace(STANDING_THEN, STANDING_PAGED + STANDING_THEN, 1)
        out[i] = line + _line_parts(hot[i])[1]
    return out


def _check_standing(doc: Doc, f: Findings, root: str, standing: str | None) -> Doc:
    held = doc.frontmatter.get("standing_rules")
    pointed = _standing_pointed(doc)
    if not held and not pointed:
        return doc
    if held and root and held not in standing_rels(root):
        f.fail(
            f"frontmatter: standing_rules must be '{standing_rel(root)}' (got {held!r})"
        )
        return doc
    if not held:
        f.fail(
            f"frontmatter: {', '.join(pointed)} point at a standing-rules file, but no standing_rules key names one"
        )
        return doc
    for title in STANDING_SECTIONS:
        if title not in doc.titles or pointed.get(title) == (held, title):
            continue
        if title not in pointed and title in STANDING_INLINE_OK:
            continue
        f.fail(
            f"{title}: standing_rules is set, so this section holds only '{STANDING_PREFIX}{held}#{title}'",
            CheckKind.POINTER,
        )
        return doc
    if standing is not None:
        text, rel = standing, held
    else:
        text, rel = _standing_text(doc)
    resolved = _standing_doc(doc, text) if text is not None else None
    if resolved is None:
        f.fail(
            f"standing rules: {rel} is not on disk or lacks {' or '.join(f'## {t}' for t in pointed)}",
            CheckKind.POINTER,
        )
        return doc
    return resolved


def index_rel(chain_root: str) -> str:
    """`archive/<chain-root-stem>/retired-index.md`: retired-entries index."""
    return f"{ARCHIVE_DIR}/{_stem(chain_root)}/{INDEX_FILE}"


def _is_pointer(line: str) -> bool:
    """A line naming an archive file and a retire heading."""
    return bool(HOP_NAME_RE.search(line)) and any(h in line for h in RETIRE_HEADINGS)


def _index_lines(text: str) -> list[str]:
    """The retire pointers an index's text holds, in file order."""
    return [line for line in text.splitlines() if line.startswith(POINTER_PREFIX)]


def _index_pointer(doc: Doc) -> str | None:
    """The index file Review before you continue names, or None."""
    return next(
        (
            line[len(INDEX_PREFIX) :].strip()
            for line in doc.section("Review before you continue") or []
            if line.startswith(INDEX_PREFIX)
        ),
        None,
    )


def _read_index(doc: Doc) -> tuple[str | None, str | None]:
    """The index `doc` names and its text (None when unreadable or foreign)."""
    rel = _index_pointer(doc)
    if rel is None:
        return None, None
    if rel != index_rel(doc.frontmatter.get("chain_root", "")):
        return rel, None
    try:
        return rel, (doc.path.parent / rel).read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return rel, None


def _index_doc(doc: Doc, text: str) -> Doc:
    """`doc` with its index line replaced by the index's pointers."""
    lines = list(doc.lines)
    for i, line in enumerate(lines):
        if line.startswith(INDEX_PREFIX):
            lines[i : i + 1] = _index_lines(text)
            return replace(_doc_from_lines(doc.path, lines), size=doc.size)
    return doc


def _index_header(root: str) -> list[str]:
    return ["---", f"type: {INDEX_TYPE}", f"chain_root: {root}", "---", "", INDEX_NOTE]


def _split_index(
    hot: list[str], rel: str, term: str, prior: str | None, header: list[str]
) -> tuple[list[str], str | None]:
    """Move each retire pointer line out of Review before you continue into the index."""
    content = [_line_parts(line)[0] for line in hot]
    span = next(
        (
            (at, end)
            for name, at, end in section_spans(content, 0)
            if name == "Review before you continue"
        ),
        None,
    )
    if span is None:
        return hot, prior
    found = [
        i
        for i in range(span[0] + 1, span[1])
        if content[i].startswith(INDEX_PREFIX)
        or (content[i].startswith(POINTER_PREFIX) and _is_pointer(content[i]))
    ]
    known = set(_index_lines(prior or ""))
    added: list[str] = []
    for i in found:
        line = content[i]
        if not line.startswith(INDEX_PREFIX) and line not in known:
            known.add(line)
            added.append(line)
    if not known:
        return hot, prior
    out = list(hot)
    for i in reversed(found):
        del out[i]
    at = (
        found[0]
        if found
        else _section_end(_content_doc(out), "Review before you continue")
    )
    out.insert(at, f"{INDEX_PREFIX}{rel}{term}")
    if prior is None:
        return out, "\n".join([*header, "", *added]) + "\n"
    if not added:
        return out, prior
    return out, prior.rstrip("\n") + "\n" + "\n".join(added) + "\n"


def _index_split(
    hot: list[str], handoffs: Path, doc: Doc, term: str
) -> tuple[list[str], Path, str | None, bytes | None] | int:
    """`_split_index` against the chain's index on disk."""
    root = doc.frontmatter.get("chain_root", "")
    rel = index_rel(root)
    target = handoffs / rel
    try:
        prior: bytes | None = target.read_bytes()
        prior_text = prior.decode("utf-8")
    except FileNotFoundError:
        prior, prior_text = None, None
    except (OSError, UnicodeDecodeError) as exc:
        return _die(
            1, f"cannot read the retired-entries index {rel} ({exc}); nothing written"
        )
    out, text = _split_index(hot, rel, term, prior_text, _index_header(root))
    return out, target, text, prior
