"""Geometry of produce.py's click ring, standard library only so the tests exercise it where numpy, Pillow and
ffmpeg are absent.

The ring is drawn as a rounded band: an accent stroke on the line `gap` px outside the clicked box, and a white
halo HALO strokes wide that starts half a stroke outside that line and reaches inward. The band's inner edge is
therefore (HALO - 0.5) strokes inside the line, and the gap keeps CLEAR px more so the halo stays off the box.
"""

from collections.abc import Sequence
from typing import NamedTuple

HALO = 1.8
CLEAR = 1.0
SMALL_TARGET = 120
SMALL_SCALE = 2.5
SMALL_ZOOM_END = 1.1


class Ring(NamedTuple):
    stroke: float
    gaps: tuple[float, ...]
    line: tuple[float, float, float, float]
    outer: tuple[float, float, float, float]
    bbox: list[float]


def small_scale(box: Sequence[float], z: float, zoom: float) -> float:
    """Gap and stroke multiplier: SMALL_SCALE for a small box in an unzoomed shot, 1 from SMALL_ZOOM_END up."""
    if max(box[2], box[3]) / z >= SMALL_TARGET:
        return 1.0
    k = min(max((SMALL_ZOOM_END - zoom) / (SMALL_ZOOM_END - 1.0), 0.0), 1.0)
    return 1.0 + (SMALL_SCALE - 1.0) * k


def ring(
    box: Sequence[float],
    grow: float,
    z: float,
    frame: tuple[int, int],
    zoom: float | None = None,
) -> Ring | None:
    """The ring around `box` (x, y, w, h in output px) at eased growth `grow` (0 to 1) and `z` output px per page
    px, in a `frame` (width, height), or None when none of it is on screen. `zoom` is the camera zoom, where it differs from z
    (an output larger than the page).

    stroke: accent width. gaps: (left, top, right, bottom) from the box to the accent line. Each side shrinks
    only to keep its own band inside the frame, and never below the gap that keeps the halo off the box; past
    that the side crosses the frame edge and is clipped. line: the accent line's rectangle (x0, y0, x1, y1).
    outer: the band's bounds clipped to the frame. bbox: the band's unclipped bounds, for the render log.
    """
    width, height = frame
    k = small_scale(box, z, zoom or z)
    stroke = 3.0 * z * k
    gap = (3 + 9 * grow) * z * k
    floor = (HALO - 0.5) * stroke + CLEAR
    x, y, w, h = box
    dist = (x, y, width - x - w, height - y - h)
    gaps = tuple(max(min(gap, d - stroke - 1), floor) for d in dist)
    line = (x - gaps[0], y - gaps[1], x + w + gaps[2], y + h + gaps[3])
    band = (line[0] - stroke, line[1] - stroke, line[2] + stroke, line[3] + stroke)
    outer = (
        max(band[0], 1),
        max(band[1], 1),
        min(band[2], width - 1),
        min(band[3], height - 1),
    )
    if int(outer[2] - outer[0]) <= 0 or int(outer[3] - outer[1]) <= 0:
        return None
    return Ring(stroke, gaps, line, outer, [round(v, 1) for v in band])
