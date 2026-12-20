"""The timing rules an edit plan must keep. Each function returns one sentence per broken rule."""

from collections.abc import Iterable, Sequence
from typing import Any

from demo_common import move_duration
from edl_segments import Segment, Window


def source_rules(segments: list[Segment], forbidden: list[Window]) -> list[str]:
    """No segment shows source inside a navigation or loading window."""
    return [
        f"{sg['kind']}/{sg['step']} shows source inside a navigation or loading window"
        for sg in segments
        for a0, a1 in forbidden
        if sg["src1"] > sg["src0"] and sg["src0"] < a1 - 1e-6 and sg["src1"] > a0 + 1e-6
    ]


def camera_rules(
    cam: Sequence[dict[str, Any]],
    cuts: Iterable[float],
    state_cuts: Iterable[float],
    cfg: dict[str, Any],
    width: int,
) -> list[str]:
    """Camera moves keep the motion limits, rest between each other, and stay clear of every page change."""
    motion, fps = cfg["motion"], cfg["output"]["fps"]
    still, cam_clear = motion["min_still_between_moves"], cfg["pacing"]["cam_clear"]
    moves = [
        (p["t"], q["t"], p["rect"], q["rect"])
        for p, q in zip(cam, cam[1:], strict=False)
        if p["rect"] != q["rect"]
    ]
    errs = [
        f"camera move {m0:.2f}-{m1:.2f}s is faster than the motion limits allow"
        for m0, m1, r0, r1 in moves
        if m1 - m0 < move_duration(r0, r1, 0.0, width, motion) / 1.02 - 1e-3
    ]
    errs += [
        f"camera rests only {b0 - a1:.2f}s between moves at {a1:.2f}s (min {still})"
        for (_, a1, _, _), (b0, _, _, _) in zip(moves, moves[1:], strict=False)
        if b0 - a1 < still - 1e-3
    ]
    errs += [
        f"cut at {c:.2f}s while the camera moves"
        for c in cuts
        for m0, m1, _, _ in moves
        if m0 < c - 1e-6 and m1 > c - cam_clear + 1e-3
    ]
    errs += [
        f"camera moves {m0:.2f}-{m1:.2f}s across the in-page change at {s:.2f}s"
        for s in state_cuts
        for m0, m1, _, _ in moves
        if m0 < s + 2.5 / fps and m1 > s - 3.5 / fps
    ]
    return errs
