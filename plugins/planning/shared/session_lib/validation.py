"""Schema and cross-field document validation for shared session state."""

from __future__ import annotations

import collections
import json
import re
import urllib.parse
from pathlib import Path

from session_lib.constants import (
    ASSET,
    COMMENT_ID,
    COMMIT,
    FILE_EXT,
    GENERAL,
    HOST,
    HTML_ASSET,
    IMAGE_ASSET,
    IMAGE_KINDS,
    LIVE_FOLDER,
    LIVE_ID,
    LIVE_PATH,
    LIVE_URL,
    MAX_ATTACHMENTS,
    MAX_LIVE_PATH,
    MAX_LIVE_URL,
    MAX_REPORT_ADDS,
    MAX_REPORT_IMAGES,
    NONE,
    OTHER,
    REPO,
    REPORT_ID,
    REPORTS_DIR,
    STAGING,
    STORED_PATH,
    SVG_ASSET,
    UPLOAD_ACCEPTED,
    UPLOAD_ID,
    URL,
    DomainError,
)
from session_lib.inputs import prototype_tiers
from session_lib.runtime import SCHEMA_DIR, facade, schema
from session_lib.text import _bad


def state_error(doc):
    """Return the first schema error in a session document, or None."""
    return schema.first_error(doc, schema.load("state", SCHEMA_DIR))


def ops_error(doc):
    """Return the first schema error in an ops document, or None."""
    return schema.first_error(doc, schema.load("ops", SCHEMA_DIR))


def wire_error(body, shape):
    """Return the first error in an in-memory wire body, or None."""
    wire = schema.load("wire", SCHEMA_DIR)
    return schema.first_error(body, wire["$defs"][shape], "$", wire)


def _pair(previous):
    return previous["qid"], previous["variant"]


def _previous(previous, earlier, taken, field):
    qid, vid = _pair(previous)
    q = next(
        (x for x in earlier if x["id"] == qid and x["format"]["kind"] == "prototype"),
        None,
    )
    if q is None:
        raise _bad(f"{field}.qid", f"{qid[:40]} is not an earlier prototype question.")
    if vid not in {v["id"] for v in q["format"]["variants"]}:
        raise _bad(f"{field}.variant", f"{qid} has no variant {vid[:40]}.")
    if (qid, vid) in taken:
        raise _bad(field, f"{qid} {vid} already has a next version.")
    taken.add((qid, vid))
    return {"qid": qid, "variant": vid}


def _host_and_proposal_errors(doc):
    errors = []
    if HOST in doc["credentials"]["secrets"].values():
        errors.append("A session secret names the owner; only the owner link may.")
    if any(
        m["status"]["kind"] == "pending" and HOST in (m["from"], m["to"])
        for m in doc["mergeRequests"]
    ):
        errors.append(
            "A pending merge request names the owner; the owner cannot be merged."
        )
    if any(
        p["status"]["kind"] == "pending"
        and HOST in (p.get("from"), p.get("to"), p.get("pid"))
        for p in doc.get("claudeProposals", [])
    ):
        errors.append(
            "An open proposal of Claude's names the owner; the owner is never merged or admitted."
        )
    for p in doc.get("claudeProposals", []):
        named = ("from", "to") if p["kind"] == "merge" else ("pid",)
        if {k for k in ("from", "to", "pid") if k in p} != set(named) or any(
            p[k] not in p["names"] for k in named
        ):
            errors.append(
                f"Proposal {p['id']} ({p['kind']}) must name {' and '.join(named)}, each in names, and no one else."
            )
    return errors


def _question_cross_errors(q, doc, state):
    earlier, taken, seen = state
    errors = []
    for v in q["format"].get("variants", []):
        if "previous" in v:
            try:
                _previous(v["previous"], earlier, taken, "previous")
            except DomainError as e:
                errors.append(f"{q['id']} {v['id']} previous: {e.message}")
    earlier.append(q)
    later = [d for d in q["dependsOn"] if d not in seen]
    if later:
        errors.append(
            f"{q['id']} depends on {', '.join(later)}, not an earlier question."
        )
    flags = [
        (f["because"], json.dumps(f["why"], sort_keys=True)) for f in q["needsReview"]
    ]
    if len(set(flags)) != len(flags):
        errors.append(
            f"{q['id']} holds two review flags with the same because and why."
        )
    others = [
        o for o in q["format"].get("options", []) if o.get("other") or o["id"] == OTHER
    ]
    if len(others) > 1 or any(
        not (o.get("other") and o["id"] == OTHER) for o in others
    ):
        errors.append(
            f"{q['id']} holds more than one Something else option, or one without both its id and its flag."
        )
    nones = [
        o for o in q["format"].get("options", []) if o.get("none") or o["id"] == NONE
    ]
    if nones and (
        len(nones) > 1
        or q["format"]["kind"] != "multi"
        or any(not (o.get("none") and o["id"] == NONE) for o in nones)
    ):
        errors.append(
            f"{q['id']} holds a None of these option off a multi question, more than one, or one without both its id and its flag."
        )
    lock = doc["locks"].get(q["id"])
    if lock and lock["source"]["kind"] == "poll" and q["purpose"] != "poll":
        errors.append(f"{q['id']} holds a closed-poll lock but is not a poll.")
    seen.add(q["id"])
    return errors


def _report_entry_invalid(fid, r):
    if not REPORT_ID.fullmatch(fid):
        return True
    if not (
        r.get("image") is None
        or re.fullmatch(rf"{REPORTS_DIR}/{fid}\.(png|jpg|webp)", r["image"])
    ):
        return True
    if "moreImages" in r:
        more = r["moreImages"]
        if (
            "image" not in r
            or not 0 < len(more) < MAX_REPORT_IMAGES
            or any(
                not re.fullmatch(rf"{REPORTS_DIR}/{fid}-p{n}\.(png|jpg|webp)", m)
                for n, m in enumerate(more, 2)
            )
        ):
            return True
    adds = r.get("adds", [])
    if len(adds) > MAX_REPORT_ADDS:
        return True
    return any(
        not (
            a.get("image") is None
            or re.fullmatch(rf"{REPORTS_DIR}/{fid}-{n}\.(png|jpg|webp)", a["image"])
        )
        for n, a in enumerate(adds, 1)
    )


def cross_field_errors(doc):
    """Return each broken session rule that JSON schema cannot express as a sentence."""
    errors = _host_and_proposal_errors(doc)
    errors += [
        f"{where} is not a link or asset name a write route takes."
        for where in _bad_links_and_assets(doc)
    ]
    q_state = ([], set(), set())
    for q in doc["questions"]:
        errors += _question_cross_errors(q, doc, q_state)
    max_round = facade.MAX_ROUND
    per_round = collections.Counter(q["round"] for q in doc["questions"])
    errors += [
        f"Round {n} holds {k} questions; the most is {max_round}."
        for n, k in sorted(per_round.items())
        if k > max_round
    ]
    held = [
        (qid, rs)
        for qid, refs in doc["reactions"].items()
        for by in refs.values()
        for rs in by.values()
    ]
    errors += [
        f"A person holds one reaction twice, or both thumbs and down, on an answer to {qid}."
        for qid, rs in held
        if len(set(rs)) < len(rs) or {"thumbs", "down"} <= set(rs)
    ]
    errors += _upload_errors(doc)
    errors += _live_errors(doc)
    errors += [
        f"A Discussion comment on {qid[:40]} has an id the server never makes."
        for qid, lst in doc["discussions"].items()
        for c in lst
        if not COMMENT_ID.fullmatch(c["id"])
    ]
    errors += [
        f"A result under {key[:40]} names another place."
        for key, lst in doc["results"].items()
        for r in lst
        if r.get("qid", GENERAL) != key
    ]
    errors += [
        f"Report {fid[:40]} holds an id or picture name the server never makes."
        for fid, r in doc.get("reports", {}).items()
        if _report_entry_invalid(fid, r)
    ]
    return errors


def _upload_errors(doc):
    """Validate upload ids, stored paths, and attachment ownership across the document."""
    errors, by_id = [], {}
    for u in doc["uploads"]:
        if u["id"] in by_id:
            errors.append(f"Two uploads share the id {u['id'][:40]}.")
        by_id[u["id"]] = u
        if not (
            UPLOAD_ID.fullmatch(u["id"])
            and (u["ext"] == "" or FILE_EXT.fullmatch(u["ext"]))
            and (
                u["status"]["kind"] != "done"
                or STORED_PATH.fullmatch(u["status"]["stored"])
            )
        ):
            errors.append(
                f"Upload {u['id'][:40]} holds an id, extension or file name the server never makes."
            )
    for where, rec in _attaching(doc):
        atts = rec.get("attachments", [])
        if len(atts) > MAX_ATTACHMENTS:
            errors.append(f"{where} carries more than {MAX_ATTACHMENTS} files.")
        errors += [
            f"{where} carries {uid[:40]} twice."
            for uid in sorted({x for x in atts if atts.count(x) > 1})
        ]
        for uid in atts:
            u = by_id.get(uid)
            if (
                u is None
                or u["pid"] != rec.get("pid")
                or u["status"]["kind"] not in UPLOAD_ACCEPTED
            ):
                errors.append(
                    f"{where} carries {uid[:40]}, not an accepted upload of its author."
                )
    return errors


def _live_errors(doc):
    errors, ids = [], set()
    for e in doc.get("lives", []):
        if e["id"] in ids or not LIVE_ID.fullmatch(e["id"]):
            errors.append(
                f"Live prototype {e['id'][:40]} has an id the server never makes, or one another entry has."
            )
        ids.add(e["id"])
        if e["target"]["kind"] == "folder" and not (
            len(e["target"]["folder"]) <= 1000
            and LIVE_FOLDER.fullmatch(e["target"]["folder"])
        ):
            errors.append(
                f"Live prototype {e['id'][:40]} serves a folder outside staging/."
            )
        url = e["status"].get("url")
        if url is not None and not (
            len(url) <= MAX_LIVE_URL and LIVE_URL.fullmatch(url)
        ):
            errors.append(
                f"Live prototype {e['id'][:40]} runs at an address that is not a quick tunnel's https origin."
            )
        if e["status"]["kind"] in ("starting", "running") and (
            doc["session"]["phase"]["kind"] == "ended"
            or "live" not in prototype_tiers(doc["session"]["settings"])
        ):
            errors.append(
                f"Live prototype {e['id'][:40]} runs while live prototypes are off or the session has ended."
            )
        if (
            e["target"]["kind"] == "port"
            and "approvedAt" in e["status"]
            and not e["status"].get("attested")
        ):
            errors.append(
                f"Live prototype {e['id'][:40]} on a port was approved without the owner's attestation."
            )
    for q in doc["questions"]:
        for v in q["format"].get("variants", []):
            link = v.get("live")
            if link and (link["id"] not in ids or _live_path_error(link["path"])):
                errors.append(
                    f"questions[{q['id']}].format.variants.live names no live prototype, or a path a write refuses."
                )
    return errors


def _live_path_error(path):
    if (
        not isinstance(path, str)
        or len(path) > MAX_LIVE_PATH
        or not LIVE_PATH.fullmatch(path)
        or "%23" in path
    ):
        return (
            f"A live link's path starts with one / (never //), is at most {MAX_LIVE_PATH} characters of URL path and query "
            "characters, and holds no fragment (# or %23), scheme, space or backslash."
        )
    part, _, query = path.partition("?")
    if "//" in part or any(
        urllib.parse.unquote(seg) in (".", "..") for seg in part.split("/")
    ):
        return "A live link's path holds no empty, . or .. segment."
    if any(
        k.lower() in ("me", "join", "owner")
        for k, _ in urllib.parse.parse_qsl(query, keep_blank_values=True)
    ):
        return "A live link's query holds no me, join or owner key: those name the session's identities."
    return None


def _resolved(path, root, field, missing):
    try:
        return Path(path).resolve(strict=True), Path(root).resolve(strict=True)
    except (OSError, RuntimeError) as exc:
        raise _bad(field, missing) from exc


def _live_folder(path, root):
    if not isinstance(path, str) or not Path(path).is_absolute():
        raise _bad(
            "folder",
            "folder must be an absolute path to a build folder under the data folder's staging/.",
        )
    real, base = _resolved(path, root, "folder", f"No folder at {path}.")
    staging = base / STAGING
    if not real.is_relative_to(staging) or real == staging:
        raise _bad(
            "folder", f"add-live serves a build folder only from inside {staging}."
        )
    rel = real.relative_to(base)
    if (
        not real.is_dir()
        or any(part.startswith(".") for part in rel.parts)
        or not LIVE_FOLDER.fullmatch(rel.as_posix())
    ):
        raise _bad(
            "folder", "folder must name a directory with no hidden folder or name."
        )
    return rel.as_posix()


def _pics_by_q(uploads):
    out = {}
    for u in sorted(uploads, key=lambda u: u["at"]):
        out.setdefault(u["qid"], []).append(u["id"])
    return out


def _shows_as_image(u):
    return (
        u["status"]["kind"] == "done"
        and u["ext"] in IMAGE_KINDS
        and u["size"] <= facade.SHOWN_IMAGE_MAX
    )


def _approved(u):
    return u["pid"] == HOST or u.get("shown") is True


def _avatars(uploads):
    return {u["pid"]: u for u in uploads if u.get("avatar") and _shows_as_image(u)}


def _attaching(doc):
    for qid, lst in doc["cards"].items():
        yield from ((f"An answer on {qid}", c) for c in lst)
    yield from (("A chat message", m) for m in doc["chat"])
    yield from (("A request", r) for r in doc["requests"])
    yield from (("A proposal", p) for p in doc["proposals"])
    for qid, lst in doc["suggestions"].items():
        yield from ((f"A suggestion on {qid}", x) for x in lst)
    for qid, lst in doc.get("discussions", {}).items():
        yield from ((f"A comment on {qid}", x) for x in lst)


def _question_link_checks(q):
    fmt, at = q["format"], f"questions[{q['id']}]"
    checks = [
        (IMAGE_ASSET, o["image"], f"{at}.format.options.image")
        for o in fmt.get("options", [])
        if "image" in o
    ]
    for v in fmt.get("variants", []):
        if "asset" in v:
            checks.append((ASSET, v["asset"], f"{at}.format.variants.asset"))
        checks += [
            (IMAGE_ASSET, x, f"{at}.format.variants.shots") for x in v.get("shots", [])
        ]
        if "snapshot" in v:
            checks.append((HTML_ASSET, v["snapshot"], f"{at}.format.variants.snapshot"))
    if fmt["kind"] == "confirm":
        checks.append((IMAGE_ASSET, fmt["image"], f"{at}.format.image"))
    for r in q["references"]:
        if r["kind"] == "image":
            checks.append((IMAGE_ASSET, r["asset"], f"{at}.references.asset"))
        elif r["kind"] == "diagram":
            checks.append((SVG_ASSET, r["asset"], f"{at}.references.asset"))
        elif "url" in r:
            checks.append((URL, r["url"], f"{at}.references.url"))
    return checks


def _bad_links_and_assets(doc):
    bad = []
    sess = doc["session"]
    share = sess["share"]["url"]
    if share and not URL.fullmatch(share):
        bad.append("session.share.url")
    bad += [
        f"session.{k}"
        for k, pattern in (("repo", REPO), ("commit", COMMIT))
        if k in sess and not pattern.fullmatch(sess[k])
    ]
    if "commit" in sess and "repo" not in sess:
        bad.append("session.commit")
    for q in doc["questions"]:
        bad += [
            where
            for pattern, v, where in _question_link_checks(q)
            if not pattern.fullmatch(v)
        ]
    for qid, results in doc["results"].items():
        bad += [
            f"results[{qid}].sources.url"
            for r in results
            for s in r["sources"]
            if not URL.fullmatch(s["url"])
        ]
    return list(dict.fromkeys(bad))


def document_error(doc):
    """Return the first schema or cross-field error in a session document, or None."""
    return state_error(doc) or next(iter(cross_field_errors(doc)), None)
