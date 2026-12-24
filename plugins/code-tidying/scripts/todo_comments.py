from __future__ import annotations

import re

NAMED_ISSUE = r"\((?:[\w.-]+/[\w.-]+)?#\d+\)"
TRACKED = re.compile(rf"\bTODO{NAMED_ISSUE}")
UNTRACKED = re.compile(rf"\bTODO\b(?!{NAMED_ISSUE})")
UNTRACKED_OPENING = re.compile(
    rf"(?:^|\s(?:\#|//))\W*todos?(?!{NAMED_ISSUE})\s*[:(]", re.IGNORECASE
)
MENTION = re.compile(
    r"""
    https?://\S+ | \w[./]TODO\b | \bTODO\.md\b
    | \b(?i:an?|the|each|every|any|no)\s+TODO\b(?!\s*[:(])
    """,
    re.VERBOSE,
)
MESSAGE = (
    "TODO without an issue: do the work now, or name the open issue that holds it, as in "
    "TODO(#12) or TODO(owner/repo#12); when the comment only mentions the word, write to-do"
)


def names_no_issue(comment: str) -> bool:
    return bool(UNTRACKED.search(MENTION.sub("", comment)))


def opens_without_issue(comment: str) -> bool:
    return bool(UNTRACKED_OPENING.search(MENTION.sub("", comment)))
