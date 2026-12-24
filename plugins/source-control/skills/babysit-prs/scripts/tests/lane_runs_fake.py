from __future__ import annotations

import copy
from collections.abc import Callable
from typing import Any


def lane_listing(repo: str, branch: str) -> str:
    return (
        f"repos/{repo}/actions/workflows/pr-review-hosted.yml/runs"
        f"?branch={branch.replace('/', '%2F')}&event=pull_request&per_page=100"
    )


def answering(
    answers: dict[str, Any], reads: list[str] | None = None
) -> Callable[[list[str]], Any]:
    def fake(args: list[str]) -> Any:
        if reads is not None:
            reads.append(args[1])
        if args[1] not in answers:
            raise RuntimeError(f"gh: Not Found (HTTP 404) {args[1]}")
        return copy.deepcopy(answers[args[1]])

    return fake
