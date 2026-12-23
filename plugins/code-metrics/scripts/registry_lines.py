"""Reader for a sanctioned-replication registry's plain and cluster lines."""

from __future__ import annotations

from pathlib import Path

CLUSTER_MARKER = " -> "

Entry = tuple[int, str, str, list[str]]


def clean(path: str) -> str:
    return path.replace("\\", "/").lstrip("/")


def read_registry(path: str) -> list[Entry]:
    """Each line as (number, text, path, members); only a cluster line has members."""
    entries: list[Entry] = []
    with Path(path).open(encoding="utf-8") as handle:
        for number, raw in enumerate(handle, 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            canonical, _, rest = line.partition(CLUSTER_MARKER)
            members = [clean(token) for token in rest.split()]
            entries.append((number, line, clean(canonical.strip()), members))
    return entries
