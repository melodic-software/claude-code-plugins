"""Viewer-scoped snapshot overlays, name masking, and owner/guest projections."""

from __future__ import annotations

import copy
from typing import Any

from session_lib.constants import HOST, NOTIFY_SHOWN
from session_lib.text import _answers, _flat, card_ref, initials
from session_lib.validation import _approved, _pics_by_q

ByQuestion = dict[str, list[dict[str, Any]]]


class ViewsSnapshotMixin:
    """Assemble viewer-scoped GET /api/state snapshots over the cached base state."""

    def _apply_name_mask(self, snap, base, pid, mode):
        def hide(name: str) -> str:
            return initials(name) if mode == "initials" else "Someone"

        def mask_votes(by_q: ByQuestion) -> ByQuestion:
            return {
                q: [
                    {**x, "votes": [v if v == pid else "" for v in x["votes"]]}
                    for x in lst
                ]
                for q, lst in by_q.items()
            }

        snap["people"] = [
            {
                **{k: v for k, v in p.items() if k != "avatar"},
                "name": hide(p["name"]),
            }
            for p in base["people"]
        ]
        snap["mentions"] = {p: hide(n) for p, n in base["mentions"].items()}
        snap["cards"] = mask_votes(snap["cards"])
        snap["chat"] = self._masked_chat(base["chat"], pid)
        snap["discussions"] = {
            q: self._masked_chat(lst, pid) for q, lst in snap["discussions"].items()
        }
        snap["suggestions"] = mask_votes(base["suggestions"])
        snap["disagreements"] = {
            q: [{**d, "pid": d["pid"] if d["pid"] == pid else ""} for d in lst]
            for q, lst in base["disagreements"].items()
        }

    def _build_me_view(self, pid, me):
        st = self.state
        notes = st["notifications"].get(pid, [])
        return {
            "pid": pid,
            "name": me["name"],
            "role": me["role"],
            "trusted": me["trusted"],
            "color": me["color"],
            "prefs": {
                k: copy.deepcopy(v["value"])
                for k, v in st["prefs"].get(pid, {}).items()
            },
            "notifications": copy.deepcopy(notes[-NOTIFY_SHOWN:]),
            "unread": sum(1 for n in notes if not n["read"]),
            "votes": {q: by[pid] for q, by in st["votes"].items() if pid in by},
            "backs": {
                q: list(by[pid]) for q, by in st.get("backs", {}).items() if pid in by
            },
            "reactions": {
                q: {r: by[pid] for r, by in refs.items() if pid in by}
                for q, refs in st["reactions"].items()
            },
            "suggestionVotes": {
                q: by[pid] for q, by in st["suggestionVotes"].items() if pid in by
            },
            "passes": {
                q: dict(by[pid]) for q, by in st.get("passes", {}).items() if pid in by
            },
            "discussionSeen": dict(st["discussionSeen"].get(pid, {})),
            "aboutYou": copy.deepcopy(st["aboutYou"].get(pid)),
            "watcher": pid in st["credentials"].get("watchers", {}).values(),
        }

    def _apply_owner_overlay(self, snap):
        st = self.state
        snap["requests"] = copy.deepcopy(
            [r for r in st["requests"] if r["runner"] == "host"]
        )
        snap["results"] = {
            q: copy.deepcopy(kept)
            for q, lst in st["results"].items()
            if (kept := [r for r in lst if self._from_active(r)])
        }
        snap["mergeRequests"] = copy.deepcopy(
            [m for m in st["mergeRequests"] if m["status"]["kind"] == "pending"]
        )
        snap["claudeProposals"] = copy.deepcopy(self._open_claude_proposals())
        snap["uploads"] = [
            self._upload_view(u, owner=True)
            for u in st["uploads"]
            if self._active(u["pid"])
        ]
        snap["reports"] = [
            self._report_view(f, r)
            for f, r in st.get("reports", {}).items()
            if r["status"] != "resolved"
        ]
        snap["passes"] = {
            q: {p: dict(r) for p, r in by.items() if self._active(p)}
            for q, by in st.get("passes", {}).items()
        }
        snap["aboutYou"] = copy.deepcopy(st["aboutYou"])
        snap["decisions"] = copy.deepcopy(st.get("decisions", []))
        snap["ownerDevices"] = sorted(
            (dict(d) for d in st["credentials"].get("devices", {}).values()),
            key=lambda d: d["at"],
        )
        snap["removed"] = [
            {k: v[k] for k in ("pid", "name", "role", "trusted", "color", "joinedAt")}
            for v in st["people"].values()
            if v["status"]["kind"] == "removed"
        ]
        waiting_joins = sorted(
            (v for v in st["people"].values() if v["status"]["kind"] == "waiting"),
            key=lambda v: v["status"]["at"],
        )
        snap["joinRequests"] = [
            {
                "pid": v["pid"],
                "name": v["name"],
                "at": v["status"]["at"],
                "n": n,
                **{
                    k: v["status"][k] for k in ("device", "browser") if k in v["status"]
                },
            }
            for n, v in enumerate(waiting_joins, 1)
        ]
        snap["cleared"] = {
            qid: [
                {
                    "ref": self._cleared_ref(t),
                    "pid": t["pid"],
                    "clearedAt": t["clearedAt"],
                    "hidden": "hidden" in t,
                }
                for t in lst
                if self._active(t["pid"])
            ]
            for qid, lst in st.get("cleared", {}).items()
        }
        snap["cardDetails"] = {
            qid: {
                card_ref(c): {
                    k: copy.deepcopy(c[k]) for k in ("view", "deviceInfo") if k in c
                }
                for c in lst
                if c["kind"] == "person"
            }
            for qid, lst in st["cards"].items()
        }

    def _overlay_guest_results(self, snap, pid):
        st = self.state
        askers = {r["id"]: r["pid"] for r in st["requests"]}
        for qid, lst in st["results"].items():
            seen = [r for r in lst if self._result_seen_by(r, pid, askers)]
            if any(not r["published"] for r in seen):
                snap["results"] = {**snap["results"], qid: copy.deepcopy(seen)}

    def _overlay_files_and_pics(self, snap, base, own, visible, viewer):
        pid, owner = viewer
        seen = [
            *(_answers(own) if own else []),
            *(
                _flat(snap["discussions"])
                if snap["discussions"] is not base["discussions"]
                else []
            ),
            *visible,
            *snap["myRequests"],
            *(self.state["requests"] if owner else []),
        ]
        if any("attachments" in r for r in seen):
            snap["files"] = {**base["files"], **self._files_of(seen)}
        waiting = [
            u
            for u in self._loose_pics
            if not _approved(u) and (owner or u["pid"] == pid)
        ]
        if waiting:
            snap["questionPics"] = _pics_by_q(
                [
                    u
                    for u in self._loose_pics
                    if _approved(u) or owner or u["pid"] == pid
                ]
            )
            snap["files"] = {
                **snap["files"],
                **self._files_of([{"attachments": [u["id"] for u in waiting]}]),
            }

    def snapshot(self, pid):
        """GET /api/state with identity: build base state plus viewer-scoped overlays."""
        with self._lock:
            me = self._person(pid)
            st = self.state
            base = self._base()
            moderator = me["role"] in ("owner", "leader")
            owner = pid == HOST
            mode = "full" if moderator else st["session"]["settings"]["names"]
            snap = dict(base)
            active_ids = {p["pid"] for p in base["people"]}
            own = self._own_view_cards(pid, active_ids)
            if own:
                snap["cards"] = {**base["cards"], **own}
            if not owner:
                snap["questions"] = self._guest_questions()
            lives = self._lives_view(owner, snap["questions"])
            if lives is not None:
                snap["lives"] = lives
            if owner or any(
                c["pid"] == pid and "hidden" in c
                for lst in st["discussions"].values()
                for c in lst
            ):
                snap["discussions"] = self._discussions_for(pid, active_ids)
            if mode != "full":
                self._apply_name_mask(snap, base, pid, mode)
            snap.update(self._presence_view())
            snap["me"] = self._build_me_view(pid, me)
            visible = [
                p
                for p in st["proposals"]
                if self._active(p["pid"]) and (moderator or p["pid"] == pid)
            ]
            snap["proposals"] = copy.deepcopy(visible)
            snap["myRequests"] = copy.deepcopy(
                [r for r in st["requests"] if r["pid"] == pid]
            )
            snap["myReports"] = [
                self._my_report_view(f, r)
                for f, r in st.get("reports", {}).items()
                if r["by"] == pid
            ]
            snap["inbox"] = self._inbox(pid)
            if not owner:
                self._overlay_guest_results(snap, pid)
            snap["myMergeRequests"] = copy.deepcopy(
                [m for m in st["mergeRequests"] if m["from"] == pid]
            )
            snap["myUploads"] = [
                {
                    **self._upload_view(u, owner=owner),
                    **({"carried": True} if u["id"] in self._carried else {}),
                }
                for u in st["uploads"]
                if u["pid"] == pid
            ]
            self._overlay_files_and_pics(snap, base, own, visible, (pid, owner))
            if moderator:
                snap["guestKey"] = st["session"]["guestKey"]
                snap["behind"] = self._behind()
            if owner:
                self._apply_owner_overlay(snap)
            return snap
