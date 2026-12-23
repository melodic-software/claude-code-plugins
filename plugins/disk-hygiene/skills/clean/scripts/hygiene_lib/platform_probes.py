"""The platform probes a caller can replace, passed as one typed object."""

from __future__ import annotations

from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from hygiene_lib import platform_fs


@dataclass(frozen=True)
class PlatformProbes:
    """Link and mount state as a migrated module reads it."""

    is_linkish: Callable[[Path], bool]
    linux_mount_points: Callable[[], tuple[set[Path], str | None]]
    mount_state: Callable[[Path, set[Path] | None], tuple[bool, str | None]]


SYSTEM_PROBES = PlatformProbes(
    is_linkish=platform_fs.is_linkish,
    linux_mount_points=platform_fs.linux_mount_points,
    mount_state=platform_fs.mount_state,
)
