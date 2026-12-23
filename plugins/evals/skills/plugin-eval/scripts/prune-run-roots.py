#!/usr/bin/env python3
"""prune-run-roots - remove plugin-eval run roots that no run still uses.

    prune-run-roots.py [<run-root>...]

With no argument the candidates are every direct child of $HOME/.ev (a missing
$HOME/.ev has none) except the docker-links state files, and every legacy run
root: a direct child of $HOME whose name is .ev or ev followed by at least one
more character (so eval* too), other than $HOME/.ev itself. A candidate is removed only when all of these hold:

- it is a directory, not a symlink, and its realpath is a direct child of the
  realpath of $HOME/.ev, or a legacy run root: a direct child of the realpath
  of $HOME named .ev?* or ev?*, and not the realpath of $HOME/.ev;
- it holds at least one claude-eval-* directory, and an undotted legacy root
  holds nothing else directly inside it;
- nothing in it changed for 3 days: the root and every entry under it, read
  without following symlinks, has an mtime older than 3 days (a directory it
  cannot open, such as a mode-000 sealed/, counts by its own mtime);
- no process has a file open under it or its working directory there, read
  from /proc/<pid>/fd and /proc/<pid>/cwd.

Two kinds of direct child of $HOME/.ev are checked by their own rules instead:
a claude-eval-* sandbox a run left there with no run root around it is removed
under the 3-day and /proc rules above, and a loose regular file (not a symlink)
is removed once its mtime is older than 14 days and no process holds it open.

Removal follows sandboxes.md, Removing a run root: chmod u+rwx on each
claude-eval-* directory, chmod 700 on its sealed/, chmod u+rwx on every
directory below the root, then the root is removed. A symlink is never opened.

One line per candidate: `removed: <path>`, `kept (<reason>): <path>`,
`refused (<reason>): <path>`, or `left behind (<error>): <path>`. A legacy
entry that is a symlink or holds no sandbox is left, and its line says what
removing it by hand takes.

Exit: 0 every candidate was removed, kept or refused; 1 a removal failed and
left a path; 2 nothing was checked: $HOME is unset, $HOME or $HOME/.ev resolves
to the root or a shared temp directory, or /proc cannot be read.
"""

from __future__ import annotations

import argparse
import contextlib
import os
import shutil
import stat
import sys
import tempfile
import time
from pathlib import Path

MIN_PYTHON = (3, 8)
MAX_IDLE_SECONDS = 3 * 24 * 60 * 60
MAX_LOOSE_FILE_SECONDS = 14 * 24 * 60 * 60
SANDBOX_PREFIX = "claude-eval-"
LEGACY_PREFIXES = (".ev", "ev")
STATE_PREFIX = ".docker-link-swap"


def _norm_abs(raw: str) -> Path:
    base = Path(raw)
    joined = base if base.is_absolute() else Path.cwd() / base
    parts: list[str] = []
    for part in joined.parts:
        if part in ("", "."):
            continue
        if part == ".." and parts and parts[-1] not in ("..", joined.anchor):
            parts.pop()
        else:
            parts.append(part)
    return Path(*parts)


def _resolve_safe(path: Path) -> Path:
    try:
        return path.resolve()
    except (OSError, RuntimeError):
        return _norm_abs(str(path))


def shared_dirs():
    return {
        str(_resolve_safe(Path(p)))
        for p in ("/", "/tmp", "/var/tmp", tempfile.gettempdir())  # noqa: S108  # protected system roots refused by prune check
    }


def is_under(path, root):
    return path == root or path.startswith(root + os.sep)


def held_roots(roots):
    held = set()
    proc_dir = Path("/proc")
    for entry in proc_dir.iterdir():
        pid = entry.name
        if not pid.isdigit():
            continue
        links = [entry / "cwd"]
        fd_dir = entry / "fd"
        with contextlib.suppress(OSError):
            links.extend(fd_dir.iterdir())
        for link in links:
            try:
                target = os.readlink(link)  # noqa: PTH115  # Python 3.8 minimum (MIN_PYTHON)
            except OSError:
                continue
            held.update(r for r in roots if is_under(target, r))
    return held


def _lstat_mtime(path: Path):
    try:
        return path.lstat().st_mtime
    except OSError:
        return None


def changed_recently(root, now):
    if now - os.lstat(root).st_mtime <= MAX_IDLE_SECONDS:
        return True
    for dirpath, dirnames, filenames in os.walk(root, onerror=lambda _e: None):
        dir_p = Path(dirpath)
        for name in dirnames + filenames:
            mtime = _lstat_mtime(dir_p / name)
            if mtime is not None and now - mtime <= MAX_IDLE_SECONDS:
                return True
    return False


def is_sandbox(entry):
    return entry.name.startswith(SANDBOX_PREFIX) and entry.is_dir(follow_symlinks=False)


def has_sandbox(root):
    with os.scandir(root) as entries:
        return any(is_sandbox(e) for e in entries)


def only_sandboxes(root):
    with os.scandir(root) as entries:
        return all(is_sandbox(e) for e in entries)


def add_owner_rwx(path):
    mode = os.lstat(path).st_mode
    if stat.S_ISDIR(mode):
        Path(path).chmod(stat.S_IMODE(mode) | stat.S_IRWXU)


def remove(root):
    if not stat.S_ISDIR(os.lstat(root).st_mode):
        Path(root).unlink()
        return
    add_owner_rwx(root)
    with os.scandir(root) as entries:
        sandboxes = [Path(e.path) for e in entries if is_sandbox(e)]
    if Path(root).name.startswith(SANDBOX_PREFIX):
        sandboxes.append(Path(root))
    for sandbox in sandboxes:
        add_owner_rwx(sandbox)
        sealed = sandbox / "sealed"
        if sealed.is_dir() and not sealed.is_symlink():
            Path(sealed).chmod(0o700)
    for dirpath, dirnames, _ in os.walk(root):
        dir_p = Path(dirpath)
        for name in dirnames:
            add_owner_rwx(dir_p / name)
    shutil.rmtree(root)


def is_legacy_name(name):
    return any(name.startswith(p) and len(name) > len(p) for p in LEGACY_PREFIXES)


def is_legacy(path, home_root):
    p = Path(path)
    return str(p.parent) == home_root and is_legacy_name(p.name)


def idle_verdict(real: str, now: float) -> tuple[str, str]:
    if changed_recently(real, now):
        return "kept", "changed within 3 days"
    return "candidate", real


def classify_file(p: Path, real: str, ev_root: str, now: float) -> tuple[str, str]:
    if p.is_file() and str(Path(real).parent) == ev_root:
        if p.name.startswith(STATE_PREFIX):
            return "kept", f"a {STATE_PREFIX}* state file"
        if now - os.lstat(real).st_mtime <= MAX_LOOSE_FILE_SECONDS:
            return "kept", "a loose file changed within 14 days"
        return "candidate", real
    return "refused", "not a directory"


def classify(path, ev_root, home_root, now):
    path = path.rstrip(os.sep) or os.sep
    p = Path(path)
    abs_p = _norm_abs(path)
    legacy = is_legacy(str(_resolve_safe(abs_p.parent) / abs_p.name), home_root)
    if p.is_symlink():
        if legacy:
            return "refused", (
                "a symlink, not followed; rm on the link alone removes it, once "
                "nothing uses its target"
            )
        return "refused", "a symlink, not followed"
    real = str(_resolve_safe(p))
    if not p.is_dir():
        return classify_file(p, real, ev_root, now)
    if real == ev_root:
        return "refused", f"{ev_root} itself, which holds every run's root"
    legacy = is_legacy(real, home_root)
    if str(Path(real).parent) != ev_root and not legacy:
        return (
            "refused",
            f"not directly under {ev_root} and not a legacy {home_root}/.ev* or {home_root}/ev* root",
        )
    if not legacy and Path(real).name.startswith(SANDBOX_PREFIX):
        return idle_verdict(real, now)
    try:
        if not has_sandbox(real):
            if legacy:
                return "kept", (
                    f"holds no {SANDBOX_PREFIX}* sandbox, so not a run root; remove it by hand "
                    "only after checking its contents"
                )
            return "kept", f"holds no {SANDBOX_PREFIX}* sandbox"
        if legacy and not Path(real).name.startswith(".") and not only_sandboxes(real):
            return "kept", (
                f"holds entries other than {SANDBOX_PREFIX}* sandboxes, so not a run root; remove it "
                "by hand only after checking its contents"
            )
    except OSError as err:
        return "kept", f"cannot open it: {err.strerror}"
    return idle_verdict(real, now)


def default_paths(ev_path: Path, ev_root: str, home: str, home_root: str) -> list[str]:
    paths: list[str] = []
    ev_root_p = Path(ev_root)
    if ev_root_p.is_dir():
        paths += sorted(
            str(ev_path / entry.name)
            for entry in ev_root_p.iterdir()
            if not entry.name.startswith(STATE_PREFIX)
        )
    paths += sorted(
        str(Path(home) / entry.name)
        for entry in Path(home_root).iterdir()
        if is_legacy_name(entry.name)
    )
    return paths


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: prune-run-roots needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="prune-run-roots",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("paths", nargs="*", metavar="run-root")
    args = parser.parse_args(argv)

    home = os.environ.get("HOME")
    if not home:
        sys.stderr.write("error: HOME is unset\n")
        return 2
    home_root = str(_resolve_safe(Path(home)))
    if home_root in shared_dirs():
        sys.stderr.write(f"error: {home} resolves to {home_root}, a shared directory\n")
        return 2
    ev_path = Path(home) / ".ev"
    ev = str(ev_path)
    ev_root = str(_resolve_safe(ev_path))
    if ev_root in shared_dirs():
        sys.stderr.write(f"error: {ev} resolves to {ev_root}, a shared directory\n")
        return 2
    if not Path("/proc/self/fd").is_dir():
        sys.stderr.write(
            "error: /proc cannot be read, so open files cannot be checked\n"
        )
        return 2

    paths = args.paths or default_paths(ev_path, ev_root, home, home_root)

    now = time.time()
    candidates = {}
    for path in paths:
        verdict, detail = classify(path, ev_root, home_root, now)
        if verdict == "candidate":
            candidates[detail] = path
        else:
            print(f"{verdict} ({detail}): {path}")

    held = held_roots(set(candidates)) if candidates else set()
    status = 0
    for real, path in candidates.items():
        if real in held:
            print(f"kept (a process has a file open under it): {path}")
            continue
        try:
            remove(real)
        except OSError as err:
            print(f"left behind ({err.strerror or err}): {path}")
            status = 1
            continue
        print(f"removed: {path}")
    return status


if __name__ == "__main__":
    sys.exit(main())
