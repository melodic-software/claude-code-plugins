"""In-use worktree detector across Claude Code, Codex, Antigravity, and OS processes."""

from __future__ import annotations

import ctypes
import errno
import json
import os
import re
import sqlite3
import sys
import urllib.parse
from pathlib import Path
from typing import Any, cast

PATH_RE = re.compile(r'(?:[A-Za-z]:[/\\]|/)[^\s"\'`<>|;,()\[\]{}]{2,}')
QUOTED_PATH_RE = re.compile(
    r"'((?:[A-Za-z]:[/\\]|/)[^'\r\n]+)'|\"((?:[A-Za-z]:[/\\]|/)[^\"\r\n]+)\""
)
INOTIFY_RE = re.compile(
    r"inotify\s+wd:[0-9a-fA-F]+\s+ino:([0-9a-fA-F]+)\s+sdev:([0-9a-fA-F]+)"
)
MSYS_DRIVE_RE = re.compile(r"^/(?:cygdrive/)?([A-Za-z])(?:/(.*))?$")


def _source_ok(paths: set[str], partial: list[str] | None = None) -> dict[str, object]:
    out: dict[str, object] = {"checked": True, "error": "", "paths": sorted(paths)}
    if partial:
        out["partial"] = partial
    return out


def _source_err(error: str) -> dict[str, object]:
    return {"checked": False, "error": error, "paths": []}


def _norm_slash(raw: str) -> str:
    p = raw.replace("\\", "/")
    while len(p) > 1 and p.endswith("/"):
        p = p[:-1]
    return p


def _is_win(on_win: bool = False) -> bool:
    return on_win or sys.platform in ("win32", "cygwin", "msys")


def _to_win_drive(p: str, is_win: bool = False) -> str:
    if not _is_win(is_win):
        return p
    m = MSYS_DRIVE_RE.match(p)
    if not m:
        return p
    drive = m.group(1).upper()
    rest = m.group(2) or ""
    return f"{drive}:/{rest}" if rest else f"{drive}:/"


def _norm_match(raw: str, is_win: bool = False) -> str:
    p = _to_win_drive(_norm_slash(raw), is_win)
    if _is_win(is_win):
        return p.lower()
    return p


def norm_path(raw: str) -> str:
    p = raw.strip().strip("\r\n")
    if not p:
        return ""
    if p.startswith("file://"):
        parsed = urllib.parse.urlparse(p)
        p = urllib.parse.unquote(parsed.path or "")
        if re.match(r"^/[A-Za-z]:", p):
            p = p[1:]
    p = _to_win_drive(_norm_slash(p))
    if p.startswith("/") or re.match(r"^[A-Za-z]:/", p):
        try:
            path_obj = Path(p)
            if path_obj.exists():
                p = _norm_slash(str(path_obj.resolve()))
        except OSError:
            pass
        return p
    return ""


def add_path(dest: set[str], raw: str) -> None:
    p = norm_path(raw)
    if p:
        dest.add(p)


def proc_start_linux(proc_base: str, pid: int) -> str | None:
    try:
        data = (Path(proc_base) / str(pid) / "stat").read_text(
            encoding="utf-8", errors="replace"
        )
        idx = data.rfind(")")
        if idx < 0:
            return None
        fields = data[idx + 2 :].split()
        return fields[19] if len(fields) > 19 else None
    except OSError:
        return None


def _win_pid_alive(pid: int) -> bool:
    win_dll: Any = getattr(ctypes, "WinDLL", None)
    use_ctypes_err = callable(win_dll)
    kernel32: Any
    if use_ctypes_err:
        kernel32 = win_dll("kernel32", use_last_error=True)
    else:
        windll: Any = getattr(ctypes, "windll", None)
        kernel32 = getattr(windll, "kernel32", None) if windll is not None else None
    if kernel32 is None:
        return True
    process_query_limited_info = 0x1000
    still_active = 259
    error_invalid_parameter = 87
    handle: Any = kernel32.OpenProcess(process_query_limited_info, False, pid)
    if not handle:
        get_last_error: Any = getattr(ctypes, "get_last_error", None)
        raw_err: object = (
            get_last_error()
            if use_ctypes_err and callable(get_last_error)
            else kernel32.GetLastError()
        )
        return not (isinstance(raw_err, int) and raw_err == error_invalid_parameter)
    try:
        exit_code = ctypes.c_ulong(0)
        if not kernel32.GetExitCodeProcess(handle, ctypes.byref(exit_code)):
            return True
        return int(exit_code.value) == still_active
    finally:
        kernel32.CloseHandle(handle)


def _pid_alive(proc_root: str, pid: int, pstart: str) -> bool:
    if sys.platform == "win32":
        return _win_pid_alive(pid)
    if sys.platform == "linux" and Path(proc_root).is_dir():
        if not (Path(proc_root) / str(pid)).is_dir():
            return False
        cur_start = proc_start_linux(proc_root, pid)
        return not pstart or cur_start is None or cur_start == pstart
    try:
        os.kill(pid, 0)
        return True
    except PermissionError:
        return True
    except ProcessLookupError:
        return False
    except OSError:
        return True


def _scan_claude_sessions(
    sessions_dir: Path, proc_root: str, paths: set[str]
) -> str | None:
    if not sessions_dir.exists():
        return None
    if not os.access(sessions_dir, os.R_OK | os.X_OK):
        return f"unreadable directory: {sessions_dir}"
    for entry in sessions_dir.glob("*.json"):
        try:
            raw_data: object = json.loads(entry.read_text(encoding="utf-8"))
        except ValueError:
            continue
        except OSError as exc:
            if exc.errno == errno.ENOENT:
                continue
            return f"unreadable session {entry}: {exc}"
        if not isinstance(raw_data, dict):
            continue
        data = cast("dict[str, object]", raw_data)
        pid = data.get("pid")
        cwd = data.get("cwd")
        if (
            not isinstance(pid, int)
            or isinstance(pid, bool)
            or pid <= 0
            or not isinstance(cwd, str)
            or not cwd
        ):
            continue
        pstart = str(data.get("procStart") or "")
        if _pid_alive(proc_root, pid, pstart):
            add_path(paths, cwd)
    return None


def _extract_jsonl_cwds(fpath: Path, paths: set[str]) -> str | None:
    try:
        with fpath.open(encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if '"cwd"' not in line:
                    continue
                try:
                    raw_obj: object = json.loads(line)
                except ValueError:
                    continue
                if isinstance(raw_obj, dict):
                    cwd_v = cast("dict[str, object]", raw_obj).get("cwd")
                    if isinstance(cwd_v, str):
                        add_path(paths, cwd_v)
    except OSError as exc:
        if exc.errno == errno.ENOENT:
            return None
        return f"unreadable transcript {fpath}: {exc}"
    return None


def _walk_jsonl_files(root_dir: Path) -> tuple[list[Path], str | None]:
    walk_err: list[str] = []

    def _on_err(exc: OSError) -> None:
        if exc.errno != errno.ENOENT:
            walk_err.append(f"unreadable directory {exc.filename or root_dir}: {exc}")

    found: list[Path] = []
    for cur_root, _dirs, files in os.walk(root_dir, onerror=_on_err):
        found.extend(
            Path(cur_root) / fname for fname in files if fname.endswith(".jsonl")
        )
    if walk_err:
        return [], walk_err[0]
    return found, None


def _scan_claude_projects(
    projects_dir: Path, caller_sid: str, cutoff: int, paths: set[str]
) -> str | None:
    if not projects_dir.exists():
        return None
    if not os.access(projects_dir, os.R_OK | os.X_OK):
        return f"unreadable directory: {projects_dir}"
    files, walk_err = _walk_jsonl_files(projects_dir)
    if walk_err:
        return walk_err
    for fpath in files:
        norm_full = _norm_slash(str(fpath))
        if caller_sid and (
            fpath.name == f"{caller_sid}.jsonl"
            or f"/{caller_sid}/subagents/" in norm_full
        ):
            continue
        try:
            if fpath.stat().st_mtime < cutoff:
                continue
        except OSError as exc:
            if exc.errno == errno.ENOENT:
                continue
            return f"unreadable transcript {fpath}: {exc}"
        err = _extract_jsonl_cwds(fpath, paths)
        if err:
            return err
    return None


def scan_claude_code(
    claude_dir: str, proc_root: str, caller_sid: str, cutoff: int
) -> dict[str, object]:
    base = Path(claude_dir)
    if not base.exists():
        return _source_ok(set())
    if not os.access(base, os.R_OK | os.X_OK):
        return _source_err(f"unreadable directory: {base}")
    paths: set[str] = set()
    err = _scan_claude_sessions(base / "sessions", proc_root, paths)
    if err:
        return _source_err(err)
    err = _scan_claude_projects(base / "projects", caller_sid, cutoff, paths)
    if err:
        return _source_err(err)
    return _source_ok(paths)


def _read_codex_session_cwds(fpath: Path, cutoff: int, paths: set[str]) -> str | None:
    try:
        if fpath.stat().st_mtime < cutoff:
            return None
        with fpath.open(encoding="utf-8", errors="replace") as fh:
            first = fh.readline()
    except OSError as exc:
        if exc.errno == errno.ENOENT:
            return None
        return f"unreadable codex session {fpath}: {exc}"
    try:
        raw_obj: object = json.loads(first)
    except ValueError:
        return None
    if not isinstance(raw_obj, dict):
        return None
    obj = cast("dict[str, object]", raw_obj)
    payload = obj.get("payload")
    if isinstance(payload, dict):
        pcwd = cast("dict[str, object]", payload).get("cwd")
        if isinstance(pcwd, str):
            add_path(paths, pcwd)
    cwd_v = obj.get("cwd")
    if isinstance(cwd_v, str):
        add_path(paths, cwd_v)
    return None


def _scan_codex_sessions(
    sessions_dir: Path, cutoff: int, paths: set[str]
) -> str | None:
    if not sessions_dir.exists():
        return None
    if not os.access(sessions_dir, os.R_OK | os.X_OK):
        return f"unreadable directory: {sessions_dir}"
    files, walk_err = _walk_jsonl_files(sessions_dir)
    if walk_err:
        return walk_err
    for fpath in files:
        err = _read_codex_session_cwds(fpath, cutoff, paths)
        if err:
            return err
    return None


def _scan_codex_sqlite(db_path: Path, cutoff: int, paths: set[str]) -> str | None:
    if not os.access(db_path, os.R_OK):
        return f"unreadable sqlite db: {db_path}"
    try:
        con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=2.0)
        try:
            cols = {r[1] for r in con.execute("PRAGMA table_info(threads)")}
            if "cwd" not in cols or "updated_at" not in cols:
                return None
            if "archived" in cols:
                rows = con.execute(
                    "SELECT cwd FROM threads WHERE updated_at >= ? "
                    "AND COALESCE(archived, 0) = 0",
                    (cutoff,),
                )
            else:
                rows = con.execute(
                    "SELECT cwd FROM threads WHERE updated_at >= ?",
                    (cutoff,),
                )
            for (cwd,) in rows:
                if isinstance(cwd, str) and cwd:
                    add_path(paths, cwd)
        finally:
            con.close()
    except sqlite3.Error as exc:
        return f"sqlite error in {db_path}: {exc}"
    return None


def scan_codex(codex_dir: str, cutoff: int) -> dict[str, object]:
    base = Path(codex_dir)
    if not base.exists():
        return _source_ok(set())
    if not os.access(base, os.R_OK | os.X_OK):
        return _source_err(f"unreadable directory: {base}")
    paths: set[str] = set()
    err = _scan_codex_sessions(base / "sessions", cutoff, paths)
    if err:
        return _source_err(err)
    for db_path in sorted(base.glob("state_*.sqlite")):
        err = _scan_codex_sqlite(db_path, cutoff, paths)
        if err:
            return _source_err(err)
    return _source_ok(paths)


def _add_workspace_uris(uris: object, paths: set[str]) -> None:
    if not isinstance(uris, str) or not uris:
        return
    try:
        parsed: object = json.loads(uris)
    except ValueError:
        for tok in re.split(r"[\s,]+", uris):
            if tok:
                add_path(paths, tok)
        return
    if isinstance(parsed, list):
        for u in cast("list[object]", parsed):
            if isinstance(u, str):
                add_path(paths, u)
    elif isinstance(parsed, str):
        add_path(paths, parsed)


def _record_agy_summary_row(
    row_map: dict[str, object],
    wt_base: Path,
    cutoff: int,
    paths: set[str],
    conv_roots: set[str],
) -> None:
    if row_map.get("killed"):
        return
    mtime = row_map.get("last_modified_time")
    ts = 0
    if isinstance(mtime, (int, float)):
        ts = int(mtime / 1000) if mtime > 10**11 else int(mtime)
    active = (
        row_map.get("status") == "CASCADE_RUN_STATUS_RUNNING"
        or bool(row_map.get("not_fully_idle"))
        or ts >= cutoff
    )
    if not active:
        return
    cid = row_map.get("conversation_id")
    if isinstance(cid, str) and cid:
        add_path(paths, str(wt_base / cid))
        add_path(conv_roots, str(wt_base / cid))
    _add_workspace_uris(row_map.get("workspace_uris"), paths)


def _scan_agy_db(
    db_path: Path,
    wt_base: Path,
    cutoff: int,
    paths: set[str],
    conv_roots: set[str],
) -> str | None:
    if not db_path.exists():
        return None
    if not os.access(db_path, os.R_OK):
        return f"unreadable sqlite db: {db_path}"
    try:
        con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=2.0)
        try:
            cur = con.execute("SELECT * FROM conversation_summaries")
            col_names = [desc[0] for desc in (cur.description or ())]
            if "conversation_id" not in col_names:
                return None
            for row in cur:
                row_map = {
                    col_names[i]: row[i] for i in range(min(len(col_names), len(row)))
                }
                _record_agy_summary_row(row_map, wt_base, cutoff, paths, conv_roots)
        finally:
            con.close()
    except sqlite3.Error as exc:
        return f"sqlite error in {db_path}: {exc}"
    return None


def _scan_agy_conversation_entry(
    entry: Path,
    wt_base: Path,
    cutoff: int,
    paths: set[str],
    conv_roots: set[str],
) -> str | None:
    try:
        if entry.stat().st_mtime >= cutoff:
            add_path(paths, str(wt_base / entry.stem))
            add_path(conv_roots, str(wt_base / entry.stem))
    except OSError as exc:
        if exc.errno == errno.ENOENT:
            return None
        return f"unreadable conversation {entry}: {exc}"
    return None


def _scan_agy_conversations(
    conv_dir: Path,
    wt_base: Path,
    cutoff: int,
    paths: set[str],
    conv_roots: set[str],
) -> str | None:
    if not conv_dir.exists():
        return None
    if not os.access(conv_dir, os.R_OK | os.X_OK):
        return f"unreadable directory: {conv_dir}"
    for entry in conv_dir.glob("*.pb"):
        err = _scan_agy_conversation_entry(entry, wt_base, cutoff, paths, conv_roots)
        if err is not None:
            return err
    return None


def _scan_agy_brain_child(
    child: Path,
    wt_base: Path,
    cutoff: int,
    paths: set[str],
    conv_roots: set[str],
) -> str | None:
    tpath = child / ".system_generated" / "logs" / "transcript.jsonl"
    try:
        st = tpath.stat() if tpath.exists() else child.stat()
    except OSError as exc:
        if exc.errno == errno.ENOENT:
            return None
        return f"unreadable brain dir {child}: {exc}"
    if st.st_mtime < cutoff:
        return None
    add_path(paths, str(wt_base / child.name))
    add_path(conv_roots, str(wt_base / child.name))
    meta_file = child / "active_workspaces.json"
    if not meta_file.is_file():
        return None
    try:
        raw_meta: object = json.loads(meta_file.read_text(encoding="utf-8"))
        if isinstance(raw_meta, list):
            for item in cast("list[object]", raw_meta):
                if isinstance(item, str):
                    add_path(paths, item)
    except ValueError:
        return None
    except OSError as exc:
        if exc.errno == errno.ENOENT:
            return None
        return f"unreadable workspace metadata {meta_file}: {exc}"
    return None


def _scan_agy_brain(
    brain_dir: Path,
    wt_base: Path,
    caller_agy: str,
    cutoff: int,
    out: tuple[set[str], set[str]],
) -> str | None:
    paths, conv_roots = out
    if not brain_dir.exists():
        return None
    if not os.access(brain_dir, os.R_OK | os.X_OK):
        return f"unreadable directory: {brain_dir}"
    for child in brain_dir.iterdir():
        if not child.is_dir():
            continue
        if caller_agy and child.name == caller_agy:
            continue
        err = _scan_agy_brain_child(child, wt_base, cutoff, paths, conv_roots)
        if err:
            return err
    return None


def scan_antigravity(
    agy_dir: str, caller_agy: str, cutoff: int
) -> tuple[dict[str, object], list[str]]:
    base = Path(agy_dir)
    if not base.exists():
        return _source_ok(set()), []
    if not os.access(base, os.R_OK | os.X_OK):
        return _source_err(f"unreadable directory: {base}"), []
    paths: set[str] = set()
    conv_roots: set[str] = set()
    wt_base = base / "worktrees"
    err = _scan_agy_db(
        base / "conversation_summaries.db", wt_base, cutoff, paths, conv_roots
    )
    if err:
        return _source_err(err), []
    err = _scan_agy_conversations(
        base / "conversations", wt_base, cutoff, paths, conv_roots
    )
    if err:
        return _source_err(err), []
    err = _scan_agy_brain(
        base / "brain", wt_base, caller_agy, cutoff, (paths, conv_roots)
    )
    if err:
        return _source_err(err), []
    return _source_ok(paths), sorted(conv_roots)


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
    """A process that cleared its dumpable flag (such as ssh-agent) gets root-owned
    /proc/<pid> files, so its cwd and fds cannot be read; see proc_pid(5)."""
    try:
        return (entry / "environ").stat().st_uid != my_uid
    except OSError:
        return False


def _proc_comm(entry: Path) -> str:
    try:
        return (entry / "comm").read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return "?"


def _scan_proc_fds(
    entry: Path, proc_root: str, owned: bool, paths: set[str]
) -> str | None:
    fd_dir = entry / "fd"
    if not fd_dir.is_dir():
        return None
    pid = int(entry.name)
    try:
        for fd_entry in fd_dir.iterdir():
            if not fd_entry.name.isdigit():
                continue
            try:
                add_path(paths, str(fd_entry.readlink()))
            except OSError as exc:
                if (
                    exc.errno not in (errno.ENOENT, errno.ESRCH)
                    and entry.is_dir()
                    and owned
                ):
                    return f"unreadable fd for pid {pid}"
    except OSError as exc:
        if exc.errno in (errno.ENOENT, errno.ESRCH) or not entry.is_dir():
            return None
        if owned or proc_root != "/proc":
            return f"unreadable fd dir for pid {pid}"
    return None


def _scan_proc_cmdline(entry: Path, paths: set[str]) -> None:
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
            if "/" in m or "\\" in m:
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
    ctx: tuple[str, int, bool],
    paths: set[str],
    inotify_inodes: set[str],
    partial: list[str],
) -> tuple[bool, str | None]:
    proc_root, my_uid, on_win = ctx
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
            _scan_proc_cmdline(entry, paths)
            partial.append(
                f"pid {entry.name} ({_proc_comm(entry)}) non-dumpable: cwd and open files unreadable, arguments checked"
            )
            return False, None
        return False, _handle_unreadable_cwd(entry, proc_root, owned, my_uid, on_win)
    err = _scan_proc_fds(entry, proc_root, owned, paths)
    if err:
        return True, err
    _scan_proc_cmdline(entry, paths)
    _scan_proc_inotify(entry, inotify_inodes)
    return True, None


def scan_processes(
    proc_root: str, self_pids: set[int], on_win: bool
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
    ctx = (proc_root, my_uid, on_win)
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


def cmd_collect(argv: list[str]) -> int:
    (
        out_file,
        idle_s,
        caller_sid,
        proc_root,
        now_s,
        claude_dir,
        codex_dir,
        agy_dir,
        caller_agy,
        self_pids_s,
        on_win_s,
    ) = argv[:11]
    cutoff = int(now_s) - max(0, int(idle_s)) * 60
    on_win = on_win_s == "1"
    self_pids = {int(x) for x in re.findall(r"\d+", self_pids_s)}
    self_pids.add(os.getpid())
    self_pids.add(os.getppid())

    cc = scan_claude_code(claude_dir, proc_root, caller_sid, cutoff)
    cx = scan_codex(codex_dir, cutoff)
    ag, agy_conv_roots = scan_antigravity(agy_dir, caller_agy, cutoff)
    pr, inotify_inodes, win_lines = scan_processes(proc_root, self_pids, on_win)

    all_in_use: set[str] = set()
    for src in (cc, cx, ag, pr):
        raw_paths = src.get("paths")
        if isinstance(raw_paths, list):
            for p in cast("list[object]", raw_paths):
                if isinstance(p, str) and p:
                    all_in_use.add(p)

    report = {
        "on_win": on_win,
        "sources": {
            "claude_code": cc,
            "codex": cx,
            "antigravity": ag,
            "processes": pr,
        },
        "in_use": sorted(all_in_use),
        "antigravity_conv_roots": agy_conv_roots,
        "inotify_inodes": inotify_inodes,
        "win_lines": win_lines,
    }
    with Path(out_file).open("w", encoding="utf-8") as fh:
        json.dump(report, fh, sort_keys=True)
        fh.write("\n")
    return 0


def _norm_str_list(raw: object, is_win: bool) -> list[str]:
    if not isinstance(raw, list):
        return []
    return [
        _norm_match(str(item), is_win) for item in cast("list[object]", raw) if item
    ]


def _extract_source_paths(
    report: dict[str, object], is_win: bool
) -> list[tuple[str, list[str]]]:
    raw_sources = report.get("sources")
    sources = (
        cast("dict[str, object]", raw_sources) if isinstance(raw_sources, dict) else {}
    )
    out: list[tuple[str, list[str]]] = []
    for name in ("processes", "claude_code", "codex", "antigravity"):
        raw_entry = sources.get(name)
        plist = (
            _norm_str_list(cast("dict[str, object]", raw_entry).get("paths"), is_win)
            if isinstance(raw_entry, dict)
            else []
        )
        out.append((name, plist))
    return out


def _parse_inotify_by_dev(inotify_set: set[str]) -> dict[tuple[int, int], set[int]]:
    by_dev: dict[tuple[int, int], set[int]] = {}
    for item in inotify_set:
        parts = item.split(":")
        if len(parts) != 3:
            continue
        try:
            maj, minor, ino = int(parts[0]), int(parts[1]), int(parts[2])
        except ValueError:
            continue
        by_dev.setdefault((maj, minor), set()).add(ino)
    return by_dev


def _descendant_inotify_match(
    target: Path, inotify_set: set[str], dev_inodes: set[int]
) -> bool:
    if not dev_inodes:
        return False
    skip = {".git", "node_modules", ".venv"}
    stack = [target]
    visited = 0
    max_dirs = 4096
    while stack and visited < max_dirs:
        cur = stack.pop()
        visited += 1
        try:
            with os.scandir(cur) as it:
                for ent in it:
                    if _scandir_entry_matches(ent, inotify_set, dev_inodes):
                        return True
                    try:
                        if ent.is_dir(follow_symlinks=False) and ent.name not in skip:
                            stack.append(Path(ent.path))
                    except OSError:
                        continue
        except OSError:
            continue
    return False


def _scandir_entry_matches(
    ent: os.DirEntry[str], inotify_set: set[str], dev_inodes: set[int]
) -> bool:
    try:
        if ent.inode() not in dev_inodes:
            return False
        st = ent.stat(follow_symlinks=False)
    except OSError:
        return False
    if hasattr(os, "major") and hasattr(os, "minor"):
        key = f"{os.major(st.st_dev)}:{os.minor(st.st_dev)}:{st.st_ino}"
        return key in inotify_set
    return False


def _target_candidates(
    target: str, is_win: bool
) -> tuple[set[str], str, Path | None, tuple[int, int] | None]:
    norm_t = _to_win_drive(_norm_slash(target), is_win)
    cands = {_norm_match(target, is_win), _norm_match(norm_t, is_win)}
    dev_ino = ""
    real_path: Path | None = None
    dev_pair: tuple[int, int] | None = None
    path_obj = Path(norm_t)
    if path_obj.exists():
        try:
            real_path = path_obj.resolve()
            cands.add(_norm_match(str(real_path), is_win))
            st = real_path.stat()
            if hasattr(os, "major") and hasattr(os, "minor"):
                maj = os.major(st.st_dev)
                minor = os.minor(st.st_dev)
                dev_pair = (maj, minor)
                dev_ino = f"{maj}:{minor}:{st.st_ino}"
        except OSError:
            pass
    cands.discard("")
    return cands, dev_ino, real_path, dev_pair


def _paths_match(plist: list[str], cands: set[str]) -> bool:
    for p in plist:
        for c in cands:
            if p == c or p.startswith(c + "/"):
                return True
    return False


def _ancestors_match(roots: list[str], cands: set[str]) -> bool:
    for r in roots:
        for c in cands:
            if c == r or c.startswith(r + "/"):
                return True
    return False


def _match_one_target(
    target: str,
    inotify_ctx: tuple[set[str], dict[tuple[int, int], set[int]]],
    source_paths: list[tuple[str, list[str]]],
    extra_ctx: tuple[list[str], list[str], list[str], bool],
) -> str:
    inotify_set, inotify_by_dev = inotify_ctx
    extra_in_use, win_lines, agy_conv_roots, is_win = extra_ctx
    cands, dev_ino, real_path, dev_pair = _target_candidates(target, is_win)
    if dev_ino and dev_ino in inotify_set:
        return "processes"
    if (
        real_path is not None
        and dev_pair is not None
        and dev_pair in inotify_by_dev
        and _descendant_inotify_match(real_path, inotify_set, inotify_by_dev[dev_pair])
    ):
        return "processes"
    for name, plist in source_paths:
        if _paths_match(plist, cands):
            return name
    if _ancestors_match(agy_conv_roots, cands):
        return "antigravity"
    if _paths_match(extra_in_use, cands):
        return "in-use"
    if win_lines:
        for c in cands:
            wc = c.lower().replace("/", "\\")
            pat = re.compile(re.escape(wc) + r'[\\"\' \n]')
            if any(pat.search(ln) for ln in win_lines):
                return "processes"
    return ""


def cmd_match(argv: list[str]) -> int:
    try:
        with Path(argv[0]).open(encoding="utf-8") as fh:
            raw_d: object = json.load(fh)
    except (OSError, ValueError):
        return 2
    if not isinstance(raw_d, dict):
        return 2
    d = cast("dict[str, object]", raw_d)
    is_win = _is_win(bool(d.get("on_win")))

    raw_inodes = d.get("inotify_inodes")
    inotify_set: set[str] = (
        {str(x) for x in cast("list[object]", raw_inodes)}
        if isinstance(raw_inodes, list)
        else set()
    )
    inotify_ctx = (inotify_set, _parse_inotify_by_dev(inotify_set))
    source_paths = _extract_source_paths(d, is_win)
    extra_in_use = _norm_str_list(d.get("in_use"), is_win)
    raw_win = d.get("win_lines")
    win_lines = (
        [
            str(ln).lower().replace("/", "\\") + "\n"
            for ln in cast("list[object]", raw_win)
            if ln
        ]
        if isinstance(raw_win, list)
        else []
    )
    agy_conv_roots = _norm_str_list(d.get("antigravity_conv_roots"), is_win)
    extra_ctx = (extra_in_use, win_lines, agy_conv_roots, is_win)

    raw_in = sys.stdin.buffer.read()
    targets = [
        t.decode("utf-8", errors="surrogateescape") for t in raw_in.split(b"\0") if t
    ]
    for target in targets:
        matched = _match_one_target(target, inotify_ctx, source_paths, extra_ctx)
        if matched:
            sys.stdout.buffer.write(
                f"{target}\t{matched}\n".encode("utf-8", errors="surrogateescape")
            )
    return 0


def main() -> int:
    if len(sys.argv) < 2:
        return 2
    cmd = sys.argv[1]
    if cmd == "collect":
        return cmd_collect(sys.argv[2:])
    if cmd == "match":
        return cmd_match(sys.argv[2:])
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
