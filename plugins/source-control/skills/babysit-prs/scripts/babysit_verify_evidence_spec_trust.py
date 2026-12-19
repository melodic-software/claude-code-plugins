"""Briefed, drift, skill-text, and spec-trust verification mixin for Reader."""

from __future__ import annotations

import base64
import importlib
import sys
import urllib.parse
from collections.abc import Callable
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, is_json_object, json_array, json_object
from babysit_verify_evidence_constants import (
    BRIEFED_ISSUE_QUERY,
    VENDORED_REPORT_PATH,
)
from babysit_verify_evidence_models import _UnreadableError


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


class _ReaderSpecTrustMixin:
    repo: str
    _briefed_issues: dict[int, tuple[bool, tuple[datetime, ...]]]
    _hold_names: tuple[tuple[str, ...], tuple[str, ...], datetime] | None
    _default_branch_file: Callable[..., tuple[Any, datetime]]
    _text_file: Callable[[str, str, str], str]
    _tip: Callable[[str], str]

    def _briefed(self, issue: dict[str, Any]) -> bool:
        """Whether recorded linked issue `issue`, which the lanes App wrote,
        is one intake briefed and no one holds (`briefed_issue`), read live
        once per Reader under the Actions token with every comment page."""
        ve = _ve()
        rc = ve.run_cache
        number = issue.get("number")
        app_id = self._lane_app_id()
        if (
            type(number) is not int
            or app_id is None
            or issue.get("author_type") != "Bot"
            or issue.get("author_id") != app_id
        ):
            return False
        if number not in self._briefed_issues:
            with rc.track() as taken:
                rc.note(rc.now())
                env = self._env()
                node = json_object(
                    self._graphql(
                        BRIEFED_ISSUE_QUERY, number, "briefed issue", env=env
                    ).get("issue")
                )
                comments = self._whole_comments(
                    number, node.get("comments"), "the issue", env=env
                )
                nodes = json_object(comments).get("nodes")
                if not is_json_array(nodes) or len(nodes) != comments.get("totalCount"):
                    raise _UnreadableError(
                        f"#{number}: the issue's comments could not be read"
                    )
                node = node | {"comments": comments}
            briefed = ve.briefed_issue(node, app_id)
            with rc.track() as held_taken:
                if briefed:
                    roles, labels = self._read_hold_names(number)
                    briefed = ve.briefed_issue(
                        node, app_id, (*roles, *labels)
                    ) and not self._work_status_holds(number, roles)
            self._briefed_issues[number] = (briefed, (*taken, *held_taken))
        briefed, read_at = self._briefed_issues[number]
        for at in read_at:
            rc.note(at)
        return briefed

    def _read_hold_names(self, number: int) -> tuple[tuple[str, ...], tuple[str, ...]]:
        """`hold_roles` and `binding_hold_labels` for the repository, read once
        per Reader and noted with their read time (`run_cache.note`); a failed
        binding read raises `_UnreadableError`."""
        ve = _ve()
        dated = self._hold_names
        if dated is None:
            at = ve.run_cache.now()
            try:
                dated = ve.hold_roles(self.repo), ve.binding_hold_labels(self.repo), at
            except ve.postmerge.PostMergeReadError as exc:
                raise _UnreadableError(f"#{number}: hold labels: {exc}") from exc
            self._hold_names = dated
        roles, labels, at = dated
        ve.run_cache.note(at)
        return roles, labels

    def _work_status_holds(self, number: int, roles: tuple[str, ...]) -> bool:
        """Whether issue `number`'s Work status holds it: a hold state of the
        default branch's `models.issue-status` (`with_hold_roles` over `roles`
        and the binding's `hold_states`),
        read as the lane's merge check reads it (`issue_status`). False with no
        such block or an unset status, where its labels decide
        (`briefed_issue`); a failed read, or no pipeline config on the
        default branch, raises `_UnreadableError`."""
        ve = _ve()
        mp = ve.merge_policy
        text, at = self._default_branch_file(
            "pipeline-config-text",
            mp.CONFIG_PATH,
            "pipeline config",
            read=self._text_file,
        )
        ve.run_cache.note(at)
        status = mp._issue_status_config(text)
        if status is None:
            return False
        try:
            binding_states = importlib.import_module("babysit_merge").hold_states(
                self.repo
            )
        except ve.postmerge.PostMergeReadError as exc:
            raise _UnreadableError(f"#{number}: hold states: {exc}") from exc
        status = mp.with_hold_roles(status, roles, binding_states) or status
        try:
            ref = self._tip(mp._default_branch(self.repo, shared=True))
            state = mp.issue_status(self.repo, ref, number, status)
        except mp.PolicyReadError as exc:
            raise _UnreadableError(f"#{number}: Work status: {exc}") from exc
        return state is not None and state in status.hold_states

    def _drift(self, issue: dict[str, Any], pr: Any, head: Any) -> bool:
        """Whether recorded linked issue `issue`, which github-actions[bot]
        wrote, is the upstream-drift workflow's (`drift_issue`) and the pull
        request `pr` at `head` stays inside its kind's scope."""
        ve = _ve()
        node = self._actions_issue(issue)
        drift = ve.drift_issue(node) if node is not None else None
        if drift is None:
            return False
        upstream, kind = drift
        plugin = None
        if kind == "vendored":
            plugin = ve.vendored_plugin(
                self._default_text(VENDORED_REPORT_PATH), upstream
            )
            if plugin is None:
                return False
        base = json_object(json_object(pr).get("base")).get("sha")
        if not isinstance(base, str) or not isinstance(head, str):
            raise _UnreadableError(
                f"#{issue.get('number')}: no base or head to compare"
            )
        compared = ve._read(
            ["api", f"repos/{self.repo}/compare/{base}...{head}"], "changed files"
        )
        files = json_object(compared).get("files")
        if plugin is not None:
            return ve.vendored_scope(files, plugin, self._skill_texts(compared, head))
        return ve.drift_scope(files, upstream, self._page_pin)

    def _skill_texts(self, compared: Any, head: str) -> dict[str, tuple[str, str]]:
        """resolve-pr.mjs compareFiles's reads: each modified skill_file of
        GET compare answer `compared` as text at its merge base and at `head`,
        none past SKILL_READS_MAX."""
        ve = _ve()
        answer = json_object(compared)
        files = answer.get("files")
        merge_base = json_object(answer.get("merge_base_commit")).get("sha")
        names = [
            file.get("filename")
            for file in map(json_object, files if is_json_array(files) else [])
            if file.get("status") == "modified" and ve.skill_file(file.get("filename"))
        ]
        if (
            not names
            or len(names) > ve.SKILL_READS_MAX
            or not isinstance(merge_base, str)
        ):
            return {}
        return {
            name: (self._text_at(name, merge_base), self._text_at(name, head))
            for name in names
        }

    def _text_at(self, path: str, ref: str) -> str:
        """File `path` as text at commit `ref`. A failed read raises
        `_Unreadable`."""
        file = json_object(
            _ve()._read(
                [
                    "api",
                    f"repos/{self.repo}/contents/{urllib.parse.quote(path)}?ref={ref}",
                ],
                "skill text",
            )
        )
        if file.get("encoding") != "base64" or not isinstance(file.get("content"), str):
            raise _UnreadableError(f"{path}: no content at {ref}")
        try:
            return base64.b64decode(file["content"]).decode("utf-8")
        except ValueError as exc:
            raise _UnreadableError(f"{path}: {exc}") from exc

    def _page_pin(self, path: str) -> str | None:
        """The upstream id docs/upstream page `path` pins at the default
        branch's tip (`page_pin`), shared by the run's gate processes for
        `run_cache.MAX_AGE`."""
        ve = _ve()
        mp = ve.merge_policy
        rc = ve.run_cache
        try:
            default = mp._default_branch(self.repo, shared=True)
        except mp.PolicyReadError as exc:
            raise _UnreadableError(str(exc)) from exc
        key = f"{self.repo}@{default}:{path}"
        shared = rc.get_dated("upstream-page", key, rc.MAX_AGE)
        if shared is None:
            at = rc.now()
            value = ve.page_pin(self._default_text(path, default))
            rc.put("upstream-page", key, value, at)
        else:
            value, at = shared
        rc.note(at)
        return value

    def _default_text(self, path: str, default: str | None = None) -> str:
        """File `path` as text at the default branch's tip. A failed read
        raises `_Unreadable`."""
        ve = _ve()
        mp = ve.merge_policy
        if default is None:
            try:
                default = mp._default_branch(self.repo, shared=True)
            except mp.PolicyReadError as exc:
                raise _UnreadableError(str(exc)) from exc
        file = json_object(
            ve._read(
                ["api", f"repos/{self.repo}/contents/{path}?ref={self._tip(default)}"],
                "upstream page",
            )
        )
        if file.get("encoding") != "base64" or not isinstance(file.get("content"), str):
            raise _UnreadableError(f"{path}: no page content")
        try:
            return base64.b64decode(file["content"]).decode("utf-8")
        except ValueError as exc:
            raise _UnreadableError(f"{path}: {exc}") from exc

    def _trusted_actor(self, kind: Any, actor_id: Any) -> bool:
        """The one spec-author filter (resolve-pr.mjs `trusted` is its
        twin): a User on the trusted list's humans, the PR author included."""
        return kind == "User" and actor_id in self._trusted_humans()

    def _spec_comments(self, comments: list[Any]) -> set[tuple[Any, Any]]:
        """The trusted comments, by id and update time: written, and last
        edited if ever, by a trusted actor (`_trusted_actor`)."""

        def by(actor: Any) -> bool:
            actor = json_object(actor)
            return self._trusted_actor(actor.get("__typename"), actor.get("databaseId"))

        return {
            (c.get("databaseId"), c.get("updatedAt"))
            for c in map(json_object, comments)
            if by(c.get("author"))
            and (c.get("lastEditedAt") is None or by(c.get("editor")))
        }

    def _recorded_comments(self, issue: dict[str, Any]) -> set[tuple[Any, Any]]:
        recorded = issue.get("spec_comments")
        if not is_json_array(recorded) or not all(
            is_json_object(c)
            and sorted(c) == ["id", "updated_at"]
            and isinstance(c["id"], int)
            and isinstance(c["updated_at"], str)
            for c in recorded
        ):
            raise _UnreadableError(f"#{issue.get('number')}: no spec comment record")
        return {(c["id"], c["updated_at"]) for c in recorded}

    def _trusted_spec(
        self, record: dict[str, Any], pr: Any = None, head: Any = None
    ) -> bool:
        """Every linked issue was written, and its body last edited if ever,
        by a User on the trusted list's humans (`_trusted_actor`), or matches
        one of the admitted automated spec trust rules."""

        def trusted(issue: dict[str, Any], role: str) -> bool:
            return self._trusted_actor(
                issue.get(f"{role}_type"), issue.get(f"{role}_id")
            )

        issues = [
            json_object(issue) for issue in json_array(record.get("linked_issues"))
        ]
        return bool(issues) and all(
            (
                trusted(issue, "author")
                and (issue.get("last_edited_at") is None or trusted(issue, "editor"))
            )
            or self._split_child(issue)
            or self._drift(issue, pr, head)
            or self._recurring(issue)
            or self._incident(issue)
            or self._own_agent(issue)
            or self._briefed(issue)
            for issue in issues
        )


__all__ = ["_ReaderSpecTrustMixin"]
