from __future__ import annotations

import base64
import json
import pathlib
import subprocess
import sys
import unittest
from collections.abc import Mapping
from typing import Any
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_repo_config as rc

NOT_FOUND = 404


def file_payload(text: str) -> dict[str, Any]:
    return {
        "type": "file",
        "encoding": "base64",
        "content": base64.encodebytes(text.encode()).decode(),
    }


def file_response(text: str) -> subprocess.CompletedProcess[str]:
    return subprocess.CompletedProcess([], 0, json.dumps(file_payload(text)), "")


def http_error(status: int) -> subprocess.CompletedProcess[str]:
    return subprocess.CompletedProcess([], 1, "", f"gh: request failed (HTTP {status})")


class RepoConfigFake:
    def __init__(
        self, yaml: Mapping[str, str | int | Mapping[str, str | int]] | None = None
    ) -> None:
        self.yaml = {repo.casefold(): value for repo, value in (yaml or {}).items()}
        self.calls: list[list[str]] = []

    def __call__(self, args: list[str]) -> subprocess.CompletedProcess[str]:
        self.calls.append(args)
        repo = "/".join(args[1].split("/")[1:3]).casefold()
        value = self.yaml.get(repo, NOT_FOUND)
        if args[1].endswith("/contents"):
            if value == NOT_FOUND and repo in self.yaml:
                return http_error(NOT_FOUND)
            return subprocess.CompletedProcess([], 0, "[]", "")
        allowed_paths = (
            *rc.YAML_CONFIG_PATHS,
            rc.AUTOMATION_CONFIG_PATH,
            rc.ORG_CONFIG_PATH,
        )
        matched = next(
            (p for p in allowed_paths if args[1].endswith(f"/contents/{p}")),
            None,
        )
        if matched is None:
            raise AssertionError(f"unexpected repository config read: {args}")
        if isinstance(value, Mapping):
            entry = value.get(matched, NOT_FOUND)
            if isinstance(entry, int):
                return http_error(entry)
            return file_response(entry)
        if matched not in rc.YAML_CONFIG_PATHS:
            return http_error(NOT_FOUND)
        if isinstance(value, int):
            return http_error(value)
        return file_response(value)

    def install(self, case: unittest.TestCase) -> RepoConfigFake:
        rc.reset_cache()
        patcher = mock.patch.object(rc, "gh_capture", self)
        patcher.start()
        case.addCleanup(patcher.stop)
        case.addCleanup(rc.reset_cache)
        return self
