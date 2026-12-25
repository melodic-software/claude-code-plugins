from __future__ import annotations

import json
import pathlib
import subprocess
import sys
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import babysit_merge_policy_gh as policy_gh
import babysit_postmerge as postmerge
import babysit_verify_evidence as ve
from own_agent_fake import HUMAN_ID, MAIN_TIP, REPO

ACTORS = {
    "version": 1,
    "actors": [{"id": HUMAN_ID, "login": "human-100", "kind": "human"}],
}


class SpecTrustGitHub:
    def __init__(
        self,
        issue: dict[str, Any],
        schedules: dict[str, Any] | None = None,
        tips: dict[str, str] | None = None,
    ) -> None:
        self.issue = issue
        self.schedules = schedules or {MAIN_TIP: {"items": []}}
        self.tips = tips or {"main": MAIN_TIP}
        self.issue_reads = 0
        self.schedule_refs: list[str] = []

    def ok(self, args: list[str], answer: Any) -> subprocess.CompletedProcess[str]:
        return subprocess.CompletedProcess(args, 0, json.dumps(answer), "")

    def failed(
        self, args: list[str], stderr: str = "gh: Not Found (HTTP 404)"
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.CompletedProcess(args, 1, "", stderr)

    def serve_more(self, args: list[str]) -> subprocess.CompletedProcess[str] | None:
        del args
        return None

    def _serve_policy_files(
        self, args: list[str]
    ) -> subprocess.CompletedProcess[str] | None:
        contents = f"repos/{REPO}/contents/"
        for arg in args:
            path, _, ref = arg.removeprefix(contents).partition("?ref=")
            if not arg.startswith(contents):
                continue
            if path == ve.ADMISSION_RULES_PATH:
                return self.ok(args, {})
            if path == ve.RECURRING_SCHEDULE_PATH:
                self.schedule_refs.append(ref)
                return self.ok(args, self.schedules[ref])
            if path == ve.TRUSTED_ACTORS_PATH:
                return self.ok(args, ACTORS)
            if path in ve.merge_policy.repo_config.YAML_CONFIG_PATHS:
                return self.failed(args)
        return None

    def __call__(self, args: list[str], **_: Any) -> subprocess.CompletedProcess[str]:
        if args == ["api", f"repos/{REPO}"]:
            return self.ok(args, {"default_branch": "main"})
        heads = f"repos/{REPO}/git/ref/heads/"
        if len(args) == 2 and args[1].startswith(heads):
            branch = args[1].removeprefix(heads)
            tip = {"sha": self.tips[branch], "type": "commit"}
            return self.ok(args, {"ref": f"refs/heads/{branch}", "object": tip})
        if args[:2] == ["api", "graphql"]:
            assert f"query={ve.ACTIONS_ISSUE_QUERY}" in args, args
            self.issue_reads += 1
            return self.ok(args, {"data": {"repository": {"issue": self.issue}}})
        res = self.serve_more(args) or self._serve_policy_files(args)
        if res is None:
            raise AssertionError(f"unexpected gh call: {args}")
        return res


def trusted_spec(
    fake: SpecTrustGitHub,
    linked_issues: list[dict[str, Any]],
    *pull: Any,
    branch: str = "main",
) -> bool:
    with (
        mock.patch.dict("os.environ", {}, clear=False) as env,
        mock.patch.object(postmerge, "gh_capture", side_effect=fake),
        mock.patch.object(policy_gh, "gh_capture", side_effect=fake),
    ):
        env.pop("BABYSIT_RUN_CACHE", None)
        reader = ve.Reader(REPO, branch, agent_identity=None)
        return reader._trusted_spec({"linked_issues": linked_issues}, *pull)


def issue_record(
    title: str,
    body: str,
    author: dict[str, Any],
    edited: tuple[str, dict[str, Any]] | None,
) -> dict[str, Any]:
    return {
        "title": title,
        "body": body,
        "author": author,
        "lastEditedAt": edited[0] if edited else None,
        "editor": edited[1] if edited else None,
    }
