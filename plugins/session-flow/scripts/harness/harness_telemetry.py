from __future__ import annotations

import sys
from collections import Counter
from collections.abc import Mapping, Sequence
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import claude_cli

EFFORT_LEVELS: tuple[str, ...] = ("low", "medium", "high", "xhigh", "max")
EFFORT_ENV_VAR = "CLAUDE_CODE_EFFORT_LEVEL"
EFFORT_UNSET = "unset"
EFFORT_UNRECORDED = "unrecorded"
MODEL_UNRECORDED = "unrecorded"
CLI_VERSION_UNKNOWN = "unknown"


def validate_effort(value: str | None) -> str | None:
    if value is None:
        return None
    if value not in EFFORT_LEVELS:
        allowed = ", ".join(EFFORT_LEVELS)
        raise ValueError(f"invalid effort {value!r}; expected one of {allowed}")
    return value


def effort_cli_args(effort: str | None) -> list[str]:
    validated = validate_effort(effort)
    return ["--effort", validated] if validated is not None else []


def with_effort_env(env: dict[str, str], effort: str | None) -> dict[str, str]:
    if (validated := validate_effort(effort)) is not None:
        env[EFFORT_ENV_VAR] = validated
    return env


def with_effort_settings(doc: dict[str, Any], effort: str | None) -> dict[str, Any]:
    if (validated := validate_effort(effort)) is not None:
        doc["env"] = {**dict(doc.get("env") or {}), EFFORT_ENV_VAR: validated}
    return doc


def with_effort_command(cmd: list[str], effort: str | None) -> list[str]:
    extra = effort_cli_args(effort)
    out = list(cmd)
    if not extra:
        return out
    if "--model" in out:
        index = out.index("--model") + 2
        out[index:index] = extra
    else:
        out[-1:-1] = extra
    return out


def resolve_effort(
    explicit: str | None,
    env: Mapping[str, str] | None = None,
    *,
    scrub_env: bool = False,
) -> str:
    validated = validate_effort(explicit)
    if not scrub_env and env is not None:
        inherited = (env.get(EFFORT_ENV_VAR) or "").strip()
        if inherited:
            return inherited
    if validated is not None:
        return validated
    return EFFORT_UNSET


def format_cli_version(version: tuple[int, int, int] | None) -> str:
    if version is None:
        return CLI_VERSION_UNKNOWN
    return f"{version[0]}.{version[1]}.{version[2]}"


def probe_claude_version(claude: str) -> str:
    return format_cli_version(claude_cli.claude_version(claude))


def cli_version_from_events(events: Sequence[Mapping[str, Any]]) -> str | None:
    for event in events:
        if event.get("type") == "system" and event.get("subtype") == "init":
            version = event.get("claude_code_version")
            if isinstance(version, str) and version.strip():
                return version.strip()
    return None


def classify_hop_cap(result: Mapping[str, Any]) -> str:
    timeout_layer = str(result.get("timeout_layer") or "").strip().lower()
    subtype = str(result.get("subtype") or "").strip().lower()
    terminal_reason = str(result.get("terminal_reason") or "").strip().lower()

    if timeout_layer == "kill_tree":
        return "capped:kill_tree"
    if timeout_layer == "cli":
        return "capped:cli_timeout"
    if subtype == "error_timeout":
        return "capped:kill_tree"
    if subtype == "error_max_turns" or terminal_reason == "max_turns":
        return "capped:max_turns"
    if subtype == "error_max_budget_usd" or terminal_reason in (
        "budget_exhausted",
        "max_budget_usd",
        "budget",
    ):
        return "capped:max_budget_usd"
    if (
        terminal_reason in ("timeout", "cli_timeout", "max_duration")
        or "timeout" in subtype
    ):
        return "capped:cli_timeout"
    return "no"


def is_capped(value: str) -> bool:
    return value.startswith("capped:")


def format_hop_summary_cap_detail(capped_values: Sequence[str]) -> str:
    capped = [value for value in capped_values if is_capped(value)]
    if not capped:
        return ", 0 capped"
    counts = Counter(capped)
    breakdown = ", ".join(f"{kind}={count}" for kind, count in sorted(counts.items()))
    return f", {len(capped)} capped ({breakdown})"


def _field_mismatch_warnings(
    file_rows: Sequence[tuple[str, Sequence[Mapping[str, Any]]]],
    field: str,
    unrecorded: str,
    *,
    scope: str | None = None,
) -> list[str]:
    qualifier = f" ({scope})" if scope else ""
    non_empty: list[tuple[str, list[str]]] = []
    for label, rows in file_rows:
        if not rows:
            continue
        values = sorted(
            {
                (str(row[field]).strip() or unrecorded)
                if row.get(field)
                else unrecorded
                for row in rows
            }
        )
        non_empty.append((label, values))
    if len(non_empty) > 1:
        all_values = {value for _, values in non_empty for value in values}
        if len(all_values) > 1:
            detail = ", ".join(
                f"{label}={','.join(values)}" for label, values in non_empty
            )
            return [
                f"WARNING: {field} mismatch{qualifier} across compared files: {detail}"
            ]
    elif len(non_empty) == 1:
        label, values = non_empty[0]
        if len(values) > 1:
            return [
                f"WARNING: {field} mismatch{qualifier} within {label}: {', '.join(values)}"
            ]
    return []


def effort_mismatch_warnings(
    file_rows: Sequence[tuple[str, Sequence[Mapping[str, Any]]]],
) -> list[str]:
    return _field_mismatch_warnings(file_rows, "effort", EFFORT_UNRECORDED)


def model_mismatch_warnings(
    file_rows: Sequence[tuple[str, Sequence[Mapping[str, Any]]]],
) -> list[str]:
    return _field_mismatch_warnings(file_rows, "model", MODEL_UNRECORDED)


def judge_model_mismatch_warnings(
    file_rows: Sequence[tuple[str, Sequence[Mapping[str, Any]]]],
) -> list[str]:
    return _field_mismatch_warnings(file_rows, "judge_model", MODEL_UNRECORDED)


def reader_model_mismatch_warnings(
    file_rows: Sequence[tuple[str, Sequence[Mapping[str, Any]]]],
) -> list[str]:
    readers = sorted(
        {
            str(row.get("reader") or "").strip() or "unknown"
            for _, rows in file_rows
            for row in rows
        }
    )
    warnings: list[str] = []
    for reader in readers:
        scoped = [
            (
                label,
                [
                    row
                    for row in rows
                    if (str(row.get("reader") or "").strip() or "unknown") == reader
                ],
            )
            for label, rows in file_rows
        ]
        warnings.extend(
            _field_mismatch_warnings(
                scoped, "reader_model", MODEL_UNRECORDED, scope=reader
            )
        )
    return warnings
