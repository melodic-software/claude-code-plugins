"""Cuts forbidden stretches of source out of one segment. Standard library only, so its tests run without numpy."""

from collections.abc import Iterable

SHORTEST_PART = 1e-3


def cut_segment(
    src: tuple[float, float],
    cuts: Iterable[tuple[float, float]],
    dur: float,
    slow: float | None = None,
    floor: float = 0.0,
) -> list[tuple[float, float, float]]:
    """(source start, source end, output seconds) of what is left of `src` outside every cut. The parts share
    `dur`; a segment slowed `slow` times for capture plays at real speed instead, for at least `floor` in all."""
    parts = [src]
    for cut0, cut1 in cuts:
        kept: list[tuple[float, float]] = []
        for p, q in parts:
            if q <= cut0 or p >= cut1 or p == q:
                kept.append((p, q))
                continue
            sides = ((p, min(cut0, q)), (max(cut1, p), q))
            kept += [(a, b) for a, b in sides if b - a > SHORTEST_PART]
        parts = kept
    if parts == [src]:
        return [(*src, dur)]
    span = sum(q - p for p, q in parts)
    total = max(span / slow, floor) if slow else dur
    return [(p, q, total * (q - p) / span) for p, q in parts]
