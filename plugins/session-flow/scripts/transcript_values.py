# GENERATED from lib/transcript_values.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Values every transcript reader shares: entrypoint classes, timestamps, version order, and census helpers.

- `AUTOMATED_ENTRYPOINTS`: the `entrypoint` values of headless and Agent SDK runs;
  `UNKNOWN_ENTRYPOINT` stands in for a session that records none.
- `epoch(value)` is an ISO-8601 timestamp as epoch seconds, a naive one read as UTC; None when not one.
- `version_key(version)` orders Claude Code version strings numerically.

Callers put this directory on `sys.path` and `import transcript_values`. Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import functools
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Protocol, cast

__all__ = [
    "AUTOMATED_ENTRYPOINTS",
    "CENSUS_DEPTH",
    "CENSUS_LABEL",
    "DATA_MAPS",
    "DYNAMIC_KEY",
    "UNKNOWN_ENTRYPOINT",
    "_DispatchScan",
    "_is_tool_result",
    "_iso",
    "_key_paths",
    "_label",
    "_norm_key",
    "_number",
    "_obj",
    "_percentile",
    "_relpath",
    "census_keys",
    "epoch",
    "version_key",
]

UNKNOWN_ENTRYPOINT = "unknown"
# Headless and Agent SDK `entrypoint` values, as the `app.entrypoint` attribute lists them:
# https://code.claude.com/docs/en/monitoring-usage#standard-attributes
AUTOMATED_ENTRYPOINTS = frozenset({"sdk-cli", "sdk-ts", "sdk-py"})

CENSUS_DEPTH = 3
DYNAMIC_KEY = re.compile(r"^(toolu_|srvtoolu_|call_)|[/\\\s?:]|^[0-9a-f-]{16,}$|^\d+$")
DATA_MAPS = frozenset({"trackedFileBackups", "answers", "wireToolInputs"})
CENSUS_LABEL = re.compile(r"[A-Za-z0-9_.:-]{1,64}")


def epoch(value: object) -> float | None:
    if not isinstance(value, str):
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    return (
        parsed if parsed.tzinfo else parsed.replace(tzinfo=timezone.utc)
    ).timestamp()


def version_key(version: str) -> tuple[int, ...]:
    return tuple(
        int("".join(c for c in part if c.isdigit()) or 0) for part in version.split(".")
    )


class _KeyScrubber(Protocol):
    def key(self, text: str) -> str: ...


def _obj(value: object) -> dict[str, Any]:
    return cast(dict[str, Any], value) if isinstance(value, dict) else {}


def _is_tool_result(content: object) -> bool:
    if not isinstance(content, list) or not content:
        return False
    items = cast(list[object], content)
    return all(
        isinstance(block, dict)
        and cast(dict[str, Any], block).get("type") == "tool_result"
        for block in items
    )


class _DispatchScan:
    """Per-subagent dispatch turn counts and stop/resume signals for `subagents.dispatches`."""

    def __init__(self, agent_type: str | None) -> None:
        self.agent_type = agent_type
        self.first_ts: object = None
        self.ids: set[str] = set()
        self.last_stop: str | None = None
        self.hit_max_turns = False
        self.resumed_after_turn: int | None = None
        self.resumed_after_max_turns = False

    def add(self, record: dict[str, Any]) -> None:
        if not self.first_ts:
            self.first_ts = record.get("timestamp")
        message = _obj(record.get("message"))
        kind = record.get("type")
        msg_id = message.get("id")
        if kind == "assistant" and isinstance(msg_id, str) and msg_id:
            self.ids.add(msg_id)
            stop = message.get("stop_reason")
            self.last_stop = stop if isinstance(stop, str) else None
            if self.last_stop == "max_turns":
                self.hit_max_turns = True
        elif kind == "user" and not _is_tool_result(message.get("content")):
            if self.ids:
                self.resumed_after_turn = len(self.ids)
            if self.hit_max_turns:
                self.resumed_after_max_turns = True

    def row(self, scrub: _KeyScrubber) -> dict[str, Any]:
        day = (
            self.first_ts[:10]
            if isinstance(self.first_ts, str) and len(self.first_ts) >= 10
            else "unknown"
        )
        return {
            "agent_type": scrub.key(self.agent_type)
            if self.agent_type is not None
            else None,
            "date": day,
            "turns": len(self.ids),
            "last_stop_reason": self.last_stop,
            "hit_max_turns": self.hit_max_turns,
            "resumed_after_turn": self.resumed_after_turn,
            "resumed_after_max_turns": self.resumed_after_max_turns,
        }


def _number(value: object) -> float:
    return (
        value if isinstance(value, (int, float)) and not isinstance(value, bool) else 0
    )


def _iso(epoch_seconds: float | None) -> str | None:
    if epoch_seconds is None:
        return None
    return datetime.fromtimestamp(epoch_seconds, timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )


def _percentile(values: list[float], fraction: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, round(fraction * (len(ordered) - 1)))]


def _relpath(path: str, cwd: str | None) -> str:
    if cwd:
        try:
            return Path(path).relative_to(cwd).as_posix()
        except ValueError:
            pass
    return path


@functools.lru_cache(maxsize=4096)
def _norm_key(key: str, parent: str) -> str:
    return (
        "<*>"
        if parent in DATA_MAPS or len(key) > 40 or DYNAMIC_KEY.search(key)
        else key
    )


def _key_paths(obj: object, prefix: str, depth: int, out: set[str]) -> None:
    if depth >= CENSUS_DEPTH:
        return
    if isinstance(obj, dict):
        parent = prefix.rsplit(".", 1)[-1]
        for key, value in cast(dict[object, object], obj).items():
            path = (
                f"{prefix}.{_norm_key(str(key), parent)}"
                if prefix
                else _norm_key(str(key), parent)
            )
            out.add(path)
            if parent not in DATA_MAPS:
                _key_paths(value, path, depth + 1, out)
    elif isinstance(obj, list):
        for item in cast(list[object], obj)[:50]:
            if isinstance(item, dict):
                mapping = cast(dict[object, object], item)
                kind = mapping.get("type")
                base = f"{prefix}[]" + (f"<{kind}>" if isinstance(kind, str) else "")
                for key, value in mapping.items():
                    path = f"{base}.{_norm_key(str(key), '')}"
                    out.add(path)
                    _key_paths(value, path, depth + 1, out)


def _label(value: object) -> str:
    text = str(value)
    return text if CENSUS_LABEL.fullmatch(text) else "<other>"


def _kind_census_keys(
    kind: str, record: dict[str, Any], message: dict[str, Any]
) -> list[str]:
    keys: list[str] = []
    if kind == "system":
        keys.append(f"system_subtype:{_label(record.get('subtype'))}")
    elif kind == "attachment":
        attachment = record.get("attachment")
        val = (
            cast(dict[str, Any], attachment).get("type")
            if isinstance(attachment, dict)
            else attachment
        )
        keys.append(f"attachment_type:{_label(val)}")
    elif kind == "assistant":
        for key, value in _obj(message.get("usage")).items():
            keys.append(f"usage_key:{key}")
            keys.extend(f"usage_key:{key}.{inner}" for inner in _obj(value))
        if "error" in record:
            keys.append(f"assistant_error:{_label(record.get('error'))}")
        if "effort" in record:
            keys.append(f"effort_value:{_label(record.get('effort'))}")
    elif kind == "user" and "toolDenialKind" in record:
        keys.append(f"denial_kind:{_label(record.get('toolDenialKind'))}")
    return keys


def census_keys(record: dict[str, Any]) -> tuple[str, list[str]]:
    raw_kind = record.get("type")
    kind = raw_kind if isinstance(raw_kind, str) else "<none>"
    message = _obj(record.get("message"))
    raw_ver = record.get("version")
    version = raw_ver if isinstance(raw_ver, str) else "unknown"
    model = "*"
    if kind == "assistant":
        raw_model = message.get("model")
        model = raw_model if isinstance(raw_model, str) else "unknown"
    paths: set[str] = set()
    _key_paths(record, "", 0, paths)
    keys = [
        f"record_type:{kind}",
        *(f"key_path:{kind}:{p}" for p in paths),
        *_kind_census_keys(kind, record, message),
    ]
    return f"{version}|{model}", keys
