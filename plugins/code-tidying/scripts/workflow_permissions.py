from __future__ import annotations

import re
from typing import NamedTuple

WORKFLOW_PATH = re.compile(r"^\.github/workflows/[^/]+\.ya?ml$")
PERMISSIONS_KEY = re.compile(r"^(\s*)permissions:\s*(?:#.*)?$")
PERMISSION = re.compile(r"^(\s*)([a-z][a-z-]*):\s*(read|write|none)\s*(?:#.*)?$")


class _Key(NamedTuple):
    depth: int
    is_scope: bool
    opens_permissions: bool


def scopes(path: str, source: list[str]) -> set[int]:
    """The lines that are a scope entry of a workflow permissions block, other than contents: read (zizmor undocumented-permissions)."""
    found: set[int] = set()
    if not WORKFLOW_PATH.match(path):
        return found
    above: list[_Key] = []
    for n, line in enumerate(source, 1):
        text = line.strip()
        if not text or text.startswith("#"):
            continue
        depth = len(line) - len(line.lstrip())
        while above and above[-1].depth > depth:
            above.pop()
        inside = bool(above) and above[-1].opens_permissions
        if above and above[-1].depth == depth:
            inside = above.pop().is_scope
        entry = PERMISSION.match(line) if inside else None
        if entry and entry.group(2, 3) != ("contents", "read"):
            found.add(n)
        above.append(_Key(depth, bool(entry), bool(PERMISSIONS_KEY.match(line))))
    return found
