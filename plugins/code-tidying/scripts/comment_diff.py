from __future__ import annotations

from pathlib import Path

Span = tuple[int, int, int, int]
Hunk = tuple[int, list[str], int, int]


def _read_hunk_row(
    row: str, removed: list[str] | None, left: int, right: int
) -> tuple[int, int]:
    if row.startswith(" "):
        return left - 1, right - 1
    if row.startswith("-"):
        if removed is not None:
            removed.append(row[1:])
        return left - 1, right
    if row.startswith("+"):
        return left, right - 1
    return left, right


def hunks(diff: Path | None) -> dict[str, list[Hunk] | None]:
    """Each path's -U0 hunks as (old start, removed lines, new start, added count); None for a path in more than one diff."""
    out: dict[str, list[Hunk] | None] = {}
    if diff is None:
        return out
    path: str | None = None
    hunk: Hunk | None = None
    left = right = 0
    for row in diff.read_text(encoding="utf-8", errors="replace").split("\n"):
        if left > 0 or right > 0:
            left, right = _read_hunk_row(row, hunk[1] if hunk else None, left, right)
            continue
        if row.startswith("+++ "):
            name = row[4:].removesuffix("\t")
            path, hunk = (name[2:] if name.startswith("b/") else None), None
            if path is not None:
                out[path] = None if path in out else []
        elif row.startswith("@@ "):
            old, new = row.split(" ")[1:3]
            a, _, b = old[1:].partition(",")
            c, _, d = new[1:].partition(",")
            left, right = (int(b) if b else 1), (int(d) if d else 1)
            hunk = None
            if path is not None:
                entries = out[path]
                if entries is not None:
                    hunk = (int(a), [], int(c), right)
                    entries.append(hunk)
    return out


def base(
    source: list[str], hunks: list[Hunk]
) -> tuple[list[str], dict[int, Span], dict[int, int]] | None:
    """The base text the hunks were taken from, each added line's hunk as (new start, added, old start, removed), and each other line's base line; None when the hunks do not fit."""
    old: list[str] = []
    span_of: dict[int, Span] = {}
    origin: dict[int, int] = {}
    at = 1
    for a, removed, c, d in hunks:
        stop = c if d == 0 else c - 1
        if stop < at - 1 or stop > len(source):
            return None
        origin.update((n, n - at + len(old) + 1) for n in range(at, stop + 1))
        old.extend(source[at - 1 : stop])
        if removed and len(old) + 1 != a:
            return None
        span = (c, d, len(old) + 1, len(removed))
        span_of.update((c + i, span) for i in range(d))
        old.extend(removed)
        at = stop + 1 + d
    origin.update((n, n - at + len(old) + 1) for n in range(at, len(source) + 1))
    old.extend(source[at - 1 :])
    return old, span_of, origin
