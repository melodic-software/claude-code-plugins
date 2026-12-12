"""Question input parsing, format validation, asset references, and prototype views."""

from __future__ import annotations

from dataclasses import dataclass

from session_lib.constants import (
    ASSET,
    HTML_ASSET,
    IMAGE_ASSET,
    MAX_NOTE,
    MAX_REFERENCES,
    NONE,
    NONE_OPTION,
    OPTION_COUNTS,
    OTHER,
    OTHER_OPTION,
    QID,
    SVG_ASSET,
    VARIANT,
    DomainError,
)
from session_lib.inputs import _rect
from session_lib.runtime import question_shape
from session_lib.text import _bad, _choice, _none_label, _text, _url
from session_lib.validation import _live_path_error, _pair, _previous


@dataclass(frozen=True)
class QuestionContext:
    """Context for parsing a QuestionInput during round open or proposal placement."""

    round_n: int
    origin: dict
    known: set[str]
    field: str
    made: tuple = ()


class QuestionParseMixin:
    """Parse QuestionInput payloads, formats, prototype variants, and references."""

    def _asset(self, v, field, *, image=False, pattern=None):
        pattern = pattern or (IMAGE_ASSET if image else ASSET)
        if (
            not isinstance(v, str)
            or not pattern.fullmatch(v)
            or not (self.assets_dir / v).is_file()
        ):
            raise _bad(
                field, f"{field} must name an asset added earlier with add-asset."
            )
        return v

    def _reference(self, r, field):
        kind = (
            _choice(r, "kind", ("image", "quote", "link", "diagram"))
            if isinstance(r, dict)
            else None
        )
        if kind is None:
            raise _bad(
                field, f"{field} must be an image, quote, link or diagram reference."
            )
        if kind in ("diagram", "image"):
            if kind == "diagram":
                out = {
                    "kind": "diagram",
                    "asset": self._asset(
                        r.get("asset"), f"{field}.asset", pattern=SVG_ASSET
                    ),
                    "alt": _text(r, "alt"),
                }
            else:
                out = {
                    "kind": "image",
                    "asset": self._asset(r.get("asset"), f"{field}.asset", image=True),
                }
                if r.get("rect") is not None:
                    out["rect"] = _rect(r["rect"], f"{field}.rect")
            caption = _text(r, "caption", optional=True)
            return {**out, **({"caption": caption} if caption else {})}
        if kind == "quote":
            out = {
                "kind": "quote",
                "text": _text(r, "text"),
                "source": _text(r, "source", limit=MAX_NOTE),
            }
            if r.get("url") is not None:
                out["url"] = _url(r["url"], f"{field}.url")
            return out
        out = {"kind": "link", "url": _url(r.get("url"), f"{field}.url")}
        title = _text(r, "title", limit=MAX_NOTE, optional=True)
        return {**out, **({"title": title} if title else {})}

    def _parse_alternatives(self, qi, fmt, origin, field):
        alts = qi["alternatives"]
        rec = _text(qi, "recommendation", optional=True)
        may_have_cards = fmt["kind"] == "text" and origin["kind"] != "host"
        if (rec or alts) and not may_have_cards:
            raise _bad(
                f"{field}.recommendation",
                "A recommendation and alternatives go only on a text question Claude wrote.",
            )
        if bool(rec) != bool(alts):
            raise _bad(
                f"{field}.alternatives",
                "A recommendation comes with 2 or 3 alternatives, and alternatives with a recommendation.",
            )
        if alts and not 2 <= len(alts) <= 3:
            raise _bad(
                f"{field}.alternatives", "The shared session takes 2 or 3 alternatives."
            )
        if len({a["key"] for a in alts}) != len(alts):
            raise _bad(f"{field}.alternatives", "Each alternative needs its own key.")
        parsed = []
        for i, a in enumerate(alts):
            alt = {"key": a["key"], "text": _text(a, "text")}
            tradeoff = _text(a, "tradeoff", optional=True)
            if tradeoff:
                alt["tradeoff"] = tradeoff
            parsed.append(alt)
            if question_shape.restates(alt["text"], rec):
                raise _bad(
                    f"{field}.alternatives[{i}].text",
                    f"Alternative ({a['key']}) repeats or contains the recommendation, or the recommendation contains it.",
                )
        return parsed, rec

    def _parse_question_deps(self, qi, qid, known, field):
        deps = qi["dependsOn"]
        for d in deps:
            if d == qid or d not in known:
                raise _bad(
                    f"{field}.dependsOn",
                    f"{qid} may depend only on earlier questions; {d} is not one.",
                )
        if len(set(deps)) != len(deps):
            raise _bad(f"{field}.dependsOn", "dependsOn names a question twice.")
        return list(deps)

    def _parse_question(self, qi, ctx: QuestionContext):
        """Validate schema-valid QuestionInput against cross-field rules."""
        qid = qi["id"]
        if not QID.fullmatch(qid):
            raise _bad(f"{ctx.field}.id", f"{qid} is not a question id like Q12.")
        if qid in ctx.known:
            raise _bad(f"{ctx.field}.id", f"Question id {qid} is already used.")
        fmt, purpose = qi["format"], qi["purpose"]
        if purpose == "poll" and fmt["kind"] == "text":
            raise _bad(
                f"{ctx.field}.purpose",
                "A poll needs options: use a choice, confirm or prototype format.",
            )
        q = {"id": qid, "text": _text(qi, "text")}
        for key, limit in (
            ("short", 80),
            ("scope", MAX_NOTE),
            ("context", 4000),
            ("basis", 4000),
        ):
            v = _text(qi, key, limit=limit, optional=True)
            if v:
                q[key] = v
        alts, rec = self._parse_alternatives(qi, fmt, ctx.origin, ctx.field)
        q["alternatives"] = alts
        if rec:
            q["recommendation"] = rec
        q.update(
            dependsOn=self._parse_question_deps(qi, qid, ctx.known, ctx.field),
            round=ctx.round_n,
            purpose=purpose,
            format=self._parse_format(fmt, f"{ctx.field}.format", ctx.made),
            answerScope=qi.get("answerScope", "person"),
            origin=ctx.origin,
            needsReview=[],
        )
        if qi.get("major") is True:
            q["major"] = True
        refs = qi.get("references", [])
        if len(refs) > MAX_REFERENCES:
            raise DomainError(
                400,
                "too-long",
                f"A question holds at most {MAX_REFERENCES} references.",
                field=f"{ctx.field}.references",
                max=MAX_REFERENCES,
            )
        q["references"] = [
            self._reference(r, f"{ctx.field}.references[{i}]")
            for i, r in enumerate(refs)
        ]
        targets = self._targets(qi["for"], f"{ctx.field}.for") if "for" in qi else []
        if targets:
            q["for"] = targets
        return q

    def _parse_option_format(self, fmt, field):
        kind = fmt["kind"]
        ids = [o["id"] for o in fmt["options"]]
        if any(o["id"] == OTHER or "other" in o for o in fmt["options"]):
            raise _bad(
                f"{field}.options",
                "The server adds the Something else option itself; leave it out.",
            )
        if kind == "multi" and any(
            o["id"] == NONE or "none" in o or _none_label(o.get("label"))
            for o in fmt["options"]
        ):
            raise _bad(
                f"{field}.options",
                "The server adds None of these itself: set format.none to true instead.",
            )
        least, most = OPTION_COUNTS[kind]
        if not least <= len(ids) <= most:
            raise _bad(
                f"{field}.options",
                f"A {kind} question takes {least} to {most} options.",
            )
        if len(set(ids)) != len(ids):
            raise _bad(f"{field}.options", "Each option needs its own id.")
        options = []
        for i, o in enumerate(fmt["options"]):
            opt = {"id": o["id"], "label": _text(o, "label")}
            if o.get("image") is not None:
                opt["image"] = self._asset(
                    o["image"], f"{field}.options[{i}].image", image=True
                )
            options.append(opt)
        return {
            "kind": kind,
            "options": [
                *options,
                dict(OTHER_OPTION),
                *([dict(NONE_OPTION)] if fmt.get("none") else []),
            ],
        }

    def _parse_prototype_format(self, fmt, field, made):
        if fmt.get("lookAt") is None:
            raise _bad(
                f"{field}.lookAt",
                "A prototype question says where to look: the area the variants change and the step that shows it.",
            )
        look = _text(fmt, "lookAt", limit=MAX_NOTE)
        variants, earlier = [], [*self.state["questions"], *made]
        taken = {
            _pair(v["previous"])
            for q in earlier
            for v in q["format"].get("variants", [])
            if "previous" in v
        }
        for i, v in enumerate(fmt["variants"]):
            at = f"{field}.variants[{i}]"
            if not VARIANT.fullmatch(v["id"]):
                raise _bad(f"{at}.id", "A variant id looks like v-1.")
            variants.append(
                {"id": v["id"], "label": _text(v, "label"), **self._views(v, at)}
            )
            if "previous" in v:
                variants[-1]["previous"] = _previous(
                    v["previous"], earlier, taken, f"{at}.previous"
                )
            if v.get("lookAt") is not None:
                variants[-1]["lookAt"] = _text(v, "lookAt", limit=MAX_NOTE)
        if len({v["id"] for v in variants}) != len(variants):
            raise _bad(f"{field}.variants", "Each variant needs its own id.")
        return {"kind": "prototype", "lookAt": look, "variants": variants}

    def _parse_format(self, fmt, field, made=()):
        kind = fmt["kind"]
        if kind == "text":
            return {"kind": "text"}
        if kind in OPTION_COUNTS:
            return self._parse_option_format(fmt, field)
        if kind == "scale":
            labels = {k: _text(fmt["labels"], k, limit=80) for k in ("min", "max")}
            mid = _text(fmt["labels"], "mid", limit=80, optional=True)
            return {
                "kind": "scale",
                "min": 1,
                "max": fmt["max"],
                "labels": {**labels, **({"mid": mid} if mid else {})},
            }
        if kind == "confirm":
            return {
                "kind": "confirm",
                "image": self._asset(fmt["image"], f"{field}.image", image=True),
                "rect": _rect(fmt["rect"], f"{field}.rect"),
            }
        return self._parse_prototype_format(fmt, field, made)

    def _views(self, v, at):
        """Normalize prototype variant views to `{asset}` or `{shots?, snapshot?, live?}`."""
        if "asset" in v:
            return {"asset": self._asset(v["asset"], f"{at}.asset")}
        shots = [
            self._asset(x, f"{at}.shots[{j}]", image=True)
            for j, x in enumerate(v.get("shots", []))
        ]
        if len(set(shots)) != len(shots):
            raise _bad(
                f"{at}.shots", "Each screenshot of a variant is its own picture."
            )
        snap = (
            [self._asset(v["snapshot"], f"{at}.snapshot", pattern=HTML_ASSET)]
            if "snapshot" in v
            else []
        )
        live = [self._live_link(v["live"], f"{at}.live")] if "live" in v else []
        if len(shots) + len(snap) == 1 and not live:
            return {"asset": (shots + snap)[0]}
        return {
            **({"shots": shots} if shots else {}),
            **({"snapshot": snap[0]} if snap else {}),
            **({"live": live[0]} if live else {}),
        }

    def _live_link(self, link, at):
        """Validate a variant's live prototype link against active lives and path rules."""
        why = _live_path_error(link["path"])
        if why:
            raise _bad(f"{at}.path", why)
        e = next(
            (e for e in self.state.get("lives", []) if e["id"] == link["id"]), None
        )
        if e is None or e["status"]["kind"] == "ended":
            raise _bad(
                f"{at}.id",
                f"{str(link['id'])[:40]} names no live prototype that is still on; add one with add-live first.",
            )
        return {"id": e["id"], "path": link["path"]}
