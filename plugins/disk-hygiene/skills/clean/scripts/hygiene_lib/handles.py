"""Platform execution readiness, live open-handle probes, and process liveness."""

from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path, PurePosixPath

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    DELETE,
    FILE_ATTRIBUTE_NORMAL,
    FILE_FLAG_BACKUP_SEMANTICS,
    OPEN_EXISTING,
    PLATFORM_BLOCKER,
    STDERR_DETAIL_MAX_CHARS,
    SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
)
from hygiene_lib.platform_fs import is_within

_WIN32_SHARING_VIOLATION_CODES = {32, 33}
_WIN32_ELEVATION_CODES = {5, 1314}
_WIN32_PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
_WIN32_ERROR_INVALID_PARAMETER = 87


def execution_blockers() -> list[str]:
    if engine.os_key() != "linux":
        return [PLATFORM_BLOCKER]
    required = (os.open, os.stat, os.unlink, os.rmdir)
    has_dirfd_primitives = (
        all(function in os.supports_dir_fd for function in required)
        and os.scandir in os.supports_fd
        and hasattr(os, "O_DIRECTORY")
        and hasattr(os, "O_NOFOLLOW")
    )
    if not has_dirfd_primitives:
        return ["dirfd-anchoring-unavailable"]
    _, error = engine.linux_mount_points()
    return ["mount-state-unverified"] if error else []


def windows_handle_state(path: Path) -> tuple[str, str | None]:
    rt_ctypes = engine.ctypes
    kernel32 = rt_ctypes.WinDLL("kernel32", use_last_error=True)
    create_file = kernel32.CreateFileW
    create_file.argtypes = [
        rt_ctypes.c_wchar_p,
        rt_ctypes.c_uint32,
        rt_ctypes.c_uint32,
        rt_ctypes.c_void_p,
        rt_ctypes.c_uint32,
        rt_ctypes.c_uint32,
        rt_ctypes.c_void_p,
    ]
    create_file.restype = rt_ctypes.c_void_p
    flags = FILE_FLAG_BACKUP_SEMANTICS if path.is_dir() else FILE_ATTRIBUTE_NORMAL
    handle = create_file(str(path), DELETE, 0, None, OPEN_EXISTING, flags, None)
    invalid = rt_ctypes.c_void_p(-1).value
    if handle == invalid:
        error = rt_ctypes.get_last_error()
        if error in _WIN32_SHARING_VIOLATION_CODES:
            return "open", f"win32-error-{error}"
        if error in _WIN32_ELEVATION_CODES:
            return "needs_elevation", f"win32-error-{error}"
        return "unverified", f"win32-error-{error}"
    kernel32.CloseHandle(rt_ctypes.c_void_p(handle))
    return "clear", None


def posix_handle_state(
    path: Path, open_paths: set[Path] | None = None
) -> tuple[str, str | None]:
    """Probe ``path`` (a directory's whole subtree) with one lsof run."""
    lsof = shutil.which("lsof")
    if not lsof:
        return "unverified", "lsof-not-found"
    command = [lsof, "-Fn"] + (
        ["+D", str(path)] if path.is_dir() else ["--", str(path)]
    )
    try:
        run = subprocess.run(  # noqa: S603  # trusted lsof executable resolved via shutil.which
            command,
            capture_output=True,
            text=True,
            timeout=SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return "unverified", "lsof-timeout"
    if run.stderr.strip():
        detail = run.stderr.strip()[:STDERR_DETAIL_MAX_CHARS]
        return "unverified", f"lsof-diagnostic: {detail}"
    names = [Path(line[1:]) for line in run.stdout.splitlines() if line[:1] == "n"]
    if run.returncode in (0, 1) and names:
        if open_paths is not None:
            open_paths.update(names)
        return "open", "lsof-reported-open-file"
    if run.returncode == 1 and not run.stdout.strip():
        return "clear", None
    return "unverified", f"lsof-exit-{run.returncode}"


def handle_state(
    path: Path, open_paths: set[Path] | None = None
) -> tuple[str, str | None]:
    if os.name == "nt":
        return windows_handle_state(path)
    return posix_handle_state(path, open_paths)


def handle_state_contest_reason(state: str, detail: str | None) -> str | None:
    if state == "clear":
        return None
    if state == "needs_elevation":
        return "needs-elevation"
    stem = "live-handle" if state == "open" else "handle-state-unverified"
    return stem + (f": {detail}" if detail else "")


def candidate_handle_state(
    target: Path, path: Path, expected_paths: set[str]
) -> tuple[str, str | None]:
    if os.name != "nt":
        return engine.handle_state(path)
    for relative in sorted(expected_paths):
        state, detail = engine.handle_state(
            target.joinpath(*PurePosixPath(relative).parts)
        )
        if state != "clear":
            return state, f"{relative}: {detail or state}"
    return "clear", None


def candidate_handle_skips(
    target: Path, relative: str, names: list[str]
) -> dict[str, dict[str, str]]:
    """Handle skips by entry name, from one probe of the whole candidate."""
    reported: set[Path] = set()
    path = target.joinpath(*PurePosixPath(relative).parts)
    state, detail = engine.handle_state(path, open_paths=reported)
    if state == "clear":
        return {}
    outcome = {"open": "locked", "needs_elevation": "needs-elevation"}.get(
        state, "handle-state-unverified"
    )
    held = set(names)
    if state == "open" and reported:
        known = set(names)
        root = path.resolve()
        mapped: set[str] = set()
        for open_path in reported:
            if not is_within(open_path, root):
                break
            name = PurePosixPath(relative, *open_path.relative_to(root).parts)
            if name.as_posix() not in known:
                break
            while name.as_posix() != relative:
                mapped.add(name.as_posix())
                name = name.parent
            mapped.add(relative)
        else:
            held = mapped
    return {
        name: {"path": name, "outcome": outcome, "detail": detail or ""}
        for name in held
    }


def process_alive(pid: int) -> bool:
    """Whether ``pid`` may still be running; an unreadable answer counts as alive."""
    if pid <= 0:
        return True
    if os.name == "nt":
        rt_ctypes = engine.ctypes
        kernel32 = rt_ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.OpenProcess.argtypes = [
            rt_ctypes.c_uint32,
            rt_ctypes.c_int,
            rt_ctypes.c_uint32,
        ]
        kernel32.OpenProcess.restype = rt_ctypes.c_void_p
        kernel32.CloseHandle.argtypes = [rt_ctypes.c_void_p]
        handle = kernel32.OpenProcess(_WIN32_PROCESS_QUERY_LIMITED_INFORMATION, 0, pid)
        if handle:
            kernel32.CloseHandle(handle)
            return True
        return rt_ctypes.get_last_error() != _WIN32_ERROR_INVALID_PARAMETER
    try:
        os.kill(pid, 0)
    except (ProcessLookupError, OverflowError):
        return False
    except OSError:
        return True
    return True
