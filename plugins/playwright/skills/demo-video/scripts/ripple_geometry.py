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
