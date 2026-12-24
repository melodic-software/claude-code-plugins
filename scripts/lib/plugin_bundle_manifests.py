from __future__ import annotations

from collections.abc import Iterator
from pathlib import Path

PRIMARY_MANIFEST_REL = "scripts/plugin-bundles.txt"
PRIMARY_MANIFEST_DIR_REL = "scripts/plugin-bundles.d"


def list_primary_bundle_manifests(root: Path) -> list[Path]:
    paths: list[Path] = []
    root_file = root / PRIMARY_MANIFEST_REL
    if root_file.is_file():
        paths.append(root_file)
    manifest_dir = root / PRIMARY_MANIFEST_DIR_REL
    if manifest_dir.is_dir():
        paths.extend(p for p in sorted(manifest_dir.glob("*.txt")) if p.is_file())
    return paths


def iter_primary_bundle_pairs(root: Path) -> Iterator[tuple[str, str]]:
    for manifest in list_primary_bundle_manifests(root):
        for raw_line in manifest.read_text(
            encoding="utf-8", errors="replace"
        ).splitlines():
            fields = raw_line.split("#", 1)[0].split()
            if len(fields) >= 2:
                yield fields[0], fields[1]
