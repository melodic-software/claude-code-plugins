"""Question and operation linting warnings for the planning interview surface."""

from __future__ import annotations

import re
import sys
from collections.abc import Iterator, Sequence
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import question_shape as _question_shape  # noqa: E402
from round_store import REC_BUDGET, warn  # noqa: E402

_question_shape_mod: Any = _question_shape
_withheld: Any = _question_shape_mod.withheld

BASIS_SENTENCES = 3
MASS_SUPERSEDE = 3
ID_TOKEN = re.compile(r"\b[QC][0-9]+\b")
SENTENCE_BREAK = re.compile(r"[.!?](\s|$)")
ASKS_USER = re.compile(
    r"\?(?:\s|$)|\b(?:tell|let) me\b|\bplease (?:confirm|say|choose|pick|tell|let|state|specify)\b",
    re.IGNORECASE,
)
ASKS_USER_LEAD = re.compile(r"^(?:say|choose)\b", re.IGNORECASE)
VISUAL_REF = re.compile(
    r"\b(?:the|this|that|these|those)\s+(?:[\w-]+\s+)?"
    r"(?:table|visual|diagram|chart|figure|matrix|mockup|wireframe|sketch)s?\b",
    re.IGNORECASE,
)
FACTS_TABLE = re.compile(r"^\s*\|.*\|\s*$", re.MULTILINE)
BARE_ISSUE_REF = re.compile(r"(?<![\w/&#-])#\d+\b")
CODE_SPAN = re.compile(r"`[^`\n]+`")
REPO_SLUG = re.compile(r"[\w.-]+/[\w.-]+", re.ASCII)
BRANCH_SOURCE_LINK = re.compile(
    r"https?://github\.com/[\w.-]+/[\w.-]+/blob/(?![0-9a-f]{7,40}/)[^/\s)]+/",
    re.ASCII,
)
BASIS_LABEL = re.compile(
    r"^\s*(?:basis\s*:\s*)?\**(verified|judgment)\b"
    r"|(?:^|[.!?;(\n]|\s-)\s*\**(?:basis\s*:\s*)?(verified|judgment)\**(?:\s*:[^\n]*)?[.)]*\s*$",
    re.IGNORECASE,
)
LOCAL_FILE_REF = re.compile(
    r"(?<![\w/:.@-])(?:[\w.-]+/)*[\w.-]+\.(?:md|py|json|html|sh|ts|js|yml|yaml|toml|txt|csv)\b"
    r"|\bsee\s+(?:also\s+)?(?:the\s+)?(?:block|section|list|table|appendix|file|item)\b",
    re.IGNORECASE,
)
FIELD_LINK = re.compile(r"https?://|\]\(")
FIELD_INLINE_CONTENT = re.compile(r"^\s*(?:>|[-*+]\s|\d+[.)]\s)", re.MULTILINE)
FACTS_REFERENCE = re.compile(
    r"https?://|\]\("
    r"|(?<![\w.-])(?:[\w.-]+/)*[\w-]+(?:\.[\w-]+)*\.[A-Za-z]\w*:[0-9]+\b"
    r"|(?:^|[.!?;:(\[]|\s-)\s*\**judgment\b",
    re.IGNORECASE | re.MULTILINE,
)
CHECKED_AGAINST = re.compile(
    r"^\s*\**checked against:.*$", re.IGNORECASE | re.MULTILINE
)


def strings(v: Any) -> Iterator[str]:
    if isinstance(v, str):
        yield v
    elif isinstance(v, dict):
        for x in cast(dict[Any, Any], v).values():
            yield from strings(x)
    elif isinstance(v, list):
        for x in cast(list[Any], v):
            yield from strings(x)


def warn_bare_issue_refs(doc: dict[str, Any], label: str, value: Any) -> None:
    if not REPO_SLUG.fullmatch(str(doc["meta"].get("repo") or "")) and any(
        BARE_ISSUE_REF.search(CODE_SPAN.sub("", s)) for s in strings(value)
    ):
        warn(
            f"{label} has a bare #N; the page links it only when meta.repo is set "
            "(owner/repo), so set it or write owner/repo#N"
        )


def warn_branch_source_links(
    label: str, facts: str | None, field: str = "facts"
) -> None:
    if facts and BRANCH_SOURCE_LINK.search(facts):
        warn(
            f"{label} {field} links a repo file by branch (blob/<branch>); "
            "pin the source link to a commit SHA (blob/<sha>/...)"
        )


def rec_asks_user(rec: Any) -> bool:
    return bool(ASKS_USER.search(CODE_SPAN.sub("", str(rec or ""))))


def warn_rec_asks(qid: str, rec: Any) -> None:
    if rec_asks_user(rec):
        warn(
            f"{qid} recommendation asks the user something; a recommendation carries no "
            "question, so ask it as its own question"
        )


def warn_rec_visual(
    doc: dict[str, Any], q: dict[str, Any], rec: Any, commits: Any
) -> None:
    visuals: list[dict[str, Any]] = cast(list[dict[str, Any]], doc.get("visuals") or [])
    shown = any(not v.get("archived") for v in visuals) or bool(
        FACTS_TABLE.search(str(q.get("facts") or ""))
    )
    if shown and not commits and VISUAL_REF.search(CODE_SPAN.sub("", str(rec or ""))):
        warn(
            f"{q['id']} recommendation refers to a table or visual and has no commitments; the "
            "Brief carries only the recommendation and its commitments, so write that content "
            "(the criteria, the rows) into one of them"
        )


def sentence_count(text: str) -> int:
    return len([s for s in re.split(r"(?<=[.!?])\s+", text) if s])


def basis_label(basis: str | None) -> str | None:
    m = BASIS_LABEL.search(basis or "")
    return (m.group(1) or m.group(2)).lower() if m else None


def warn_bare_file_ref(qid: str, field: str, text: str | None) -> None:
    body = text or ""
    if (
        LOCAL_FILE_REF.search(body)
        and not FIELD_LINK.search(body)
        and not FIELD_INLINE_CONTENT.search(body)
    ):
        warn(
            f"{qid} {field} names a local file or says 'see X' with no inline content or link; "
            "put the quote or list in the field in full, or link the source"
        )


def warn_unreferenced_facts(qid: str, facts: str | None, field: str = "facts") -> None:
    rest = CHECKED_AGAINST.sub("", facts or "")
    if rest.strip() and not FACTS_REFERENCE.search(rest):
        warn(
            f"{qid} {field} carries no link, file:line or judgment label; cite the source of "
            "each factual claim, or label a claim with none Judgment"
        )


def _warn_unknown_ids(q: dict[str, Any], ids: set[str | None]) -> None:
    for field in ("title", "context", "recommendation", "basis"):
        seen: set[str] = set()
        for tok in ID_TOKEN.findall(str(q.get(field) or "")):
            if tok not in ids and tok not in seen:
                seen.add(tok)
                warn(
                    f"{q['id']} {field} names {tok}, which is not a question id in this "
                    "file; spell it out or use the question's id"
                )


def _lint_one_question(
    doc: dict[str, Any], q: dict[str, Any], ids: set[str | None]
) -> None:
    qid = str(q["id"])
    warn_bare_issue_refs(doc, qid, q)
    warn_branch_source_links(qid, q.get("facts"))
    warn_branch_source_links(qid, q.get("context"), "context")
    warn_unreferenced_facts(qid, q.get("facts"))
    warn_unreferenced_facts(qid, q.get("context"), "context")
    rec = str(q.get("recommendation") or "")
    m = SENTENCE_BREAK.search(rec)
    first = m.start() + 1 if m else len(rec)
    if first > REC_BUDGET:
        warn(
            f"{qid} recommendation runs {first} characters before its first sentence "
            f"break (budget {REC_BUDGET}, R12)"
        )
    warn_rec_asks(qid, rec)
    warn_rec_visual(doc, q, rec, q.get("commits"))
    basis = str(q.get("basis") or "").strip()
    n = sentence_count(basis)
    if n > BASIS_SENTENCES:
        warn(f"{qid} basis has {n} sentences (budget {BASIS_SENTENCES}, R12)")
    if rec.strip() and not _withheld(rec) and not basis_label(basis):
        warn(
            f"{qid} basis carries no outcome label; end it with Verified: <source> "
            "or Judgment (recommendation-basis.md)"
        )
    for field, text in (
        ("facts", q.get("facts")),
        ("basis", basis),
        ("recommendation", rec),
    ):
        warn_bare_file_ref(qid, field, text)
    _warn_unknown_ids(q, ids)


def lint_questions(doc: dict[str, Any], qs: Sequence[dict[str, Any]]) -> None:
    questions: list[dict[str, Any]] = cast(list[dict[str, Any]], doc["questions"])
    ids: set[str | None] = {cast(str | None, x.get("id")) for x in questions}
    for q in qs:
        _lint_one_question(doc, q, ids)
    warn_mass_supersede(qs)


def warn_mass_supersede(qs: Sequence[dict[str, Any]]) -> None:
    pairs = [f"{q['supersedes']} by {q['id']}" for q in qs if q.get("supersedes")]
    if len(pairs) >= MASS_SUPERSEDE:
        shown = ", ".join(pairs[:5]) + (
            f" and {len(pairs) - 5} more" if len(pairs) > 5 else ""
        )
        warn(
            f"this write supersedes {len(pairs)} questions one for one ({shown}); "
            "to reword a question or change its recommendation, alternatives or commitments, "
            "use revise <id>, which keeps its id, thread and answer"
        )
