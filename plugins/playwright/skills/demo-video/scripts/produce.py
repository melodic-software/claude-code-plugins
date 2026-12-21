"""Stage 3 of the demo-video pipeline: render edl.json (plus the capture frames it points at) to an
H.264 MP4. Every editing decision lives in the EDL; this file draws it.

Layers (edl["layers"], each switchable with --off NAME[,NAME]):
  title     title card, dipping through ink to the first page frame (the only blend)
  camera    zoom/pan keyframes (off: full frame throughout)
  cursor    drawn pointer          ripple   click ring
  captions  step and outcome pills  narration  the EDL's scheduled clips

usage: produce.py EDL.json OUT.mp4 [--off LAYERS] [--jobs N]
Writes OUT.render.json beside the video: per frame, the capture shown and the overlays drawn. quality_control.py
uses it only to know which capture a frame samples; it measures everything else from the frames.
"""

import argparse
import bisect
import itertools
import json
import os
import shutil
import subprocess
from collections.abc import Iterator
from functools import lru_cache
from multiprocessing import Pool
from pathlib import Path
from typing import Any

import media_encode
from demo_common import cursor_point, font, smooth
from PIL import Image, ImageDraw
from ripple_geometry import HALO, ring

ACCENT = (45, 140, 255)
OK_GREEN = (36, 163, 92)
INK = (17, 20, 28)
RIPPLE = 0.3


SPRITE_W, SPRITE_H = 26, 34
ARROW = [(0, 0), (0, 22), (5.5, 17), (9.5, 26), (13, 24.5), (9, 16), (16, 16)]
HAND = [
    [(5, 0), (9, 16)],
    [(9, 8), (13, 18)],
    [(13, 9), (17, 18)],
    [(17, 10), (20.5, 19)],
    [(5, 13), (20.5, 25)],
    [(0.5, 11), (4.5, 19)],
    [(2, 14), (9, 21)],
]
IBEAM = [[(4, 0), (6, 22)], [(1, 0), (9, 2)], [(1, 20), (9, 22)]]
HOTSPOT = {"arrow": (0, 0), "hand": (7, 0), "text": (5, 11)}
SPRITE_OF = {"pointer": "hand", "text": "text"}


class Renderer:
    def __init__(self, edl, off):
        self.e = edl
        self.W, self.H, self.fps = edl["width"], edl["height"], edl["fps"]
        self.dsf = edl.get("dsf", 1)
        self.layers = {k: v and k not in off for k, v in edl["layers"].items()}
        cap = Path(edl["capture"])
        tl = json.loads((cap / "timeline.json").read_text())
        self.page = (0.0, 0.0, float(tl["width"]), float(tl["height"]))
        self.base = tuple(edl.get("crop") or self.page)
        self.ui = edl.get("output_scale", 1)
        self.frames = [(f["t"], str(cap / f["file"])) for f in tl["frames"]]
        self.digests = [f.get("digest", f["file"]) for f in tl["frames"]]
        self.ftimes = [t for t, _ in self.frames]
        self.segs = edl["segments"]
        self.forbidden = edl.get("forbidden_source", [])
        self.cam = edl["camera"]
        self.cur = edl["cursor"]
        self.click_out = [self.out_of(c["t"]) for c in self.cur["clicks"]]
        cs = edl["caption_style"]
        self.f_cap, self.f_badge, self.f_title, self.f_sub = (
            font(round(size * self.ui), cs.get("font"))
            for size in (cs["font_size"], 23, 80, 38)
        )
        self.load = lru_cache(maxsize=6)(self._load)
        self.view = lru_cache(maxsize=12)(self._view)
        self.cap_layers = {}

    def out_of(self, st):
        for s in self.segs:
            if s["src0"] <= st <= s["src1"] and s["src1"] > s["src0"]:
                return s["out0"] + (s["out1"] - s["out0"]) * (st - s["src0"]) / (
                    s["src1"] - s["src0"]
                )
        return None

    def seg_index(self, t_out):
        for k, s in enumerate(self.segs):
            if t_out < s["out1"]:
                return k
        return len(self.segs) - 1

    def src_in(self, k: int, t_out: float) -> float:
        s = self.segs[k]
        u = min(max((t_out - s["out0"]) / max(s["out1"] - s["out0"], 1e-9), 0.0), 1.0)
        return s["src0"] + (s["src1"] - s["src0"]) * u

    def sources(self, t_out):
        """[(source, weight)]: 'title', 'ink' (flat color) or a source time. Cuts between page
        states are hard; the only blends are the title dipping to ink and ink fading up."""
        body_start = self.segs[0]["out0"]
        tr = self.segs[0]["transition_in"] or {}
        d = tr.get("duration", 0.0) if tr.get("from") == "title" else 0.0
        if d and t_out < body_start - d:
            return [("title", 1.0)]
        if d and t_out < body_start - d / 2:
            w = smooth((t_out - (body_start - d)) / (d / 2))
            return [("title", 1 - w), ("ink", w)]
        if d and t_out < body_start:
            w = smooth((t_out - (body_start - d / 2)) / (d / 2))
            return [("ink", 1 - w), (self.src_in(0, body_start), w)]
        if t_out < body_start:
            return [("title", 1.0)]
        return [(self.src_in(self.seg_index(t_out), t_out), 1.0)]

    def rect_at(self, t_out):
        if not self.layers.get("camera"):
            return self.base
        cam = self.cam
        for p, q in itertools.pairwise(cam):
            if p["t"] <= t_out <= q["t"]:
                u = (
                    0.0
                    if q["t"] == p["t"]
                    else smooth((t_out - p["t"]) / (q["t"] - p["t"]))
                )
                return tuple(
                    p["rect"][j] + (q["rect"][j] - p["rect"][j]) * u for j in range(4)
                )
        return tuple(cam[-1]["rect"])

    def capture_index(self, st):
        i = max(0, bisect.bisect_right(self.ftimes, st) - 1)
        for a0, a1 in self.forbidden:
            if a0 < self.ftimes[i] < a1:
                i = min(bisect.bisect_left(self.ftimes, a1), len(self.frames) - 1)
        return i

    def cursor_at(self, st):
        pos = (self.cur["start"]["x"], self.cur["start"]["y"])
        for m in self.cur["moves"]:
            if st < m["t"]:
                break
            if st <= m["t1"]:
                u = (st - m["t"]) / max(m["t1"] - m["t"], 1e-9)
                return cursor_point(m["from"], m["to"], m.get("bow"), u)
            pos = (m["to"]["x"], m["to"]["y"])
        return pos

    def sprite_at(self, st):
        """The sprite for the cursor the page itself showed under the pointer at source time `st`."""
        kind = None
        for k in self.cur.get("kinds", []):
            if k["t"] > st:
                break
            kind = k["kind"]
        return SPRITE_OF.get(kind, "arrow")

    def _load(self, path):
        return Image.open(path).convert("RGB")

    def _view(self, path, rect):
        d = self.dsf
        im = self.load(path)
        box = (
            max(rect[0] * d, 0),
            max(rect[1] * d, 0),
            min((rect[0] + rect[2]) * d, im.width),
            min((rect[1] + rect[3]) * d, im.height),
        )
        return im.resize((self.W, self.H), Image.LANCZOS, box=box)

    def title(self):
        img = Image.new("RGB", (self.W, self.H), INK)
        d = ImageDraw.Draw(img)
        t = self.e["title"]
        d.text(
            (self.W / 2, self.H / 2 - 36 * self.ui),
            t["text"],
            font=self.f_title,
            fill=(255, 255, 255),
            anchor="mm",
        )
        d.text(
            (self.W / 2, self.H / 2 + 52 * self.ui),
            t["subtitle"],
            font=self.f_sub,
            fill=(150, 200, 255),
            anchor="mm",
        )
        return img

    @staticmethod
    @lru_cache(maxsize=64)
    def cursor_sprite(q, kind="arrow"):
        """(image, (x, y) of its hotspot in the image) for a sprite of size q."""
        scale = 4
        k = q / 20.0 * scale
        img = Image.new("RGBA", (int(SPRITE_W * k), int(SPRITE_H * k)), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        off = 2 * k
        if kind == "arrow":
            d.polygon(
                [(off + x * k + 1.2 * k, off + y * k + 1.6 * k) for x, y in ARROW],
                fill=(0, 0, 0, 70),
            )
            d.polygon(
                [(off + x * k, off + y * k) for x, y in ARROW],
                fill=(255, 255, 255, 255),
                outline=(0, 0, 0, 255),
                width=max(1, int(1.5 * k)),
            )
        else:
            hand = kind == "hand"
            black, white = (0, 0, 0, 255), (255, 255, 255, 255)
            under, over = (black, white) if hand else (white, black)
            for grow, fill in ((1.2, under), (0, over)):
                for (x0, y0), (x1, y1) in HAND if hand else IBEAM:
                    d.rounded_rectangle(
                        [
                            off + (x0 - grow) * k,
                            off + (y0 - grow) * k,
                            off + (x1 + grow) * k,
                            off + (y1 + grow) * k,
                        ],
                        radius=(min(x1 - x0, y1 - y0) / 2 + grow) * k if hand else 0,
                        fill=fill,
                    )
            for x in (9, 13, 17) if hand else ():
                d.line(
                    [(off + x * k, off + 10 * k), (off + x * k, off + 17 * k)],
                    fill=black,
                    width=max(1, int(0.9 * k)),
                )
        hx, hy = HOTSPOT[kind]
        return (
            img.resize((img.width // scale, img.height // scale), Image.LANCZOS),
            ((off + hx * k) / scale, (off + hy * k) / scale),
        )

    def ripple(self, img: Any, box: Any, age: float, z: float) -> Any:
        """A rounded ring growing outward from the clicked element's box, never over its label,
        clipped to the frame (geometry in ripple_geometry.ring). Returns its outer box in output px, or None."""
        if not (0 <= age <= RIPPLE):
            return None
        u = age / RIPPLE
        g = ring(box, smooth(u), z, (self.W, self.H), z * self.base[2] / self.W)
        if g is None:
            return None
        stroke, (x0, y0, x1, y1), (ox0, oy0, ox1, oy1) = g.stroke, g.line, g.outer
        alpha = int(230 * (1 - u) ** 0.8)
        scale = 3
        w, h = int(ox1 - ox0) + 2, int(oy1 - oy0) + 2
        ox0, oy0 = int(ox0), int(oy0)
        layer = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        rad = (min(box[3], box[2]) / 2 + min(g.gaps)) * scale
        rect = [
            (x0 - ox0 - stroke / 2) * scale,
            (y0 - oy0 - stroke / 2) * scale,
            (x1 - ox0 + stroke / 2) * scale,
            (y1 - oy0 + stroke / 2) * scale,
        ]
        d.rounded_rectangle(
            rect,
            radius=rad,
            outline=(255, 255, 255, alpha),
            width=int(stroke * HALO * scale),
        )
        d.rounded_rectangle(
            rect, radius=rad, outline=(*ACCENT, alpha), width=int(stroke * scale)
        )
        layer = layer.resize((w, h), Image.LANCZOS)
        img.paste(layer, (int(ox0), int(oy0)), layer)
        return g.bbox

    def caption_layer(self, ci):
        """Solid ink pill with a step badge (number) or outcome badge (check) and white text (~18:1)."""
        if ci in self.cap_layers:
            return self.cap_layers[ci]
        c = self.e["captions"][ci]
        w, h = (round(v * self.ui) for v in c["box"][2:])
        scale, ui = 4, self.ui
        layer = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle(
            [0, 0, w * scale - 1, h * scale - 1],
            radius=h * scale // 2,
            fill=(*self.e["caption_style"]["background"], 255),
        )
        layer = layer.resize((w, h), Image.LANCZOS)
        cy, r = h // 2, round(19 * ui)
        badge = Image.new("RGBA", (2 * r * scale, 2 * r * scale), (0, 0, 0, 0))
        d = ImageDraw.Draw(badge)
        outcome = c["kind"] == "outcome"
        d.ellipse(
            [0, 0, 2 * r * scale - 1, 2 * r * scale - 1],
            fill=(*(OK_GREEN if outcome else ACCENT), 255),
        )
        if outcome:
            k = r * scale / 21
            d.line(
                [(11 * k, 21.5 * k), (18 * k, 28.5 * k), (31 * k, 14 * k)],
                fill=(255, 255, 255, 255),
                width=int(4 * k),
                joint="curve",
            )
        badge = badge.resize((2 * r, 2 * r), Image.LANCZOS)
        x0 = (h - 2 * r) // 2 + round(2 * ui)
        layer.alpha_composite(badge, (x0, cy - r))
        d = ImageDraw.Draw(layer)
        fg = (*self.e["caption_style"]["text"], 255)
        if not outcome:
            d.text(
                (x0 + r, cy + 1), c["badge"], font=self.f_badge, fill=fg, anchor="mm"
            )
        d.text(
            (x0 + 2 * r + 14 * ui, cy + 1),
            c["text"],
            font=self.f_cap,
            fill=fg,
            anchor="lm",
        )
        self.cap_layers[ci] = layer
        return layer

    def caption_alpha(self, t_out, c):
        """Fade in, and fade out to exactly 0 one frame before the span end, so nothing lingers."""
        a, b = c["span"]
        f = self.e["caption_style"]["fade"]
        k = smooth((t_out - a) / f) if t_out >= a else 0.0
        if not c.get("hold_through_end"):
            k = min(k, smooth((b - 1 / self.fps - t_out) / f))
        return 0.0 if k < 0.02 else k

    def _draw_ripples(
        self, img: Any, log: dict[str, Any], state: tuple[Any, ...]
    ) -> None:
        t_out, st, rect, used, z = state
        for c, oc in zip(self.cur["clicks"], self.click_out, strict=True):
            if oc is None or not (0 <= t_out - oc <= RIPPLE):
                continue
            if (
                used
                and self.digests[self.capture_index(c["t"])]
                != self.digests[self.capture_index(st)]
            ):
                continue
            b = c["box"]
            drawn = self.ripple(
                img,
                (
                    (b[0] - rect[0]) * z,
                    (b[1] - rect[1]) * z,
                    b[2] * z,
                    b[3] * z,
                ),
                t_out - oc,
                z,
            )
            if drawn:
                log["ripple"] = drawn

    def _draw_cursor(
        self, img: Any, log: dict[str, Any], state: tuple[Any, ...]
    ) -> None:
        t_out, st, rect, z = state
        cx, cy = self.cursor_at(st)
        px, py = (cx - rect[0]) * z, (cy - rect[1]) * z
        press = any(oc is not None and 0 <= t_out - oc <= 0.1 for oc in self.click_out)
        kind = self.sprite_at(st)
        spr, (hx, hy) = self.cursor_sprite(
            round(20 * 1.3 * z * (0.85 if press else 1.0)), kind
        )
        img.paste(spr, (round(px - hx), round(py - hy)), spr)
        log["cursor"] = [round(px, 1), round(py, 1)]
        log["sprite"] = kind

    def _draw_captions(self, img: Any, log: dict[str, Any], t_out: float) -> None:
        for ci, c in enumerate(self.e["captions"]):
            if c["span"][0] <= t_out <= c["span"][1]:
                k = self.caption_alpha(t_out, c)
                if k <= 0:
                    continue
                layer = self.caption_layer(ci)
                if k < 1:
                    layer = layer.copy()
                    layer.putalpha(
                        layer.getchannel("A").point(lambda v, k=k: int(v * k))
                    )
                at = tuple(round(v * self.ui) for v in c["box"][:2])
                img.paste(layer, at, layer)
                log["caption"] = [*at, *layer.size]

    def frame(self, fi):
        t_out = fi / self.fps
        rect = self.rect_at(t_out)
        rect_key = tuple(round(v, 2) for v in rect)
        srcs = (
            self.sources(t_out)
            if self.layers.get("title")
            else [
                (self.src_in(0, t_out) if s in ("title", "ink") else s, w)
                for s, w in self.sources(t_out)
            ]
        )
        img, used = None, []
        for s, w in srcs:
            if s == "title":
                part = self.title()
            elif s == "ink":
                part = Image.new("RGB", (self.W, self.H), INK)
            else:
                i = self.capture_index(s)
                part = self.view(self.frames[i][1], rect_key).copy()
                used.append(round(self.frames[i][0], 4))
            img = part if img is None else Image.blend(img, part, w)
        log: dict[str, Any] = {
            "t_out": round(t_out, 4),
            "src": [s if isinstance(s, str) else round(s, 4) for s, _ in srcs],
            "w": [round(w, 3) for _, w in srcs],
            "rect": [round(v, 2) for v in rect],
            "captures": used,
        }
        page_srcs = [s for s, _ in srcs if not isinstance(s, str)]
        title_w = sum(w for s, w in srcs if isinstance(s, str))
        z = self.W / rect[2]
        if page_srcs and title_w < 0.5:
            st = page_srcs[-1]
            if self.layers.get("ripple"):
                self._draw_ripples(img, log, (t_out, st, rect, used, z))
            hidden = (
                self.cur.get("hidden_from") is not None
                and t_out >= self.cur["hidden_from"]
            )
            if self.layers.get("cursor") and not hidden:
                self._draw_cursor(img, log, (t_out, st, rect, z))
        if self.layers.get("captions"):
            self._draw_captions(img, log, t_out)
        return img, log


R = None


def _init(edl, off):
    global R
    R = Renderer(edl, off)


def _render(fi):
    img, log = R.frame(fi)
    return img.tobytes(), log


DRAW_CHUNK = 6


def draw_in_windows(pool: Any, nframes: int, jobs: int) -> Iterator[tuple[bytes, Any]]:
    """Each frame's (pixels, log) in order, one window of frames at a time. A single imap over every frame would
    keep all the finished ones in memory while the encoder catches up; a window bounds how many can wait."""
    window = DRAW_CHUNK * jobs
    for first in range(0, nframes, window):
        batch = range(first, min(first + window, nframes))
        yield from pool.imap(_render, batch, chunksize=DRAW_CHUNK)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("edl")
    ap.add_argument("out")
    ap.add_argument("--off", default="", help="comma-separated layers to switch off")
    ap.add_argument("--jobs", type=int, default=min(16, os.cpu_count() or 4))
    ap.add_argument(
        "--preset",
        help="x264 preset in place of the demo-video profile's (a faster draft encode)",
    )
    a = ap.parse_args(argv)
    edl = json.loads(Path(a.edl).read_text(encoding="utf-8"))
    off = set(filter(None, a.off.split(",")))
    width, height, fps = edl["width"], edl["height"], edl["fps"]
    nframes = round(edl["total"] * fps)
    video_args = list(media_encode.PROFILES["demo-video"]["video"])
    if a.preset:
        video_args[video_args.index("-preset") + 1] = a.preset
    out = Path(a.out)
    video_only = out.with_suffix(".video.mp4")
    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg is None:
        raise SystemExit("ffmpeg not found on PATH")
    cmd = [
        ffmpeg,
        "-hide_banner",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        f"{width}x{height}",
        "-r",
        str(fps),
        "-i",
        "-",
        *video_args,
        str(video_only),
    ]
    proc = subprocess.Popen(  # noqa: S603  # resolved ffmpeg binary with demo-video encode profile
        cmd, stdin=subprocess.PIPE
    )
    logs = []
    with Pool(a.jobs, initializer=_init, initargs=(edl, off)) as pool:
        for buf, log in draw_in_windows(pool, nframes, a.jobs):
            proc.stdin.write(buf)
            logs.append(log)
    proc.stdin.close()
    if proc.wait():
        raise SystemExit("ffmpeg video encode failed")
    clips = (
        edl.get("audio", [])
        if edl["layers"].get("narration") and "narration" not in off
        else []
    )
    if clips:
        media_encode.mix(video_only, clips, out, nframes / fps)
        video_only.unlink()
    else:
        video_only.replace(out)
    out.with_suffix(".render.json").write_text(json.dumps({"fps": fps, "frames": logs}))
    print(
        f"{out}: {nframes} frames, {nframes / fps:.2f}s, narration clips={len(clips)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
