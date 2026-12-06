"""Root-children admission filtering, listing, and explicit selection normalization."""

from __future__ import annotations

import fnmatch
import os
import stat
from collections import Counter
from collections.abc import Iterable
from pathlib import Path
from typing import Any

from hygiene_lib._runtime import engine
from hygiene_lib.constants import (
    FILE_ATTRIBUTE_HIDDEN,
    FILE_ATTRIBUTE_SYSTEM,
    LINUX_OS_ROOT_FILE_GLOBS,
    LINUX_OS_ROOT_FILE_NAMES,
    MACOS_OS_ROOT_FILE_NAMES,
    WINDOWS_OS_ROOT_EXTRA_NAMES,
    WINDOWS_OS_ROOT_FILE_NAMES,
    WINDOWS_VOLUME_SYSTEM_NAMES,
    HygieneError,
)
from hygiene_lib.platform_fs import _windows_env_roots, is_within
from hygiene_lib.protection import has_protected_name

_MACOS_OS_OWNED_NAMES = (
    "System",
    "Library",
    "Applications",
    "private",
    "Volumes",
    "cores",
    "usr",
    "bin",
    "sbin",
    "etc",
    "dev",
    "tmp",
    "var",
)
_LINUX_OS_OWNED_NAMES = (
    "bin",
    "boot",
    "dev",
    "etc",
    "home",
    "lib",
    "lib64",
    "lost+found",
    "media",
    "mnt",
    "opt",
    "proc",
    "root",
    "run",
    "sbin",
    "srv",
    "sys",
    "tmp",
    "usr",
    "var",
)


def volume_root_os_owned_names(platform_key: str | None = None) -> set[str]:
    current = platform_key or engine.os_key()
    if current == "windows":
        names: Iterable[str] = (
            WINDOWS_VOLUME_SYSTEM_NAMES
            | WINDOWS_OS_ROOT_EXTRA_NAMES
            | {root.name for root in _windows_env_roots()}
        )
    elif current == "macos":
        names = _MACOS_OS_OWNED_NAMES
    else:
        names = _LINUX_OS_OWNED_NAMES
    return {name.casefold() for name in names}


def volume_root_os_owned_file_name_matches(
    name: str,
    platform_key: str | None = None,
) -> bool:
    current = platform_key or engine.os_key()
    folded = name.casefold()
    if current == "windows":
        return folded in WINDOWS_OS_ROOT_FILE_NAMES
    if current == "macos":
        return folded in MACOS_OS_ROOT_FILE_NAMES
    return folded in LINUX_OS_ROOT_FILE_NAMES or any(
        fnmatch.fnmatch(folded, pattern) for pattern in LINUX_OS_ROOT_FILE_GLOBS
    )


def volume_root_home_container_name(platform_key: str | None = None) -> str:
    return "home" if (platform_key or engine.os_key()) == "linux" else "Users"


def root_child_listing_fields(info: os.stat_result | None) -> dict[str, Any]:
    if info is None:
        return {}
    if stat.S_ISDIR(info.st_mode):
        kind = "directory"
    elif stat.S_ISREG(info.st_mode):
        kind = "file"
    else:
        kind = "other"
    fields: dict[str, Any] = {
        "kind": kind,
        "logical_size": int(info.st_size),
        "mtime": int(info.st_mtime_ns),
    }
    if engine.os_key() == "windows":
        fields["attributes"] = int(getattr(info, "st_file_attributes", 0) or 0)
    return fields


def root_children_skipped_reason_counts(
    skipped: list[dict[str, Any]],
) -> dict[str, int]:
    counts = Counter(
        reason
        for item in skipped
        if isinstance(reason := item.get("reason"), str) and reason
    )
    return dict(sorted(counts.items()))


def withheld_home_container_note(skipped: list[dict[str, Any]]) -> str:
    names = {
        item["name"].casefold() for item in skipped if isinstance(item.get("name"), str)
    }
    container = volume_root_home_container_name()
    withheld = None
    if container.casefold() in names:
        withheld = container
    elif "users" in names:
        withheld = "Users"
    elif "home" in names:
        withheld = "home"
    if withheld is None:
        return ""
    home = engine.user_home()
    home_text = str(home) if home is not None else "the current user's home directory"
    return (
        f" {withheld} is withheld as OS-owned; the current user's home "
        f"({home_text}) is a separate target."
    )


def _strict_volume_root_name_reason(
    name: str,
    info: os.stat_result,
    is_dir: bool,
    is_reg: bool,
    os_owned_names: set[str] | None,
) -> str | None:
    if name.startswith("."):
        return "hidden"
    folded = name.casefold()
    owned = (
        os_owned_names
        if os_owned_names is not None
        else engine.volume_root_os_owned_names()
    )
    if is_dir and folded in owned:
        return "os-owned"
    if is_reg and volume_root_os_owned_file_name_matches(name):
        return "os-owned"
    if name.startswith("$"):
        return "os-owned"
    attributes = int(getattr(info, "st_file_attributes", 0) or 0)
    if attributes & FILE_ATTRIBUTE_HIDDEN:
        return "hidden"
    if attributes & FILE_ATTRIBUTE_SYSTEM:
        return "system"
    return None


def _strict_volume_root_path_reason(path: Path, is_regular_or_dir: bool) -> str | None:
    for root in engine.system_roots():
        if path.absolute() == root.absolute() or is_within(
            path.absolute(), root.absolute()
        ):
            return "os-owned"
    if not is_regular_or_dir:
        return "not-regular-file-or-directory"
    return None


def _root_child_stat_reason(
    info: os.stat_result, strict_volume_root: bool
) -> tuple[str | None, bool, bool]:
    if engine.is_linkish_stat(info):
        return "symlink-junction-or-reparse-point", False, False
    if engine.is_cloud_placeholder_stat(info):
        return "cloud-placeholder", False, False
    is_dir = stat.S_ISDIR(info.st_mode)
    is_reg = stat.S_ISREG(info.st_mode)
    if not strict_volume_root and not (is_dir or is_reg):
        return "not-regular-file-or-directory", is_dir, is_reg
    return None, is_dir, is_reg


def _root_child_mount_reason(
    path: Path, known_linux_mounts: set[Path] | None
) -> str | None:
    mounted, mount_error = engine.mount_state(path, known_linux_mounts)
    if mount_error:
        return "mount-state-unverified"
    if mounted:
        return "nested-mount-point"
    return None


def root_child_skip_reason(
    path: Path,
    *,
    exact_names: set[str],
    known_linux_mounts: set[Path] | None = None,
    os_owned_names: set[str] | None = None,
    strict_volume_root: bool = True,
) -> str | None:
    """Why an immediate child must not be offered or audited."""
    try:
        info = path.lstat()
    except OSError as exc:
        return f"unreadable:{exc}"
    stat_reason, is_dir, is_reg = _root_child_stat_reason(info, strict_volume_root)
    if stat_reason is not None:
        return stat_reason
    name = path.name
    if name in {".", ".."} or not name:
        return "invalid-name"
    if strict_volume_root:
        name_reason = _strict_volume_root_name_reason(
            name, info, is_dir, is_reg, os_owned_names
        )
        if name_reason is not None:
            return name_reason
    if is_reg and engine.is_virtual_disk_name(name):
        return "virtual-disk"
    if has_protected_name(path, exact_names):
        return "baseline-protected-name"
    mount_reason = _root_child_mount_reason(path, known_linux_mounts)
    if mount_reason is not None:
        return mount_reason
    if strict_volume_root:
        return _strict_volume_root_path_reason(path, is_dir or is_reg)
    return None


def enumerate_root_children(
    target: Path,
    policy: dict[str, Any],
    known_linux_mounts: set[Path] | None = None,
    *,
    strict_volume_root: bool = True,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """List immediate children into admitted vs skipped buckets."""
    exact_names = set(policy["protected_exact_names"])
    os_owned = engine.volume_root_os_owned_names()
    admitted: list[dict[str, Any]] = []
    skipped: list[dict[str, Any]] = []
    try:
        with os.scandir(target) as iterator:
            children = sorted(iterator, key=lambda entry: entry.name.casefold())
    except OSError as exc:
        raise HygieneError(f"cannot enumerate target children: {exc}") from exc
    for child in children:
        path = Path(child.path)
        try:
            info: os.stat_result | None = path.lstat()
        except OSError:
            info = None
        reason = root_child_skip_reason(
            path,
            exact_names=exact_names,
            known_linux_mounts=known_linux_mounts,
            os_owned_names=os_owned,
            strict_volume_root=strict_volume_root,
        )
        listing = {
            "name": child.name,
            "path": str(path),
            **root_child_listing_fields(info),
        }
        if reason is None:
            admitted.append(listing)
        else:
            skipped.append({**listing, "reason": reason})
    return admitted, skipped


def root_child_names_case_sensitive(platform_key: str | None = None) -> bool:
    """Whether root-child selection must preserve exact basenames."""
    return (platform_key or engine.os_key()) == "linux"


def normalize_root_child_selection(
    selected: list[str],
    admitted: list[dict[str, Any]],
    *,
    skipped: list[dict[str, Any]] | None = None,
    case_sensitive: bool | None = None,
) -> list[str]:
    if not selected:
        raise HygieneError(
            "--root-children requires an explicit --root-child selection; "
            "a general clean-everything request is not selection"
        )
    sensitive = (
        root_child_names_case_sensitive() if case_sensitive is None else case_sensitive
    )
    if sensitive:
        by_name = {item["name"]: item["name"] for item in admitted}
    else:
        by_name = {item["name"].casefold(): item["name"] for item in admitted}
    skipped_by_key: dict[str, str] = {}
    for item in skipped or ():
        raw_name = item.get("name")
        reason = item.get("reason")
        if not isinstance(raw_name, str) or not isinstance(reason, str):
            continue
        key = raw_name if sensitive else raw_name.casefold()
        skipped_by_key.setdefault(key, reason)
    resolved: list[str] = []
    seen: set[str] = set()
    for raw in selected:
        if not raw or raw in {".", ".."} or "/" in raw or "\\" in raw:
            raise HygieneError(
                f"--root-child must be an immediate basename, not a path: {raw!r}"
            )
        key = raw if sensitive else raw.casefold()
        if key not in by_name:
            withheld = skipped_by_key.get(key)
            if withheld:
                raise HygieneError(f"--root-child {raw!r} is withheld ({withheld})")
            raise HygieneError(
                f"--root-child {raw!r} is not an admitted immediate child "
                "of the scan target"
            )
        if key in seen:
            continue
        seen.add(key)
        resolved.append(by_name[key])
    return resolved
