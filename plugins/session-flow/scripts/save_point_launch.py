from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import sys
from dataclasses import dataclass
from pathlib import Path

import plugin_paths
from save_point_chain import _git_toplevel
from save_point_doc import Doc, RefusedError
from save_point_rails import _rail_regions
from save_point_schema import (
    COPY_LINE,
    GOAL_COPY_LINE,
    LAUNCH_CHECKOUT,
    LAUNCH_COMMAND,
    PROFILE_RELAUNCH_RE,
    RAIL_RE,
)

_PS_REMOVE_PREFIX_RE = re.compile(r"Remove-Item\s+[^;]+;\s*")
_UNSAFE_GOAL_ARGV_CHARS = re.compile(r'["%!^&|<>]')


@dataclass(frozen=True)
class LaunchOptions:
    pointer_only: bool = False
    goal_condition: str | None = None
    warnings: list[str] | None = None


@dataclass(frozen=True)
class RelayRequest:
    shell: str | None
    markdown: bool
    checkout_arg: str | None
    start_command_arg: str | None


def _ps_quote(value: str) -> str:
    return "'" + re.sub("['\u2018\u2019\u201a\u201b]", lambda m: m[0] * 2, value) + "'"


def _ps_invoke(command: str) -> str:
    stripped = command.lstrip()
    pos = 0
    while m := _PS_REMOVE_PREFIX_RE.match(stripped, pos):
        pos = m.end()
    if pos < len(stripped) and stripped[pos] in ("'", '"'):
        return f"{stripped[:pos]}& {stripped[pos:]}"
    return stripped


def _goal_condition(prompt_text: str) -> str | None:
    if not prompt_text.startswith("/goal "):
        return None
    body = prompt_text[len("/goal ") :].lstrip()
    parts: list[str] = []
    for line in body.splitlines():
        trimmed = line.strip()
        if trimmed.startswith("Read @"):
            break
        if trimmed:
            parts.append(trimmed)
    return " ".join(parts)


def _resolve_shell(shell: str | None) -> str:
    if shell is not None:
        return shell
    windows = sys.platform == "win32" and not os.environ.get("MSYSTEM")
    powershell = Path(os.environ.get("SHELL", "")).stem.lower() in {
        "pwsh",
        "powershell",
    }
    return "powershell" if windows or powershell else "posix"


def _build_pointer_prompt(
    prompt_path: str,
    shell: str,
    command: str,
    opts: LaunchOptions,
) -> str:
    may_reach_cmd = (
        shell == "powershell"
        or command.startswith("Remove-Item ")
        or sys.platform == "win32"
    )
    if (
        opts.goal_condition
        and may_reach_cmd
        and _UNSAFE_GOAL_ARGV_CHARS.search(opts.goal_condition)
    ):
        note = (
            "/goal was not armed because the condition contains shell metacharacters "
            "that Windows/PowerShell cannot pass safely in argv: "
            f"run `/goal {opts.goal_condition}` in the new session "
            f"(full prompt in {prompt_path})."
        )
        if opts.warnings is not None:
            opts.warnings.append(note)
        else:
            print(f"WARN: {note}", file=sys.stderr)
        return f"Read {prompt_path} and resume from that handoff."
    if opts.goal_condition:
        return f"/goal {opts.goal_condition} (Read {prompt_path} and resume from that handoff.)"
    if opts.goal_condition is not None:
        return f"/goal Read {prompt_path} and resume from that handoff."
    return f"Read {prompt_path} and resume from that handoff."


def _build_powershell_invocation(
    command: str, prompt_path: str, pointer: str, pointer_only: bool
) -> str:
    if command.startswith("env "):
        command = "sh -c " + _ps_quote(command + ' "$1"') + " sh"
    else:
        command = _ps_invoke(command)
    if pointer_only:
        return (
            f"Get-Item -LiteralPath {_ps_quote(prompt_path)} -ErrorAction Stop | Out-Null; "
            f"{command} {_ps_quote(pointer)}"
        )
    read_ps = f"(Get-Content -LiteralPath {_ps_quote(prompt_path)} -Raw -Encoding UTF8 -ErrorAction Stop)"
    return (
        "if ($PSVersionTable.PSVersion -lt [version]'7.3') { throw 'Run this command in pwsh 7.3 or newer.' }; "
        "if ((Get-Command claude -ErrorAction Ignore).Source -match '[.](cmd|bat)$') { throw "
        "'claude here is a .cmd or .bat shim, which cuts a multi-line prompt and expands %VARS%: "
        "start claude and paste the copy region instead.' }; "
        f"$PSNativeCommandArgumentPassing = 'Standard'; {command} {read_ps}"
    )


def _launch_command(
    checkout: Path,
    command: str,
    prompt: Path,
    shell: str | None,
    *,
    options: LaunchOptions | None = None,
) -> str:
    opts = options or LaunchOptions()
    if not checkout.is_absolute() or not checkout.is_dir():
        raise ValueError(
            f"launch checkout is not an existing absolute directory: {checkout}"
        )
    if not command.strip() or any(c in command for c in "`\r\n"):
        raise ValueError("--start-command must be one nonempty line without backticks")
    resolved_shell = _resolve_shell(shell)
    prompt_path = prompt.absolute().as_posix()
    pointer = _build_pointer_prompt(prompt_path, resolved_shell, command, opts)
    if resolved_shell == "powershell" or command.startswith("Remove-Item "):
        launch_ps = _build_powershell_invocation(
            command, prompt_path, pointer, opts.pointer_only
        )
        if resolved_shell == "powershell":
            return f"Set-Location -LiteralPath {_ps_quote(str(checkout))} -ErrorAction Stop; & {{ {launch_ps} }}"
        invocation = f"pwsh -NoProfile -Command {shlex.quote(launch_ps)}"
    else:
        quoted_prompt = shlex.quote(prompt_path)
        arg = shlex.quote(pointer) if opts.pointer_only else f'"$(cat {quoted_prompt})"'
        invocation = f"{command} {arg}"
        if sys.platform == "win32" and (
            not opts.pointer_only or pointer.startswith("/goal ")
        ):
            invocation = "MSYS2_ARG_CONV_EXCL='/goal ' " + invocation
        invocation = f": < {quoted_prompt} && {invocation}"
    return f"cd {shlex.quote(checkout.as_posix())} && {invocation}"


def _relay_launch_command(
    checkout: Path,
    command: str,
    prompt: Path,
    shell: str | None,
    *,
    goal_condition: str | None = None,
) -> tuple[str, str | None]:
    """Build a sibling-relay launch command with a short pointer prompt."""
    warnings: list[str] = []
    launch = _launch_command(
        checkout,
        command,
        prompt,
        shell,
        options=LaunchOptions(
            pointer_only=True,
            goal_condition=goal_condition,
            warnings=warnings,
        ),
    )
    return launch, (warnings[0] if warnings else None)


def cmd_launch(args: argparse.Namespace) -> int:
    prompt = Path(args.file)
    if not prompt.is_file():
        raise RefusedError(1, f"launch prompt file does not exist: {prompt}")
    try:
        if getattr(args, "relay", False):
            goal_condition = _goal_condition(
                prompt.read_text(encoding="utf-8", errors="replace")
            )
            launch, goal_note = _relay_launch_command(
                Path(args.checkout),
                args.start_command,
                prompt,
                args.shell,
                goal_condition=goal_condition,
            )
            if goal_note:
                print(f"WARN: {goal_note}", file=sys.stderr)
            print(launch)
        else:
            print(
                _launch_command(
                    Path(args.checkout), args.start_command, prompt, args.shell
                )
            )
    except ValueError as exc:
        raise RefusedError(1, str(exc)) from exc
    return 0


def _extract_copy_prompt(lines: list[str]) -> str:
    rails = [i for i, line in enumerate(lines) if RAIL_RE.match(line.strip())]
    prompt = ""
    for above, region, _ in _rail_regions(lines, rails):
        if GOAL_COPY_LINE in above:
            prompt = "/goal " + "\n".join(region)
            break
        if COPY_LINE in above:
            prompt = "\n".join(region)
    if not prompt:
        raise ValueError("launch prompt has no copy region")
    return prompt


def _consume_saved_launch(
    lines: list[str], doc: Doc, *, checkout_override: str | None = None
) -> tuple[bool, Path | None, str | None]:
    path = doc.path
    if "launch" in doc.frontmatter:
        match json.loads(doc.frontmatter["launch"]):
            case []:
                return True, None, None
            case [str(directory), str(command)]:
                checkout = Path(directory)
            case _:
                raise ValueError(
                    "launch frontmatter must contain a checkout and command, or an empty list"
                )
        if (
            len(lines) >= 2
            and lines[0].startswith(LAUNCH_CHECKOUT)
            and lines[1].startswith(LAUNCH_COMMAND)
        ):
            del lines[:2]
        return False, checkout, command
    copy = lines.index(COPY_LINE) if COPY_LINE in lines else 0
    if not copy or not (old := PROFILE_RELAUNCH_RE.fullmatch(lines[copy - 1])):
        return False, None, None
    checkout = (
        Path(checkout_override) if checkout_override else _git_toplevel(path.parent)
    )
    if checkout is None:
        raise ValueError(
            f"cannot locate the checkout for the saved profile command in {path}"
        )
    del lines[copy - 1]
    return False, checkout, old[1]


def _emit_relay(lines: list[str], doc: Doc, req: RelayRequest) -> None:
    path = doc.path
    suppressed, saved_checkout, saved_command = _consume_saved_launch(
        lines, doc, checkout_override=req.checkout_arg
    )
    if suppressed and not req.checkout_arg and not req.start_command_arg:
        return
    if req.checkout_arg:
        checkout = Path(req.checkout_arg)
    else:
        checkout = (
            saved_checkout or _git_toplevel(path.parent) or _git_toplevel(Path.cwd())
        )
        if checkout is None:
            raise ValueError(
                f"cannot locate a git checkout for {path}; pass --checkout"
            )
    start_command = req.start_command_arg or saved_command or "claude"
    prompt_file = path.with_suffix(".prompt.txt")
    prompt = _extract_copy_prompt(lines)
    launch, goal_note = _relay_launch_command(
        checkout,
        start_command,
        prompt_file,
        req.shell,
        goal_condition=_goal_condition(prompt),
    )
    if exc := plugin_paths.write_error(prompt_file, prompt):
        raise ValueError(f"cannot write launch prompt {prompt_file}: {exc}")
    display = ["```", launch, "```"] if req.markdown else [launch]
    header = [
        f"Sibling relay (--relay): start a fresh session in {checkout.as_posix()} from {prompt_file.as_posix()}. The copy instructions below are the manual fallback.",
    ]
    if goal_note:
        print(f"WARN: {goal_note}", file=sys.stderr)
        header.append(f"Note: {goal_note}")
    lines[:0] = [*header, *display]


def _emit_launch(lines: list[str], doc: Doc, shell: str | None, markdown: bool) -> None:
    path = doc.path
    suppressed, checkout, command = _consume_saved_launch(lines, doc)
    if suppressed or checkout is None or command is None:
        return
    prompt_file = path.with_suffix(".prompt.txt")
    try:
        launch = _launch_command(checkout, command, prompt_file, shell)
        prompt = _extract_copy_prompt(lines)
        if exc := plugin_paths.write_error(prompt_file, prompt):
            raise ValueError(f"cannot write launch prompt {prompt_file}: {exc}")
    except ValueError:
        lines[:0] = [f"Start command for the new session: {command}"]
        raise
    display = ["```", launch, "```"] if markdown else [launch]
    lines[:0] = [
        "Run this terminal command to start the new session. The copy instructions below are for recovery.",
        *display,
    ]
