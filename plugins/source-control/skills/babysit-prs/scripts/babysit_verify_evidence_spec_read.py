"""Trusted-actor, default-branch file, split-child, and own-agent readers for Reader."""

from __future__ import annotations

import importlib
import json
import sys
from collections.abc import Callable
from datetime import datetime
from types import ModuleType
from typing import Any

from babysit_util import is_json_array, is_json_object, json_object
from babysit_verify_evidence_constants import (
    ACTIONS_BOT_ID,
    ACTIONS_ISSUE_QUERY,
    ADMISSION_RULES_PATH,
    OWN_AGENT_ISSUE_QUERY,
    OWN_AGENT_SIZES,
    RECURRING_SCHEDULE_PATH,
    SPLIT_CHILD_QUERY,
    TRUSTED_ACTORS_PATH,
)
from babysit_verify_evidence_models import _UnreadableError


def _ve() -> ModuleType:
    return sys.modules.get("babysit_verify_evidence") or importlib.import_module(
        "babysit_verify_evidence"
    )


class _ReaderSpecReadMixin:
    def _trusted_humans(self) -> frozenset[int]:
        """The trusted list's human ids at the branch, shared by the run's
        gate processes for `run_cache.MAX_AGE`; each answer notes when it
        was read (`run_cache.note`)."""
        rc = _ve().run_cache
        key = f"{self.repo}@{self.branch}"
        if self._humans is None:
            shared = rc.get_dated("trusted-humans", key, rc.MAX_AGE)
            if shared is not None and is_json_array(shared[0]):
                self._humans = frozenset(i for i in shared[0] if type(i) is int)
                self._humans_at = shared[1]
        if self._humans is None:
            self._read_trusted_list()
        if self._humans_at is not None:
            rc.note(self._humans_at)
        return self._humans or frozenset()

    def _tip(self, branch: str) -> str:
        """`branch`'s tip SHA (`merge_policy.base_tip`), so no tag of the same
        name stands in for it, or the one `evidence` already read."""
        mp = _ve().merge_policy
        owner, _, name = self.repo.partition("/")
        try:
            return mp.remembered_base_tip(owner, name, branch)
        except mp.PolicyReadError as exc:
            raise _UnreadableError(str(exc)) from exc

    def _read_trusted_list(self) -> None:
        """Read the trusted list at the branch's tip once: its human ids, and
        every login's id (`_lane_app_id`), each shared by the run's gate
        processes."""
        ve = _ve()
        mp = ve.merge_policy
        rc = ve.run_cache
        key = f"{self.repo}@{self.branch}"
        at = rc.now()
        tip = self._tip(self.branch)
        owner, _, name = self.repo.partition("/")
        label = "trusted-actor list"
        try:
            team = mp.team_yaml_at(owner, name, tip)
            standards = mp.opts_in_to_standards(team)
            text = (
                mp.standards_file(standards, mp.STANDARDS_TRUSTED_ACTORS)
                if standards
                else None
            )
        except mp.PolicyReadError as exc:
            raise _UnreadableError(f"{label}: {exc}") from exc
        if standards:
            try:
                raw = json.loads(text or "null")
            except ValueError as exc:
                raise _UnreadableError(f"{label}: {exc}") from exc
        else:
            raw = self._raw_file(TRUSTED_ACTORS_PATH, tip, label)
        listing = json_object(raw)
        actors = listing.get("actors")
        if listing.get("version") != 1 or not is_json_array(actors):
            raise _UnreadableError("trusted-actor list does not match its schema")
        actor_rows = [json_object(a) for a in actors]
        self._humans = frozenset(
            a["id"]
            for a in actor_rows
            if a.get("kind") == "human" and isinstance(a.get("id"), int)
        )
        self._logins = {
            a["login"].lower(): a["id"]
            for a in actor_rows
            if isinstance(a.get("login"), str) and type(a.get("id")) is int
        }
        self._humans_at = self._logins_at = at
        rc.put("trusted-humans", key, sorted(self._humans), at)
        rc.put("trusted-logins", key, self._logins, at)

    def _lane_app_id(self) -> int | None:
        """The lanes App's id: the trusted list's id for `agent_identity`
        with its `[bot]` suffix, as resolve-pr.mjs reads `laneAppId`."""
        rc = _ve().run_cache
        identity = (self.agent_identity or "").strip().lower().removesuffix("[bot]")
        if not identity:
            return None
        if self._logins is None:
            key = f"{self.repo}@{self.branch}"
            shared = rc.get_dated("trusted-logins", key, rc.MAX_AGE)
            if shared is not None and is_json_object(shared[0]):
                self._logins = {k: v for k, v in shared[0].items() if type(v) is int}
                self._logins_at = shared[1]
        if self._logins is None:
            self._read_trusted_list()
        if self._logins_at is not None:
            rc.note(self._logins_at)
        app_id = (self._logins or {}).get(f"{identity}[bot]")
        return app_id if type(app_id) is int else None

    def _task_list(self) -> str | None:
        """Admission's `task-list` at the repository's default branch."""
        if not self._task_list_read:
            self._task_list_value, self._task_list_at = self._default_branch_file(
                "task-list",
                ADMISSION_RULES_PATH,
                "admission rules",
                lambda rules: json_object(rules).get("task-list"),
            )
            self._task_list_read = True
        if self._task_list_at is not None:
            _ve().run_cache.note(self._task_list_at)
        value = self._task_list_value
        return value if isinstance(value, str) and value else None

    def _split_child(self, issue: dict[str, Any]) -> bool:
        """Whether recorded linked issue `issue`, which the lanes App wrote,
        is a size split's sub-issue whose body counts (`split_child_body`)."""
        ve = _ve()
        rc = ve.run_cache
        app_id = self._lane_app_id()
        number = issue.get("number")
        if (
            app_id is None
            or type(number) is not int
            or issue.get("author_type") != "Bot"
            or issue.get("author_id") != app_id
        ):
            return False
        if number not in self._split_children:
            with rc.track() as taken:
                task_list = self._task_list()
                rc.note(rc.now())
                node = json_object(
                    self._graphql(
                        SPLIT_CHILD_QUERY, number, "split sub-issue", env=self._env()
                    ).get("issue")
                )
                parent = json_object(node.get("parent"))
                if (
                    json_object(parent.get("repository")).get("nameWithOwner")
                    == self.repo
                ):
                    comments = self._whole_comments(
                        parent.get("number"),
                        parent.get("comments"),
                        "the split parent",
                        env=self._env(),
                    )
                    node = node | {"parent": parent | {"comments": comments}}
                body = ve.split_child_body(
                    node, self.repo, self._trusted_humans(), app_id, task_list
                )
            self._split_children[number] = (body is not None, tuple(taken))
        counts, read_at = self._split_children[number]
        for at in read_at:
            rc.note(at)
        return counts

    def _schedule(self) -> Any:
        """The recurring schedule at the repository's default branch."""
        if not self._schedule_read:
            self._schedule_value, self._schedule_at = self._default_branch_file(
                "recurring-schedule", RECURRING_SCHEDULE_PATH, "recurring schedule"
            )
            self._schedule_read = True
        if self._schedule_at is not None:
            _ve().run_cache.note(self._schedule_at)
        return self._schedule_value

    def _raw_file(self, path: str, ref: str, label: str) -> Any:
        """The repository JSON file at `path` on `ref`: from a checkout whose
        HEAD is `ref`, else read raw (`_read`)."""
        ve = _ve()
        text = ve.merge_policy.checkout_file_at(path, ref)
        if text is not None:
            try:
                return json.loads(text) if text.strip() else None
            except ValueError as exc:
                raise _UnreadableError(f"{label}: {exc}") from exc
        return ve._read(
            [
                "api",
                "-H",
                "Accept: application/vnd.github.raw",
                f"repos/{self.repo}/contents/{path}?ref={ref}",
            ],
            label,
        )

    def _default_branch_file(
        self,
        section: str,
        path: str,
        label: str,
        pick: Callable[[Any], Any] = lambda raw: raw,
        read: Callable[[str, str, str], Any] | None = None,
    ) -> tuple[Any, datetime]:
        """`pick` of the file at `path` on the repository's default branch's
        tip, read by `read` (by default `_raw_file`), and when it was read."""
        ve = _ve()
        mp = ve.merge_policy
        rc = ve.run_cache
        try:
            default = mp._default_branch(self.repo, shared=True)
        except mp.PolicyReadError as exc:
            raise _UnreadableError(str(exc)) from exc
        key = f"{self.repo}@{default}"
        shared = rc.get_dated(section, key, rc.MAX_AGE)
        if shared is not None:
            return shared
        at = rc.now()
        value = pick((read or self._raw_file)(path, self._tip(default), label))
        rc.put(section, key, value, at)
        return value, at

    def _text_file(self, path: str, ref: str, label: str) -> str:
        """The repository file at `path` on `ref` as text, for a file that is
        not JSON. A failed read or no such file raises `_Unreadable`."""
        mp = _ve().merge_policy
        owner, _, name = self.repo.partition("/")
        try:
            text = mp.checkout_file_at(path, ref)
            if text is None:
                text = mp._file_at(owner, name, path, ref)
        except mp.PolicyReadError as exc:
            raise _UnreadableError(f"{label}: {exc}") from exc
        if text is None:
            raise _UnreadableError(f"{label}: {path} is not on {ref}")
        return text

    def _actions_issue(self, issue: dict[str, Any]) -> Any:
        """Recorded linked issue `issue` as `ACTIONS_ISSUE_QUERY` reads it,
        once per Reader, when github-actions[bot] wrote it; else None."""
        rc = _ve().run_cache
        number = issue.get("number")
        if (
            type(number) is not int
            or issue.get("author_type") != "Bot"
            or issue.get("author_id") != ACTIONS_BOT_ID
        ):
            return None
        if number not in self._actions_issues:
            with rc.track() as taken:
                rc.note(rc.now())
                node = self._graphql(
                    ACTIONS_ISSUE_QUERY, number, "github-actions issue", env=self._env()
                ).get("issue")
            self._actions_issues[number] = (node, tuple(taken))
        node, read_at = self._actions_issues[number]
        for at in read_at:
            rc.note(at)
        return node

    def _recurring(self, issue: dict[str, Any]) -> bool:
        """Whether recorded linked issue `issue`, which github-actions[bot]
        wrote, names its one schedule row (`recurring_row`)."""
        node = self._actions_issue(issue)
        return node is not None and _ve().recurring_row(node, self._schedule())

    def _incident(self, issue: dict[str, Any]) -> bool:
        """Whether recorded linked issue `issue`, which github-actions[bot]
        wrote, is a main-red incident (`main_red_incident`)."""
        node = self._actions_issue(issue)
        return node is not None and _ve().main_red_incident(node)

    def _own_agent_ids(self) -> frozenset[int]:
        """The identities on admission's `own-agents` list at the default
        branch (`own_agent_ids`)."""
        ve = _ve()
        if self._own_agents is None:
            self._own_agents = self._default_branch_file(
                "own-agents",
                ADMISSION_RULES_PATH,
                "admission rules",
                lambda rules: json_object(rules).get("own-agents"),
            )
        section, at = self._own_agents
        ve.run_cache.note(at)
        return ve.own_agent_ids(section, self._lane_app_id())

    def _own_agent_issue(self, number: int) -> Any:
        """Issue `number` as `OWN_AGENT_ISSUE_QUERY` reads it, once per Reader
        under the Actions token."""
        rc = _ve().run_cache
        if number not in self._own_agent_issues:
            with rc.track() as taken:
                rc.note(rc.now())
                node = self._graphql(
                    OWN_AGENT_ISSUE_QUERY, number, "own-agent issue", env=self._env()
                ).get("issue")
            self._own_agent_issues[number] = (node, tuple(taken))
        node, read_at = self._own_agent_issues[number]
        for at in read_at:
            rc.note(at)
        return node

    def _size(self, number: int) -> str | None:
        """Issue `number`'s Size as admission counts it (`counted_size`),
        once per Reader under the Actions token."""
        ve = _ve()
        mp = ve.merge_policy
        rc = ve.run_cache
        if number not in self._sizes:
            with rc.track() as taken:
                rc.note(rc.now())
                if self._size_field is None:
                    self._size_field = self._default_branch_file(
                        "issue-size-field",
                        mp.CONFIG_PATH,
                        "pipeline config",
                        ve.size_field,
                        self._text_file,
                    )
                size, at = self._size_field
                rc.note(at)
                values = self._actions(
                    [
                        "api",
                        f"repos/{self.repo}/issues/{number}/issue-field-values",
                        "-H",
                        f"X-GitHub-Api-Version: {mp.FIELD_API_VERSION}",
                    ],
                    f"#{number} field values",
                )
                node = self._graphql(
                    mp.ISSUE_STATUS_QUERY,
                    number,
                    "field events",
                    env=self._env(),
                ).get("issue")
                events = json_object(json_object(node).get("timelineItems")).get(
                    "nodes"
                )
                if not is_json_array(values) or not is_json_array(events):
                    raise _UnreadableError(
                        f"#{number}: the Size field could not be read"
                    )
                app_id = self._lane_app_id()
                humans = self._trusted_humans()
                counted = ve.counted_size(
                    values, events, size, lambda a: a in humans or a == app_id
                )
            self._sizes[number] = (counted, tuple(taken))
        counted, read_at = self._sizes[number]
        for at in read_at:
            rc.note(at)
        return counted

    def _issue_listing(self, number: int, kind: str) -> list[dict[str, Any]]:
        """Every page of issue `number`'s REST `kind` listing, under the
        Actions token."""
        label = f"#{number} {kind}"
        endpoint = f"repos/{self.repo}/issues/{number}/{kind}?per_page=100"
        pages = self._actions(["api", endpoint, "--paginate", "--slurp"], label)
        try:
            return _ve().flatten_paginated_items(pages, label)
        except RuntimeError as exc:
            raise _UnreadableError(str(exc)) from exc

    def _patch_capped(self, number: int) -> bool:
        """Whether issue `number`'s last run stopped over the scan job's
        patch cap (`patch_cap_stopped`), once per Reader."""
        ve = _ve()
        mp = ve.merge_policy
        rc = ve.run_cache
        if number not in self._patch_caps:
            with rc.track() as taken:
                rc.note(rc.now())
                if self._status_field is None:
                    self._status_field = self._default_branch_file(
                        "issue-status-field",
                        mp.CONFIG_PATH,
                        "pipeline config",
                        ve.status_field,
                        self._text_file,
                    )
                status, at = self._status_field
                rc.note(at)
                nodes = None
                if status is not None:
                    node = self._graphql(
                        mp.ISSUE_STATUS_QUERY,
                        number,
                        "field events",
                        env=self._env(),
                    ).get("issue")
                    nodes = json_object(json_object(node).get("timelineItems")).get(
                        "nodes"
                    )
                    if not is_json_array(nodes):
                        raise _UnreadableError(
                            f"#{number}: the Work status field could not be read"
                        )
                capped = ve.patch_cap_stopped(
                    self._issue_listing(number, "comments"),
                    self._issue_listing(number, "events"),
                    self._trusted_humans(),
                    self._lane_app_id(),
                    nodes,
                    status,
                )
            self._patch_caps[number] = (capped, tuple(taken))
        capped, read_at = self._patch_caps[number]
        for at in read_at:
            rc.note(at)
        return capped

    def _own_agent(self, issue: dict[str, Any]) -> bool:
        """Whether recorded linked issue `issue` is an own-agent filing
        admission admits (`own_agent_filing`) sized small or medium, with no
        patch-cap stop standing."""
        number = issue.get("number")
        author = issue.get("author_id")
        if (
            type(number) is not int
            or type(author) is not int
            or issue.get("author_type") != "Bot"
        ):
            return False
        ids = self._own_agent_ids()
        return (
            author in ids
            and _ve().own_agent_filing(self._own_agent_issue(number), ids)
            and self._size(number) in OWN_AGENT_SIZES
            and not self._patch_capped(number)
        )


__all__ = ["_ReaderSpecReadMixin"]
