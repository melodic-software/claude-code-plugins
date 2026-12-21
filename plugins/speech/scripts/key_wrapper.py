"""Safe argv-only secret wrapper resolution and key-check helper for speech scripts.

Accepts either a single executable name/path (no whitespace or shell syntax) or a
JSON array of non-empty argument strings. Rejects shell command strings, shell
metacharacters, and inline shell flags (-c, /c, -Command), resolves executables
through PATHEXT on Windows (skipping extensionless POSIX shims), and launches
with shell=False only.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import sys
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import cast

CHILD_VAR = "SPEECH_KEY_WRAPPER_CHILD"
DEFAULT_PATHEXT = (".COM", ".EXE", ".BAT", ".CMD")
WINDOWS_PYTHON_STUB = "appinstallerpythonredirector.exe"
BATCH_SUFFIXES = (".bat", ".cmd")
CMD_META_CHARS = frozenset('&|<>^%!"')
SHELL_META_CHARS = frozenset(";|&$`()<>%^!")
BARE_FORBIDDEN_CHARS = frozenset(" \t\r\n'\"*?[]~#{}")
ARG_FORBIDDEN_CHARS = frozenset("'\"*?~")
POSIX_SHELL_NAMES = frozenset({"sh", "bash", "dash", "zsh", "fish", "ksh"})
CMD_SHELL_NAMES = frozenset({"cmd", "cmd.exe"})
PWSH_SHELL_NAMES = frozenset({"powershell", "powershell.exe", "pwsh", "pwsh.exe"})
SHELL_NAMES = POSIX_SHELL_NAMES | CMD_SHELL_NAMES | PWSH_SHELL_NAMES
SHELL_INLINE_FLAGS = frozenset(
    {
        "-c",
        "-lc",
        "--command",
        "/c",
        "/k",
        "-command",
        "-commandwithargs",
        "-cwa",
        "-encodedcommand",
        "-enc",
        "-ec",
    }
)
FORMAT_HINT = (
    "key_wrapper must be a single executable name/path (no spaces) or a JSON argv "
    'array such as ["my-wrapper", "--env", "{env}={secret}", "--"]; shell command '
    "strings and shell metacharacters are not allowed"
)


class InvalidWrapperError(ValueError):
    """Raised when key_wrapper is malformed or contains shell syntax."""


def _kill_process_tree(proc: subprocess.Popen[str]) -> None:
    if os.name == "nt":
        taskkill = shutil.which("taskkill")
        if taskkill:
            subprocess.run(  # noqa: S603 - validated argv, no shell
                [taskkill, "/F", "/T", "/PID", str(proc.pid)],
                check=False,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        proc.kill()
        return
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    except OSError:
        proc.kill()


def _run_process_tree(
    cmd: Sequence[str],
    **kwargs: object,
) -> subprocess.CompletedProcess[str]:
    env_opt = cast(Mapping[str, str] | None, kwargs.get("env"))
    stdin_opt = cast(int | None, kwargs.get("stdin"))
    stdout_opt = cast(int | None, kwargs.get("stdout"))
    stderr_opt = cast(int | None, kwargs.get("stderr"))
    if kwargs.get("capture_output"):
        stdout_opt = subprocess.PIPE
        stderr_opt = subprocess.PIPE
    timeout_opt = cast(float | None, kwargs.get("timeout"))
    if os.name == "nt":
        flags = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
        proc = subprocess.Popen(  # noqa: S603 - validated argv, no shell
            cmd,
            env=env_opt,
            stdin=stdin_opt,
            stdout=stdout_opt,
            stderr=stderr_opt,
            text=True,
            creationflags=flags,
        )
    else:
        proc = subprocess.Popen(  # noqa: S603 - validated argv, no shell
            cmd,
            env=env_opt,
            stdin=stdin_opt,
            stdout=stdout_opt,
            stderr=stderr_opt,
            text=True,
            start_new_session=True,
        )
    try:
        out, err = proc.communicate(timeout=timeout_opt)
    except subprocess.TimeoutExpired:
        _kill_process_tree(proc)
        out, err = proc.communicate()
        raise subprocess.TimeoutExpired(
            cmd,
            0.0 if timeout_opt is None else timeout_opt,
            output=out,
            stderr=err,
        ) from None
    return subprocess.CompletedProcess(cmd, proc.returncode, out, err)


@dataclass(frozen=True)
class ProbeEnv:
    """Execution environment overrides for wrapper resolution and testing."""

    env: Mapping[str, str] | None = None
    platform: str | None = None
    run_child: Callable[..., subprocess.CompletedProcess[str]] = _run_process_tree


def normalize_option(raw: str | None) -> str:
    """An empty, blank, or unsubstituted ${...} option counts as unset."""
    text = (raw or "").strip()
    return "" if not text or text.startswith("${") else text


def _has_control_or_meta(token: str, extra_forbidden: frozenset[str]) -> bool:
    for ch in token:
        code = ord(ch)
        if code < 32 or code == 127 or ch in SHELL_META_CHARS or ch in extra_forbidden:
            return True
    return False


def _has_cmd_meta(token: str) -> bool:
    return any(ord(ch) < 32 or ord(ch) == 127 or ch in CMD_META_CHARS for ch in token)


def _is_inline_shell_flag(flag: str, exe_name: str) -> bool:
    lower = flag.lower()
    if lower in SHELL_INLINE_FLAGS:
        return True
    if exe_name in POSIX_SHELL_NAMES:
        return (
            lower.startswith("-")
            and not lower.startswith("--")
            and len(lower) > 1
            and "c" in lower[1:]
            and lower[1:].isalpha()
        )
    if exe_name in PWSH_SHELL_NAMES and lower.startswith("-") and len(lower) >= 2:
        return "-commandwithargs".startswith(lower) or "-encodedcommand".startswith(
            lower
        )
    return False


def _reject_inline_shell(argv: Sequence[str]) -> None:
    exe_name = argv[0].replace("\\", "/").rsplit("/", 1)[-1].lower()
    if exe_name not in SHELL_NAMES:
        return
    if any(_is_inline_shell_flag(arg, exe_name) for arg in argv[1:]):
        raise InvalidWrapperError(
            "key_wrapper must not invoke a shell command string (-c, /c, -Command); "
            "pass a direct executable or interpreter -File argv array"
        )


def _parse_json_argv(text: str, env_var: str, secret_name: str) -> list[str]:
    try:
        parsed: object = json.loads(text)
    except ValueError as exc:
        raise InvalidWrapperError(FORMAT_HINT) from exc
    if not isinstance(parsed, list) or not parsed:
        raise InvalidWrapperError(FORMAT_HINT)
    items = cast("list[object]", parsed)
    out: list[str] = []
    for idx, item in enumerate(items):
        if not isinstance(item, str) or not item.strip():
            raise InvalidWrapperError(FORMAT_HINT)
        if _has_control_or_meta(item, ARG_FORBIDDEN_CHARS):
            raise InvalidWrapperError(FORMAT_HINT)
        expanded = (
            item
            if idx == 0
            else item.replace("{env}", env_var).replace("{secret}", secret_name)
        )
        if "{" in expanded or "}" in expanded:
            raise InvalidWrapperError(FORMAT_HINT)
        out.append(expanded)
    _reject_inline_shell(out)
    return out


def parse_wrapper(raw: str | None, env_var: str) -> list[str] | None:
    """Parse and validate key_wrapper into a safe argv prefix, or None when unset."""
    text = normalize_option(raw)
    if not text:
        return None
    secret_name = env_var.lower().replace("_", "-")
    if text.startswith("["):
        return _parse_json_argv(text, env_var, secret_name)
    if _has_control_or_meta(text, BARE_FORBIDDEN_CHARS):
        raise InvalidWrapperError(FORMAT_HINT)
    return [text]


def _is_windows_python_stub(candidate: Path) -> bool:
    if candidate.parent.name.lower() != "windowsapps":
        return False
    try:
        target = str(candidate.readlink())
    except OSError:
        return candidate.stem.lower() in {"python", "python3"}
    return target.replace("\\", "/").rsplit("/", 1)[-1].lower() == WINDOWS_PYTHON_STUB


def _is_runnable(candidate: Path, plat: str) -> bool:
    if plat == "win32":
        if candidate.is_symlink() and _is_windows_python_stub(candidate):
            return False
        return candidate.is_file()
    return candidate.is_file() and os.access(candidate, os.X_OK)


def _windows_candidates(base: Path, exts: tuple[str, ...]) -> list[Path]:
    lower = base.name.lower()
    if any(lower.endswith(ext.lower()) for ext in exts):
        return [base]
    return [base.with_name(base.name + ext) for ext in exts]


def _resolve_windows(name: str, env_map: Mapping[str, str]) -> str | None:
    raw_ext = env_map.get("PATHEXT") or ";".join(DEFAULT_PATHEXT)
    exts = tuple(ext for ext in raw_ext.split(";") if ext)
    if "/" in name or "\\" in name:
        for candidate in _windows_candidates(Path(name), exts):
            if _is_runnable(candidate, "win32"):
                return str(candidate)
        return None
    path_var = env_map.get("PATH") or env_map.get("Path") or ""
    sep = os.pathsep if sys.platform == "win32" else ";"
    for directory in path_var.split(sep):
        if not directory:
            continue
        for candidate in _windows_candidates(Path(directory) / name, exts):
            if _is_runnable(candidate, "win32"):
                return str(candidate)
    return None


def resolve_executable(
    name: str,
    env: Mapping[str, str] | None = None,
    platform: str | None = None,
) -> str | None:
    """Resolve an executable on PATH (PATHEXT-aware on win32; skips extensionless shims)."""
    plat = sys.platform if platform is None else platform
    env_map = os.environ if env is None else env
    if plat == "win32":
        return _resolve_windows(name, env_map)
    if "/" in name:
        candidate = Path(name)
        return str(candidate) if _is_runnable(candidate, plat) else None
    for directory in env_map.get("PATH", "").split(":"):
        if not directory:
            continue
        candidate = Path(directory) / name
        if _is_runnable(candidate, plat):
            return str(candidate)
    return None


def build_wrapped_command(
    wrapper_raw: str | None,
    env_var: str,
    child_argv: Sequence[str],
    probe: ProbeEnv | None = None,
) -> list[str] | None:
    """Return [resolved_exe, *wrapper_args, *child_argv], or None when wrapper is unset."""
    argv = parse_wrapper(wrapper_raw, env_var)
    if argv is None:
        return None
    cfg = probe or ProbeEnv()
    resolved = resolve_executable(argv[0], env=cfg.env, platform=cfg.platform)
    if resolved is None:
        raise FileNotFoundError(
            f"key_wrapper executable {argv[0]!r} was not found on PATH"
        )
    if resolved.lower().endswith(BATCH_SUFFIXES) and any(
        _has_cmd_meta(arg) for arg in child_argv
    ):
        raise InvalidWrapperError(
            "key_wrapper resolved to a .bat/.cmd script, which cannot safely "
            "receive child arguments containing cmd.exe metacharacters or newlines"
        )
    return [resolved, *argv[1:], *child_argv]


def run_wrapped(
    wrapper_raw: str | None,
    env_var: str,
    child_argv: Sequence[str],
    probe: ProbeEnv | None = None,
    timeout: float | None = None,
) -> subprocess.CompletedProcess[str] | None:
    """Launch child_argv under key_wrapper with shell=False and CHILD_VAR=1."""
    cfg = probe or ProbeEnv()
    cmd = build_wrapped_command(wrapper_raw, env_var, child_argv, cfg)
    if cmd is None:
        return None
    env_map = os.environ if cfg.env is None else cfg.env
    child_env = {**env_map, CHILD_VAR: "1"}
    kwargs: dict[str, object] = {
        "env": child_env,
        "stdin": subprocess.DEVNULL,
        "stdout": subprocess.DEVNULL,
        "stderr": subprocess.PIPE,
        "text": True,
    }
    if timeout is not None:
        kwargs["timeout"] = timeout
    return cfg.run_child(cmd, **kwargs)


def check_key(
    env_var: str,
    wrapper_raw: str | None,
    check_argv: Sequence[str],
    probe: ProbeEnv | None = None,
) -> tuple[bool, str]:
    """Check whether env_var resolves directly or via key_wrapper without printing its value."""
    cfg = probe or ProbeEnv()
    env_map = os.environ if cfg.env is None else cfg.env
    if env_map.get(env_var, "").strip():
        return True, ""
    if env_map.get(CHILD_VAR) == "1":
        return False, ""
    cmd = build_wrapped_command(wrapper_raw, env_var, check_argv, cfg)
    if cmd is None:
        return False, ""
    child_env = {**env_map, CHILD_VAR: "1"}
    try:
        result = cfg.run_child(
            cmd,
            env=child_env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
    except OSError as exc:
        return False, f"key_wrapper could not be started ({exc})"
    ok = result.returncode == 0 and (result.stdout or "").strip() == "present"
    return ok, ""
