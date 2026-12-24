import hashlib
import json
import os
import re
import stat
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from time import monotonic
from typing import TypedDict

if sys.platform not in ("linux", "win32"):
    print("Worktree inventory requires Linux or Windows", file=sys.stderr)
    raise SystemExit(2)

LIMIT = 4096
SCAN_LIMIT = 65_536
PENDING_LIMIT = 32_768
REPORT_BYTES = 1024 * 1024
HERE = Path(__file__).resolve().parent
SCHEMA = "worktree-inventory/1"

ROOTS = r"""
set -eo pipefail
exec 3>&1
source "$1"
_worktree_root_git() {
  command git "$@" || { printf 'error\0' >&3; return 1; }
}
worktree_root_collect_all
origin="$HOME/.gitconfig"
if [[ $OSTYPE == msys* || $OSTYPE == cygwin* ]]; then origin=$(cygpath -m "$origin"); fi
for index in "${!WORKTREE_ROOT_INC_RESOLVED[@]}"; do
  file=${WORKTREE_ROOT_INC_RESOLVED[index]}
  if [[ ${WORKTREE_ROOT_INC_KINDS[index]} == include &&
        ${WORKTREE_ROOT_INC_ORIGINS[index]} == "$origin" &&
        ${WORKTREE_ROOT_INC_PATHS[index]} == '~/.config/git/maintenance.inc' &&
        $file == "$HOME/.config/git/maintenance.inc" && -x ${file%/*} &&
        ! -e $file && ! -L $file ]]; then
    continue
  fi
  [[ -f "$file" && -r "$file" ]] || printf 'error\0'
done
for root in "${WORKTREE_ROOT_ALL[@]}"; do printf '%s\0' "$root"; done
"""


class IncompleteError(Exception):
    pass


class Row(TypedDict):
    path: str
    linked: bool
    locked: bool
    detached: bool


def require(condition: object, reason: str) -> None:
    if not condition:
        raise IncompleteError(reason)


def local_windows_path(path: Path) -> None:
    require(
        path.is_absolute()
        and re.fullmatch(r"[A-Za-z]:", path.drive)
        and not any(":" in p for p in path.parts[1:]),
        "invalid-local-path",
    )


def direct(info: os.stat_result) -> bool:
    return not (
        getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
    )


def direct_directory(path: Path) -> None:
    if sys.platform == "win32":
        local_windows_path(path)
    for parent in (*reversed(path.parents), path):
        info = parent.lstat()
        require(stat.S_ISDIR(info.st_mode) and direct(info), "invalid-directory")


def read_line(path: Path) -> str:
    flags = os.O_RDONLY
    if sys.platform == "win32":
        before = path.lstat()
        require(stat.S_ISREG(before.st_mode) and direct(before), "invalid-metadata")
    else:
        flags |= os.O_NOFOLLOW | os.O_NONBLOCK
    with os.fdopen(os.open(path, flags), "rb") as f:
        info = os.fstat(f.fileno())
        current = path.lstat()
        require(
            stat.S_ISREG(info.st_mode)
            and (info.st_dev, info.st_ino) == (current.st_dev, current.st_ino),
            "invalid-metadata",
        )
        data = f.read(8193)
    require(
        len(data) <= 8192 and data.endswith(b"\n") and b"\0" not in data,
        "incomplete-metadata",
    )
    return os.fsdecode(data[:-1])


def locate(base: Path, value: str) -> Path:
    if sys.platform == "win32":
        direct_directory(base / value)
    path = (base / value).resolve(strict=True)
    require(path.is_dir(), "invalid-gitdir")
    return path


def store_for(checkout: Path) -> tuple[Path, Path | None]:
    marker = checkout / ".git"
    info = marker.lstat()
    require(direct(info), "invalid-marker")
    if stat.S_ISDIR(info.st_mode):
        return marker, None
    text = read_line(marker)
    require(text.startswith("gitdir: "), "invalid-gitfile")
    admin = locate(checkout, text[8:])
    common = locate(admin, read_line(admin / "commondir"))
    require(admin.parent == common / "worktrees", "invalid-registration")
    return common, admin


def registrations(common: Path) -> dict[Path, Path]:
    folder = common / "worktrees"
    try:
        info = folder.lstat()
    except FileNotFoundError:
        return {}
    require(stat.S_ISDIR(info.st_mode) and direct(info), "invalid-store")
    entries: dict[Path, Path] = {}
    for admin in folder.iterdir():
        info = admin.lstat()
        require(
            len(entries) < LIMIT and stat.S_ISDIR(info.st_mode) and direct(info),
            "invalid-store",
        )
        marker = admin / read_line(admin / "gitdir")
        require(marker.name == ".git", "invalid-backlink")
        if sys.platform == "win32":
            direct_directory(marker.parent)
            require(direct(marker.lstat()), "invalid-backlink")
        path = marker.parent.resolve()
        require(path not in entries, "duplicate-registration")
        entries[path] = admin
    return entries


def parse_list(data: bytes) -> dict[Path, set[bytes]]:
    require(data.endswith(b"\0\0"), "truncated-list")
    rows: dict[Path, set[bytes]] = {}
    for record in data[:-2].split(b"\0\0"):
        first, *fields = record.split(b"\0")
        path = Path(os.fsdecode(first.removeprefix(b"worktree ")))
        require(first.startswith(b"worktree ") and path.is_absolute(), "invalid-list")
        require(path not in rows and len(rows) < LIMIT, "invalid-list")
        flags = {field.partition(b" ")[0] for field in fields}
        if fields == [b"bare"]:
            require(not rows, "invalid-bare-record")
        else:
            require(
                len(fields) >= 2
                and re.fullmatch(rb"HEAD [0-9a-f]{40}(?:[0-9a-f]{24})?", fields[0])
                and (fields[1] == b"detached" or fields[1].startswith(b"branch refs/")),
                "invalid-list",
            )
        rows[path] = flags
    return rows


def internal_file_link(link: Path, root: Path) -> bool:
    try:
        raw = os.readlink(link)  # noqa: PTH115  # false-positive: Path.readlink() drops the trailing '/' and '/.' that this function checks for
        target = Path(raw)
        if target.is_absolute() or raw.endswith(("/", "/.")) or target.name == "..":
            return False
        here = link.parent
        for part in target.parts[:-1]:
            if part == "..":
                if here == root:
                    return False
                here = here.parent
            else:
                here /= part
                if not stat.S_ISDIR(here.lstat().st_mode):
                    return False
        return stat.S_ISREG((here / target.name).lstat().st_mode)
    except OSError:
        return False


class Inventory:
    def __init__(self, bash: Path | None = None) -> None:
        self.bash = bash
        self.deadline = monotonic() + 90
        self.roots: list[Path] = []
        self.visited: set[Path] = set()
        self.checkouts: set[Path] = set()
        self.stores: dict[Path, dict[Path, Path | None]] = {}
        self.rows: list[Row] = []
        self.issues: list[str] = []
        self.outside = 0

    def run(self, *args: str | Path) -> bytes:
        remaining = self.deadline - monotonic()
        require(remaining > 0, "time-limit")
        env = {
            "HOME": os.environ["HOME"],
            "PATH": os.environ["PATH"],
            "XDG_CONFIG_HOME": os.environ.get("XDG_CONFIG_HOME", ""),
            "GIT_NO_LAZY_FETCH": "1",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_ALLOW_PROTOCOL": "",
            "GIT_OPTIONAL_LOCKS": "0",
            "GIT_TERMINAL_PROMPT": "0",
        }
        cwd = "/"
        if self.bash is not None:
            cwd = os.environ["SYSTEMROOT"]
            env.update(SYSTEMROOT=cwd, USERPROFILE=os.environ["HOME"])
        result = subprocess.run(  # noqa: S603  # false-positive: no shell, and the program is git, bash or the --git-bash path that main() checks, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            args,
            cwd=cwd,
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            timeout=min(10, remaining),
        )
        require(not result.returncode and not result.stderr, "discovery-failed")
        require(len(result.stdout) <= REPORT_BYTES * 4, "metadata-limit")
        return result.stdout

    def visit(self, root: Path) -> None:
        pending = [root]
        while pending:
            here = pending.pop()
            if here in self.visited:
                continue
            require(monotonic() < self.deadline, "time-limit")
            require(len(self.visited) < SCAN_LIMIT, "scan-limit")
            self.visited.add(here)
            try:
                self.visit_one(here, pending)
            except (OSError, IncompleteError, RuntimeError) as error:
                self.issue(error)

    def visit_one(self, here: Path, pending: list[Path]) -> None:
        if self.bash is not None:
            require(direct(here.lstat()), "reparse-point")
        try:
            (here / ".git").lstat()
        except FileNotFoundError:
            with os.scandir(here) as children:
                for child in children:
                    require(monotonic() < self.deadline, "time-limit")
                    if self.bash is not None:
                        require(
                            direct(child.stat(follow_symlinks=False)), "reparse-point"
                        )
                    if child.is_symlink():
                        if "symlink-skipped" not in self.issues and not any(
                            here.is_relative_to(root)
                            and internal_file_link(Path(child.path), root)
                            for root in self.roots
                        ):
                            self.issues.append("symlink-skipped")
                    elif child.is_dir(follow_symlinks=False):
                        require(len(pending) < PENDING_LIMIT, "pending-limit")
                        pending.append(Path(child.path))
            return
        common, admin = store_for(here)
        self.checkouts.add(here)
        self.stores.setdefault(common, {})[here] = admin

    def nested_link(self, path: Path, admin: Path | None) -> bool:
        if (
            admin is None
            or path in self.visited
            or not any(parent in self.checkouts for parent in path.parents)
            or any(part.casefold() in {".git", ".."} for part in path.parts)
        ):
            return False
        marker = path / ".git"
        try:
            direct_directory(path)
            return (
                read_line(admin / "gitdir") == marker.as_posix()
                and read_line(marker) == f"gitdir: {admin.as_posix()}"
                and read_line(admin / "commondir") == "../.."
            )
        except (OSError, IncompleteError):
            return False

    def inspect(self, common: Path, observed: dict[Path, Path | None]) -> None:
        entries = registrations(common)
        data = self.run(
            self.bash.with_name("git.exe") if self.bash else "git",
            "--git-dir",
            common,
            "-c",
            "core.fsmonitor=false",
            "-c",
            "core.hooksPath=/dev/null",
            "worktree",
            "list",
            "--porcelain",
            "-z",
        )
        listing = parse_list(data)
        main = next(iter(listing))
        require(
            main == (common if b"bare" in listing[main] else common.parent),
            "wrong-main",
        )
        require(set(listing) - {main} == entries.keys(), "partial-list")
        require(observed.keys() <= listing.keys(), "unlisted-checkout")
        for path, flags in listing.items():
            if path == main and b"bare" in flags:
                continue
            if not any(path.is_relative_to(root) for root in self.roots):
                if path != main:
                    if self.bash is not None:
                        require(
                            b"prunable" not in flags
                            and store_for(path) == (common, entries[path]),
                            "invalid-outside-registration",
                        )
                    self.outside += 1
                continue
            require(len(self.rows) < LIMIT, "row-limit")
            paired = (
                entries.get(path) == observed[path]
                if path in observed
                else b"prunable" not in flags
                and self.nested_link(path, entries.get(path))
            )
            if not paired:
                self.issues.append("unpaired-path")
                continue
            if b"prunable" in flags:
                self.issues.append("stale-registration")
                continue
            self.rows.append(
                Row(
                    path=str(path),
                    linked=path != main,
                    locked=b"locked" in flags,
                    detached=b"detached" in flags,
                )
            )

    def _inspect_store(self, common: Path, observed: dict[Path, Path | None]) -> None:
        try:
            self.inspect(common, observed)
        except (
            OSError,
            IncompleteError,
            RuntimeError,
            subprocess.TimeoutExpired,
        ) as error:
            self.issue(error)

    def collect(self) -> None:
        raw = self.run(
            self.bash or "bash",
            "-c",
            ROOTS,
            "inventory",
            (HERE / "worktree-root-resolve.sh").as_posix(),
        )
        require(raw.endswith(b"\0"), "no-roots")
        for value in dict.fromkeys(raw[:-1].split(b"\0")):
            root = Path(os.fsdecode(value))
            if (
                not root.is_absolute()
                or root == root.parent
                or root in Path.home().parents
                or root == Path.home()
            ):
                self.issues.append("invalid-root-or-include")
                continue
            self.roots.append(root)
            try:
                if self.bash is not None:
                    direct_directory(root)
                require(
                    root.resolve(strict=True) == root and root.is_dir(), "invalid-root"
                )
                self.visit(root)
            except (OSError, IncompleteError, RuntimeError) as error:
                self.issue(error)
        for common, observed in self.stores.items():
            self._inspect_store(common, observed)
        if self.bash is not None:
            return
        for root in self.roots:
            if not any(Path(row["path"]).is_relative_to(root) for row in self.rows):
                self.issues.append("no-checkouts")

    def issue(self, error: Exception) -> None:
        self.issues.append(
            str(error) if isinstance(error, IncompleteError) else type(error).__name__
        )


def open_state(folder: Path) -> int:
    if sys.platform != "linux":
        raise IncompleteError("unsupported-publication")
    require(
        folder.is_absolute()
        and ".git" not in folder.parts
        and ".." not in folder.parts,
        "invalid-state",
    )
    flags = os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open("/", flags)
    try:
        for part in (*folder.parts[1:], None):
            try:
                os.stat(".git", dir_fd=fd, follow_symlinks=False)
            except FileNotFoundError:
                pass
            else:
                raise IncompleteError("state-in-checkout")
            if part is None:
                break
            try:
                child = os.open(part, flags, dir_fd=fd)
            except FileNotFoundError:
                os.mkdir(part, 0o700, dir_fd=fd)
                child = os.open(part, flags, dir_fd=fd)
            os.close(fd)
            fd = child
        return fd
    except BaseException:
        os.close(fd)
        raise


def verify_previous(fd: int, name: str) -> bool:
    if sys.platform != "linux":
        raise IncompleteError("unsupported-publication")
    try:
        old = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
    except FileNotFoundError:
        return False
    with os.fdopen(old, "rb") as src:
        prior = os.fstat(src.fileno())
        require(
            stat.S_ISREG(prior.st_mode)
            and prior.st_nlink == 1
            and prior.st_uid == os.getuid()
            and not prior.st_mode & 0o077
            and prior.st_size <= REPORT_BYTES,
            "foreign-report",
        )
        data = src.read(REPORT_BYTES + 1)
        if name == ".pending":
            prefix = json.dumps({"schema": SCHEMA})[:-1].encode()
            require(data.startswith(prefix), "foreign-pending")
        else:
            require(json.loads(data).get("schema") == SCHEMA, "unknown-report")
    return True


def publish(inventory: Inventory) -> None:
    if sys.platform != "linux":
        raise IncompleteError("unsupported-publication")
    import fcntl

    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    folder = state / "worktree-reap/inventory"
    require(
        not any(
            folder.is_relative_to(root)
            for root in (*inventory.roots, *inventory.stores)
        ),
        "state-in-root",
    )
    fd = open_state(folder)
    try:
        info = os.fstat(fd)
        require(info.st_uid == os.getuid() and not info.st_mode & 0o077, "public-state")
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        name = "latest.json"
        verify_previous(fd, name)
        report: dict[str, object] = {
            "schema": SCHEMA,
            "mode": "report-only",
            "complete": not inventory.issues,
            "time": datetime.now(timezone.utc).isoformat(),
            "roots": list(map(str, inventory.roots)),
            "stores": len(inventory.stores),
            "outside": inventory.outside,
            "rows": inventory.rows,
            "issues": inventory.issues,
            "removed": 0,
            "would": 0,
        }
        body = json.dumps(report).encode()
        if len(body) > REPORT_BYTES:
            inventory.issues.append("report-limit")
            report.update(complete=False, rows=[], roots=[], issues=["report-limit"])
            body = json.dumps(report).encode()
        tmp = ".pending"
        anonymous = getattr(os, "O_TMPFILE", 0)
        require(anonymous != 0, "anonymous-staging-unavailable")
        out = os.open(".", os.O_WRONLY | anonymous, 0o600, dir_fd=fd)
        with os.fdopen(out, "wb") as sink:
            sink.write(body)
            sink.flush()
            os.fsync(sink.fileno())
            if verify_previous(fd, tmp):
                os.unlink(tmp, dir_fd=fd)
            os.link(f"/proc/self/fd/{sink.fileno()}", tmp, dst_dir_fd=fd)
        os.replace(tmp, name, src_dir_fd=fd, dst_dir_fd=fd)
        os.fsync(fd)
        print(
            f"inventory complete={report['complete']} observed={len(inventory.rows)} "
            f"issues={len(inventory.issues)} sha256={hashlib.sha256(body).hexdigest()}"
        )
    finally:
        os.close(fd)


def windows_report(inventory: Inventory) -> int:
    if inventory.issues or not inventory.roots:
        print("Worktree inventory incomplete", file=sys.stderr)
        return 4
    print(
        json.dumps(
            {
                "schema": SCHEMA,
                "mode": "report-only",
                "complete": True,
                "time": datetime.now(timezone.utc).isoformat(timespec="microseconds"),
                "roots": len(inventory.roots),
                "stores": len(inventory.stores),
                "observed": len(inventory.rows),
                "locked": sum(row["locked"] for row in inventory.rows),
                "outside": inventory.outside,
                "issues": 0,
                "removed": 0,
                "would": 0,
            }
        )
    )
    return 0


def main() -> int:
    args = sys.argv[1:]
    bash = None
    if sys.platform == "win32":
        bash = Path(args[2]) if len(args) == 3 and args[1] == "--git-bash" else None
        if (
            bash is None
            or not os.environ.get("SYSTEMROOT")
            or not bash.is_absolute()
            or bash.name.lower() != "bash.exe"
            or not bash.is_file()
            or not bash.with_name("git.exe").is_file()
        ):
            print(
                "Requires SystemRoot and --report-only --git-bash <path to Git for Windows bash.exe>",
                file=sys.stderr,
            )
            return 2
        args = args[:1]
    if (
        not Path(os.getenv("HOME", "")).is_absolute()
        or not os.getenv("PATH")
        or args != ["--report-only"]
        or os.getenv("WORKTREE_REAP_SCRIPTS")
    ):
        print(
            "Requires HOME, PATH and --report-only without overrides", file=sys.stderr
        )
        return 2
    os.umask(0o077)
    inventory = Inventory(bash)
    try:
        inventory.collect()
    except (IncompleteError, OSError, RuntimeError, subprocess.TimeoutExpired) as error:
        inventory.issue(error)
    if inventory.bash is not None:
        return windows_report(inventory)
    try:
        publish(inventory)
    except (IncompleteError, OSError, ValueError, RuntimeError, AttributeError):
        print("inventory report unavailable", file=sys.stderr)
        return 4
    return 4 if inventory.issues else 0


if __name__ == "__main__":
    sys.exit(main())
