#!/usr/bin/env python3
"""Fail-closed Claude Code PreToolUse adapter for the disk-hygiene guard.

Delegates command-safety evaluation to ``destructive_guard_core`` and wraps its
verdict in Claude Code's ``hookSpecificOutput`` / ``permissionDecision``
envelope, watchdog deadline, telemetry, decision log, and clean-run markers.

Exit-code contract (see ``main`` / ``_decide`` / ``_watchdog_fire``): only ``0``
(a deliberate JSON allow/deny decision on stdout, or a deliberate defer)
and ``2`` (a blocking deny, one-line diagnostic on stderr) are reachable.
"""

from __future__ import annotations

import contextlib
import functools
import json
import math
import os
import sys
import threading
import time
from pathlib import Path

_SCRIPT_DIR = Path(__file__).resolve().parent
_LIB_DIR = Path(__file__).resolve().parents[3] / "lib"
for _extra in (_LIB_DIR, _SCRIPT_DIR):
    if str(_extra) not in sys.path:
        sys.path.insert(0, str(_extra))

import data_root_state  # noqa: E402  (path set above; plugin-bundled module)
import destructive_guard_core  # noqa: E402  (path set above; plugin-bundled module)
import engine_grammar  # noqa: E402  (path set above; plugin-bundled module)
import guard_decision_log  # noqa: E402  (path set above; plugin-bundled module)
import guard_shell_rules  # noqa: E402  (path set above; plugin-bundled module)
import hook_telemetry  # noqa: E402  (path set above; plugin-bundled module)
import install_authority  # noqa: E402  (path set above; plugin-bundled module)
import killswitch_config  # noqa: E402  (path set above; plugin-bundled module)

_SHELL_EXPANSION_OR_OPERATOR_CHARS = guard_shell_rules.SHELL_EXPANSION_OR_OPERATOR_CHARS
_OPERATOR_LABELS = guard_shell_rules.OPERATOR_LABELS
_READONLY_SUPPORTING_BASH_HEADS = guard_shell_rules.READONLY_SUPPORTING_BASH_HEADS

_ALLOWED_ENGINE_SUBCOMMANDS = destructive_guard_core.ALLOWED_ENGINE_SUBCOMMANDS
_READONLY_ENGINE_SUBCOMMANDS = destructive_guard_core.READONLY_ENGINE_SUBCOMMANDS
_MUTATING_ENGINE_SUBCOMMANDS = destructive_guard_core.MUTATING_ENGINE_SUBCOMMANDS
_APPLY_GENERIC_REASON = destructive_guard_core.APPLY_GENERIC_REASON
_APPLY_PLAN_READ_LIMIT = destructive_guard_core.APPLY_PLAN_READ_LIMIT
_HANDOFF_APPLY_GENERIC_REASON = destructive_guard_core.HANDOFF_APPLY_GENERIC_REASON
_MUTATION_REASONS = destructive_guard_core.MUTATION_REASONS

_MODE_FLAG = "--mode"
_MODE_BELT = destructive_guard_core.MODE_BELT
_MODE_ENGINE_GATE = destructive_guard_core.MODE_ENGINE_GATE
_ENGINE_MARKER = destructive_guard_core.ENGINE_MARKER

_AUTHORIZED_DATA_ROOT_FLAG = install_authority.AUTHORIZED_DATA_ROOT_FLAG
_CLAUDE_PLUGIN_DATA_ENV = install_authority.CLAUDE_PLUGIN_DATA_ENV
_AUTHORIZED_DATA_ROOT_PLACEHOLDER = install_authority.AUTHORIZED_DATA_ROOT_PLACEHOLDER
_PLUGIN_ROOT_FLAG = install_authority.PLUGIN_ROOT_FLAG
_PLUGIN_ROOT_PLACEHOLDER = install_authority.PLUGIN_ROOT_PLACEHOLDER
_NO_DATA_ROOT_REASON = install_authority.NO_DATA_ROOT_REASON

DATA_ROOT_CHANNEL_DIRECT = install_authority.DATA_ROOT_CHANNEL_DIRECT
DATA_ROOT_CHANNEL_CACHE = install_authority.DATA_ROOT_CHANNEL_CACHE
DATA_ROOT_CHANNEL_DIRECTORY = install_authority.DATA_ROOT_CHANNEL_DIRECTORY

_RUN_MARKER_DIRNAME = data_root_state.RUN_MARKER_DIRNAME
_RUN_IDLE_TIMEOUT_SECONDS = data_root_state.RUN_IDLE_TIMEOUT_SECONDS

_UNWRITTEN_MARKER_ENV_VAR = "DISK_HYGIENE_UNWRITTEN_MARKER"
_PLUGIN_ROOT_TEXT = Path(__file__).resolve().parents[3].as_posix()
_CHECKER_HINT = (
    f'diagnose with: node "{_PLUGIN_ROOT_TEXT}/lib/prerequisites.mjs" check '
    f'"{_PLUGIN_ROOT_TEXT}"'
)
_HOOK_ID = "destructive-guard"

_plugins_cache_index = install_authority.plugins_cache_index
_cache_install_segments = install_authority.cache_install_segments
_sanitized_plugin_id = install_authority.sanitized_plugin_id
_plugin_data_root_from_root = install_authority.plugin_data_root_from_root
_account_home = install_authority.account_home
_DirectoryInstall = install_authority.DirectoryInstall
_same_or_within = install_authority._same_or_within
_argv_flag_value = install_authority.argv_flag_value
_user_settings_path_from_root = install_authority.user_settings_path_from_root
_plugin_id_from_root = install_authority.plugin_id_from_root
_display_data_root = install_authority.display_data_root
_display_path = install_authority.display_path

_literal_shell_words = guard_shell_rules.literal_shell_words
_marker_tokens = guard_shell_rules.marker_tokens
_marker_tokens_with_words = guard_shell_rules.marker_tokens_with_words
_carries_marker = guard_shell_rules.carries_marker
_powershell_without_string_data = guard_shell_rules.powershell_without_string_data
_bash_reads_only = guard_shell_rules.bash_reads_only
_parse_bracket_test_words = guard_shell_rules.parse_bracket_test_words
_absolute_bracket_test_words = guard_shell_rules.absolute_bracket_test_words
_readonly_supporting_basename = guard_shell_rules.readonly_supporting_basename
_nt_known_git_installation_roots = guard_shell_rules.nt_known_git_installation_roots
_unparsable_reason = guard_shell_rules.unparsable_reason
_display_text = guard_shell_rules.display_text
_script_path_key = guard_shell_rules.script_path_key
_apply_reason = destructive_guard_core.apply_reason
_handoff_reason = destructive_guard_core.handoff_reason
_owner_run_tail = destructive_guard_core.owner_run_tail


def decision(value: str, reason: str) -> dict[str, object]:
    payload: dict[str, object] = {
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": value,
            "permissionDecisionReason": reason,
        }
    }
    notice = _unwritten_marker_notice()
    if notice:
        payload["systemMessage"] = notice
    return payload


def _unwritten_marker_notice() -> str | None:
    marker = os.environ.get(_UNWRITTEN_MARKER_ENV_VAR)
    if not marker:
        return None
    return (
        f"disk-hygiene: this guard launch could not be recorded in "
        f"{_display_text(marker)}, so the end-of-turn check for a guard that "
        "failed silently may skip it. Make that file writable; "
        f"{_CHECKER_HINT}"
    )


def _telemetry_status_for_permission(value: str) -> str:
    return "blocked" if value == "deny" else "ok"


def _emit_guard_telemetry(
    start: float,
    tool_name: str,
    status: str,
    *,
    decision_value: str | None = None,
) -> None:
    data: dict[str, object] = {"tool": tool_name or ""}
    if decision_value is not None:
        data["decision"] = decision_value
    hook_telemetry.emit(
        "destructive-guard",
        "PreToolUse",
        status,
        start,
        data,
        os.environ.get("CLAUDE_PROJECT_DIR"),
    )


def _record_decision(
    command: str,
    tool_name: str,
    decision_value: str,
    rule: str,
    reason: str | None = None,
) -> None:
    with contextlib.suppress(BaseException):
        guard_decision_log.record(
            resolve_authorized_data_root(),
            hook=_HOOK_ID,
            decision=decision_value,
            rule=rule,
            tool=tool_name or "",
            mode=resolve_mode(),
            command=command,
            reason=reason,
        )


def _display_python() -> str:
    return install_authority.display_python()


def _trusted_config_dir() -> Path | None:
    return install_authority.trusted_config_dir(account_home_fn=_account_home)


@functools.lru_cache(maxsize=8)
def _directory_marketplace_install(plugin_root: str) -> _DirectoryInstall | None:
    return install_authority.directory_marketplace_install(
        plugin_root, config_dir=_trusted_config_dir()
    )


def _directory_install_for(plugin_root: str) -> _DirectoryInstall | None:
    if _plugins_cache_index(Path(plugin_root).parts) is not None:
        return None
    return _directory_marketplace_install(plugin_root)


@functools.lru_cache(maxsize=1)
def _plugin_cache_family_root() -> str | None:
    """Tree holding every cached version of this plugin, derived from ``__file__``."""
    return install_authority.plugin_cache_family_root(__file__)


def _within_plugin_cache_family(value: str) -> bool:
    return destructive_guard_core.within_plugin_cache_family(
        value, family_root=_plugin_cache_family_root()
    )


def _engine_script_path() -> Path:
    return Path(__file__).resolve().with_name(_ENGINE_MARKER)


def _probe_script_path() -> Path:
    return (
        Path(__file__).resolve().parents[2]
        / "setup"
        / "scripts"
        / "kill_switch_probe.py"
    )


@functools.lru_cache(maxsize=1)
def _nt_trusted_readonly_bin_roots() -> tuple[Path, ...]:
    return guard_shell_rules.compute_nt_trusted_readonly_bin_roots(
        _nt_known_git_installation_roots
    )


def _readonly_head_options(
    *, include_trusted_head: bool = False
) -> guard_shell_rules.ReadonlyHeadOptions:
    return guard_shell_rules.ReadonlyHeadOptions(
        nt_git_roots_fn=_nt_known_git_installation_roots,
        nt_trusted_roots_fn=_nt_trusted_readonly_bin_roots,
        trusted_head_fn=(
            _trusted_system_readonly_head if include_trusted_head else None
        ),
    )


def _path_under_trusted_readonly_bin(path: Path) -> bool:
    return guard_shell_rules.path_under_trusted_readonly_bin(
        path, nt_trusted_roots_fn=_nt_trusted_readonly_bin_roots
    )


def _trusted_system_readonly_head(head: str) -> bool:
    return guard_shell_rules.trusted_system_readonly_head(
        head, options=_readonly_head_options()
    )


def is_exact_readonly_supporting_command(command: str) -> bool:
    return guard_shell_rules.is_exact_readonly_supporting_command(
        command, options=_readonly_head_options(include_trusted_head=True)
    )


def _engine_gate_relevant(command: str, tool_name: str = "Bash") -> bool:
    options = guard_shell_rules.RelevanceOptions(
        engine_script=_engine_script_path(),
        within_cache_family=_within_plugin_cache_family,
        path_ops=os.path,
    )
    return guard_shell_rules.engine_gate_relevant(command, tool_name, options=options)


def _guard_context(
    *,
    mode: str | None = None,
    tool_name: str = "Bash",
    enabled: bool = True,
    authority: str | None = None,
    session_id: str | None = None,
) -> destructive_guard_core.GuardContext:
    return destructive_guard_core.GuardContext(
        mode=resolve_mode() if mode is None else mode,
        tool_name=tool_name,
        enabled=enabled,
        authorized_data_root=authority,
        session_id=session_id,
        engine_script=_engine_script_path(),
        probe_script=_probe_script_path(),
        cache_family_root=_plugin_cache_family_root(),
        code_anchor=Path(__file__).resolve(),
        run_idle_timeout_seconds=_RUN_IDLE_TIMEOUT_SECONDS,
        path_ops=os.path,
        readonly_head_options=_readonly_head_options(include_trusted_head=True),
        hooks=destructive_guard_core.EvaluationHooks(
            engine_gate_relevant_fn=_engine_gate_relevant,
        ),
    )


def _decide_context(
    *,
    mode: str,
    tool_name: str,
    enabled: bool,
    authority: str | None,
    session_id: str | None,
) -> destructive_guard_core.GuardContext:
    return destructive_guard_core.GuardContext(
        mode=mode,
        tool_name=tool_name,
        enabled=enabled,
        authorized_data_root=authority,
        session_id=session_id,
        engine_script=_engine_script_path(),
        probe_script=_probe_script_path(),
        cache_family_root=_plugin_cache_family_root(),
        code_anchor=Path(__file__).resolve(),
        run_idle_timeout_seconds=_RUN_IDLE_TIMEOUT_SECONDS,
        path_ops=os.path,
        readonly_head_options=_readonly_head_options(include_trusted_head=True),
        hooks=destructive_guard_core.EvaluationHooks(
            engine_gate_relevant_fn=_engine_gate_relevant,
            is_kill_switch_probe_fn=is_exact_kill_switch_probe,
            is_readonly_supporting_fn=is_exact_readonly_supporting_command,
            classify_engine_command_fn=classify_exact_engine_command,
            powershell_decision_fn=powershell_decision,
        ),
    )


def resolve_mode() -> str:
    value = _argv_flag_value(sys.argv[1:], _MODE_FLAG)
    return value if value in {_MODE_BELT, _MODE_ENGINE_GATE} else _MODE_BELT


def _argv_authorized_data_root(argv: list[str]) -> str | None:
    return install_authority.argv_flag_value(argv, _AUTHORIZED_DATA_ROOT_FLAG)


def _plugin_root_argument() -> str | None:
    return install_authority.parse_plugin_root_arg(sys.argv[1:])


def resolve_authorized_data_root() -> str | None:
    return resolve_authorized_data_root_channel()[0]


def resolve_authorized_data_root_channel() -> tuple[str | None, str | None]:
    auth = install_authority.resolve_install_authority(
        plugin_root=_plugin_root_argument(),
        authorized_data_root=_argv_authorized_data_root(sys.argv[1:]),
        directory_install_fn=_directory_install_for,
    )
    return auth.data_root, auth.channel


def data_root_for_plugin_root(plugin_root: str | None) -> str | None:
    return data_root_channel_for_plugin_root(plugin_root)[0]


def data_root_channel_for_plugin_root(
    plugin_root: str | None,
) -> tuple[str | None, str | None]:
    auth = install_authority.resolve_install_authority(
        plugin_root=plugin_root,
        directory_install_fn=_directory_install_for,
    )
    return auth.data_root, auth.channel


def _resolve_user_settings_path() -> Path | None:
    return install_authority.resolve_install_authority(
        plugin_root=_plugin_root_argument(),
        directory_install_fn=_directory_install_for,
    ).user_settings_path


def resolve_disk_hygiene_enabled() -> bool:
    plugin_root = _plugin_root_argument()
    plugin_id = _plugin_id_from_root(plugin_root) if plugin_root else None
    return killswitch_config.resolve_effective(
        _resolve_user_settings_path(),
        killswitch_config.managed_settings_path(),
        plugin_id,
    )


def launch_disclosure(plugin_root: str | None) -> dict[str, str | None]:
    return install_authority.launch_disclosure(
        plugin_root,
        directory_install_fn=_directory_install_for,
    )


def classify_exact_engine_command(command: str, authority: str | None) -> str | None:
    return destructive_guard_core.classify_exact_engine_command(
        command, authority, context=_guard_context(authority=authority)
    )


def is_exact_engine_apply(command: str, authority: str | None) -> bool:
    return classify_exact_engine_command(command, authority) == "apply"


def is_exact_kill_switch_probe(command: str) -> bool:
    return destructive_guard_core.is_exact_kill_switch_probe(
        command, context=_guard_context()
    )


def powershell_decision(command: str, enabled: bool) -> tuple[str, str] | None:
    return guard_shell_rules.powershell_decision(
        command,
        enabled=enabled,
        is_engine_relevant=_engine_gate_relevant,
    )


def _engine_mismatch_reason(command: str, authority: str | None) -> str:
    return destructive_guard_core.engine_mismatch_reason(
        command, authority, context=_guard_context(authority=authority)
    )


def _bash_denial_guidance(
    authority: str | None,
    mode: str | None = None,
    command: str | None = None,
    enabled: bool = True,
) -> str:
    resolved = resolve_mode() if mode is None else mode
    return destructive_guard_core.bash_denial_guidance(
        authority,
        mode=resolved,
        command=command,
        context=_guard_context(mode=resolved, authority=authority, enabled=enabled),
    )


def _run_marker_path(authority: str, session_id: str) -> Path:
    return data_root_state.CleanRunStore(authority).marker_path(session_id)


def _preview_plan_file(words: list[str]) -> str | None:
    plan = _argv_flag_value(words, "--plan")
    if plan:
        return plan
    snapshot = _argv_flag_value(words, "--snapshot")
    tier = _argv_flag_value(words, "--tier")
    return (
        engine_grammar.inline_plan_path(snapshot, tier) if snapshot and tier else None
    )


def _record_run_step(
    command: str, command_kind: str, authority: str | None, session_id: str | None
) -> None:
    if not authority or not session_id:
        return
    with contextlib.suppress(Exception):
        store = data_root_state.CleanRunStore(
            authority, idle_timeout_seconds=_RUN_IDLE_TIMEOUT_SECONDS
        )
        words = _literal_shell_words(command) or []
        if command_kind == "preview" or command_kind in _MUTATING_ENGINE_SUBCOMMANDS:
            ends_with = (
                _preview_plan_file(words)
                if command_kind == "preview"
                else _argv_flag_value(words, "--report")
            )
            if not ends_with:
                return
            ends_with = os.fspath(Path(ends_with).expanduser().resolve(strict=False))
            store.record_step(
                session_id,
                ends_with,
                manual_lane_check=lambda marker: _manual_lane_open(
                    marker, authority, session_id
                ),
            )
        elif command_kind == "handoff-verify":
            store.record_step(session_id, None)
        else:
            store.record_step(session_id, None, touch_only=True)


def _manual_lane_open(marker: Path, authority: str, session_id: str) -> bool:
    if not _run_open(authority, session_id):
        return False
    try:
        return json.loads(marker.read_text(encoding="utf-8"))["ends_with"] is None
    except Exception:  # noqa: BLE001 - an unreadable marker keeps the run
        return True


def _run_open(authority: str | None, session_id: str | None) -> bool:
    if not authority or not session_id:
        return True
    return data_root_state.CleanRunStore(
        authority, idle_timeout_seconds=_RUN_IDLE_TIMEOUT_SECONDS
    ).is_open(session_id)


_WATCHDOG_ENV_VAR = "DISK_HYGIENE_GUARD_WATCHDOG_SECONDS"
_WATCHDOG_DEFAULT_SECONDS = 10.0

_EMIT_LOCK = threading.Lock()
_DECISION_EMITTED = False
_COMMAND_UNDER_DECISION: str | None = None
_tool_under_decision = ""
_EMIT_LOCK_WAIT_SECONDS = 0.5
_INVOCATION_TOKEN: object | None = None
_MAIN_RESULT: int | None = None

_DECLARED_HOOK_TIMEOUT_SECONDS = 60.0
_HOOK_STARTUP_HEADROOM_SECONDS = 10.0
_WATCHDOG_MAX_SECONDS = _DECLARED_HOOK_TIMEOUT_SECONDS - _HOOK_STARTUP_HEADROOM_SECONDS


def _emit_decision(payload: dict[str, object]) -> bool:
    global _DECISION_EMITTED
    with _EMIT_LOCK:
        if _DECISION_EMITTED:
            return False
        _DECISION_EMITTED = True
        print(json.dumps(payload))
        return True


def _emit_notice_only() -> None:
    notice = _unwritten_marker_notice()
    if notice:
        _emit_decision({"systemMessage": notice})


def _publish_command_for_watchdog(command: str, tool_name: str = "") -> None:
    global _COMMAND_UNDER_DECISION, _tool_under_decision
    with _EMIT_LOCK:
        _COMMAND_UNDER_DECISION = command
        _tool_under_decision = tool_name


def _reset_decision_state(main_result: int | None = None) -> None:
    global _DECISION_EMITTED, _COMMAND_UNDER_DECISION, _INVOCATION_TOKEN
    global _MAIN_RESULT, _tool_under_decision
    with _EMIT_LOCK:
        _DECISION_EMITTED = False
        _COMMAND_UNDER_DECISION = None
        _tool_under_decision = ""
        _INVOCATION_TOKEN = None
        _MAIN_RESULT = main_result


def _watchdog_seconds() -> float:
    raw = os.environ.get(_WATCHDOG_ENV_VAR)
    if not raw:
        return _WATCHDOG_DEFAULT_SECONDS
    try:
        value = float(raw)
    except ValueError:
        return _WATCHDOG_DEFAULT_SECONDS
    if not math.isfinite(value) or value <= 0:
        return _WATCHDOG_DEFAULT_SECONDS
    return min(value, _WATCHDOG_MAX_SECONDS)


def _write_diagnostic(message: str) -> None:
    """Write a deny diagnostic to stderr without ever preempting exit 2."""
    try:
        print(message, file=sys.stderr, flush=True)
    except BaseException:  # noqa: BLE001 -- deny must outrank the diagnostic
        _discard_stream(sys.stderr)


def _discard_stream(stream: object) -> None:
    with contextlib.suppress(BaseException):
        target_fd = stream.fileno()
        null_fd = os.open(os.devnull, os.O_WRONLY)
        try:
            os.dup2(null_fd, target_fd)
        finally:
            if null_fd != target_fd:
                os.close(null_fd)


def _watchdog_marker_present(command: str | None) -> bool:
    if command is None:
        return True
    try:
        return any(_carries_marker(token) for token in _marker_tokens(command))
    except BaseException:  # noqa: BLE001 -- an unclassifiable command is not safe
        return True


def _watchdog_fire(deadline: float) -> None:
    """Hard-exit watchdog: fail closed unless engine-gate sees a marker-free command."""
    deny_diagnostic = (
        f"destructive_guard: internal deadline of {deadline:g}s exceeded; "
        f"denying by default. Raise {_WATCHDOG_ENV_VAR} (up to "
        f"{_WATCHDOG_MAX_SECONDS:g}s) if this guard legitimately needs longer "
        "on this filesystem."
    )

    if not _EMIT_LOCK.acquire(timeout=_EMIT_LOCK_WAIT_SECONDS):
        _write_diagnostic(deny_diagnostic)
        os._exit(2)  # noqa: SLF001 -- hard exit is the point; see docstring
        return

    global _DECISION_EMITTED
    try:
        token = getattr(
            threading.current_thread(), "guard_invocation_token", _INVOCATION_TOKEN
        )
        if token is not _INVOCATION_TOKEN:
            with contextlib.suppress(BaseException):
                sys.stdout.flush()
            os._exit(  # noqa: SLF001 -- hard exit is the point; see docstring
                _MAIN_RESULT if _MAIN_RESULT is not None else 2
            )
            return

        command = _COMMAND_UNDER_DECISION

        if _DECISION_EMITTED:
            with contextlib.suppress(BaseException):
                sys.stdout.flush()
            os._exit(0)  # noqa: SLF001 -- hard exit is the point; see docstring
            return

        if (
            resolve_mode() != _MODE_ENGINE_GATE
            or command is None
            or _watchdog_marker_present(command)
        ):
            _write_diagnostic(deny_diagnostic)
            os._exit(2)  # noqa: SLF001 -- hard exit is the point; see docstring
            return

        _DECISION_EMITTED = True
        with contextlib.suppress(BaseException):
            print(
                json.dumps(
                    decision(
                        "deny",
                        f"disk-hygiene could not finish checking this command "
                        f"within {deadline:g}s; it names no disk-hygiene engine "
                        f"script. Raise {_WATCHDOG_ENV_VAR} (up to "
                        f"{_WATCHDOG_MAX_SECONDS:g}s) if this host is slow. "
                        + _owner_run_tail(command, _tool_under_decision),
                    )
                )
            )
            sys.stdout.flush()
        os._exit(0)  # noqa: SLF001 -- hard exit is the point; see docstring
        return
    finally:
        _EMIT_LOCK.release()


def _settle(
    command: str,
    tool_name: str,
    start: float,
    verdict: destructive_guard_core.GuardDecision,
) -> int:
    _emit_decision(decision(verdict.decision, verdict.reason))
    _emit_guard_telemetry(
        start,
        tool_name,
        _telemetry_status_for_permission(verdict.decision),
        decision_value=verdict.decision,
    )
    _record_decision(command, tool_name, verdict.decision, verdict.rule, verdict.reason)
    return 0


def _stand_down(command: str, tool_name: str, start: float) -> int:
    _emit_guard_telemetry(start, tool_name, "ok")
    _record_decision(
        command, tool_name, guard_decision_log.DECISION_NONE, "belt-no-open-run"
    )
    return 0


def _decide(
    command: str, tool_name: str, start: float, session_id: str | None = None
) -> int:
    mode = resolve_mode()
    if mode == _MODE_ENGINE_GATE and not _engine_gate_relevant(command, tool_name):
        _emit_notice_only()
        return 0

    enabled = resolve_disk_hygiene_enabled()
    authority = resolve_authorized_data_root()
    verdict = destructive_guard_core.evaluate_command(
        command,
        _decide_context(
            mode=mode,
            tool_name=tool_name,
            enabled=enabled,
            authority=authority,
            session_id=session_id,
        ),
    )

    if verdict.record_run_step and verdict.command_kind:
        _record_run_step(command, verdict.command_kind, authority, session_id)
    if verdict.rule == "belt-no-open-run":
        return _stand_down(command, tool_name, start)
    if verdict.rule == "powershell-no-flagged-spelling":
        _emit_guard_telemetry(start, tool_name, "ok")
        _record_decision(
            command,
            tool_name,
            guard_decision_log.DECISION_NONE,
            verdict.rule,
        )
        _emit_notice_only()
        return 0
    return _settle(command, tool_name, start, verdict)


def main() -> int:
    start = time.perf_counter()
    _reset_decision_state()
    deadline = _watchdog_seconds()
    watchdog: threading.Timer | None = None
    result = 2
    global _INVOCATION_TOKEN
    token = object()
    with _EMIT_LOCK:
        _INVOCATION_TOKEN = token
    try:
        watchdog = threading.Timer(deadline, _watchdog_fire, args=(deadline,))
        watchdog.guard_invocation_token = token  # type: ignore[attr-defined]
        watchdog.daemon = True
        watchdog.start()
        tool_name = ""
        try:
            payload = json.load(sys.stdin)
            tool_name = payload.get("tool_name", "")
            command = payload["tool_input"]["command"]
            if not isinstance(command, str):
                raise TypeError("command is not text")
            _publish_command_for_watchdog(command, str(tool_name))
        except (KeyError, TypeError, ValueError, json.JSONDecodeError) as exc:
            reason = f"disk-hygiene guard could not validate the shell call: {exc}"
            _emit_decision(decision("deny", reason))
            _emit_guard_telemetry(
                start,
                str(tool_name),
                "blocked",
                decision_value="deny",
            )
            _record_decision("", str(tool_name), "deny", "unparsable-payload", reason)
            result = 0
            return result
        session_id = payload.get("session_id")
        result = _decide(
            command,
            tool_name,
            start,
            session_id if isinstance(session_id, str) else None,
        )
        return result
    except BaseException as exc:
        _emit_guard_telemetry(start, "", "error")
        diagnostic = (
            f"destructive_guard: internal error, denying by default "
            f"({type(exc).__name__}: {exc})"
        )
        _write_diagnostic(diagnostic)
        _record_decision("", "", "deny", "internal-error", diagnostic)
        result = 2
        return result
    finally:
        if watchdog is not None:
            watchdog.cancel()
        with contextlib.suppress(BaseException):
            sys.stdout.flush()
        _reset_decision_state(result)


if __name__ == "__main__":
    _exit_code = main()
    try:
        sys.stdout.flush()
    except BaseException:
        _write_diagnostic(
            "destructive_guard: the decision could not be written to stdout; "
            "denying by default."
        )
        _discard_stream(sys.stdout)
        _exit_code = 2
    with contextlib.suppress(BaseException):
        sys.stderr.flush()
    # os._exit, not SystemExit: a failed shutdown flush would turn a blocking 2 into 120.
    os._exit(_exit_code)  # noqa: SLF001
