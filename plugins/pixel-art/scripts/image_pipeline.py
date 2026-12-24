from typing import Any

import palette as palette_mod


def cell_downscale(
    rows: list[list[Any]], target_w: int, target_h: int
) -> list[list[Any]]:
    if target_w < 1 or target_h < 1:
        raise ValueError("target frame size must be at least 1x1")
    src_h = len(rows)
    src_w = len(rows[0]) if rows else 0
    if src_w < 1 or src_h < 1:
        raise ValueError("source image is empty")
    return [
        [
            rows[min(src_h - 1, int((y + 0.5) * src_h / target_h))][
                min(src_w - 1, int((x + 0.5) * src_w / target_w))
            ]
            for x in range(target_w)
        ]
        for y in range(target_h)
    ]


def frame_from_rgba(rows, palette, target_w, target_h):
    scaled = cell_downscale(rows, target_w, target_h)
    return palette_mod.snap_frame_rows(scaled, palette)


def palette_violations(rows, palette):
    allowed = {(*palette_mod.hex_rgb(color), 255) for color in palette.values()}
    allowed.add((0, 0, 0, 0))
    return sum(pixel not in allowed for row in rows for pixel in row)
