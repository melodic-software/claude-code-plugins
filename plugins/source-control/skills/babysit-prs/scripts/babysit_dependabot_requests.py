from __future__ import annotations

import re
from collections.abc import Collection, Iterable
from datetime import datetime, timedelta
from typing import Any

from babysit_util import json_object

REBASE_COMMAND = "@dependabot rebase"
RECREATE_COMMAND = "@dependabot recreate"
TRUSTED_ASSOCIATIONS = frozenset({"OWNER", "MEMBER"})
_FALLBACK_TRUSTED_ASSOCIATIONS = frozenset({"OWNER", "MEMBER", "COLLABORATOR"})
_REQUEST_MARKER = re.compile(
    r"^<!-- babysit-dependabot-rebase base=([0-9a-f]{40}) -->$"
)
REQUEST_COOLDOWN = timedelta(hours=1)


def _when_utc(text: Any) -> datetime | None:
    try:
        return datetime.fromisoformat(str(text).replace("Z", "+00:00"))
    except ValueError:
        return None


def counted_requests(
    comments: Iterable[Any],
    identities: Collection[str] = (),
    trusted_humans: Collection[int] | None = None,
) -> list[tuple[str, datetime | None]]:
    own = {i.casefold() for i in identities}
    found: list[tuple[str, datetime | None]] = []
    for comment in map(json_object, comments):
        user = json_object(comment.get("user"))
        login = str(user.get("login") or "").casefold()
        uid = user.get("id")
        assoc = comment.get("author_association")
        if login not in own:
            if trusted_humans is None:
                if assoc not in _FALLBACK_TRUSTED_ASSOCIATIONS:
                    continue
            else:
                listed = type(uid) is int and uid > 0 and uid in trusted_humans
                org_member = bool(trusted_humans) and assoc in TRUSTED_ASSOCIATIONS
                if not (listed or org_member):
                    continue
        lines = str(comment.get("body") or "").replace("\r", "").split("\n")
        marker = _REQUEST_MARKER.match(lines[1] if len(lines) > 1 else "")
        if marker and lines[0] in (REBASE_COMMAND, RECREATE_COMMAND):
            found.append((marker.group(1), _when_utc(comment.get("created_at"))))
    return found


__all__ = (
    "REBASE_COMMAND",
    "RECREATE_COMMAND",
    "REQUEST_COOLDOWN",
    "TRUSTED_ASSOCIATIONS",
    "_FALLBACK_TRUSTED_ASSOCIATIONS",
    "_REQUEST_MARKER",
    "_when_utc",
    "counted_requests",
)
