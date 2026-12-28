from __future__ import annotations

import contextlib
import ntpath
import os
import platform
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

WINDOWS = os.name == "nt"

if WINDOWS:
    import ctypes
    import msvcrt
    from ctypes import wintypes

    _k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    _k32.OpenProcess.restype = wintypes.HANDLE
    _k32.OpenProcess.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
    _k32.GetExitCodeProcess.argtypes = (wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD))
    _k32.QueryFullProcessImageNameW.argtypes = (
        wintypes.HANDLE,
        wintypes.DWORD,
        wintypes.LPWSTR,
        ctypes.POINTER(wintypes.DWORD),
    )
    _k32.GetProcessTimes.argtypes = (wintypes.HANDLE,) + (
        ctypes.POINTER(wintypes.FILETIME),
    ) * 4
    _k32.CloseHandle.argtypes = (wintypes.HANDLE,)
    _QUERY = 0x1000
    _STILL_ACTIVE = 259
else:
    import fcntl


def interpreter():
    base = getattr(sys, "_base_executable", "")
    if WINDOWS and sys.prefix == sys.base_prefix and Path(base).is_file():
        return base
    return sys.executable


def python(*args):
    return [interpreter(), "-I", *args]


def open_private(path, mode="ab"):
    flags = os.O_WRONLY | os.O_CREAT | (os.O_APPEND if "a" in mode else os.O_TRUNC)
    return os.fdopen(os.open(path, flags | getattr(os, "O_BINARY", 0), 0o600), mode)


def _try_replace(tmp: str | Path, path: str | Path) -> bool:
    try:
        Path(tmp).replace(path)
        return True
    except PermissionError:
        return False


def replace_into(tmp, path):
    for _ in range(20):
        if _try_replace(tmp, path):
            return
        time.sleep(0.05)
    Path(tmp).unlink()
    raise OSError(f"could not replace {path}")


def write_private(path: str | Path, text: str) -> None:
    path = Path(path)
    tmp = path.with_name(f"{path.name}.{os.getpid()}.{time.monotonic_ns()}.tmp")
    try:
        with open_private(tmp, "wb") as f:
            f.write(text.encode("utf-8"))
            f.flush()
            os.fsync(f.fileno())
        replace_into(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            tmp.unlink()
        raise


def make_private_dir(path):
    path = Path(path)
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    if not WINDOWS:
        path.chmod(0o700)
    return path


def which(name):
    if not WINDOWS:
        return shutil.which(name)
    os.environ["NODEFAULTCURRENTDIRECTORYINEXEPATH"] = "1"
    found = shutil.which(name)
    if found and Path(found).resolve().parent == Path.cwd().resolve():
        return None
    return found


def _is_wsl():
    return (
        bool(os.environ.get("WSL_DISTRO_NAME"))
        or "microsoft" in platform.uname().release.lower()
    )


def _unescape_mount(field):
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), field)


def _mount_table():
    try:
        lines = (
            Path("/proc/self/mounts")
            .read_text(encoding="utf-8", errors="replace")
            .splitlines()
        )
    except OSError:
        return []
    return [
        (_unescape_mount(f[1]), f[2], f[3])
        for f in (line.split() for line in lines)
        if len(f) >= 4
    ]


def data_dir_problem(path):
    if WINDOWS:
        profile = os.environ.get("USERPROFILE", "")
        where = ntpath.normcase(ntpath.realpath(str(path)))
        home = ntpath.normcase(ntpath.realpath(profile)) if profile else ""
        try:
            inside = bool(home) and ntpath.commonpath([where, home]) == home
        except ValueError:
            inside = False
        if not inside:
            return f"the data folder {path} is outside your user profile ({profile or 'USERPROFILE is not set'}); Windows keeps it private only there"
        return None
    if not _is_wsl():
        return None
    where = str(Path(path).resolve())
    mounts = [
        m
        for m in _mount_table()
        if where == m[0] or where.startswith(m[0].rstrip("/") + "/")
    ]
    if not mounts:
        return None
    point, fstype, options = max(mounts, key=lambda m: len(m[0]))
    drvfs = fstype == "drvfs" or "aname=drvfs" in options
    if drvfs and "metadata" not in re.split(r"[,;]", options):
        return f"the data folder {path} is on a Windows drive ({point}) mounted without metadata, so its files cannot be made private; use a folder in the Linux file system"
    return None


def spawn(cmd, log=None, env=None, cwd=None):
    out = open_private(log, "wb") if log else subprocess.DEVNULL
    kw = {
        "stdin": subprocess.DEVNULL,
        "stdout": out,
        "stderr": subprocess.STDOUT if log else subprocess.DEVNULL,
        "close_fds": True,
        "env": env,
        "cwd": cwd,
    }
    try:
        if not WINDOWS:
            return subprocess.Popen(cmd, start_new_session=True, **kw)  # noqa: S603  # false-positive: no shell, and only this plugin builds cmd
        flags = subprocess.DETACHED_PROCESS | subprocess.CREATE_NEW_PROCESS_GROUP
        try:
            return subprocess.Popen(  # noqa: S603  # false-positive: no shell, and only this plugin builds cmd
                cmd, creationflags=flags | subprocess.CREATE_BREAKAWAY_FROM_JOB, **kw
            )
        except OSError:
            return subprocess.Popen(cmd, creationflags=flags, **kw)  # noqa: S603  # false-positive: no shell, and only this plugin builds cmd
    finally:
        if log:
            out.close()


def release(proc):
    if proc.poll() is None:
        proc.returncode = 0


def _pid_ok(pid):
    return isinstance(pid, int) and not isinstance(pid, bool) and pid > 1


def _output(cmd, timeout=5, env=None):
    try:
        return subprocess.run(  # noqa: S603  # false-positive: no shell, and cmd is one of this file's fixed probes
            cmd, capture_output=True, text=True, timeout=timeout, env=env
        ).stdout
    except (OSError, subprocess.SubprocessError):
        return None


@contextlib.contextmanager
def _handle(pid):
    h = _k32.OpenProcess(_QUERY, False, pid)
    try:
        yield h
    finally:
        if h:
            _k32.CloseHandle(h)


def describe(pid):
    if WINDOWS:
        with _handle(pid) as h:
            if not h:
                return None
            size = wintypes.DWORD(32768)
            buf = ctypes.create_unicode_buffer(size.value)
            return (
                buf.value
                if _k32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size))
                else None
            )
    try:
        return (
            (Path("/proc") / str(pid) / "cmdline")
            .read_bytes()
            .replace(b"\0", b" ")
            .decode("utf-8", "replace")
            .strip()
        )
    except OSError:
        pass
    return (_output(["ps", "-o", "args=", "-p", str(pid)]) or "").strip() or None


def exe_name(pid):
    if not _pid_ok(pid) or not _running(pid):
        return None
    if WINDOWS:
        seen = describe(pid)
        return ntpath.basename(seen) if seen else None
    try:
        return Path(f"/proc/{pid}/exe").readlink().name.removesuffix(" (deleted)")
    except OSError:
        if Path("/proc/self/exe").exists():
            return None
    comm = (_output(["ps", "-o", "comm=", "-p", str(pid)]) or "").strip()
    return Path(comm).name if comm else None


def command_line(pid):
    if not _pid_ok(pid):
        return None
    if WINDOWS:
        query = f"(Get-CimInstance Win32_Process -Filter 'ProcessId={pid}').CommandLine"
        cmd = ["powershell", "-NoProfile", "-NonInteractive", "-Command", query]
    else:
        try:
            raw = (Path("/proc") / str(pid) / "cmdline").read_bytes()
            return raw.decode("utf-8", "replace").split("\0")[:-1] or None
        except OSError:
            pass
        cmd = ["ps", "-ww", "-o", "args=", "-p", str(pid)]
    args = [
        a or b
        for a, b in re.findall(
            r'"([^"]*)"|(\S+)', (_output(cmd, timeout=30) or "").strip()
        )
    ]
    return args or None


def _stat_fields(pid: int) -> list[str]:
    stat = (Path("/proc") / str(pid) / "stat").read_text()
    return stat.rsplit(")", 1)[1].split()


def started(pid):
    if not _pid_ok(pid):
        return None
    if WINDOWS:
        with _handle(pid) as h:
            if not h:
                return None
            times = [wintypes.FILETIME() for _ in range(4)]
            if not _k32.GetProcessTimes(h, *(ctypes.byref(t) for t in times)):
                return None
            return str(times[0].dwHighDateTime << 32 | times[0].dwLowDateTime)
    try:
        return _stat_fields(pid)[19]
    except (OSError, IndexError):
        if Path("/proc/self/stat").exists():
            return None
    out = _output(
        ["ps", "-o", "lstart=", "-p", str(pid)],
        env={**os.environ, "LC_ALL": "C", "TZ": "UTC"},
    )
    return " ".join((out or "").split()) or None


def _running(pid):
    if WINDOWS:
        with _handle(pid) as h:
            if not h:
                return False
            code = wintypes.DWORD()
            return (
                bool(_k32.GetExitCodeProcess(h, ctypes.byref(code)))
                and code.value == _STILL_ACTIVE
            )
    with contextlib.suppress(ChildProcessError, OSError):
        if os.waitpid(pid, os.WNOHANG)[0] == pid:
            return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    try:
        return _stat_fields(pid)[0] != "Z"
    except (OSError, IndexError):
        pass
    out = _output(["ps", "-o", "stat=", "-p", str(pid)])
    if out is None:
        return True
    state = out.strip()
    return bool(state) and not state.startswith("Z")


def alive(pid, marker, start=None):
    if not _pid_ok(pid) or not _running(pid):
        return False
    seen = describe(pid)
    return (
        seen is not None
        and marker.lower() in seen.lower()
        and (start is None or started(pid) == start)
    )


def stop(pid, marker, start=None, wait=5.0):
    if pid == os.getpid() or not alive(pid, marker, start):
        return False
    with contextlib.suppress(OSError):
        os.kill(pid, signal.SIGTERM)
    if _gone_within(pid, wait):
        return True
    if not WINDOWS:
        with contextlib.suppress(OSError):
            os.kill(pid, signal.SIGKILL)
        _gone_within(pid, wait)
    return not _running(pid)


def _gone_within(pid, wait):
    deadline = time.monotonic() + wait
    while time.monotonic() < deadline:
        if not _running(pid):
            return True
        time.sleep(0.05)
    return False


@contextlib.contextmanager
def locked(path, timeout=30.0):
    with open_private(path, "ab") as f:
        deadline = time.monotonic() + timeout
        while True:
            try:
                if WINDOWS:
                    f.seek(0)
                    msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    fcntl.flock(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() > deadline:
                    raise TimeoutError(f"{path} is locked by another process") from None
                time.sleep(0.05)
        try:
            yield
        finally:
            if WINDOWS:
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(f.fileno(), fcntl.LOCK_UN)
