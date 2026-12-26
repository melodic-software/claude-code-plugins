from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from hygiene_lib import platform_fs


@dataclass(frozen=True)
class PlatformProbes:
    is_linkish: Callable[[Path], bool]
    linux_mount_points: Callable[[], tuple[set[Path], str | None]]
    mount_state: Callable[[Path, set[Path] | None], tuple[bool, str | None]]


def _system_is_linkish(path: Path) -> bool:
    return platform_fs.is_linkish(path)


def _system_linux_mount_points() -> tuple[set[Path], str | None]:
    return platform_fs.linux_mount_points()


def _system_mount_state(
    path: Path, known_linux_mounts: set[Path] | None = None
) -> tuple[bool, str | None]:
    return platform_fs.mount_state(path, known_linux_mounts)


SYSTEM_PROBES = PlatformProbes(
    is_linkish=_system_is_linkish,
    linux_mount_points=_system_linux_mount_points,
    mount_state=_system_mount_state,
)
