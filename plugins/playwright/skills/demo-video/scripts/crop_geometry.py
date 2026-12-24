import math
from collections.abc import Sequence

EPS = 1e-9


def _axis(
    start: float, size: float, extent: float, padding: float, scale: float
) -> tuple[float, float, int]:
    lo = max(start - padding / scale, 0.0)
    hi = min(start + size + padding / scale, extent)
    n = max(2, 2 * math.ceil((hi - lo) * scale / 2 - EPS))
    if n / scale > extent + EPS:
        n = 2 * math.floor(extent * scale / 2 + EPS)
    length = n / scale
    return min(max((lo + hi) / 2 - length / 2, 0.0), extent - length), length, n


def crop_scale(
    component: Sequence[float], page_w: float, page_h: float, padding: float, dsf: float
) -> float:
    _, _, w, h = component
    return max(1.0, min(dsf, (page_w - 2 * padding) / w, (page_h - 2 * padding) / h))


def crop_box(
    component: Sequence[float],
    page_w: float,
    page_h: float,
    padding: float,
    scale: float = 1.0,
) -> tuple[list[float], int, int]:
    x, w, out_w = _axis(component[0], component[2], page_w, padding, scale)
    y, h, out_h = _axis(component[1], component[3], page_h, padding, scale)
    return [x, y, w, h], out_w, out_h
