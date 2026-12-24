"""Paths and file writes the session-flow scripts share.

- `data_root(env, plugin_root)` is the plugin data directory: `CLAUDE_PLUGIN_DATA` when its last
  path segment is `session-flow` or starts with `session-flow-` (another plugin's hook can export
  its own directory under that name, and a `--plugin-dir` run gets `session-flow-inline`), else
  derived from an installed plugin root `<config>/plugins/cache/<marketplace>/<plugin>/<version>`
  as `<config>/plugins/data/<plugin@marketplace>` with every character outside `[A-Za-z0-9_-]`
  replaced by `-`, else None. A Bash-tool command never receives `CLAUDE_PLUGIN_DATA`, so the
  derivation is the normal case there (plugins manifest reference, "Environment variables").
- `write_atomic(path, payload)` writes text or bytes through a private temp file beside `path` and
  `os.replace`, retrying while Windows refuses the replace because a reader holds the target open;
  False when that outlasts the retries. The file is created 0600. `write_error` is the same write
  returning the error that stopped it, or None.
- `stage_write(path, payload)` and `replace_staged(staged, path)` are its two halves, for a caller
  that stages several files before it replaces any. `keep_mode` gives the new file the mode of the
  one it replaces.
- `run_git(directory, *args, timeout=None)` is `git -C <directory> <args>` as a completed process,
  or None when git cannot start or runs past `timeout`.
- `file_lock(path, wait)` holds an exclusive lock on `path` (created 0600, its folder must exist)
  and yields True, or yields False without the lock when another holder kept it past `wait`
  seconds.

Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import contextlib
import os
import re
import shutil
import subprocess
import tempfile
import time
from collections.abc import Iterator, Mapping
from pathlib import Path

try:
    import fcntl

    def _try_lock(fd: int) -> None:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)

    def _unlock(fd: int) -> None:
        fcntl.flock(fd, fcntl.LOCK_UN)

except ImportError:
    import msvcrt

    def _try_lock(fd: int) -> None:
        os.lseek(fd, 0, os.SEEK_SET)
        msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)

    def _unlock(fd: int) -> None:
        os.lseek(fd, 0, os.SEEK_SET)
        msvcrt.locking(fd, msvcrt.LK_UNLCK, 1)


PLUGIN_NAME = "session-flow"
SELF_IGNORE = ".gitignore"
REPLACE_RETRIES = 20
REPLACE_RETRY_SECONDS = 0.05
LOCK_POLL_SECONDS = 0.01


def data_root(
    env: Mapping[str, str], plugin_root: str | os.PathLike | None
) -> Path | None:
    configured = env.get("CLAUDE_PLUGIN_DATA", "")
    segment = Path(configured.rstrip("/\\")).name if configured else ""
    if segment == PLUGIN_NAME or segment.startswith(f"{PLUGIN_NAME}-"):
        return Path(configured).expanduser()
    if plugin_root is None:
        return None
    version_dir = Path(plugin_root)
    plugin_dir = version_dir.parent
    marketplace_dir = plugin_dir.parent
    cache_dir = marketplace_dir.parent
    if cache_dir.name != "cache" or cache_dir.parent.name != "plugins":
        return None
    plugin_id = re.sub(
        r"[^A-Za-z0-9_-]", "-", f"{plugin_dir.name}@{marketplace_dir.name}"
    )
    return cache_dir.parent / "data" / plugin_id


def stage_write(
    path: Path,
    payload: str | bytes,
    *,
    keep_mode: bool = False,
    suffix: str = ".tmp",
) -> Path:
    data = payload.encode("utf-8") if isinstance(payload, str) else payload
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, name = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.", suffix=suffix)
    staged = Path(name)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        if keep_mode:
            with contextlib.suppress(FileNotFoundError):
                shutil.copymode(path, staged)
    except BaseException:
        staged.unlink(missing_ok=True)
        raise
    return staged


def _try_replace(staged: Path, path: Path) -> OSError | None:
    try:
        staged.replace(path)
    except OSError as exc:
        return exc
    return None


def replace_staged(staged: Path, path: Path) -> OSError | None:
    """Move `staged` onto `path`, or remove it and return the error that stopped the move."""
    error = None
    try:
        for _ in range(REPLACE_RETRIES):
            error = _try_replace(staged, path)
            if not isinstance(error, PermissionError):
                break
            time.sleep(REPLACE_RETRY_SECONDS)
    except BaseException:
        staged.unlink(missing_ok=True)
        raise
    if error is not None:
        with contextlib.suppress(OSError):
            staged.unlink(missing_ok=True)
    return error


def write_atomic(path: Path, payload: str | bytes) -> bool:
    error = replace_staged(stage_write(path, payload), path)
    if error is not None and not isinstance(error, PermissionError):
        raise error
    return error is None


def write_error(
    path: Path,
    payload: str | bytes,
    *,
    keep_mode: bool = False,
    suffix: str = ".tmp",
) -> OSError | None:
    try:
        staged = stage_write(path, payload, keep_mode=keep_mode, suffix=suffix)
    except OSError as exc:
        return exc
    return replace_staged(staged, path)


@contextlib.contextmanager
def file_lock(path: Path, wait: float) -> Iterator[bool]:
    fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        deadline = time.monotonic() + wait
        while True:
            try:
                _try_lock(fd)
                break
            except OSError:
                if time.monotonic() > deadline:
                    yield False
                    return
                time.sleep(LOCK_POLL_SECONDS)
        try:
            yield True
        finally:
            _unlock(fd)
    finally:
        os.close(fd)


def run_git(
    directory: str | os.PathLike, *args: str, timeout: float | None = None
) -> subprocess.CompletedProcess[str] | None:
    git_bin = shutil.which("git") or "git"
    try:
        return subprocess.run(  # noqa: S603 -- runs resolved git with explicit args
            [git_bin, "-C", str(directory), *args],
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


def python_name(executable: str) -> str:
    return "python" if Path(executable).stem == "python" else "python3"


def git_toplevel(path: str | os.PathLike) -> Path | None:
    """Resolve the enclosing Git work-tree root for ``path``, walking up if ``path`` does not yet exist."""
    probe = Path(path)
    while not probe.exists() and probe.parent != probe:
        probe = probe.parent
    result = run_git(probe, "rev-parse", "--show-toplevel")
    if result is None or result.returncode != 0:
        return None
    top = result.stdout.strip()
    return Path(top).resolve() if top else None


def default_memory_dir(
    cwd: str | os.PathLike | None = None,
    env: Mapping[str, str] | None = None,
    plugin_root: str | os.PathLike | None = None,
) -> Path | None:
    """Default memory root: ``.work`` inside a Git repo, else ``<data_root>/artifacts``."""
    cwd_path = Path.cwd() if cwd is None else Path(cwd)
    if git_toplevel(cwd_path) is not None:
        return Path(".work")
    env_map = os.environ if env is None else env
    root = data_root(env_map, plugin_root)
    return root / "artifacts" if root is not None else None


def is_self_ignored(root: str | os.PathLike) -> bool:
    """True when ``<root>/.gitignore`` contains a bare ``*`` or ``**`` line."""
    try:
        lines = (Path(root) / SELF_IGNORE).read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError):
        return False
    return any(line.strip() in ("*", "**") for line in lines)


def is_repo_root(path: str | os.PathLike, repo_top: Path | None = None) -> bool:
    """True when ``path`` is a Git repository or worktree root."""
    resolved = Path(path).resolve()
    if (resolved / ".git").exists():
        return True
    return repo_top is not None and resolved == repo_top.resolve()


def validate_memory_root(
    path: str | os.PathLike,
    repo_top: Path | None = None,
    *,
    require_self_ignore: bool = False,
) -> Path:
    """Validate and resolve a memory root.

    Rejects a repository root (every top-level directory there would look like a slice
    and writing ``.gitignore`` would overwrite the repository's own file) and rejects an
    existing directory outside the repository unless its ``.gitignore`` carries a bare
    ``*`` or ``**`` self-ignore guard. When ``require_self_ignore`` is True, the guard is
    required regardless of whether ``path`` sits inside or outside the repository.
    """
    memory = Path(path).resolve()
    top = repo_top.resolve() if repo_top is not None else git_toplevel(memory)
    if is_repo_root(memory, top):
        raise ValueError(
            f"memory root {memory.as_posix()} is the repository root; "
            "it must be a dedicated directory below it"
        )
    outside = top is None or not memory.is_relative_to(top)
    if require_self_ignore:
        if not is_self_ignored(memory):
            raise ValueError(
                f"memory root {memory.as_posix()} lacks the self-ignore guard: "
                f"{(memory / SELF_IGNORE).as_posix()} must contain a line '*'"
            )
    elif outside and memory.is_dir() and not is_self_ignored(memory):
        raise ValueError(
            f"memory root {memory.as_posix()} is outside the repository and "
            f"lacks the self-ignore guard: {(memory / SELF_IGNORE).as_posix()} "
            "must contain a line '*'"
        )
    return memory
