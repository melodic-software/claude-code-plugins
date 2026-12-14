"""Cuts a forbidden stretch of source out of one segment. Standard library only, so its tests run without numpy."""


def cut_segment(
    src0: float,
    src1: float,
    cut0: float,
    cut1: float,
    dur: float,
    slow: float | None = None,
    floor: float = 0.0,
) -> list[tuple[float, float, float]]:
    """(source start, source end, output seconds) of what is left of src0..src1 outside cut0..cut1. The parts share
    `dur`; a segment slowed `slow` times for capture plays at real speed instead, for at least `floor` in all."""
    parts = [(src0, min(cut0, src1)), (max(cut1, src0), src1)]
    parts = [(p, q) for p, q in parts if q - p > 1e-3]
    span = sum(q - p for p, q in parts)
    total = max(span / slow, floor) if slow else dur
    return [(p, q, total * (q - p) / span) for p, q in parts]
