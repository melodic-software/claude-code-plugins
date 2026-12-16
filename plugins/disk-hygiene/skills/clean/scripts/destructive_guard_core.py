#!/usr/bin/env python3
"""Harness-agnostic command-safety evaluator and portable CLI for disk-hygiene.

Evaluates a shell command against disk-hygiene's fail-closed allowlist and
returns a structured ``allow`` / ``deny`` decision with zero harness
envelope coupling. External harnesses and CI can invoke this module directly
via ``--command`` (or ``--command-stdin``) and consume the JSON verdict on
stdout.
"""

from __future__ import annotations

import argparse
import json
import os
import stat
import sys
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Literal, cast

_PLUGIN_ROOT = Path(__file__).resolve().parents[3]
_LIB_DIR = _PLUGIN_ROOT / "lib"
if str(_LIB_DIR) not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import data_root_state  # noqa: E402
import engine_grammar  # noqa: E402
import guard_shell_rules  # noqa: E402
import install_authority  # noqa: E402

DecisionValue = Literal["allow", "deny"]

owner_run_tail = cast("Callable[[str, str], str]", guard_shell_rules.owner_run_tail)
_display_text = cast("Callable[[str], str]", guard_shell_rules.display_text)

MODE_BELT = "belt"
MODE_ENGINE_GATE = "engine-gate"
ENGINE_MARKER = guard_shell_rules.ENGINE_MARKER

ALLOWED_ENGINE_SUBCOMMANDS = engine_grammar.SUBCOMMAND_NAMES
READONLY_ENGINE_SUBCOMMANDS = frozenset(
    {"scan", "inventory", "preview", "handoff-verify", "catalog"}
)
MUTATING_ENGINE_SUBCOMMANDS = frozenset({"apply", "handoff-apply"})

RUN_IDLE_TIMEOUT_SECONDS = data_root_state.RUN_IDLE_TIMEOUT_SECONDS
NO_DATA_ROOT_REASON = install_authority.NO_DATA_ROOT_REASON

APPLY_GENERIC_REASON = (
    "disk-hygiene is ready to apply one exact, previewed tier. Only the owner "
    "runs it, after checking it matches the tier and paths the preview just showed."
)
HANDOFF_APPLY_GENERIC_REASON = (
    "disk-hygiene is ready to re-verify and remove the approved paths of one "
    "tier. Only the owner runs it, after checking it matches the tier and "
    "paths the report just showed."
)
APPLY_PLAN_READ_LIMIT = 1 << 20
APPLY_SNAPSHOT_READ_LIMIT = 16 << 20


def default_engine_script_path() -> Path:
    return Path(__file__).resolve().with_name(ENGINE_MARKER)


def default_probe_script_path() -> Path:
    return (
        Path(__file__).resolve().parents[2]
        / "setup"
        / "scripts"
        / "kill_switch_probe.py"
    )


@dataclass(frozen=True)
class EvaluationHooks:
    """Optional callable seams for host adapters and call-graph fault tests."""

    engine_gate_relevant_fn: Callable[[str, str], bool] | None = None
    is_kill_switch_probe_fn: Callable[[str], bool] | None = None
    is_readonly_supporting_fn: Callable[[str], bool] | None = None
    classify_engine_command_fn: Callable[[str, str | None], str | None] | None = None
    powershell_decision_fn: Callable[[str, bool], tuple[str, str] | None] | None = None


class _UnsetType:
    pass


_UNSET_CACHE_FAMILY = _UnsetType()


@dataclass(frozen=True)
class GuardContext:
    """Explicit inputs for one harness-agnostic command evaluation."""

    mode: str = MODE_BELT
    tool_name: str = "Bash"
    enabled: bool = True
    authorized_data_root: str | None = None
    cwd: Path | str | None = None
    session_id: str | None = None
    run_open: bool | None = None
    engine_script: Path | None = None
    probe_script: Path | None = None
    python_executable: str | None = None
    cache_family_root: str | None | _UnsetType = _UNSET_CACHE_FAMILY
    code_anchor: Path | None = None
    run_idle_timeout_seconds: float = RUN_IDLE_TIMEOUT_SECONDS
    path_ops: guard_shell_rules.PathOps = guard_shell_rules.DEFAULT_PATH_OPS
    readonly_head_options: guard_shell_rules.ReadonlyHeadOptions | None = None
    hooks: EvaluationHooks | None = None

    def normalized_mode(self) -> str:
        return self.mode if self.mode in {MODE_BELT, MODE_ENGINE_GATE} else MODE_BELT

    def resolved_cwd(self) -> Path | None:
        if self.cwd is None:
            return None
        return Path(self.cwd).expanduser().resolve(strict=False)

    def resolved_engine_script(self) -> Path:
        return (
            self.engine_script
            if self.engine_script is not None
            else default_engine_script_path()
        )

    def resolved_probe_script(self) -> Path:
        return (
            self.probe_script
            if self.probe_script is not None
            else default_probe_script_path()
        )

    def resolved_python(self) -> str:
        return self.python_executable or sys.executable

    def resolved_code_anchor(self) -> Path:
        return (
            self.code_anchor
            if self.code_anchor is not None
            else self.resolved_engine_script()
        )

    def resolved_cache_family_root(self) -> str | None:
        if isinstance(self.cache_family_root, _UnsetType):
            return install_authority.plugin_cache_family_root(
                self.resolved_code_anchor()
            )
        return self.cache_family_root


@dataclass(frozen=True)
class GuardDecision:
    """Structured verdict produced by ``evaluate_command``."""

    decision: DecisionValue
    rule: str
    reason: str
    mode: str
    tool: str
    deferred: bool = False
    command_kind: str | None = None
    record_run_step: bool = False

    def to_dict(self) -> dict[str, object]:
        return {
            "decision": self.decision,
            "rule": self.rule,
            "reason": self.reason,
            "deferred": self.deferred,
            "mode": self.mode,
            "tool": self.tool,
            "command_kind": self.command_kind,
        }


def _data_root_key(value: str, *, cwd: Path | None = None) -> str:
    candidate = Path(value).expanduser()
    if cwd is not None and not candidate.is_absolute():
        candidate = cwd / candidate
    return guard_shell_rules.normalize_case(os.fspath(candidate.resolve(strict=False)))


def _is_current_python(value: str, python_executable: str) -> bool:
    candidate_path = Path(value)
    if not candidate_path.is_absolute():
        return False
    try:
        runtime = Path(python_executable).resolve(strict=True)
        candidate = candidate_path.absolute()
        return guard_shell_rules.normalize_case(
            os.fspath(candidate)
        ) == guard_shell_rules.normalize_case(
            os.fspath(runtime)
        ) and candidate.samefile(runtime)
    except OSError:
        return False


def _cached_version(
    value: str | Path, family_root: str | None
) -> tuple[int, ...] | None:
    if family_root is None:
        return None
    try:
        relative = Path(value).resolve(strict=True).relative_to(Path(family_root))
        return tuple(int(part) for part in relative.parts[0].split("."))
    except (OSError, ValueError, IndexError):
        return None


def is_newer_cached_engine(
    value: str,
    *,
    family_root: str | None,
    code_anchor: Path | None = None,
    cwd: Path | None = None,
) -> bool:
    """True when ``value`` is this plugin's engine from a newer cached version."""
    candidate = Path(value)
    if cwd is not None and not candidate.is_absolute():
        candidate = cwd / candidate
    anchor = code_anchor if code_anchor is not None else Path(__file__).resolve()
    theirs = _cached_version(candidate, family_root)
    ours = _cached_version(anchor, family_root)
    return (
        theirs is not None
        and ours is not None
        and theirs > ours
        and candidate.name.casefold() == ENGINE_MARKER
    )


def within_plugin_cache_family(
    value: str,
    *,
    family_root: str | None,
    cwd: Path | None = None,
) -> bool:
    if family_root is None:
        return False
    candidate_path = Path(value)
    if cwd is not None and not candidate_path.is_absolute():
        candidate_path = cwd / candidate_path
    try:
        candidate = candidate_path.resolve(strict=True)
    except OSError:
        return False
    return data_root_state.is_within(candidate, Path(family_root))


def _is_authorized_data_root(
    value: str, authority: str | None, *, cwd: Path | None = None
) -> bool:
    return bool(authority) and _data_root_key(value, cwd=cwd) == _data_root_key(
        authority
    )


def _is_authorized_data_root_file(value: str, authority: str | None) -> bool:
    if not authority:
        return False
    return data_root_state.DataRoot(authority).is_authorized_file(value)


def _engine_external_checks(
    authority: str | None, *, cwd: Path | None = None
) -> dict[str, object]:
    def check_root(value: str) -> bool:
        return _is_authorized_data_root(value, authority, cwd=cwd)

    def check_file(value: str) -> bool:
        return _is_authorized_data_root_file(value, authority)

    return {
        engine_grammar.AUTHORIZED_DATA_ROOT: check_root,
        engine_grammar.AUTHORIZED_DATA_ROOT_FILE: check_file,
    }


def classify_exact_engine_command(
    command: str,
    authority: str | None,
    *,
    context: GuardContext | None = None,
) -> str | None:
    """Return the subcommand name for one canonical engine invocation, else None."""
    ctx = context or GuardContext()
    tokens = guard_shell_rules.literal_shell_words(command)
    if tokens is None:
        return None
    if len(tokens) < 3 or not _is_current_python(tokens[0], ctx.resolved_python()):
        return None
    cwd = ctx.resolved_cwd()
    engine_key = guard_shell_rules.script_path_key(str(ctx.resolved_engine_script()))
    if guard_shell_rules.script_path_key(tokens[1], cwd=cwd) != engine_key:
        return None
    subcommand = tokens[2]
    if subcommand not in ALLOWED_ENGINE_SUBCOMMANDS:
        return None
    words = tokens[3:]
    if engine_grammar.DATA_ROOT_FLAG in words and engine_grammar.match_invocation(
        subcommand, words, _engine_external_checks(authority, cwd=cwd)
    ):
        return subcommand
    return None


def is_exact_engine_apply(
    command: str,
    authority: str | None,
    *,
    context: GuardContext | None = None,
) -> bool:
    return classify_exact_engine_command(command, authority, context=context) == "apply"


def is_exact_kill_switch_probe(
    command: str, *, context: GuardContext | None = None
) -> bool:
    """Return True only for the exact, argument-free bundled probe invocation."""
    ctx = context or GuardContext()
    tokens = guard_shell_rules.literal_shell_words(command)
    if (
        tokens is None
        or len(tokens) != 2
        or not _is_current_python(tokens[0], ctx.resolved_python())
    ):
        return False
    cwd = ctx.resolved_cwd()
    return guard_shell_rules.script_path_key(
        tokens[1], cwd=cwd
    ) == guard_shell_rules.script_path_key(str(ctx.resolved_probe_script()))


def _relevance_check(context: GuardContext) -> Callable[[str, str], bool]:
    if context.hooks is not None and context.hooks.engine_gate_relevant_fn is not None:
        return context.hooks.engine_gate_relevant_fn
    cwd = context.resolved_cwd()
    family_root = context.resolved_cache_family_root()
    options = guard_shell_rules.RelevanceOptions(
        engine_script=context.resolved_engine_script(),
        within_cache_family=lambda candidate: within_plugin_cache_family(
            candidate, family_root=family_root, cwd=cwd
        ),
        cwd=cwd,
        path_ops=context.path_ops,
    )
    return lambda cmd, tool="Bash": guard_shell_rules.engine_gate_relevant(
        cmd, tool, options=options
    )


def _resolves_to_engine(word: str, context: GuardContext) -> bool:
    key = guard_shell_rules.script_path_key(word, cwd=context.resolved_cwd())
    engine_key = guard_shell_rules.script_path_key(
        str(context.resolved_engine_script())
    )
    return key is not None and key == engine_key


def _wrong_python_reason(word: str, context: GuardContext) -> str:
    python_display = install_authority.display_python(context.resolved_python())
    return (
        f"{engine_grammar.clip_token(word)} is not this hook's Python; "
        f'the interpreter must be "{python_display}".'
    )


def _engine_operand_mismatch(
    tokens: list[str], operand: str, context: GuardContext
) -> str:
    python_display = install_authority.display_python(context.resolved_python())
    named = (
        "is the engine path"
        if Path(operand).is_absolute()
        else "resolves to the engine from the current directory"
    )
    read = (
        ""
        if guard_shell_rules.is_interpreter(tokens[0])
        else " The Read and Grep tools can read it."
    )
    return (
        f"{engine_grammar.clip_token(operand)} {named}, and only a call "
        f'through "{python_display}" may name it; '
        f"{engine_grammar.clip_token(tokens[0])} is not that interpreter.{read}"
    )


def _wrong_script_reason(script_word: str, context: GuardContext) -> str:
    stale = (
        " That engine is a newer installed version of this plugin, so this "
        "guard was loaded before an update: run /reload-plugins, then /clear, "
        "and load /disk-hygiene:clean again."
        if is_newer_cached_engine(
            script_word,
            family_root=context.resolved_cache_family_root(),
            code_anchor=context.resolved_code_anchor(),
            cwd=context.resolved_cwd(),
        )
        else ""
    )
    engine_display = install_authority.display_path(context.resolved_engine_script())
    return (
        f"{engine_grammar.clip_token(script_word)} is not the bundled engine "
        f'"{engine_display}".{stale}'
    )


def _engine_subcommand_mismatch(
    tokens: list[str], authority: str | None, *, cwd: Path | None = None
) -> str:
    subcommand = tokens[2]
    if subcommand not in ALLOWED_ENGINE_SUBCOMMANDS:
        return (
            f"{engine_grammar.clip_token(subcommand)} is not an engine "
            f"subcommand; use one of {', '.join(ALLOWED_ENGINE_SUBCOMMANDS)}."
        )
    words = tokens[3:]
    if engine_grammar.DATA_ROOT_FLAG not in words:
        return (
            f"{engine_grammar.DATA_ROOT_FLAG} is missing; every engine call "
            f"passes {engine_grammar.DATA_ROOT_FLAG} with the authorized root."
        )
    return (
        engine_grammar.explain_mismatch(
            subcommand, words, _engine_external_checks(authority, cwd=cwd)
        )
        or "The arguments do not match the engine grammar."
    )


def engine_mismatch_reason(
    command: str,
    authority: str | None,
    *,
    context: GuardContext | None = None,
) -> str:
    ctx = context or GuardContext()
    tokens = guard_shell_rules.literal_shell_words(command)
    if tokens is None:
        return guard_shell_rules.unparsable_reason(command)
    python_ok = _is_current_python(tokens[0], ctx.resolved_python())
    if not python_ok:
        operand = next(
            (word for word in tokens[1:] if _resolves_to_engine(word, ctx)), None
        )
        if operand is not None:
            return _engine_operand_mismatch(tokens, operand, ctx)
        payload = next(
            (
                word
                for word in tokens
                if guard_shell_rules.reads_as_engine_payload(word)
            ),
            None,
        )
        if payload is not None:
            return (
                f"{engine_grammar.clip_token(payload)} holds the engine filename with "
                "an interpreter or as its first word, so the gate reads it as an "
                "engine call."
            )
    if len(tokens) < 3:
        return (
            f"The command has {len(tokens)} word(s); an engine call is "
            "<hook python> <engine script> <subcommand> <flags>."
        )
    if not python_ok:
        return _wrong_python_reason(tokens[0], ctx)
    if not _resolves_to_engine(tokens[1], ctx):
        return _wrong_script_reason(tokens[1], ctx)
    return _engine_subcommand_mismatch(tokens, authority, cwd=ctx.resolved_cwd())


def bash_denial_reason(
    command: str | None,
    authority: str | None,
    *,
    context: GuardContext | None = None,
) -> str:
    ctx = context or GuardContext()
    is_relevant = _relevance_check(ctx)
    engine = command is not None and is_relevant(command, "Bash")
    wrong_python = False
    if command is None:
        reason = "Not an allowed shape."
    elif engine:
        reason = engine_mismatch_reason(command, authority, context=ctx)
    else:
        tokens = guard_shell_rules.literal_shell_words(command)
        wrong_python = (
            bool(tokens)
            and guard_shell_rules.is_interpreter(tokens[0])
            and not _is_current_python(tokens[0], ctx.resolved_python())
        )
        reason = (
            _wrong_python_reason(tokens[0], ctx)
            if wrong_python and tokens
            else "Not an allowed shape."
        )
    if authority is None and (command is None or engine or wrong_python):
        reason += " " + NO_DATA_ROOT_REASON
    return reason


def bash_denial_guidance(
    authority: str | None,
    *,
    mode: str = MODE_BELT,
    command: str | None = None,
    context: GuardContext | None = None,
) -> str:
    ctx = context or GuardContext(mode=mode, authorized_data_root=authority)
    reason = bash_denial_reason(command, authority, context=ctx)
    if mode == MODE_ENGINE_GATE:
        return f"disk-hygiene: denied: {reason} Allowed shapes: /disk-hygiene:clean."
    if not ctx.enabled:
        return (
            f"disk-hygiene: denied by the /disk-hygiene:clean session belt: {reason} "
            "Allowed shapes: /disk-hygiene:clean. Disk-hygiene execution is "
            "disabled (audit-only mode), so the belt holds whether or not a clean "
            "run is open, for as long as execution stays disabled; do supporting "
            "inspection with non-Bash read-only tools."
        )
    return (
        f"disk-hygiene: denied by the /disk-hygiene:clean session belt: {reason} "
        "Allowed shapes: /disk-hygiene:clean. The belt holds while a clean run is "
        "open: from an engine preview until the run's apply or handoff-apply "
        "writes its report or the preview ends in manual-handoff-lane or blocked, "
        "and from each handoff-verify, until "
        f"{ctx.run_idle_timeout_seconds / 60:g} minutes pass with no engine call."
    )


def _read_json_file(path: str, limit: int) -> object:
    try:
        file_path = Path(path)
        if not stat.S_ISREG(file_path.stat().st_mode):
            return None
        with file_path.open("rb") as handle:
            data = handle.read(limit + 1)
        return None if len(data) > limit else json.loads(data)
    except Exception:  # noqa: BLE001 -- text only; the verdict stays "deny"
        return None


def _snapshot_location(snapshot_path: str) -> str:
    snapshot = _read_json_file(snapshot_path, APPLY_SNAPSHOT_READ_LIMIT)
    target = (
        cast(dict[str, object], snapshot).get("target")
        if isinstance(snapshot, dict)
        else None
    )
    if isinstance(target, str):
        return f"under {_display_text(target)}"
    return "(snapshot-relative; the snapshot target could not be read)"


def apply_reason(command: str) -> str:
    """Tier, count, and every path of the plan an apply command names."""
    try:
        words = guard_shell_rules.literal_shell_words(command) or []
        flags = {
            flag: words[index + 1]
            for index, flag in enumerate(words[:-1])
            if flag in {"--plan", "--snapshot"}
        }
        raw_plan = _read_json_file(flags["--plan"], APPLY_PLAN_READ_LIMIT)
        if not isinstance(raw_plan, dict):
            return APPLY_GENERIC_REASON
        plan = cast(dict[str, object], raw_plan)
        raw_candidates = plan.get("candidates")
        tier = plan.get("tier")
        if not isinstance(tier, str) or not isinstance(raw_candidates, list):
            return APPLY_GENERIC_REASON
        paths: list[str] = []
        for entry in cast(list[object], raw_candidates):
            if not isinstance(entry, dict):
                return APPLY_GENERIC_REASON
            path = cast(dict[str, object], entry).get("path")
            if not isinstance(path, str):
                return APPLY_GENERIC_REASON
            paths.append(path)
        if not paths:
            return APPLY_GENERIC_REASON
        return (
            f"disk-hygiene is ready to apply one exact, previewed tier: "
            f"{_display_text(tier)}, "
            f"{len(paths)} path(s) {_snapshot_location(flags['--snapshot'])}:\n"
            + "\n".join(f"- {_display_text(path)}" for path in paths)
            + "\nOnly the owner runs it, after checking it matches the tier "
            "and paths the preview just showed."
        )
    except Exception:  # noqa: BLE001 -- text only; the verdict stays "deny"
        return APPLY_GENERIC_REASON


def handoff_reason(command: str) -> str:
    """Tier, count, and every path a handoff-apply command names."""
    try:
        words = guard_shell_rules.literal_shell_words(command) or []
        values: dict[str, list[str]] = {
            flag: [] for flag in ("--snapshot", "--tier", "--path", "--vcs-evidence")
        }
        for index, word in enumerate(words[:-1]):
            if word in values:
                values[word].append(words[index + 1])
        (snapshot,) = values["--snapshot"]
        (tier,) = values["--tier"]
        paths = values["--path"]
        if not paths:
            return HANDOFF_APPLY_GENERIC_REASON
        windows = os.name == "nt"
        removal = "send to the Recycle Bin" if windows else "delete"
        loss = (
            " That includes version-control content you acknowledged losing: "
            "unpushed commits and untracked or ignored files, which "
            + ("only the Recycle Bin can restore." if windows else "do not come back.")
            if values["--vcs-evidence"]
            else ""
        )
        return (
            f"disk-hygiene is ready to re-verify and {removal} the approved paths of "
            f"one tier: {_display_text(tier)}, {len(paths)} path(s) "
            f"{_snapshot_location(snapshot)}:\n"
            + "\n".join(f"- {_display_text(path)}" for path in paths)
            + f"\nA path that is not clear when its turn comes is skipped.{loss} "
            "Only the owner runs it, after checking it matches the tier and "
            "paths the report just showed."
        )
    except Exception:  # noqa: BLE001 -- text only; the verdict stays "deny"
        return HANDOFF_APPLY_GENERIC_REASON


MUTATION_REASONS: dict[str, Callable[[str], str]] = {
    "apply": apply_reason,
    "handoff-apply": handoff_reason,
}


def _is_run_open(context: GuardContext) -> bool:
    if context.run_open is not None:
        return context.run_open
    if not context.authorized_data_root or not context.session_id:
        return True
    return data_root_state.CleanRunStore(
        context.authorized_data_root,
        idle_timeout_seconds=context.run_idle_timeout_seconds,
    ).is_open(context.session_id)


def _belt_released(
    command: str,
    context: GuardContext,
    is_relevant: Callable[[str, str], bool],
) -> bool:
    return (
        context.enabled
        and context.normalized_mode() != MODE_ENGINE_GATE
        and not is_relevant(command, context.tool_name)
        and not _is_run_open(context)
    )


def _evaluate_powershell(
    command: str,
    context: GuardContext,
    is_relevant: Callable[[str, str], bool],
) -> GuardDecision:
    mode = context.normalized_mode()
    if context.hooks is not None and context.hooks.powershell_decision_fn is not None:
        verdict = context.hooks.powershell_decision_fn(command, context.enabled)
    else:
        verdict = guard_shell_rules.powershell_decision(
            command,
            enabled=context.enabled,
            is_engine_relevant=is_relevant,
        )
    if verdict is None:
        return GuardDecision(
            decision="allow",
            rule="powershell-no-flagged-spelling",
            reason="PowerShell command contains no flagged disk-hygiene mutation spelling.",
            mode=mode,
            tool=context.tool_name,
            deferred=True,
        )
    if _belt_released(command, context, is_relevant):
        return GuardDecision(
            decision="allow",
            rule="belt-no-open-run",
            reason="Belt stood down because no clean run is open.",
            mode=mode,
            tool=context.tool_name,
            deferred=True,
        )
    return GuardDecision(
        decision=cast(DecisionValue, verdict[0]),
        rule="powershell-deletion-spelling",
        reason=verdict[1],
        mode=mode,
        tool=context.tool_name,
    )


def _evaluate_engine_subcommand(
    command: str,
    command_kind: str,
    context: GuardContext,
) -> GuardDecision:
    mode = context.normalized_mode()
    record_step = mode != MODE_ENGINE_GATE
    if command_kind in READONLY_ENGINE_SUBCOMMANDS:
        return GuardDecision(
            decision="allow",
            rule=f"exact-engine-{command_kind}",
            reason="Exact bundled disk-hygiene read-only gate invocation.",
            mode=mode,
            tool=context.tool_name,
            command_kind=command_kind,
            record_run_step=record_step,
        )
    if context.enabled:
        return GuardDecision(
            decision="deny",
            rule=f"exact-engine-{command_kind}",
            reason=(
                f"{MUTATION_REASONS[command_kind](command)} "
                + owner_run_tail(command, context.tool_name)
            ),
            mode=mode,
            tool=context.tool_name,
            command_kind=command_kind,
            record_run_step=record_step,
        )
    readonly = [
        name
        for name in ALLOWED_ENGINE_SUBCOMMANDS
        if name in READONLY_ENGINE_SUBCOMMANDS
    ]
    return GuardDecision(
        decision="deny",
        rule=f"kill-switch-disabled-{command_kind}",
        reason=(
            "Disk-hygiene execution is disabled; only exact bundled "
            f"{', '.join(readonly[:-1])}, and {readonly[-1]} invocations are "
            "permitted."
        ),
        mode=mode,
        tool=context.tool_name,
        command_kind=command_kind,
    )


def _check_kill_switch_probe(command: str, context: GuardContext) -> bool:
    if context.hooks is not None and context.hooks.is_kill_switch_probe_fn is not None:
        return context.hooks.is_kill_switch_probe_fn(command)
    return is_exact_kill_switch_probe(command, context=context)


def _check_readonly_supporting(command: str, context: GuardContext) -> bool:
    if (
        context.hooks is not None
        and context.hooks.is_readonly_supporting_fn is not None
    ):
        return context.hooks.is_readonly_supporting_fn(command)
    return guard_shell_rules.is_exact_readonly_supporting_command(
        command, options=context.readonly_head_options
    )


def _classify_engine(command: str, context: GuardContext) -> str | None:
    if (
        context.hooks is not None
        and context.hooks.classify_engine_command_fn is not None
    ):
        return context.hooks.classify_engine_command_fn(
            command, context.authorized_data_root
        )
    return classify_exact_engine_command(
        command, context.authorized_data_root, context=context
    )


def evaluate_command(
    command: str, context: GuardContext | None = None
) -> GuardDecision:
    """Evaluate one shell command without harness I/O or side effects."""
    ctx = context or GuardContext()
    mode = ctx.normalized_mode()
    is_relevant = _relevance_check(ctx)

    if mode == MODE_ENGINE_GATE and not is_relevant(command, ctx.tool_name):
        return GuardDecision(
            decision="allow",
            rule="engine-gate-irrelevant",
            reason="Command does not reference the disk-hygiene engine; deferred by engine-gate.",
            mode=mode,
            tool=ctx.tool_name,
            deferred=True,
        )

    if ctx.tool_name == "PowerShell":
        return _evaluate_powershell(command, ctx, is_relevant)

    if _check_kill_switch_probe(command, ctx):
        return GuardDecision(
            decision="allow",
            rule="kill-switch-probe",
            reason="Exact bundled disk-hygiene kill-switch probe (read-only report).",
            mode=mode,
            tool=ctx.tool_name,
        )

    if _check_readonly_supporting(command, ctx):
        if mode != MODE_ENGINE_GATE:
            return GuardDecision(
                decision="allow",
                rule="readonly-supporting-allowlist",
                reason=(
                    "Exact literal-form read-only supporting Bash command "
                    "(disk-hygiene belt inspection allowlist)."
                ),
                mode=mode,
                tool=ctx.tool_name,
            )
        return GuardDecision(
            decision="deny",
            rule="readonly-supporting-allowlist",
            reason=(
                "Exact literal-form read-only supporting Bash command "
                "(disk-hygiene belt inspection allowlist) that names the "
                "disk-hygiene engine; the engine gate passes only exact engine "
                "invocations. " + owner_run_tail(command, ctx.tool_name)
            ),
            mode=mode,
            tool=ctx.tool_name,
        )

    command_kind = _classify_engine(command, ctx)
    if command_kind in READONLY_ENGINE_SUBCOMMANDS or (
        command_kind in MUTATING_ENGINE_SUBCOMMANDS
    ):
        assert command_kind is not None
        return _evaluate_engine_subcommand(command, command_kind, ctx)

    if _belt_released(command, ctx, is_relevant):
        return GuardDecision(
            decision="allow",
            rule="belt-no-open-run",
            reason="Belt stood down because no clean run is open.",
            mode=mode,
            tool=ctx.tool_name,
            deferred=True,
        )

    return GuardDecision(
        decision="deny",
        rule="not-exact-engine-command",
        reason=bash_denial_guidance(
            ctx.authorized_data_root,
            mode=mode,
            command=command,
            context=ctx,
        ),
        mode=mode,
        tool=ctx.tool_name,
    )


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Evaluate a shell command against the disk-hygiene safety guard and "
            "print a structured JSON verdict."
        )
    )
    command_group = parser.add_mutually_exclusive_group(required=True)
    command_group.add_argument(
        "--command",
        help="Shell command string to evaluate.",
    )
    command_group.add_argument(
        "--command-stdin",
        action="store_true",
        help="Read the raw shell command string from stdin.",
    )
    parser.add_argument(
        "--cwd",
        help="Working directory used to resolve relative paths in the command.",
    )
    parser.add_argument(
        "--mode",
        choices=(MODE_BELT, MODE_ENGINE_GATE),
        default=MODE_BELT,
        help="Evaluation mode: belt (fail-closed) or engine-gate (engine-only).",
    )
    parser.add_argument(
        "--tool",
        choices=("Bash", "PowerShell"),
        default="Bash",
        help="Shell dialect of the command.",
    )
    parser.add_argument(
        "--authorized-data-root",
        help="Authorized persistent data root for engine commands.",
    )
    parser.add_argument(
        "--disabled",
        action="store_true",
        help="Evaluate in audit-only mode (execution kill switch disabled).",
    )
    parser.add_argument(
        "--python",
        help="Expected absolute Python interpreter path (defaults to current Python).",
    )
    parser.add_argument(
        "--engine-script",
        help="Path to hygiene.py (defaults to bundled sibling).",
    )
    parser.add_argument(
        "--probe-script",
        help="Path to kill_switch_probe.py (defaults to bundled probe).",
    )
    parser.add_argument(
        "--session-id",
        help="Optional session identifier for clean-run belt-release checks.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    command_text = (
        sys.stdin.read() if cast(bool, args.command_stdin) else cast(str, args.command)
    )
    engine_arg = cast(str | None, args.engine_script)
    probe_arg = cast(str | None, args.probe_script)
    context = GuardContext(
        mode=cast(str, args.mode),
        tool_name=cast(str, args.tool),
        enabled=not cast(bool, args.disabled),
        authorized_data_root=cast(str | None, args.authorized_data_root),
        cwd=cast(str | None, args.cwd),
        session_id=cast(str | None, args.session_id),
        engine_script=Path(engine_arg) if engine_arg else None,
        probe_script=Path(probe_arg) if probe_arg else None,
        python_executable=cast(str | None, args.python),
    )
    verdict = evaluate_command(command_text, context)
    print(json.dumps(verdict.to_dict()))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
