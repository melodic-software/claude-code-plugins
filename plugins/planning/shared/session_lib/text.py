"""Text normalization, mention tokenization, card refs, and field validators."""

from __future__ import annotations

import collections
import datetime
import hashlib
import re

from session_lib.constants import (
    GENERAL,
    MAX_NAME,
    MAX_SELECTOR,
    MAX_TEXT,
    MENTION,
    NONE_LABELS,
    SELECTOR,
    URL,
    DomainError,
)
from session_lib.runtime import question_shape
from session_lib.text_unicode import (
    _DROPPED_KINDS,
    _looks_like_claude,
    _name_key,
    _visible,
)


def _element(selector):
    return (
        selector
        if len(selector) <= MAX_SELECTOR and SELECTOR.fullmatch(selector)
        else None
    )


def _answers(cards):
    return [c for lst in cards.values() for c in lst if c.get("kind") == "person"]


def _flat(by_qid):
    return [x for lst in by_qid.values() for x in lst]


def tokenize(text, names):
    """Replace each standalone @Name with <@pid>, longest name first, skipping ambiguous names."""
    if "@" not in text or not names:
        return text
    holders = collections.defaultdict(set)
    for name, pid in names:
        holders[name.casefold()].add(pid)
    by = {n: next(iter(pids)) for n, pids in holders.items() if len(pids) == 1}
    if not by:
        return text
    alt = "|".join(re.escape(n) for n in sorted(by, key=len, reverse=True))
    pattern = re.compile(rf"(?<![^\W_])@({alt})(?!\w)", re.IGNORECASE)
    parts = MENTION.split(text)
    for i in range(0, len(parts), 2):
        parts[i] = pattern.sub(
            lambda m: (
                f"<@{by[m.group(1).casefold()]}>"
                if m.group(1).casefold() in by
                else m.group(0)
            ),
            parts[i],
        )
    return "".join(p if i % 2 == 0 else f"<@{p}>" for i, p in enumerate(parts))


def mention_texts(doc):
    """(holder, key) of every text a person wrote that can hold a mention, as state.json keeps it."""
    out = []
    for c in [*_answers(doc["cards"]), *_flat(doc.get("cleared", {}))]:
        out += [
            (c, "text"),
            *((v, "text") for v in c.get("history", []) if isinstance(v, dict)),
        ]
    out += [
        (lk["source"], "text")
        for lk in doc["locks"].values()
        if "text" in (lk.get("source") or {})
    ]
    for s in _flat(doc["suggestions"]):
        out += [(s, "text"), (s, "note")]
    out += [
        (q, "text")
        for q in doc["questions"]
        if (q.get("origin") or {}).get("kind") == "host"
    ]
    out += [
        (r, "text")
        for key in ("proposals", "chat", "annotations", "requests")
        for r in doc[key]
    ]
    out += [(c, "text") for c in _flat(doc["discussions"])]
    out += [
        (m["replyTo"], "excerpt")
        for m in doc["chat"]
        if isinstance(m.get("replyTo"), dict)
    ]
    out += [
        (n, "body")
        for lst in doc["notifications"].values()
        for n in lst
        if n.get("kind") in ("mention", "reply")
    ]
    return [(h, k) for h, k in out if isinstance(h, dict) and isinstance(h.get(k), str)]


def sha256(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def iso(ts):
    return datetime.datetime.fromtimestamp(ts, datetime.timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )


def one_line(text):
    return " ".join(str(text).split())


def clip(text, n):
    """Cut text to at most n characters without splitting a mention token."""
    if len(text) <= n:
        return text
    cut = next(
        (
            m.start()
            for m in MENTION.finditer(text, max(0, n - 34), n + 34)
            if m.start() < n < m.end()
        ),
        n,
    )
    return text[:cut]


def _retoken(obj, old, new):
    for k, v in list(obj.items() if isinstance(obj, dict) else enumerate(obj)):
        if isinstance(v, str):
            obj[k] = v.replace(old, new)
        elif isinstance(v, (dict, list)):
            _retoken(v, old, new)


def initials(name):
    return " ".join(w[0] for w in str(name or "?").split()[:2]).upper() or "?"


def _edited(card):
    return {"edited": True} if "edited" in card else {}


def _files(card):
    return {"attachments": list(card["attachments"])} if "attachments" in card else {}


def card_ref(card):
    if card["kind"] == "person":
        return f"p:{card['pid']}" + (f":{card['device']}" if card.get("device") else "")
    if card["kind"] == "claude":
        return f"c:{card['key']}"
    return f"o:{card['option']}"


def _moderated(card):
    return any(k in card for k in ("hidden", "edited", "history"))


def _on(x):
    return f"on question {x['qid']}" if "qid" in x else "about the session"


def _where(x):
    return {"qid": x["qid"]} if "qid" in x else {"scope": GENERAL}


def _answer_where(qid):
    return f"in an answer on question {qid}"


def ref_author(ref):
    """Return the pid that wrote a person card, or None for Claude and option cards."""
    return ref.split(":")[1] if ref.startswith("p:") else None


def _question_view(q):
    rec = q.get("recommendation")
    held = question_shape.withheld(rec)
    alts = [
        {**a, "restates": True} if question_shape.restates(a["text"], rec) else a
        for a in q["alternatives"]
    ]
    if not held and all(x is a for x, a in zip(alts, q["alternatives"], strict=True)):
        return q
    return {**q, "alternatives": alts, **({"withheld": True} if held else {})}


def _bad(field, message):
    return DomainError(400, "bad-field", message, field=field)


def _merged_error():
    return DomainError(
        401,
        "merged-into-owner",
        "This browser was merged into the owner. Open your owner link here.",
    )


def _none_label(label):
    return (
        isinstance(label, str)
        and " ".join(label.casefold().strip(" .\u2026").split()) in NONE_LABELS
    )


def _body(body):
    if not isinstance(body, dict):
        raise _bad("body", "The request body must be a JSON object.")
    return body


def _person_name(body, *, empty_ok=False):
    name = _text(body, "name", limit=MAX_NAME, empty_ok=empty_ok)
    if _looks_like_claude(name):
        raise DomainError(
            400,
            "reserved-name",
            "Claude is the AI's name in this session; pick another name.",
            field="name",
        )
    return name


def _text(body, field, *, limit=MAX_TEXT, empty_ok=False, optional=False):
    v = _body(body).get(field)
    if v is None:
        if optional:
            return None
        v = ""
    elif not isinstance(v, str):
        raise _bad(field, f"{field} must be a string.")
    v = _visible(v).strip()
    if not v and not empty_ok:
        raise DomainError(400, "empty", f"{field} is empty.", field=field)
    if len(v) > limit:
        raise DomainError(
            400,
            "too-long",
            f"{field} allows at most {limit} characters.",
            field=field,
            max=limit,
        )
    return v


def _choice(body, field, allowed, *, optional=False):
    v = _body(body).get(field)
    if v is None and optional:
        return None
    if v not in allowed:
        raise _bad(field, f"{field} must be one of {', '.join(map(str, allowed))}.")
    return v


def _bool(body, field, *, default=False):
    v = _body(body).get(field, default)
    if not isinstance(v, bool):
        raise _bad(field, f"{field} must be true or false.")
    return v


def _ident(body, field, *, optional=False):
    v = _body(body).get(field)
    if v is None and optional:
        return None
    if not isinstance(v, str) or not v or len(v) > 100:
        raise _bad(field, f"{field} must name an id.")
    return v


def _url(v, field):
    if not isinstance(v, str) or len(v) > MAX_TEXT or not URL.fullmatch(v.strip()):
        raise _bad(field, f"{field} must be a link starting with http:// or https://.")
    return v.strip()


__all__ = [
    "_DROPPED_KINDS",
    "_answer_where",
    "_answers",
    "_bad",
    "_body",
    "_bool",
    "_choice",
    "_edited",
    "_element",
    "_files",
    "_flat",
    "_ident",
    "_merged_error",
    "_moderated",
    "_name_key",
    "_none_label",
    "_on",
    "_person_name",
    "_question_view",
    "_retoken",
    "_text",
    "_url",
    "_visible",
    "_where",
    "card_ref",
    "clip",
    "initials",
    "iso",
    "mention_texts",
    "one_line",
    "ref_author",
    "sha256",
    "tokenize",
]
