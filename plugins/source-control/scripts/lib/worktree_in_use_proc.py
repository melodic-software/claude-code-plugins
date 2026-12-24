from __future__ import annotations

import errno
import os
import re
from collections.abc import Callable
from pathlib import Path

PATH_RE = re.compile(r'(?:[A-Za-z]:[/\\]|/)[^\s"\'`<>|;,()\[\]{}]{2,}')
QUOTED_PATH_RE = re.compile(
    r"'((?:[A-Za-z]:[/\\]|/)[^'\r\n]+)'|\"((?:[A-Za-z]:[/\\]|/)[^\"\r\n]+)\""
)
INOTIFY_RE = re.compile(
    r"inotify\s+wd:[0-9a-fA-F]+\s+ino:([0-9a-fA-F]+)\s+sdev:([0-9a-fA-F]+)"
)


def _source_ok(paths: set[str], partial: list[str] | None = None) -> dict[str, object]:
    out: dict[str, object] = {"checked": True, "error": "", "paths": sorted(paths)}
    if partial:
        out["partial"] = partial
    return out


def _source_err(error: str) -> dict[str, object]:
    return {"checked": False, "error": error, "paths": []}


def is_user_manager(proc_base: str, pid: int, uid: int, allow_pam: bool = True) -> bool:
    try:
        cg = (Path(proc_base) / str(pid) / "cgroup").read_text(
            encoding="utf-8", errors="replace"
        )
        if cg != f"0::/user.slice/user-{uid}.slice/user@{uid}.service/init.scope\n":
            return False
        st = (Path(proc_base) / str(pid) / "stat").read_text(
            encoding="utf-8", errors="replace"
        )
    except OSError:
        return False
    if re.match(r"^\d+ \(systemd\) \S+ 1 ", st):
        return True
    if allow_pam:
        m = re.match(r"^\d+ \(\(sd-pam\)\) \S+ (\d+) ", st)
        if m:
            return is_user_manager(proc_base, int(m.group(1)), uid, False)
    return False


def _handle_unreadable_cwd(
    entry: Path, proc_root: str, owned: bool, my_uid: int, on_win: bool
) -> str | None:
    if not on_win and proc_root != "/proc":
        return f"unreadable cwd in {entry}"
    if not (owned and entry.is_dir()):
        return None
    pid = int(entry.name)
    try:
        stat_txt = (entry / "stat").read_text(encoding="utf-8", errors="replace")
    except OSError:
        if not entry.is_dir():
            return None
        return f"unreadable proc stat for pid {pid}"
    if re.search(r"\) [ZX] ", stat_txt):
        return None
    if is_user_manager(proc_root, pid, my_uid):
        return None
    return f"unreadable cwd for owned pid {pid}"


def _is_non_dumpable(entry: Path, my_uid: int) -> bool:
    # The dumpable attribute: https://man7.org/linux/man-pages/man5/proc_pid.5.html
    try:
        return (entry / "environ").stat().st_uid != my_uid
    except OSError:
        return False


def _proc_comm(entry: Path) -> str:
    try:
        return (entry / "comm").read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return "?"


def _is_vanished_or_zombie(entry: Path) -> bool:
    if not entry.is_dir():
        return True
    try:
        stat_txt = (entry / "stat").read_text(encoding="utf-8", errors="replace")
    except OSError:
        return not entry.is_dir()
    return bool(re.search(r"\) [ZX] ", stat_txt))


def _ignore_live_fd_race(entry: Path, proc_root: str, my_uid: int) -> bool:
    if proc_root != "/proc":
        return False
    if _is_vanished_or_zombie(entry):
        return True
    return my_uid >= 0 and (
        _is_non_dumpable(entry, my_uid)
        or is_user_manager(proc_root, int(entry.name), my_uid)
    )


def _scan_fd_links(
    entry: Path,
    ctx: tuple[str, int, bool, Callable[[set[str], str], None]],
    owned: bool,
    paths: set[str],
) -> str | None:
    proc_root, my_uid, _on_win, add_path = ctx
    for fd_entry in (entry / "fd").iterdir():
        if not fd_entry.name.isdigit():
            continue
        try:
            add_path(paths, str(fd_entry.readlink()))
        except OSError as exc:
            if exc.errno in (errno.ENOENT, errno.ESRCH):
                continue
            if _ignore_live_fd_race(entry, proc_root, my_uid):
                return None
            if owned:
                return f"unreadable fd for pid {int(entry.name)}"
    return None


def _scan_proc_fds(
    entry: Path,
    ctx: tuple[str, int, bool, Callable[[set[str], str], None]],
    owned: bool,
    paths: set[str],
) -> str | None:
    proc_root, my_uid, _on_win, _add_path = ctx
    fd_dir = entry / "fd"
    if not fd_dir.is_dir():
        return None
    pid = int(entry.name)
    try:
        return _scan_fd_links(entry, ctx, owned, paths)
    except OSError as exc:
        if exc.errno in (errno.ENOENT, errno.ESRCH) or _ignore_live_fd_race(
            entry, proc_root, my_uid
        ):
            return None
        if owned or proc_root != "/proc":
            return f"unreadable fd dir for pid {pid}"
    return None


def _scan_proc_cmdline(
    entry: Path,
    paths: set[str],
    add_path: Callable[[set[str], str], None],
) -> None:
    cmdline_file = entry / "cmdline"
    if not cmdline_file.is_file():
        return
    try:
        raw_cmd = cmdline_file.read_bytes()
    except OSError:
        return
    for part in raw_cmd.split(b"\0"):
        if not part:
            continue
        s = part.decode("utf-8", errors="ignore")
        if len(s) > 1:
            add_path(paths, s)
        if "=" in s:
            rhs = s.split("=", 1)[1].strip("\"'")
            if len(rhs) > 1:
                add_path(paths, rhs)
        for q1, q2 in QUOTED_PATH_RE.findall(s):
            add_path(paths, q1 or q2)
        for m in PATH_RE.findall(s):
            add_path(paths, m)


def _scan_proc_inotify(entry: Path, inotify_inodes: set[str]) -> None:
    fdinfo_dir = entry / "fdinfo"
    if not (fdinfo_dir.is_dir() and os.access(fdinfo_dir, os.R_OK | os.X_OK)):
        return
    try:
        files = list(fdinfo_dir.iterdir())
    except OSError:
        return
    for info_file in files:
        if not info_file.name.isdigit():
            continue
        try:
            txt = info_file.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        if "inotify " not in txt:
            continue
        for m in INOTIFY_RE.finditer(txt):
            ino = int(m.group(1), 16)
            sdev_raw = int(m.group(2), 16)
            inotify_inodes.add(f"{sdev_raw >> 20}:{sdev_raw & 0xFFFFF}:{ino}")


def _scan_one_proc(
    entry: Path,
    ctx: tuple[str, int, bool, Callable[[set[str], str], None]],
    paths: set[str],
    inotify_inodes: set[str],
    partial: list[str],
) -> tuple[bool, str | None]:
    proc_root, my_uid, on_win, add_path = ctx
    try:
        st = entry.stat()
    except OSError:
        return False, None
    owned = my_uid >= 0 and st.st_uid == my_uid
    try:
        add_path(paths, str((entry / "cwd").readlink()))
    except OSError as exc:
        if proc_root == "/proc" and exc.errno in (errno.ENOENT, errno.ESRCH):
            return False, None
        if owned and proc_root == "/proc" and _is_non_dumpable(entry, my_uid):
            _scan_proc_cmdline(entry, paths, add_path)
            partial.append(
                f"pid {entry.name} ({_proc_comm(entry)}) non-dumpable: cwd and open files unreadable, arguments checked"
            )
            return False, None
        return False, _handle_unreadable_cwd(entry, proc_root, owned, my_uid, on_win)
    err = _scan_proc_fds(entry, ctx, owned, paths)
    if err:
        return True, err
    _scan_proc_cmdline(entry, paths, add_path)
    _scan_proc_inotify(entry, inotify_inodes)
    return True, None


def scan_processes(
    proc_root: str,
    self_pids: set[int],
    on_win: bool,
    add_path: Callable[[set[str], str], None],
) -> tuple[dict[str, object], list[str], list[str]]:
    win_lines: list[str] = []
    if on_win:
        raw_win = os.environ.get("IN_USE_WIN_PROCS", "")
        win_lines = [ln for ln in raw_win.splitlines() if ln.strip()]
        if not win_lines:
            return _source_err("Windows Win32_Process query read no process"), [], []
    pbase = Path(proc_root)
    if not pbase.is_dir() or not os.access(pbase, os.R_OK | os.X_OK):
        if on_win:
            return _source_ok(set()), [], win_lines
        return _source_err(f"proc root unreadable: {pbase}"), [], win_lines
    try:
        entries = list(pbase.iterdir())
    except OSError as exc:
        return _source_err(str(exc)), [], win_lines
    my_uid = os.getuid() if hasattr(os, "getuid") else -1
    paths: set[str] = set()
    inotify_inodes: set[str] = set()
    seen_any = False
    partial: list[str] = []
    ctx = (proc_root, my_uid, on_win, add_path)
    for entry in entries:
        if not entry.name.isdigit() or int(entry.name) in self_pids:
            continue
        read_cwd, err = _scan_one_proc(entry, ctx, paths, inotify_inodes, partial)
        if read_cwd:
            seen_any = True
        if err:
            return _source_err(err), [], win_lines
    if not seen_any and not on_win:
        return (
            _source_err(f"proc scan saw zero readable processes under {pbase}"),
            [],
            win_lines,
        )
    return _source_ok(paths, partial), sorted(inotify_inodes), win_lines
