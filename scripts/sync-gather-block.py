#!/usr/bin/env python3
"""Generate the gather-block rule text in every skill that carries its markers.

Exit codes: 0 up to date or rewritten; 1 stale under `--check`, or a skill with the gather heading
and no markers; 2 empty block, malformed markers, no skill with markers, an unreadable file, or
wrong arguments.
"""

from __future__ import annotations

import argparse
import difflib
import pathlib
import sys

BEGIN = "<!-- BEGIN GENERATED: gather-block. Edit BLOCK_TEXT in scripts/sync-gather-block.py, then run scripts/sync-gather-block.py -->"
END = "<!-- END GENERATED: gather-block -->"
HEADING = "## Repository context. Gather first"
ROOT = pathlib.Path(__file__).resolve().parent.parent

BLOCK_TEXT = (
    "Run each command below as its own Bash call, all sent together in one message "
    "([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).\n"
    "Keep any bound in the command's own pipe "
    "([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).\n"
    "Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an "
    "unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines "
    "([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/"
    "lib/references/gather-block.md#the-pre-compute-block-runs-as-one-shell-invocation))."
)


class SyncFailError(Exception):
    def __init__(self, code: int, *lines: str):
        super().__init__("\n".join(lines))
        self.code = code


def render(text: str) -> str:
    body = text.strip()
    if not body:
        raise SyncFailError(2, "BLOCK_TEXT is empty")
    return "\n".join([BEGIN, body, END])


def splice(text: str, block: str) -> str:
    start, end = text.find(BEGIN), text.find(END)
    if text.count(BEGIN) != 1 or text.count(END) != 1 or start > end:
        raise SyncFailError(
            2, "expected one BEGIN and one END generated marker, BEGIN first"
        )
    return text[:start] + block + text[end + len(END) :]


def _scan_skills(
    root: pathlib.Path, block: str
) -> tuple[int, dict[pathlib.Path, tuple[str, str]], list[str]]:
    stale: dict[pathlib.Path, tuple[str, str]] = {}
    unmarked: list[str] = []
    consumers = 0
    for skill in sorted(root.glob("plugins/*/skills/*/SKILL.md")):
        rel = skill.relative_to(root).as_posix()
        try:
            current = skill.read_text(encoding="utf-8")
        except OSError as exc:
            raise SyncFailError(2, f"cannot read {rel}: {exc}") from exc
        if BEGIN not in current and END not in current:
            if HEADING in current.splitlines():
                unmarked.append(rel)
            continue
        consumers += 1
        try:
            updated = splice(current, block)
        except SyncFailError as exc:
            raise SyncFailError(exc.code, f"{rel}: {exc}") from exc
        if updated != current:
            stale[skill] = (current, updated)
    return consumers, stale, unmarked


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("root", nargs="?", type=pathlib.Path, default=ROOT)
    parser.add_argument(
        "--check", action="store_true", help="fail with a diff when a block is stale"
    )
    args = parser.parse_args()

    try:
        block = render(BLOCK_TEXT)
        consumers, stale, unmarked = _scan_skills(args.root, block)
    except SyncFailError as exc:
        print(exc, file=sys.stderr)
        return exc.code

    if not consumers:
        print("gather-block: no skill carries the generated markers", file=sys.stderr)
        return 2
    for rel in unmarked:
        print(
            f"{rel}: '{HEADING}' has no generated gather-block markers; add them and run"
            " python3 scripts/sync-gather-block.py",
            file=sys.stderr,
        )

    if args.check and stale:
        for skill, (current, updated) in stale.items():
            rel = skill.relative_to(args.root).as_posix()
            sys.stderr.writelines(
                difflib.unified_diff(
                    current.splitlines(keepends=True),
                    updated.splitlines(keepends=True),
                    f"{rel} (committed)",
                    f"{rel} (generated)",
                )
            )
        print(
            "\ngather-block: stale. Run: python3 scripts/sync-gather-block.py",
            file=sys.stderr,
        )
        return 1
    for skill, (_, updated) in stale.items():
        skill.write_text(updated, encoding="utf-8", newline="\n")
        print(f"gather-block: rewrote {skill.relative_to(args.root).as_posix()}")
    if unmarked:
        return 1
    if not stale:
        print(f"gather-block: up to date ({consumers} skills)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
