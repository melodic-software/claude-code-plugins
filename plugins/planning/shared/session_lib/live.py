"""Live prototype supervision and prototype element annotations."""

from __future__ import annotations

import copy

from session_lib.constants import (
    LIVE_ID,
    LIVE_URL,
    MAX_LIVE_URL,
    MAX_SELECTOR,
    SELECTOR,
    DomainError,
)
from session_lib.inputs import _rect, prototype_tiers
from session_lib.runtime import facade
from session_lib.text import _bad, _body, _ident, _text


class LivePrototypesMixin:
    """Live prototype lifecycle, supervision hooks, and prototype element annotations."""

    def _live_on(self):
        return "live" in prototype_tiers(self.state["session"]["settings"])

    def _live(self, lid):
        if not isinstance(lid, str) or not LIVE_ID.fullmatch(lid):
            raise _bad("id", "id names a live prototype, like L1.")
        e = next((e for e in self.state.get("lives", []) if e["id"] == lid), None)
        if e is None:
            raise DomainError(404, "not-found", f"No live prototype {lid}.")
        return e

    def _end_live(self, e, reason):
        old = e["status"]
        e["status"] = {
            "kind": "ended",
            "endedAt": self.now(),
            "reason": reason,
            **{k: old[k] for k in ("approvedAt", "attested") if k in old},
        }

    def _end_lives(self, reason):
        for e in self.state.get("lives", []):
            if e["status"]["kind"] != "ended":
                self._end_live(e, reason)

    def approve_live(self, pid, body):
        """POST /api/live/approve: owner approves a pending live prototype to start."""
        _body(body)
        with self._tx():
            self._owner(pid)
            if not self._live_on():
                raise DomainError(
                    403, "live-off", "Live prototypes are off in this session."
                )
            if self._ended():
                raise DomainError(
                    409, "wrong-status", "The session has ended.", status="ended"
                )
            e = self._live(body.get("id"))
            if e["status"]["kind"] != "pending":
                raise DomainError(
                    409,
                    "wrong-status",
                    f"Live prototype {e['id']} is {e['status']['kind']}.",
                    status=e["status"]["kind"],
                )
            port = e["target"]["kind"] == "port"
            if port:
                self._live_port(e["target"]["port"])
            if port and body.get("attest") is not True:
                raise _bad(
                    "attest",
                    "A server on a port starts only once you confirm it runs on sample data only, with writes stubbed and no credentials in its environment.",
                )
            e["status"] = {
                "kind": "starting",
                "approvedAt": self.now(),
                **({"attested": True} if port else {}),
            }
            return {"live": e["id"], "entry": copy.deepcopy(e)}

    def live_started(self, lid, url):
        """Transition a starting live prototype to running at url, or return False if ended."""
        with self._lock:
            if self._live(lid)["status"]["kind"] != "starting":
                return False
        if not self._is_live_url(url):
            raise DomainError(
                502,
                "live-failed",
                "The live prototype did not start: its server answered no https address.",
            )
        with self._tx():
            e = self._live(lid)
            if e["status"]["kind"] != "starting":
                return False
            e["status"] = {
                **e["status"],
                "kind": "running",
                "startedAt": self.now(),
                "url": url,
            }
            return True

    @staticmethod
    def _is_live_url(url):
        """Return True if url is a valid quick-tunnel https origin."""
        return (
            isinstance(url, str)
            and len(url) <= MAX_LIVE_URL
            and bool(LIVE_URL.fullmatch(url))
        )

    def live_start_failed(self, lid):
        """Reset a starting live prototype back to pending so owner may retry."""
        with self._lock:
            if self._live(lid)["status"]["kind"] != "starting":
                return
            with self._tx():
                self._live(lid)["status"] = {"kind": "pending"}

    def live_status(self, lid):
        """Return status kind of live entry lid, or None if missing."""
        with self._lock:
            return next(
                (
                    e["status"]["kind"]
                    for e in self.state.get("lives", [])
                    if e["id"] == lid
                ),
                None,
            )

    def live_entries(self):
        """Return a deep copy of every live entry for server supervision."""
        with self._lock:
            return copy.deepcopy(self.state.get("lives", []))

    def live_moved(self, lid, url):
        """Update running live entry url after a tunnel restart, or return False if not running."""
        if not self._is_live_url(url):
            raise DomainError(
                502,
                "live-failed",
                "The live prototype did not restart: its server answered no https address.",
            )
        with self._tx():
            e = self._live(lid)
            if e["status"]["kind"] != "running":
                return False
            if e["status"]["url"] != url:
                e["status"] = {**e["status"], "url": url}
            return True

    def live_ended(self, lid, reason="failed"):
        """Mark a starting or running live entry ended outside an owner route."""
        with self._lock:
            if self.live_status(lid) not in ("starting", "running"):
                return False
            with self._tx():
                self._end_live(self._live(lid), reason)
            return True

    def stop_all_lives(self):
        """End every non-ended live entry and return the ids ended."""
        with self._lock:
            ids = [
                e["id"]
                for e in self.state.get("lives", [])
                if e["status"]["kind"] != "ended"
            ]
            if ids:
                with self._tx():
                    self._end_lives("stopped")
            return ids

    def stop_live(self, pid, body):
        """POST /api/live/stop: owner ends one live prototype."""
        _body(body)
        with self._tx():
            self._owner(pid)
            e = self._live(body.get("id"))
            if e["status"]["kind"] == "ended":
                raise DomainError(
                    409,
                    "wrong-status",
                    f"Live prototype {e['id']} has ended.",
                    status="ended",
                )
            self._end_live(e, "stopped")
            return {"live": e["id"], "status": "ended"}

    def _lives_view(self, owner, questions):
        """Render lives snapshot for owner (full entries) or guest (linked entries only)."""
        lives = self.state.get("lives")
        if not lives:
            return None
        if owner:

            def local(e):
                if e["status"]["kind"] == "running":
                    return {"url": e["status"]["url"]}
                if e["target"]["kind"] == "port" and e["status"]["kind"] in (
                    "pending",
                    "starting",
                ):
                    return {"url": f"http://127.0.0.1:{e['target']['port']}"}
                return {}

            return [{**copy.deepcopy(e), **local(e)} for e in lives]
        linked = {
            v["live"]["id"]
            for q in questions
            if q["format"]["kind"] == "prototype"
            for v in q["format"]["variants"]
            if "live" in v
        }
        return [
            {
                "id": e["id"],
                "label": e["label"],
                "status": {"kind": e["status"]["kind"]},
                **(
                    {"url": e["status"]["url"]}
                    if e["status"]["kind"] == "running"
                    else {}
                ),
            }
            for e in lives
            if e["id"] in linked
        ]

    def is_prototype(self, qid):
        """Return True if qid is a prototype question."""
        with self._lock:
            return any(
                q["id"] == qid and q["format"]["kind"] == "prototype"
                for q in self.state["questions"]
            )

    def annotate(self, pid, body):
        """POST /api/annotate: pin a note to an element selector and percent rect on a prototype variant."""
        text = _text(body, "text")
        variant = _ident(body, "variant")
        anchor = _body(body).get("anchor")
        if (
            not isinstance(anchor, dict)
            or set(anchor) != {"selector", "rect"}
            or not isinstance(anchor["selector"], str)
        ):
            raise _bad("anchor", "anchor must be {selector, rect}.")
        if len(anchor["selector"]) > MAX_SELECTOR or not SELECTOR.fullmatch(
            anchor["selector"]
        ):
            raise _bad(
                "anchor.selector",
                "anchor.selector must be an element path like body > div:nth-of-type(2) > button.",
            )
        rect = _rect(anchor["rect"], "anchor.rect")
        now = self.now()
        with self._tx() as st:
            self._writer(pid)
            self._throttle(pid, "annotate", now)
            text = self._tokenize(pid, text)
            q = self._question(body.get("qid"))
            if q["format"]["kind"] != "prototype":
                raise _bad("qid", "Notes pin to prototype questions only.")
            if variant not in self._options(q):
                raise _bad("variant", "No such variant on this question.")
            if self._round(q["round"]) is None:
                raise DomainError(
                    409, "round-not-open", f"Round {q['round']} has not opened yet."
                )
            max_my_notes = facade.MAX_MY_NOTES
            if (
                sum(
                    1
                    for a in st["annotations"]
                    if a["pid"] == pid and a["qid"] == q["id"]
                )
                >= max_my_notes
            ):
                raise DomainError(
                    400,
                    "too-long",
                    f"You can pin at most {max_my_notes} notes on one prototype.",
                    field="annotations",
                    max=max_my_notes,
                )
            max_annotations = facade.MAX_ANNOTATIONS
            if len(st["annotations"]) >= max_annotations:
                raise DomainError(
                    409,
                    "notes-full",
                    f"This session holds at most {max_annotations} notes.",
                    max=max_annotations,
                )
            aid = self._next("A")
            st["annotations"].append(
                {
                    "id": aid,
                    "pid": pid,
                    "qid": q["id"],
                    "variant": variant,
                    "at": now,
                    "text": text,
                    "anchor": {"selector": anchor["selector"], "rect": rect},
                }
            )
            self._notify_mentions(
                text, pid, f"in a note on question {q['id']}", qid=q["id"]
            )
        self._wrote(pid, "annotate", now)
        return {"id": aid}
