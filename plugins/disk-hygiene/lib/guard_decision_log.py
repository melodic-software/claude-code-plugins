from __future__ import annotations

import contextlib
import json
import os
import re
from collections.abc import Mapping
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, NamedTuple, TextIO

SCHEMA_VERSION = "1.0"

LOG_DIRNAME = "guard-decisions"
LOG_FILENAME = "decisions.jsonl"
ROTATED_FILENAME = "decisions.previous.jsonl"

MAX_BYTES = 1_048_576
MAX_TEXT_CHARS = 400
MAX_SCAN_CHARS = 4096

FILE_MODE = 0o600
DIR_MODE = 0o700

DISABLE_ENV = "DISK_HYGIENE_GUARD_DECISION_LOG"
_OFF_VALUES = frozenset({"0", "off", "false", "no"})

DECISION_NONE = "none"
DECISION_NOT_RUN = "not-run"

OMIT_COMMAND_RULES = frozenset(
    {
        "powershell-no-flagged-spelling",
        "not-exact-engine-command",
    }
)

REDACTED = "<redacted>"


def _github_token_shape() -> re.Pattern[str]:
    source = Path(__file__).with_name("github-token-pattern.txt")
    try:
        shape = re.compile(source.read_text(encoding="utf-8").strip())
    except (OSError, UnicodeDecodeError, re.error):
        return _EVERYTHING
    return _EVERYTHING if shape.search("") else shape


_EVERYTHING = re.compile(r".+", re.DOTALL)
_SECRET_SHAPES: tuple[re.Pattern[str], ...] = (
    re.compile(
        r"-----BEGIN[^-]{1,64}PRIVATE KEY-----"
        r"(?:(?!-----BEGIN).){0,16384}?"
        r"-----END[^-]{1,64}PRIVATE KEY-----",
        re.DOTALL,
    ),
    re.compile(r"\b(?:sk|rk|pk)-[A-Za-z0-9_-]{16,}"),
    _github_token_shape(),
    re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}"),
    re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    re.compile(r"\beyJ[A-Za-z0-9_-]{10,512}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}"),
    re.compile(r"\beyJ[A-Za-z0-9_-]{513}[A-Za-z0-9_.-]*"),
    re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._+/=-]{8,}"),
    re.compile(
        r"(?i)\b(?:bearer|token|api[_-]?key|secret|password|passwd|pwd)"
        r"['\"]?\s*[:=]\s*['\"]?[A-Za-z0-9._+/=-]{8,}"
    ),
    re.compile(r"\b[a-z][a-z0-9+.-]{0,63}://[^\s:@/]+:[^\s:@/]+@[^\s]+"),
    re.compile(
        r"(?i)(?:\$env:)?(?<![A-Za-z0-9_])[0-9]*+"
        r"(?=[A-Za-z_][A-Za-z0-9_]*?(?:SECRET|KEY|TOKEN|PASSWORD|PASSWD|PWD|CREDENTIAL))"
        r"[A-Za-z0-9_]++\s*[=:]\s*['\"]?[^\s'\"]+"
    ),
)


def enabled() -> bool:
    return os.environ.get(DISABLE_ENV, "").strip().casefold() not in _OFF_VALUES


def omit_command_text(decision: str, rule: str) -> bool:
    return decision == DECISION_NONE or rule in OMIT_COMMAND_RULES


def _timestamp() -> str:
    return (
        datetime.now(timezone.utc)
        .isoformat(timespec="milliseconds")
        .replace("+00:00", "Z")
    )


def _redact_secrets(text: str) -> str:
    for pattern in _SECRET_SHAPES:
        text = pattern.sub(REDACTED, text)
    return text


_KEY_RUNNING_TO_CUT = re.compile(r"-----BEGIN[^-]+PRIVATE KEY-----.*\Z", re.DOTALL)
_JWT_RUNNING_TO_CUT = re.compile(r"(?:ghs_(?:[0-9]+_)?)?eyJ")
_SAFE_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.+/=-"


def _redact_cut_tail(text: str) -> str:
    text = _KEY_RUNNING_TO_CUT.sub(REDACTED, text)
    run_start = len(text.rstrip(_SAFE_CHARS))
    jwt = _JWT_RUNNING_TO_CUT.search(text, run_start)
    return text[: jwt.start()] + REDACTED if jwt else text


def _clip(value: object) -> str | None:
    if value is None:
        return None
    text = str(value)
    if len(text) > MAX_SCAN_CHARS:
        scanned = _redact_cut_tail(_redact_secrets(text[:MAX_SCAN_CHARS]))
        window = MAX_TEXT_CHARS - max(0, MAX_SCAN_CHARS - len(scanned))
        return scanned[: max(0, window)] + "..."
    text = _redact_secrets(text)
    if len(text) > MAX_TEXT_CHARS:
        return text[:MAX_TEXT_CHARS] + "..."
    return text


class DecisionFields(NamedTuple):
    hook: str
    decision: str
    rule: str
    tool: str | None = None
    mode: str | None = None
    command: str | None = None
    reason: str | None = None
    extra: Mapping[str, Any] | None = None


def build_record(fields: DecisionFields) -> dict[str, Any]:
    record: dict[str, Any] = {
        "schema_version": SCHEMA_VERSION,
        "timestamp": _timestamp(),
        "hook": fields.hook,
        "decision": fields.decision,
        "rule": fields.rule,
    }
    if fields.tool is not None:
        record["tool"] = fields.tool
    if fields.mode is not None:
        record["mode"] = fields.mode
    if fields.command is not None:
        if omit_command_text(fields.decision, fields.rule):
            record["command_chars"] = len(fields.command)
        else:
            record["command"] = _clip(fields.command)
    if fields.reason is not None:
        record["reason"] = _clip(fields.reason)
    for key, value in (fields.extra or {}).items():
        record[key] = _clip(value) if isinstance(value, str) else value
    return record


def log_path(data_root: str) -> Path:
    return Path(data_root) / LOG_DIRNAME / LOG_FILENAME


def _restrict_mode(path: Path, mode: int) -> None:
    with contextlib.suppress(OSError, NotImplementedError):
        path.chmod(mode)


def _ensure_log_dir(directory: Path) -> None:
    directory.mkdir(mode=DIR_MODE, parents=True, exist_ok=True)
    _restrict_mode(directory, DIR_MODE)


def _open_append(path: Path) -> TextIO:
    flags = os.O_APPEND | os.O_CREAT | os.O_WRONLY | getattr(os, "O_CLOEXEC", 0)
    fd = os.open(path, flags, FILE_MODE)
    try:
        return os.fdopen(fd, "a", encoding="utf-8", newline="\n")
    except BaseException:
        os.close(fd)
        raise


def _rotate(path: Path) -> None:
    path.replace(path.parent / ROTATED_FILENAME)


def record(data_root: str | None, **fields: Any) -> bool:
    try:
        if not data_root or not enabled():
            return False
        line = json.dumps(
            build_record(DecisionFields(**fields)),
            separators=(",", ":"),
            ensure_ascii=False,
        )
        path = log_path(data_root)
        try:
            handle = _open_append(path)
        except (FileNotFoundError, NotADirectoryError):
            _ensure_log_dir(path.parent)
            handle = _open_append(path)
        with handle:
            handle.write(line + "\n")
            handle.flush()
            size = handle.tell()
        _restrict_mode(path, FILE_MODE)
        _restrict_mode(path.parent, DIR_MODE)
        if size >= MAX_BYTES:
            _rotate(path)
        return True
    except BaseException:
        return False
