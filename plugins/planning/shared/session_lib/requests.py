"""Claude request queue, moves, guest-Claude runner endpoints, and watcher keys."""

from __future__ import annotations

import copy
from dataclasses import dataclass

from session_lib.constants import (
    GENERAL,
    HOST,
    MAX_MY_RESULTS,
    MAX_MY_ROUND_RESULTS,
    MAX_NOTE,
    MAX_RUN_IDS,
    REQUEST_KINDS,
    DomainError,
)
from session_lib.runtime import facade
from session_lib.text import (
    _answers,
    _bad,
    _body,
    _choice,
    _ident,
    _on,
    _text,
    sha256,
)


@dataclass(frozen=True)
class RequestSpec:
    """Parameters for creating a Claude request record."""

    kind: str
    text: str
    runner: str
    now: float
    msg: str | None = None
    audience: str = "everyone"
    att: tuple | list = ()


class RequestsMixin:
    """Claude request queue, request moves, guest-Claude runners, and watcher keys."""

    def _request(self, rid, *, runner=None, owner_pid=None):
        r = next((r for r in self.state["requests"] if r["id"] == rid), None)
        if (
            r is None
            or (runner and r["runner"] != runner)
            or (owner_pid and r["pid"] != owner_pid)
        ):
            raise DomainError(404, "no-such-request", f"No request {rid}.")
        return r

    @staticmethod
    def _request_in(r, allowed):
        """Raise 409 when request r is not in one of the allowed statuses."""
        status = r["status"]["kind"]
        if status not in allowed:
            raise DomainError(
                409, "wrong-status", f"Request {r['id']} is {status}.", status=status
            )

    def request(self, pid, body):
        """POST /api/request: file a Claude request on a question or the whole session."""
        kind = _choice(body, "kind", REQUEST_KINDS)
        text = _text(body, "text")
        runner = _choice(body, "runner", ("host", "self"), optional=True) or "host"
        general = _choice(body, "scope", (GENERAL,), optional=True) is not None
        audience = (
            _choice(body, "audience", ("everyone", "me"), optional=True) or "everyone"
        )
        if audience == "me" and runner == "self":
            raise _bad(
                "audience",
                "Your own Claude's answer already shows only to you and the host until the host shares it.",
            )
        if general and _body(body).get("qid") is not None:
            raise _bad("qid", "A request about the whole session names no question.")
        if general and runner == "self":
            raise _bad(
                "runner", "A request about the whole session runs on the host's Claude."
            )
        if runner == "self" and _body(body).get("attachments"):
            raise _bad(
                "attachments", "Your own Claude cannot read files sent to the host."
            )
        now = self.now()
        with self._tx():
            self._writer(pid)
            text = self._tokenize(pid, text)
            q = None if general else self._question(body.get("qid"))
            spec = RequestSpec(
                kind=kind,
                text=text,
                runner=runner,
                now=now,
                audience=audience,
                att=self._attachments(pid, body),
            )
            rid = self._new_request(pid, q, spec)["id"]
            if runner == "host":
                self._notify_mentions(
                    text,
                    pid,
                    f"in a request {'on question ' + q['id'] if q else 'about the session'}",
                    qid=q and q["id"],
                )
        self._wrote(pid, "request", now)
        return {"id": rid}

    def _new_request(self, pid, q, spec: RequestSpec):
        """Create and enqueue a request; owner's host requests start running immediately."""
        st = self.state
        self._throttle(pid, "request", spec.now)
        pending = sum(
            1
            for r in st["requests"]
            if r["pid"] == pid
            and (
                r["status"]["kind"] == "pending"
                or (r["runner"] == "self" and r["status"]["kind"] == "running")
            )
        )
        max_pending = facade.MAX_PENDING_REQUESTS
        if pending >= max_pending:
            raise DomainError(
                429,
                "too-many-pending",
                f"You have {max_pending} requests waiting already.",
            )
        rid = self._next("R")
        st["requests"].append(
            {
                "id": rid,
                "pid": pid,
                **({"qid": q["id"]} if q else {}),
                **({"msg": spec.msg} if spec.msg else {}),
                **({"audience": "me"} if spec.audience == "me" else {}),
                "at": spec.now,
                "kind": spec.kind,
                "text": spec.text,
                "edited": False,
                "runner": spec.runner,
                "status": {"kind": "pending"},
                **({"attachments": list(spec.att)} if spec.att else {}),
            }
        )
        r = st["requests"][-1]
        if spec.runner == "host" and pid == HOST:
            self._run([r])
        self._seen_now(pid, rid)
        return r

    def _run_request_batch(self, st, body):
        ids = _body(body).get("ids")
        if (
            not isinstance(ids, list)
            or not ids
            or len(ids) > MAX_RUN_IDS
            or not all(isinstance(i, str) for i in ids)
        ):
            raise _bad("ids", f"ids must list 1 to {MAX_RUN_IDS} request ids.")
        run = [
            r
            for r in st["requests"]
            if r["id"] in ids
            and r["runner"] == "host"
            and r["status"]["kind"] == "pending"
            and self._active(r["pid"])
        ]
        if not run:
            raise DomainError(
                409,
                "wrong-status",
                "None of these requests is still waiting.",
                status="not-pending",
            )
        self._run(run)
        return {"ran": [r["id"] for r in run]}

    def act_on_request(self, pid, body):
        """POST /api/request/act: owner manages host requests and results, or asker moves pending request."""
        action = _choice(
            body,
            "action",
            (
                "edit",
                "decline",
                "fail",
                "rerun",
                "run",
                "publish",
                "discard",
                "takedown",
                "move",
            ),
        )
        if action == "move":
            with self._write_as(pid, "request-move"):
                return self._move_request(pid, body)
        now = self.now()
        with self._tx() as st:
            self._owner(pid)
            if action == "run":
                return self._run_request_batch(st, body)
            if action in ("publish", "discard", "takedown"):
                return self._act_on_result(pid, _ident(body, "id"), action)
            r = self._request(_ident(body, "id"), runner="host")
            allowed = {
                "edit": ("pending",),
                "decline": ("pending",),
                "fail": ("running",),
                "rerun": ("running", "failed"),
            }
            self._request_in(r, allowed[action])
            if action == "edit":
                text = self._tokenize(r["pid"], _text(body, "text"))
                if text != r["text"]:
                    r["text"], r["edited"] = text, True
            elif action == "decline":
                self._decline(r, pid)
            elif action == "fail":
                r["status"] = {
                    "kind": "failed",
                    "at": now,
                    "reason": "Cancelled by the owner.",
                    "cancelled": True,
                }
                self._event("request-cancelled", request=r["id"])
                self._notify(
                    r["pid"],
                    "request",
                    f"Your request {_on(r)} was cancelled.",
                    actor=pid,
                    qid=r.get("qid"),
                )
            else:
                self._run([r])
                self._unseen(HOST, "fail:" + r["id"])
            return {"id": r["id"], "status": r["status"]["kind"]}

    def _validate_request_move(self, pid, r, body):
        general = _choice(body, "scope", (GENERAL,), optional=True) is not None
        if general and _body(body).get("qid") is not None:
            raise _bad("qid", "A request about the whole session names no question.")
        if general and r["runner"] == "self":
            raise _bad(
                "scope", "A request about the whole session runs on the host's Claude."
            )
        to = None if general else self._question(body.get("qid"))["id"]
        if r.get("qid") == to:
            raise DomainError(
                409, "same-place", f"Request {r['id']} is {_on(r)} already."
            )
        if r["status"]["kind"] == "running":
            raise DomainError(
                409, "wrong-status", f"Request {r['id']} is running.", status="running"
            )
        if pid != HOST and r["runner"] == "host" and r["status"]["kind"] != "pending":
            raise DomainError(
                409,
                "taken-up",
                "The host already took up this request, so only the host can move it.",
                status=r["status"]["kind"],
            )
        return to

    def _move_request(self, pid, body):
        """Move a request and its uncited result to another question or session scope."""
        r = self._request(_ident(body, "id"), owner_pid=None if pid == HOST else pid)
        to = self._validate_request_move(pid, r, body)
        key, results = r.get("qid", GENERAL), self.state["results"]
        res = next((x for x in results.get(key, ()) if x["request"] == r["id"]), None)
        if res and any(
            res["id"] in c.get("cites", ()) for c in _answers(self.state["cards"])
        ):
            raise DomainError(
                409,
                "cited",
                "This answer is cited in someone's answer, so it stays where it is.",
            )
        if res:
            self._drop_result(key, res)
            results.setdefault(to or GENERAL, []).append(res)
        for x in (r, res) if res else (r,):
            x.pop("qid", None)
            if to:
                x["qid"] = to
        if res and res["published"]:
            if pid == HOST:
                self._claude_says(res, r)
            else:
                res["published"] = False
                res.pop("publishedAt", None)
                self._unseen(HOST, "share:" + res["id"])
        if pid != HOST:
            self._unseen(HOST, "run:" + r["id"])
        if pid != r["pid"]:
            self._notify(
                r["pid"], "request", f"Your request moved {_on(r)}.", actor=pid, qid=to
            )
        return {"id": r["id"], **({"qid": to} if to else {"scope": GENERAL})}

    def _decline(self, r, by):
        r["status"] = {"kind": "declined", "at": self.now()}
        self._notify(
            r["pid"],
            "request",
            f"Your request {_on(r)} was declined.",
            actor=by,
            qid=r.get("qid"),
        )

    def _run(self, reqs):
        ev = self._event(
            "request-run",
            requests=[
                {
                    "id": r["id"],
                    **self._run_where(r),
                    "kind": r["kind"],
                    "text": r["text"],
                    **(
                        {"attachments": list(r["attachments"])}
                        if "attachments" in r
                        else {}
                    ),
                }
                for r in reqs
            ],
        )
        for r in reqs:
            r["status"] = {
                "kind": "running",
                "since": self.now(),
                "eventSeq": ev["seq"],
            }

    def _run_where(self, r):
        """Build location payload for a request-run event sent to Claude."""
        if "qid" in r:
            return {"qid": r["qid"], "question": self._question(r["qid"])["text"]}
        return {"scope": GENERAL, **({"from": "chat"} if "msg" in r else {})}

    def my_requests(self, pid, body):
        """GET /api/mine/requests: list pid's self-runner requests, optionally filtered by status."""
        status = _choice(
            body or {},
            "status",
            ("pending", "running", "declined", "done", "failed"),
            optional=True,
        )
        with self._lock:
            me = self._person(pid)
            full = self.state["session"]["settings"]["names"] == "full" or me[
                "role"
            ] in ("owner", "leader")
            mine = [
                r
                for r in self.state["requests"]
                if r["pid"] == pid
                and r["runner"] == "self"
                and (status is None or r["status"]["kind"] == status)
            ]
            return {
                "requests": [
                    self._plain_all(
                        {
                            **copy.deepcopy(r),
                            "question": self._question(r["qid"])["text"],
                        },
                        full,
                    )
                    for r in mine
                ]
            }

    def claim_my_request(self, pid, body):
        with self._write_as(pid, "mine-claim"):
            r = self._request(_ident(body, "id"), runner="self", owner_pid=pid)
            self._request_in(r, ("pending",))
            r["status"] = {"kind": "running", "since": self.now()}
            return {"id": r["id"], "status": "running"}

    def post_my_result(self, pid, body):
        """POST /api/mine/requests/result: store a guest's own Claude result awaiting owner share."""
        with self._write_as(pid, "mine-result") as st:
            r = self._request(_ident(body, "id"), runner="self", owner_pid=pid)
            self._request_in(r, ("running",))
            rnd = self._question(r["qid"])["round"]
            in_round = {q["id"] for q in st["questions"] if q["round"] == rnd}
            mine = [
                x
                for qid, lst in st["results"].items()
                if qid in in_round
                for x in lst
                if x["by"].get("pid") == pid
            ]
            if sum(1 for x in mine if x["qid"] == r["qid"]) >= MAX_MY_RESULTS:
                raise DomainError(
                    409,
                    "results-full",
                    f"Your Claude can post at most {MAX_MY_RESULTS} answers on one question.",
                    max=MAX_MY_RESULTS,
                )
            if len(mine) >= MAX_MY_ROUND_RESULTS:
                raise DomainError(
                    409,
                    "results-full",
                    f"Your Claude can post at most {MAX_MY_ROUND_RESULTS} answers in one round.",
                    max=MAX_MY_ROUND_RESULTS,
                )
            max_results = facade.MAX_RESULTS
            if sum(len(lst) for lst in st["results"].values()) >= max_results:
                raise DomainError(
                    409,
                    "results-full",
                    f"This session holds at most {max_results} results.",
                    max=max_results,
                )
            res = self._new_result(
                r["qid"], r, body, {"kind": "guest-claude", "pid": pid}, False
            )
            return {"id": res["id"]}

    def fail_my_request(self, pid, body):
        reason = _text(body, "reason", limit=MAX_NOTE)
        with self._write_as(pid, "mine-fail"):
            r = self._request(_ident(body, "id"), runner="self", owner_pid=pid)
            self._request_in(r, ("pending", "running"))
            r["status"] = {
                "kind": "failed",
                "at": self.now(),
                "reason": reason,
                "cancelled": False,
            }
            return {"id": r["id"], "status": "failed"}

    def issue_watcher(self, pid, _body):
        """POST /api/watcher: issue a guest watcher key, replacing any prior one."""
        if pid == HOST:
            raise DomainError(
                403,
                "guests-only",
                "Watcher keys are for a guest's own Claude; the owner's Claude already runs this session.",
            )
        with self._write_as(pid, "watcher") as st:
            self._drop_watcher(pid)
            token = self.ids.token(32)
            st["credentials"].setdefault("watchers", {})[sha256(token)] = pid
            return {"token": token}

    def revoke_watcher(self, pid, _body):
        """POST /api/watcher/revoke: invalidate pid's watcher key."""
        with self._write_as(pid, "watcher-revoke"):
            self._drop_watcher(pid)
            return {"watcher": False}

    def _drop_watcher(self, pid):
        watchers = self.state["credentials"].get("watchers", {})
        for h in [h for h, p in watchers.items() if p == pid]:
            watchers.pop(h)
