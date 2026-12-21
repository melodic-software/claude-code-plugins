"""OS detection, link/cloud probes, mount tables, system roots, and virtual disks."""

from __future__ import annotations

import base64
import functools
import ntpath
import os
import platform
import posixpath
import re
import shutil
import stat
import subprocess
import sys
from pathlib import Path, PurePosixPath, PureWindowsPath

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    _LINUX_SYSTEM_ROOTS,
    _MACOS_SYSTEM_ROOTS,
    _WINDOWS_SHELL_FOLDER_VALUES,
    CLOUD_PLACEHOLDER_ATTRIBUTES,
    FILE_ATTRIBUTE_REPARSE_POINT,
    STDERR_DETAIL_MAX_CHARS,
    SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
    WINDOWS_DISK_IMAGE_PROBE,
    WINDOWS_OS_DRIVE_MARKERS,
    WINDOWS_VOLUME_SYSTEM_NAMES,
)

IO_AND_SUBPROCESS_ERRORS: tuple[type[BaseException], ...] = (
    OSError,
    subprocess.SubprocessError,
)
VIRTUAL_DISK_PROBE_ERRORS: tuple[type[BaseException], ...] = (
    OSError,
    subprocess.SubprocessError,
    ValueError,
)
_MOUNTINFO_MIN_FIELDS = 10
_MOUNTINFO_SEPARATOR_OFFSET = 6
_OCTAL_ZERO_BYTE = 48
_OCTAL_SEVEN_BYTE = 55
_WINDOWS_DRIVE_LETTER_COUNT = 26
_ASCII_UPPER_A = 65
_WINDOWS_ENV_ROOT_KEYS = (
    "SystemRoot",
    "ProgramFiles",
    "ProgramFiles(x86)",
    "ProgramData",
)


def samefile_paths(left: Path, right: Path) -> bool:
    return (
        ntpath.samefile(left, right)
        if os.name == "nt"
        else posixpath.samefile(left, right)
    )


def normcase_str(path: str | Path) -> str:
    text = os.fspath(path)
    return ntpath.normcase(text) if os.name == "nt" else posixpath.normcase(text)


def realpath_str(path: str | Path) -> str:
    text = os.fspath(path)
    return ntpath.realpath(text) if os.name == "nt" else posixpath.realpath(text)


def os_key() -> str:
    system = platform.system().lower()
    return {"darwin": "macos", "windows": "windows", "linux": "linux"}.get(
        system, system
    )


def user_home() -> Path | None:
    try:
        return Path.home()
    except RuntimeError:
        return None


def is_within(path: Path, parent: Path) -> bool:
    if (
        os.name != "nt"
        and isinstance(path, PurePosixPath)
        and isinstance(parent, PurePosixPath)
    ):
        child, root = str(path), str(parent)
        if child[:1] == root[:1] == "/" and "//" not in (child[:2], root[:2]):
            return child == root or child.startswith(root.rstrip("/") + "/")
    try:
        path_mod = ntpath if os.name == "nt" else posixpath
        norm_path = normcase_str(path)
        norm_parent = normcase_str(parent)
        return path_mod.commonpath([norm_path, norm_parent]) == norm_parent
    except ValueError:
        return False


def is_linkish_stat(info: os.stat_result) -> bool:
    """Link-like for an already-taken stat: symlink or Windows reparse point."""
    if stat.S_ISLNK(info.st_mode):
        return True
    return bool(getattr(info, "st_file_attributes", 0) & FILE_ATTRIBUTE_REPARSE_POINT)


def is_cloud_placeholder_stat(info: os.stat_result) -> bool:
    """Whether an already-taken stat describes cloud-resident, non-local content."""
    return bool(getattr(info, "st_file_attributes", 0) & CLOUD_PLACEHOLDER_ATTRIBUTES)


def link_and_cloud_state(path: Path) -> tuple[bool, bool]:
    """Return (link-like, cloud-placeholder) for one path from a single lstat."""
    try:
        info = path.lstat()
    except OSError:
        return False, False
    return engine.is_linkish_stat(info), engine.is_cloud_placeholder_stat(info)


def is_linkish(path: Path) -> bool:
    """Return true for every link-like Windows reparse point, including on 3.11."""
    return engine.link_and_cloud_state(path)[0]


def has_linkish_component(path: Path, stop: Path | None = None) -> bool:
    current = path
    while True:
        if engine.is_linkish(current):
            return True
        if current == stop or current.parent == current:
            return False
        current = current.parent


def _decode_mountinfo_path(value: str) -> str:
    result = bytearray()
    index = 0
    encoded = os.fsencode(value)
    while index < len(encoded):
        has_octal_escape = (
            encoded[index : index + 1] == b"\\"
            and index + 3 < len(encoded)
            and all(
                _OCTAL_ZERO_BYTE <= byte <= _OCTAL_SEVEN_BYTE
                for byte in encoded[index + 1 : index + 4]
            )
        )
        if has_octal_escape:
            result.append(int(encoded[index + 1 : index + 4], 8))
            index += 4
        else:
            result.append(encoded[index])
            index += 1
    return os.fsdecode(bytes(result))


def linux_mount_points() -> tuple[set[Path], str | None]:
    if engine.os_key() != "linux":
        return set(), None
    try:
        lines = Path("/proc/self/mountinfo").read_text(encoding="utf-8").splitlines()
        points = {
            Path(_decode_mountinfo_path(fields[4])).absolute()
            for line in lines
            if len(fields := line.split()) >= _MOUNTINFO_MIN_FIELDS
            and "-" in fields[_MOUNTINFO_SEPARATOR_OFFSET:]
        }
    except (OSError, UnicodeError, ValueError) as exc:
        return set(), f"cannot read /proc/self/mountinfo: {exc}"
    if not points:
        return set(), "no mount points were reported by /proc/self/mountinfo"
    return points, None


def mount_state(
    path: Path, known_linux_mounts: set[Path] | None = None
) -> tuple[bool, str | None]:
    if engine.os_key() == "linux":
        points = known_linux_mounts
        if points is None:
            points, error = engine.linux_mount_points()
            if error:
                return False, error
        return path.absolute() in points, None
    try:
        return path.is_mount(), None
    except OSError as exc:
        return False, str(exc)


def windows_drive_roots() -> list[Path]:
    if os.name != "nt":
        return []
    rt_ctypes = engine.ctypes
    get_logical_drives = rt_ctypes.WinDLL(
        "kernel32", use_last_error=True
    ).GetLogicalDrives
    get_logical_drives.argtypes = []
    get_logical_drives.restype = rt_ctypes.c_uint32
    mask = get_logical_drives()
    if not mask:
        raise OSError(rt_ctypes.get_last_error(), "GetLogicalDrives failed")
    return [
        Path(f"{chr(_ASCII_UPPER_A + index)}:\\")
        for index in range(_WINDOWS_DRIVE_LETTER_COUNT)
        if mask & (1 << index)
    ]


def _same_directory(left: Path, right: Path | None) -> bool:
    """Filesystem identity, so a symlinked, short or differently cased spelling still matches."""
    if right is None:
        return False
    try:
        return left.samefile(right)
    except OSError:
        return normcase_str(realpath_str(left)) == normcase_str(realpath_str(right))


@functools.cache
def known_shell_folder_paths() -> frozenset[Path]:
    """Where Windows records the user's shell folders, wherever they were moved."""
    if sys.platform != "win32":
        return frozenset()
    import winreg

    key_path = r"Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
    found: set[Path] = set()
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key_path) as key:
            for name in _WINDOWS_SHELL_FOLDER_VALUES:
                try:
                    value = winreg.QueryValueEx(key, name)[0]
                except OSError:
                    continue
                if isinstance(value, str) and value:
                    expanded = Path(ntpath.expandvars(value))
                    found.add(expanded)
                    found.add(Path(realpath_str(expanded)))
    except OSError:
        return frozenset()
    return frozenset(found)


def _windows_env_roots() -> list[Path]:
    """The OS-install roots the environment names, absolute, skipping the unset."""
    return [
        Path(value).absolute()
        for key in _WINDOWS_ENV_ROOT_KEYS
        if (value := os.environ.get(key))
    ]


def system_roots(
    platform_key: str | None = None, windows_roots: list[Path] | None = None
) -> list[Path]:
    current_platform = platform_key or engine.os_key()
    if current_platform == "windows":
        roots: list[Path] = _windows_env_roots()
        drive_roots = (
            windows_roots if windows_roots is not None else windows_drive_roots()
        )
        for drive_root in drive_roots:
            roots.extend(drive_root / name for name in WINDOWS_VOLUME_SYSTEM_NAMES)
        return roots
    if current_platform == "macos":
        return list(_MACOS_SYSTEM_ROOTS)
    return list(_LINUX_SYSTEM_ROOTS)


def os_drive_markers(
    platform_key: str | None = None, windows_roots: list[Path] | None = None
) -> list[Path]:
    """Paths whose presence within a volume identifies it as an OS/system drive."""
    current_platform = platform_key or engine.os_key()
    if current_platform != "windows":
        return engine.system_roots(current_platform)
    markers = _windows_env_roots()
    drive_roots = windows_roots if windows_roots is not None else windows_drive_roots()
    for drive_root in drive_roots:
        markers.extend(drive_root / name for name in WINDOWS_OS_DRIVE_MARKERS)
    return markers


def is_volume_root(path: Path) -> bool:
    return path.parent == path


def is_os_managed_target(
    target: Path,
    roots: list[Path] | None = None,
    markers: list[Path] | None = None,
) -> bool:
    """Reasoned OS-managed classification for a whole-volume audit target."""
    target_abs = target.absolute()
    for root in roots if roots is not None else engine.system_roots():
        if is_within(target_abs, root.absolute()):
            return True
    for marker in markers if markers is not None else os_drive_markers():
        marker_abs = marker.absolute()
        if is_within(marker_abs, target_abs) and marker_abs.exists():
            return True
    return False


def windows_disk_image_mounts(path: Path) -> list[str] | None:
    powershell = shutil.which("powershell")
    if not powershell:
        raise OSError("powershell not found")
    encoded = base64.b64encode(WINDOWS_DISK_IMAGE_PROBE.encode("utf-16-le")).decode()
    run = subprocess.run(  # noqa: S603  # trusted powershell executable resolved via shutil.which
        [powershell, "-NoProfile", "-NonInteractive", "-EncodedCommand", encoded],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=SUBPROCESS_TIMEOUT_DEFAULT_SECONDS,
        check=False,
        env={**os.environ, "DISK_HYGIENE_IMAGE": str(path)},
    )
    lines = [line.strip() for line in run.stdout.splitlines() if line.strip()]
    if run.returncode != 0 or not lines or lines[0] not in {"attached", "detached"}:
        detail = run.stderr.strip()[:STDERR_DETAIL_MAX_CHARS]
        raise ValueError(f"Get-DiskImage exit {run.returncode}: {detail}")
    if lines[0] == "detached":
        return None
    return sorted(
        {line.rstrip("\\") for line in lines[1:] if not line.startswith("\\\\?\\")}
    )


def linux_loop_mounts(
    path: Path,
    sys_block: Path = Path("/sys/block"),
    mountinfo: Path = Path("/proc/self/mountinfo"),
) -> list[str] | None:
    if not sys_block.is_dir():
        raise OSError(f"{sys_block} is not readable")
    image = realpath_str(path)
    devices = {
        backing.parent.parent.name
        for backing in sys_block.glob("loop*/loop/backing_file")
        if backing.read_text(encoding="utf-8").strip() == image
    }
    if not devices:
        return None
    mounts: set[str] = set()
    for line in mountinfo.read_text(encoding="utf-8").splitlines():
        fields = line.split()
        if "-" not in fields[_MOUNTINFO_SEPARATOR_OFFSET:]:
            continue
        separator = fields.index("-", _MOUNTINFO_SEPARATOR_OFFSET)
        if len(fields) < separator + 3:
            raise ValueError(
                f"malformed mountinfo line: {line[:STDERR_DETAIL_MAX_CHARS]}"
            )
        source = fields[separator + 2].removeprefix("/dev/")
        if re.sub(r"p\d+$", "", source) in devices:
            mounts.add(_decode_mountinfo_path(fields[4]))
    return sorted(mounts)


def is_wsl() -> bool:
    return (
        "microsoft" in platform.release().lower()
        or Path("/proc/sys/fs/binfmt_misc/WSLInterop").exists()
    )


def virtual_disk_attachment(path: Path) -> list[str] | None:
    """Where an attached disk image is mounted, or None when it is detached."""
    if os.name == "nt":
        return windows_disk_image_mounts(path)
    if engine.os_key() == "linux":
        mounts = engine.linux_loop_mounts(path)
        if mounts is None and engine.is_wsl():
            raise OSError("WSL cannot see the Windows host's disk attachments")
        return mounts
    raise OSError("no virtual-disk attach probe on this platform")


def windows_escaping_path(relative: str) -> bool:
    """True on Windows when joining ``relative`` onto the target can leave it."""
    if engine.os_key() != "windows":
        return False
    for part in PurePosixPath(relative).parts:
        pure = PureWindowsPath(part)
        if pure.drive or pure.root or ".." in pure.parts:
            return True
    return False
