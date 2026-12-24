"""Print the unjustified rows of a `code-metrics/suppressions/v1` document as a `candidate-handoff/v1` envelope.

Usage: suppression_handoff.py <document> <config scan> <start ms> <include configs: 0|1> <inline gap> <origin url> <repository root>
"""

from __future__ import annotations

import json
import re
import sys
import time
from pathlib import Path
from typing import TypedDict

ORIGIN_NAME = re.compile(r"[:/]([^/:]+/[^/]+?)(?:\.git)?$")


class Suppression(TypedDict):
    file: str
    line: int
    tool: str
    rules: list[str]
    wildcards: list[str]
    justified: bool
    reason: str | None
    correctness: bool


class Document(TypedDict):
    suppressions: list[Suppression]


class Exclusion(TypedDict):
    file: str
    line: int
    tool: str
    kind: str
    rules: list[str]
    target: str | None
    justified: bool
    reason: str | None


class Gap(TypedDict):
    code: str
    surface: str
    detail: str


class ConfigScan(TypedDict):
    exclusions: list[Exclusion]
    gaps: list[Gap]


def _repo_identity(origin_url: str, root: str) -> str:
    named = ORIGIN_NAME.search(origin_url.strip())
    return named.group(1) if named else str(Path(root).resolve())


def _repo_path(name: str) -> str:
    path = name.replace("\\", "/")
    is_outside = path.startswith(("/", "../")) or path == ".."
    return "." if is_outside else path


def _suppression_candidate(found: Suppression) -> dict[str, object]:
    path, line, tool = _repo_path(found["file"]), found["line"], found["tool"]
    rules = ",".join(found["rules"] + found["wildcards"]) or "unspecified"
    missing = "rule-id" if found["reason"] else "reason"
    return {
        "id": f"suppression:{tool}:{path}:{line}:{missing}",
        "dimension": "unjustified-suppression",
        "summary": f"Unjustified {tool} suppression ({rules}) in {path}:{line}",
        "locations": [{"path": path, "line": line}],
        "evidence": f"{tool} suppression of {rules} is missing {missing}.",
        "rung": 3,
        "confidence": "medium-low",
        "metrics": {
            "tool": tool,
            "rules": found["rules"],
            "wildcards": found["wildcards"],
            "justified": False,
            "correctness": found["correctness"],
            "reason": found["reason"],
        },
        "size_hint": "S",
        "human_gated": True,
    }


def _exclusion_candidate(found: Exclusion) -> dict[str, object]:
    path, line = _repo_path(found["file"]), found["line"]
    tool, kind = found["tool"], found["kind"]
    subject = ",".join(found["rules"]) or found["target"] or "entry"
    return {
        "id": f"config-exclusion:{tool}:{path}:{line}:{kind}:{subject}",
        "dimension": "config-exclusion",
        "summary": f"Unjustified {tool} {kind} ({subject}) in {path}:{line}",
        "locations": [{"path": path, "line": line}],
        "evidence": f"{tool} {kind} for {subject} has no adjacent comment explaining why it is excluded.",
        "rung": 3,
        "confidence": "medium-low",
        "metrics": found,
        "size_hint": "S",
        "human_gated": True,
    }


def main(argv: list[str]) -> int:
    (
        document_path,
        configs_path,
        start_ms,
        include_configs,
        inline_gap,
        origin_url,
        root,
    ) = argv
    document: Document = json.loads(Path(document_path).read_text(encoding="utf-8"))
    configs: ConfigScan = json.loads(Path(configs_path).read_text(encoding="utf-8"))
    has_configs = include_configs == "1"

    gaps: list[Gap] = []
    if inline_gap:
        gaps.append(
            {
                "code": "no-merge-base",
                "surface": "inline-suppressions",
                "detail": inline_gap,
            }
        )
    candidates = [
        _suppression_candidate(found)
        for found in document["suppressions"]
        if not found["justified"]
    ]
    if has_configs:
        gaps += configs["gaps"]
        candidates += [
            _exclusion_candidate(found)
            for found in configs["exclusions"]
            if not found["justified"]
        ]

    status = "ok"
    if gaps:
        status = "partial" if candidates or has_configs else "gap"
    envelope = {
        "schema_version": "candidate-handoff/v1",
        "producer": {
            "plugin": "code-metrics",
            "skill": "audit-suppressions",
            "script": "skills/audit-suppressions/scripts/audit-suppressions.sh",
        },
        "repo": _repo_identity(origin_url, root),
        "status": status,
        "elapsed_ms": max(0, int(time.time() * 1000) - int(start_ms)),
        "candidates": candidates,
        "gaps": gaps,
    }
    print(json.dumps(envelope, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
