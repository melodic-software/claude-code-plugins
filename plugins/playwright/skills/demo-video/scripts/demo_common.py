import bisect
import itertools
import json
import math
import shutil
import subprocess
from collections.abc import Mapping, Sequence
from functools import cached_property, lru_cache
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageFont

HERE = Path(__file__).resolve().parent
DEFAULTS = HERE / "defaults.json"

SMOOTH_PEAK_V = 1.875
SMOOTH_PEAK_A = 10 / 3**0.5
SMOOTH_10_90 = 0.5068

FONT_CANDIDATES = (
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    "/usr/share/fonts/TTF/DejaVuSans.ttf",
    "/Library/Fonts/Arial.ttf",
    "/System/Library/Fonts/Supplemental/Arial.ttf",
    "C:/Windows/Fonts/segoeui.ttf",
    "C:/Windows/Fonts/arial.ttf",
)


def load_config(override: str | Path | None = None) -> Any:
    cfg = json.loads(DEFAULTS.read_text())
    if override:
        for section, values in json.loads(
            Path(override).read_text(encoding="utf-8")
        ).items():
            if section not in cfg:
                raise SystemExit(f"config: unknown section {section!r} in {override}")
            unknown = set(values) - set(cfg[section])
            if unknown:
                raise SystemExit(
                    f"config: unknown keys {sorted(unknown)} in section {section!r} of {override}"
                )
            cfg[section].update(values)
    fps = cfg["output"]["fps"]
    if type(fps) is not int or not 1 <= fps <= 240:
        raise SystemExit(
            f"config: output.fps must be a whole number from 1 to 240, got {fps}"
        )
    return cfg


def smooth(u: float) -> float:
    u = min(max(u, 0.0), 1.0)
    return u * u * u * (u * (u * 6 - 15) + 10)


def cursor_point(
    frm: Mapping[str, float],
    to: Mapping[str, float],
    bow: Sequence[float] | None,
    u: float,
) -> tuple[float, ...]:
    u = min(max(u, 0.0), 1.0)
    e = (
        4 * u * u * u
        if u < 0.5
        else 1 - ((-2 * u + 2) * (-2 * u + 2) * (-2 * u + 2)) / 2
    )
    s = 1 - e
    dx, dy = to["x"] - frm["x"], to["y"] - frm["y"]
    b0, b1 = bow or (0, 0)
    p1 = (frm["x"] + dx / 3 - b0 * dy, frm["y"] + dy / 3 + b0 * dx)
    p2 = (frm["x"] + (2 * dx) / 3 - b1 * dy, frm["y"] + (2 * dy) / 3 + b1 * dx)
    return tuple(
        s * s * s * frm[k]
        + 3 * s * s * e * p1[i]
        + 3 * s * e * e * p2[i]
        + e * e * e * to[k]
        for i, k in enumerate(("x", "y"))
    )


def rect_at(cam: Sequence[Mapping[str, Any]], t: float) -> list[float]:
    for p, q in itertools.pairwise(cam):
        if p["t"] <= t <= q["t"]:
            u = 0 if q["t"] == p["t"] else smooth((t - p["t"]) / (q["t"] - p["t"]))
            return [p["rect"][j] + (q["rect"][j] - p["rect"][j]) * u for j in range(4)]
    return cam[-1]["rect"]


def cursor_at(
    start: Mapping[str, float], moves: Sequence[Mapping[str, Any]], st: float
) -> tuple[float, ...]:
    pos: tuple[float, ...] = (start["x"], start["y"])
    for m in moves:
        if st < m["t"]:
            break
        if st <= m["t1"]:
            u = (st - m["t"]) / max(m["t1"] - m["t"], 1e-9)
            return cursor_point(m["from"], m["to"], m.get("bow"), u)
        pos = (m["to"]["x"], m["to"]["y"])
    return pos


def capture_index(
    ftimes: Sequence[float], forbidden: Sequence[Sequence[float]], st: float
) -> int:
    i = max(0, bisect.bisect_right(ftimes, st) - 1)
    for a0, a1 in forbidden:
        if a0 < ftimes[i] < a1:
            i = min(bisect.bisect_left(ftimes, a1), len(ftimes) - 1)
    return i


def first_captures(cap: Path, frames: Sequence[Mapping[str, Any]]) -> list[Path]:
    first: dict[str, Path] = {}
    return [
        first.setdefault(f.get("digest", f["file"]), cap / f["file"]) for f in frames
    ]


def _try_truetype(candidate: str, size: int) -> Any | None:
    try:
        return ImageFont.truetype(candidate, size)
    except OSError:
        return None


@lru_cache(maxsize=16)
def font(size, path=None):
    for candidate in (path, *FONT_CANDIDATES) if path else FONT_CANDIDATES:
        loaded = _try_truetype(candidate, size)
        if loaded is not None:
            return loaded
    return ImageFont.load_default(size)


def pill_width(text: str, cfg: Any, font_path: str | None = None) -> int:
    c = cfg["captions"]
    return int(font(c["font_size"], font_path).getlength(text) + c["pill_h"] + 36)


def anchor_box(
    name: str, w: int, width: int, height: int, cfg: Any
) -> tuple[int, int, int, int]:
    c = cfg["captions"]
    x = width - c["margin"] - w if name.endswith("right") else c["margin"]
    return (x, height - c["margin"] - c["pill_h"], w, c["pill_h"])


def move_duration(
    r0: Sequence[float],
    r1: Sequence[float],
    nominal: float,
    width: float,
    motion: Mapping[str, float],
) -> float:
    z0, z1 = width / r0[2], width / r1[2]
    dz = abs(math.log(z1 / z0))
    dp = pan_travel(r0, r1, width)
    if dz < 1e-9 and dp < 1e-9:
        return 0.0
    zr, pr = motion["max_zoom_rate"], motion["max_pan_speed"]
    za, pa = motion["max_zoom_accel"], motion["max_pan_accel"]
    t = max(
        nominal,
        motion["min_move_duration"],
        SMOOTH_PEAK_V * dz / zr,
        SMOOTH_PEAK_V * dp / pr,
        math.sqrt(SMOOTH_PEAK_A * dz / za),
        math.sqrt(SMOOTH_PEAK_A * dp / pa),
    )
    f = motion["combined_fraction"]
    if SMOOTH_PEAK_V * dz / t > f * zr and SMOOTH_PEAK_V * dp / t > f * pr:
        t = max(t, SMOOTH_PEAK_V * min(dz / (f * zr), dp / (f * pr)))
    return round(t * 1.02, 3)


def pan_travel(r0: Sequence[float], r1: Sequence[float], width: float) -> float:
    c0 = (r0[0] + r0[2] / 2, r0[1] + r0[3] / 2)
    c1 = (r1[0] + r1[2] / 2, r1[1] + r1[3] / 2)
    return (
        math.hypot(c1[0] - c0[0], c1[1] - c0[1])
        * max(width / r0[2], width / r1[2])
        / width
    )


def clip_duration(path: str | Path) -> float:
    ffprobe = shutil.which("ffprobe")
    if ffprobe is None:
        raise FileNotFoundError("ffprobe executable not found on PATH")
    out = subprocess.run(  # noqa: S603  # false-positive: ffprobe from PATH with fixed options and one clip path
        [
            ffprobe,
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "csv=p=0",
            str(path),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    return float(out.stdout.strip())


class Ink:
    def __init__(
        self,
        path: str | Path,
        width: int,
        height: int,
        word_gap: int,
        content_box: Sequence[float] | None = None,
    ) -> None:
        g = np.asarray(
            Image.open(path).convert("L").resize((width, height), Image.BOX), np.float32
        )
        gx = np.zeros_like(g)
        gx[:, 1:] = np.abs(np.diff(g, axis=1))
        glyph = (gx > 5).astype(np.int32)
        if content_box is not None:
            glyph = np.zeros_like(glyph)
            x, y, w, h = map(int, content_box)
            glyph[max(y, 0) : y + h, max(x, 0) : x + w] = 1
        c = np.pad(glyph.cumsum(1), ((0, 0), (1, 0)))
        lo = np.clip(np.arange(width) - word_gap, 0, width)
        hi = np.clip(np.arange(width) + word_gap + 1, 0, width)
        self.mask: Any = (c[:, hi] - c[:, lo]) > 0
        self.W, self.H = width, height

    @cached_property
    def integ(self) -> Any:
        return np.pad(
            self.mask.astype(np.float64).cumsum(0).cumsum(1), ((1, 0), (1, 0))
        )

    def count(self, x0: float, y0: float, x1: float, y1: float) -> float:
        x0, y0 = max(math.floor(x0), 0), max(math.floor(y0), 0)
        x1, y1 = min(math.ceil(x1), self.W), min(math.ceil(y1), self.H)
        if x1 <= x0 or y1 <= y0:
            return 0.0
        integ = self.integ
        return float(integ[y1, x1] - integ[y0, x1] - integ[y1, x0] + integ[y0, x0])

    def centroid(self):
        ys, xs = np.nonzero(self.mask)
        if not len(xs):
            return self.W / 2, self.H / 2
        return float(xs.mean()), float(ys.mean())


def union_ink(
    keys: Sequence[tuple[str | Path, Sequence[float] | None]],
    width: int,
    height: int,
    word_gap: int,
) -> Ink:
    distinct = list(dict.fromkeys((str(p), tuple(m) if m else None) for p, m in keys))
    ink = Ink(distinct[0][0], width, height, word_gap, distinct[0][1])
    for path, mb in distinct[1:]:
        ink.mask |= Ink(path, width, height, word_gap, mb).mask
    return ink


@lru_cache(maxsize=64)
def _change_view(path):
    return np.asarray(
        Image.open(path).convert("L").resize((480, 270), Image.BOX), np.float32
    )


def page_change(a: str | Path, b: str | Path) -> float:
    if str(a) == str(b):
        return 0.0
    return float((np.abs(_change_view(str(a)) - _change_view(str(b))) > 24).mean())


def edge_ink(
    ink: Ink,
    rect: Sequence[float],
    band: float,
    size: tuple[int, int],
    tol: float = 0.5,
) -> dict[str, float]:
    width, height = size
    x0, y0, w, h = rect
    x1, y1 = x0 + w, y0 + h
    out: dict[str, float] = {}
    if x0 > tol:
        out["left"] = ink.count(x0 - band, y0, x0 + band, y1)
    if x1 < width - tol:
        out["right"] = ink.count(x1 - band, y0, x1 + band, y1)
    if y0 > tol:
        out["top"] = ink.count(x0, y0 - band, x1, y0 + band)
    if y1 < height - tol:
        out["bottom"] = ink.count(x0, y1 - band, x1, y1 + band)
    return out
