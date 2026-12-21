"""Reusable helpers for per-plugin sharded ratchet baseline directories.

A sharded baseline directory stores one `<shard><suffix>` file per plugin
(`plugins/<plugin>/...` -> `<plugin>`), with non-plugin paths routed to
`_global<suffix>`. Parallel PRs touching disjoint plugins therefore edit
disjoint files and avoid merge-queue conflicts.

Single-file mode stays supported when an explicit file path (existing file, or
non-existent path ending in ``suffix``) is passed via environment override.
"""

from __future__ import annotations

import re
from collections import defaultdict
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Generic, TypeVar

K = TypeVar("K")
V = TypeVar("V")

GLOBAL_SHARD = "_global"
_INLINE_COMMENT_RE = re.compile(r"(?:^|\s+)#.*$")


class ShardedBaselineError(Exception):
    """Raised when a baseline file or layout violates structural invariants."""


@dataclass(frozen=True)
class ShardFormat(Generic[K, V]):
    """Serialization callbacks and extension for a sharded baseline."""

    key_path: Callable[[K], str]
    format_single: Callable[[dict[K, V]], str]
    format_shard: Callable[[str, dict[K, V]], str]
    suffix: str = ".txt"


def shard_name_for_path(rel: str) -> str:
    """Return the shard stem for a repo-relative path (`<plugin>` or `_global`)."""
    parts = rel.split("/")
    if len(parts) >= 3 and parts[0] == "plugins" and parts[1]:
        return parts[1]
    return GLOBAL_SHARD


def is_single_file_mode(path: Path, suffix: str = ".txt") -> bool:
    """Return True when ``path`` targets a single flat file rather than a shard dir."""
    return path.is_file() or (not path.exists() and path.suffix == suffix)


def guard_legacy_flat_baseline(
    root: Path,
    legacy_rel: str,
    default_dir_rel: str,
    env_override: str | None,
) -> None:
    """Reject accidental coexistence of a retired flat baseline beside a shard dir."""
    if env_override:
        return
    if (root / legacy_rel).exists():
        msg = (
            f"legacy flat baseline {legacy_rel} exists alongside per-plugin "
            f"{default_dir_rel}/; remove {legacy_rel}"
        )
        raise ShardedBaselineError(msg)


def load_baseline_file(
    path: Path,
    parse_row: Callable[[str, Path, int], tuple[K, V]],
    key_path: Callable[[K], str],
    *,
    expected_shard: str | None = None,
    suffix: str = ".txt",
) -> dict[K, V]:
    """Load and validate a single baseline file (flat or per-shard)."""
    entries: dict[K, V] = {}
    for lineno, raw in enumerate(
        path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        line = _INLINE_COMMENT_RE.sub("", raw).strip()
        if not line:
            continue
        key, value = parse_row(line, path, lineno)
        if expected_shard is not None:
            actual_shard = shard_name_for_path(key_path(key))
            if actual_shard != expected_shard:
                msg = (
                    f"{path}:{lineno}: row for {key_path(key)} belongs in "
                    f"{actual_shard}{suffix}, not {path.name}"
                )
                raise ShardedBaselineError(msg)
        if key in entries:
            msg = f"{path}:{lineno}: duplicate baseline row for {key_path(key)}"
            raise ShardedBaselineError(msg)
        entries[key] = value
    return entries


def load_sharded_baseline(
    path: Path,
    parse_row: Callable[[str, Path, int], tuple[K, V]],
    key_path: Callable[[K], str],
    *,
    suffix: str = ".txt",
) -> tuple[dict[K, V], list[Path]]:
    """Load a flat baseline file or every ``*<suffix>`` shard in a directory."""
    if not path.exists():
        return {}, []
    if is_single_file_mode(path, suffix=suffix):
        return (
            load_baseline_file(path, parse_row, key_path, suffix=suffix),
            [],
        )
    entries: dict[K, V] = {}
    empty_files: list[Path] = []
    for file_path in sorted(path.glob(f"*{suffix}")):
        shard_entries = load_baseline_file(
            file_path,
            parse_row,
            key_path,
            expected_shard=file_path.stem,
            suffix=suffix,
        )
        if not shard_entries:
            empty_files.append(file_path)
            continue
        for key, value in shard_entries.items():
            if key in entries:
                msg = f"{file_path}: duplicate baseline row for {key_path(key)}"
                raise ShardedBaselineError(msg)
            entries[key] = value
    return entries, empty_files


def _write_if_changed(target: Path, content: str) -> None:
    if not target.exists() or target.read_text(encoding="utf-8") != content:
        target.write_text(content, encoding="utf-8")


def write_sharded_baseline(
    baseline_path: Path,
    entries: dict[K, V],
    fmt: ShardFormat[K, V],
    *,
    changed_shards: set[str] | None = None,
) -> int | None:
    """Write entries to a single file (returning None) or disjoint shard files."""
    if is_single_file_mode(baseline_path, suffix=fmt.suffix):
        baseline_path.parent.mkdir(parents=True, exist_ok=True)
        _write_if_changed(baseline_path, fmt.format_single(entries))
        return None

    baseline_path.mkdir(parents=True, exist_ok=True)
    grouped: dict[str, dict[K, V]] = defaultdict(dict)
    for key, value in entries.items():
        grouped[shard_name_for_path(fmt.key_path(key))][key] = value

    for shard, shard_entries in sorted(grouped.items()):
        target = baseline_path / f"{shard}{fmt.suffix}"
        if (
            changed_shards is not None
            and shard not in changed_shards
            and target.exists()
        ):
            continue
        _write_if_changed(target, fmt.format_shard(shard, shard_entries))

    for existing in sorted(baseline_path.glob(f"*{fmt.suffix}")):
        if existing.stem not in grouped:
            existing.unlink()

    return len(grouped)
