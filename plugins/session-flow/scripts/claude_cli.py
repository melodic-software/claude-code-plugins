from __future__ import annotations

import functools
import json
import re
import shutil
import subprocess

# https://code.claude.com/docs/en/cli-reference#cli-flags
_PERMISSION_PROMPTS_FLOOR = (2, 1, 259)
_CLAUDE_VERSION_CACHE: tuple[int, int, int] | bool | None = False


def parse_claude_version(text: str) -> tuple[int, int, int] | None:
    match = re.search(r"(\d+)\.(\d+)\.(\d+)", text)
    return tuple(map(int, match.groups())) if match else None


def claude_version(claude: str) -> tuple[int, int, int] | None:
    global _CLAUDE_VERSION_CACHE
    if _CLAUDE_VERSION_CACHE is False:
        try:
            proc = subprocess.run(  # noqa: S603  # false-positive: an argument list, no shell
                [claude, "--version"],
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=30,
                check=False,
            )
            _CLAUDE_VERSION_CACHE = parse_claude_version(
                (proc.stdout or "") + (proc.stderr or "")
            )
        except (OSError, subprocess.TimeoutExpired):
            _CLAUDE_VERSION_CACHE = None
    return _CLAUDE_VERSION_CACHE if isinstance(_CLAUDE_VERSION_CACHE, tuple) else None


def claude_version_at_least(claude: str, floor: tuple[int, int, int]) -> bool:
    version = claude_version(claude)
    return version is not None and floor <= version


ORG_ID_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{0,63}")
ACCOUNT_PREFIX = "- Claude account at handoff: orgId "


def account_line(org_id: str | None, reason: str) -> str:
    return ACCOUNT_PREFIX + (org_id or f"unknown ({reason})")


def org_id_from_handoff(text: str) -> tuple[str | None, str]:
    for line in text.splitlines():
        if line.startswith(ACCOUNT_PREFIX):
            value = line[len(ACCOUNT_PREFIX) :].strip()
            if ORG_ID_RE.fullmatch(value) and value != "unknown":
                return value, ""
            return None, f"handoff recorded {value}"
    return None, "handoff records no account line"


@functools.cache
def auth_status_text(claude: str = "claude") -> tuple[str | None, str]:
    resolved = shutil.which(claude)
    if resolved is None:
        return None, f"{claude} is not on PATH"
    try:
        proc = subprocess.run(  # noqa: S603  # false-positive: an argument list, no shell
            [resolved, "auth", "status", "--json"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=30,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, f"{claude} auth status failed: {type(exc).__name__}"
    if proc.returncode != 0 and not proc.stdout.strip():
        return None, f"{claude} auth status exited {proc.returncode}"
    return proc.stdout, ""


def org_id_from_status(text: str | None, reason: str = "") -> tuple[str | None, str]:
    if text is None:
        return None, reason or "no auth status"
    try:
        status = json.loads(text)
    except ValueError:
        return None, "auth status is not JSON"
    if not isinstance(status, dict):
        return None, "auth status is not a JSON object"
    if status.get("loggedIn") is False:
        return None, "not logged in"
    org_id = status.get("orgId")
    if not isinstance(org_id, str) or not org_id:
        return None, "auth status has no orgId"
    if not ORG_ID_RE.fullmatch(org_id):
        return None, "orgId has an unexpected shape"
    return org_id, ""


def permission_prompts_args(claude: str) -> list[str]:
    if claude_version_at_least(claude, _PERMISSION_PROMPTS_FLOOR):
        return ["--permission-prompts", "none"]
    return []
