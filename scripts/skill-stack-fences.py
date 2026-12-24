#!/usr/bin/env python3
"""Exit codes: 0 with the lines printed; 2 when git cannot list files or none is in scope."""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from pathlib import Path

MIN_PYTHON = (3, 12)
AGENT_SHELLS = "bash sh shell zsh console powershell pwsh ps1 batch bat cmd"
DATA_AND_PROSE = (
    "text txt plaintext markdown md json jsonc jsonl yaml yml toml ini csv diff"
)
DIAGRAMS_AND_CONFIG = "mermaid gitconfig"
PRECOMPUTE_BLOCK = "!"
OWN_DATA_QUERIES = "sql regex"
EXCLUDED_TAGS = frozenset(
    " ".join(
        (
            AGENT_SHELLS,
            DATA_AND_PROSE,
            DIAGRAMS_AND_CONFIG,
            PRECOMPUTE_BLOCK,
            OWN_DATA_QUERIES,
        )
    ).split()
)
SKIPPED_DIRS = frozenset(
    {"evals", "tests", "test", "__tests__", "fixtures", "testdata", "vendor"}
)
CONTAINER_PREFIX = r"(?:\s*(?:>|[-*+](?=\s)|\d{1,9}[.)](?=\s)))*\s*"
OPENING = re.compile(rf"^({CONTAINER_PREFIX})(`{{3,}}|~{{3,}})(.*)$")
CLOSING = re.compile(r"^([\s>]*)(`{3,}|~{3,})\s*$")
QUOTE_MARKERS = re.compile(r"[\s>]*")


def fail(message: str) -> int:
    print(f"skill-stack-fences: {message}", file=sys.stderr)
    return 2


def in_scope(path: str) -> bool:
    parts = path.split("/")
    return (
        len(parts) >= 4
        and parts[0] == "plugins"
        and parts[2] in ("skills", "agents")
        and path.endswith(".md")
        and not SKIPPED_DIRS.intersection(parts[3:-1])
    )


def tag_of(info: str) -> str:
    words = info.split()
    return words[0].strip("{}.").lower() if words else ""


def count_fences(text: str) -> int:
    count = 0
    fence = ""
    quote_depth = 0
    for line in text.splitlines():
        if fence:
            if QUOTE_MARKERS.match(line).group(0).count(">") < quote_depth:
                fence = ""
            else:
                closing = CLOSING.match(line)
                if (
                    closing
                    and closing.group(1).count(">") == quote_depth
                    and closing.group(2)[0] == fence[0]
                    and len(closing.group(2)) >= len(fence)
                ):
                    fence = ""
                continue
        match = OPENING.match(line)
        if not match:
            continue
        prefix, marker, info = match.groups()
        if marker[0] == "`" and "`" in info:
            continue
        fence = marker
        quote_depth = prefix.count(">")
        tag = tag_of(info)
        if tag and tag not in EXCLUDED_TAGS:
            count += 1
    return count


def main() -> int:
    git_bin = shutil.which("git") or "git"
    listed = subprocess.run(  # noqa: S603  # false-positive: fixed git ls-files over plugins/
        [git_bin, "ls-files", "-z", "--", "plugins/"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if listed.returncode != 0:
        return fail(f"git ls-files failed: {listed.stderr.strip()}")
    paths = sorted(p for p in listed.stdout.split("\0") if p and in_scope(p))
    if not paths:
        return fail("no skill or agent markdown in scope")
    for path in paths:
        with Path(path).open(encoding="utf-8", errors="replace") as handle:
            count = count_fences(handle.read())
        if count:
            print(f"{path} fences={count}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
