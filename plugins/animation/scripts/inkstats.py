#!/usr/bin/env python3
"""Style statistics of an ink film, computed the same way for a source clip and for any render.

usage: inkstats.py <film> [--fps N] [--cuts T,T,..|shots.json | --seg S] [--region X,Y,W,H] [--t T0-T1] [--json OUT]
                   [--rows OUT] [--pack PACK]
  <film>    a video, a render.py frame folder (fNNNN.png, played at --fps, else its render.json fps, else BASE_FPS), or a
            rotoscope work dir
            (src/dNNN.png timed by d/index.json; the last drawing holds until that index's duration)
  --cuts    shot boundaries in seconds, or a produce shots.json whose shot t0 values are those boundaries.
            Each shot is a column of the table. Without it, columns are --seg seconds
            long (default 3.35). Columns are for reading only: the check judges the whole film.
  --region  measure only this box of every frame (a prop, a dark field); --t keeps only frames with T0 <= t < T1
  --json    write the summary: per statistic p10/p50/p90 over drawings, the timing values, and per column medians
  --rows    write the per-drawing rows (for analysis; a style pack never holds them)
  --pack    a style pack directory or its style.json. Each statistic in the pack's `check` must have its film value
            (the median over drawings, or a timing value such as per_second) inside the pack's band, and the ink and
            paper colors must sit within the palette tolerance. A statistic the film leaves undefined (flat with no
            dark drawings, boil with no held pairs, grain with no ink interior) is n/a: neither pass nor fail, and
            left out of the distance. Prints each row with its distance to source and exits 1 if any row fails.
            The pack's `measured_only` statistics (subject-sensitive) print beside the source value, unjudged.
            Distance of a row: |film - source| / |band edge - source| on the film's side of the source value, so 0 is
            the source and 1 is the band edge on either side; a row fails above 1. The film's distance is the mean
            over the rows it defines, and ranks films that all pass.
Frames that repeat a drawing (decode.is_repeat) are dropped, so a 24 fps
capture and a variable-rate source both reduce to distinct drawings with their hold times.
A work dir's last drawing holds until d/index.json duration (its t1), not one frame after its start.

Per drawing (gray = RGB2GRAY; ink and paper = the gray histogram modes below and above 128; T = their midpoint):
  ink       fraction of the frame darker than T
  soft      mid-gray pixels (between ink + 16 and paper - 16) per ink edge pixel: the edge ramp width in px
  w10 w50 w90   ink stroke width percentiles, px: 2 x the distance transform on its ridge
  pw50      paper width median, px: the same on paper (slivers and gaps between strokes)
  rough     raw contour length / length after approxPolyDP(4 px) - 1, contours over 50 px: edge wobble
            plus the share of small marks (nicks, dashes, specks), each rough by construction under a 4 px fit
  straight  share of contour length in straight runs of 30 px or more (approxPolyDP 1.5 px): ruled lines
  straight_border straight_caption   the same over the contour segments whose midpoint lies in that content class,
            leaving out segments that run along the frame edge; None under 200 px of such contour
  specks    ink islands of 2-200 px per megapixel      gaps  paper islands of 2-200 px per megapixel
  holes     paper share of the ink after a 7 px closing: streaks and gouges inside masses
  ink_sd paper_sd   gray standard deviation inside eroded ink and paper: dry brush and paper grain
  field_sd  the same inside the largest connected ink area (the dark field), eroded; 0 when it has no core
  flat      dark drawings only (ink >= 0.5): share of mostly-ink 32 px blocks that lie fully inside eroded ink
            with gray sd under 2: the balance of flat black to textured ink
  grain     inside the ink interior (ink eroded 5 px), sd of the 5x5 box-mean gray over sd of the gray: near 1 for
            texture in patches wider than 5 px, near 0.2 for pixel noise, lower for 1-2 px stripes. On a near-flat
            black a few stray pixels and codec residue set it, not visible texture
  period    inside the eroded ink, over spatial frequencies at pitches of 3-24 px, the largest ratio of a bin's
            power to the mean power of all bins at the same frequency (every direction), divided by ln(eroded ink
            pixels): large for a texture at one fixed pitch and direction (ruled stripes, combed dry brush), near
            the noise level for irregular texture and for smooth tone drift, whose power falls with frequency
            alike in every direction. The largest of many such ratios grows as the log of the ink area; the
            division takes the area out
  sliver    median area / width^2 of the paper islands inside the ink (carved slivers and gouges, 6-20000 px, not
            touching the frame edge; width = 2 x the largest distance to ink): long thin lines high, chunky cuts low
  sliver_border sliver_caption   the same over the islands whose centroid lies in that content class; None under 3
Content classes, from the ink mask alone, so a source and any film get them the same way:
  border    the ring within BORDER (3%) of the short side of the frame edge, for every border row: the hand-drawn
            frame stroke with the paper margin outside it. On the woodcut source the stroke starts 9 px in (p95
            10) and is 19 px wide (median), so it ends by 29 px = 3% of the 982 px short side. A drawing has the
            class when the ring is PRESENT (10%) or more ink
  (the caption box grows by CAPTION (1.3% of the short side) for every caption row: its hand-drawn outline. On the
            woodcut source the outline starts at the paper edge and is 13 px wide (median over 231 box sides with an
            outer edge), 1.3% of the 982 px short side)
  caption   a caption panel: a paper rectangle (after a 5 px closing of the ink) in the top quarter of the frame, not
            touching its edge, 0.2-6% of the frame, at least 1.5x as wide as tall, filling 80% of its rotated box
            and holding ink (lettering), outside the border ring
  interior  everything else: the subject. straight and sliver there and over the whole frame follow what is drawn
  ink_rgb paper_rgb median colors of the ink and paper cores
Per pair of consecutive drawings:
  boil      over the border and caption classes of both drawings (the anchor), on pairs whose anchor ink share
            changes under 1 point and that have 500 or more anchor edge pixels: ink/paper disagreement there per
            anchor edge pixel, the mean edge displacement in px of the frame and caption between two drawings. The
            anchor holds still in every film of the style, so boil does not depend on what the subject does
  held      share of pairs boil is measured on
Per drawing duration: hold in frames at the base rate (on 1s, 2s, 3s, 4+), drawings per second, and offstep: the
share of consecutive drawing pairs whose two holds do not add up to twice the most common hold. It is 0 for a film
strictly on 3s. Re-timing onto the base-rate grid that moves one drawing a frame early (a 2 then a 4 on 3s) is a
pair whose holds add to twice the mode, so it counts as on step, but a lone 2 or 4 between 3s puts both of its
pairs off step. The base rate is the pack's knobs.frame_rate.base_fps with --pack, else the film's fps.
With --pack, a film whose frame size differs from the pack's measured_from.size prints a warning (the statistics are
in pixels). A drawing whose ink or paper mode holds under WEAK_PEAK of the frame is counted in a printed note: every
statistic assumes two flat tones.
"""

import argparse
import functools
import itertools
import json
import sys
from pathlib import Path
from typing import Any

import cv2
import decode
import numpy as np
import workdir

SEG = 3.35
BASE_FPS = 24
STATS = (
    "ink",
    "soft",
    "w10",
    "w50",
    "w90",
    "pw50",
    "rough",
    "straight",
    "straight_border",
    "straight_caption",
    "specks",
    "gaps",
    "holes",
    "ink_sd",
    "paper_sd",
    "field_sd",
    "flat",
    "grain",
    "period",
    "sliver",
    "sliver_border",
    "sliver_caption",
    "boil",
)
FLAT_B, FLAT_SD = 32, 2
BORDER = 0.03
PRESENT = 0.1
CAPTION = 0.013
CLASSES = ("border", "caption")
WEAK_PEAK = 0.005


def film_end(film, last_t, fps):
    """When the last drawing's hold ends: a video's stream end, a work dir's last t1, else one frame after last_t."""
    if isinstance(film, (str, Path)):
        film = Path(film)
        if film.is_file():
            return decode.end(film)
        ix_path = workdir.index(film)
        if ix_path.is_file():
            ix = json.loads(ix_path.read_text(encoding="utf-8"))
            ds = ix.get("drawings") or []
            if ds and len(ds[-1]) > 2:
                return ds[-1][2]
            if "duration" in ix:
                return ix["duration"]
    return last_t + 1 / fps


def drawings(film, fps, region=None, window=None):
    """Yield (rgb, t0) for each distinct drawing (cropped to region, inside window), and finally (None, end time)."""
    prev, t = None, 0.0
    t0, t1 = window or (-1e9, 1e9)
    for rgb, t in decode.frames(film, fps):
        if t < t0:
            continue
        if t >= t1:
            t = t1
            break
        if region:
            x, y, w, h = region
            if (
                x < 0
                or y < 0
                or w < 1
                or h < 1
                or x + w > rgb.shape[1]
                or y + h > rgb.shape[0]
            ):
                sys.exit(
                    f"inkstats: --region {x},{y},{w},{h} is not inside the {rgb.shape[1]}x{rgb.shape[0]} frame"
                )
            rgb = rgb[y : y + h, x : x + w]
        if decode.is_repeat(prev, rgb):
            continue
        prev = rgb.astype(np.int16)
        yield rgb, t
    else:
        t = min(film_end(film, t, fps), t1)
    yield None, t


def ridge_widths(mask):
    m = cv2.copyMakeBorder(
        mask.astype(np.uint8), 1, 1, 1, 1, cv2.BORDER_CONSTANT, value=0
    )
    dt = cv2.distanceTransform(m, cv2.DIST_L2, 5)[1:-1, 1:-1]
    r = (dt >= 1) & (dt >= cv2.dilate(dt, np.ones((3, 3), np.uint8)) - 1e-3)
    return 2 * dt[r]


def islands(st: Any, size: int) -> float:
    """Components of 2-200 px per megapixel, from the connectedComponentsWithStats rows of a size px mask."""
    a = st[1:, 4]
    return int(((a >= 2) & (a <= 200)).sum()) * 1e6 / size


def captions(ink):
    """Caption panel boxes (x0, y0, x1, y1): see the caption class above."""
    height, width = ink.shape
    paper = 1 - cv2.morphologyEx(
        ink.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)
    )
    cs, hier = cv2.findContours(paper, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
    out = []
    for c, (_, _, child, parent) in zip(cs, hier[0] if cs else [], strict=True):
        x, y, w, h = cv2.boundingRect(c)
        a = cv2.contourArea(c)
        if (
            parent == -1
            and child != -1
            and 0.002 * height * width <= a <= 0.06 * height * width
            and x > 0
            and y > 0
            and x + w < width
            and y + h <= height / 4
            and w >= 1.5 * h
            and a >= 0.8 * np.prod(cv2.minAreaRect(c)[1])
        ):
            out.append((x, y, x + w, y + h))
    return out


def classes(ink, boxes):
    """Content class per pixel: 0 border (the BORDER ring), 1 caption (each box grown by CAPTION),
    2 interior."""
    height, width = ink.shape
    e, p = round(BORDER * min(height, width)), round(CAPTION * min(height, width))
    lab = np.full((height, width), 2, np.uint8)
    for x0, y0, x1, y1 in boxes:
        lab[max(0, y0 - p) : y1 + p, max(0, x0 - p) : x1 + p] = 1
    lab[:e], lab[height - e :], lab[:, :e], lab[:, width - e :] = 0, 0, 0, 0
    return lab


def at(lab, xy):
    """Class of each (x, y) point."""
    xy = np.clip(np.round(xy).astype(int), 0, [lab.shape[1] - 1, lab.shape[0] - 1])
    return lab[xy[:, 1], xy[:, 0]]


def contour_stats(ink, lab):
    """(rough, straight, {class: straight share}) over contours of 50 px or more."""
    cs, _ = cv2.findContours(ink.astype(np.uint8), cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE)
    height, width = ink.shape
    raw = smooth = total = straight = 0.0
    segs = [np.zeros((0, 2))]
    for c in cs:
        length = cv2.arcLength(c, True)
        if length < 50:
            continue
        raw += length
        smooth += cv2.arcLength(cv2.approxPolyDP(c, 4, True), True)
        p = cv2.approxPolyDP(c, 1.5, True)[:, 0].astype(float)
        q = np.roll(p, -1, 0)
        seg = np.hypot(*(q - p).T)
        total += seg.sum()
        straight += seg[seg >= 30].sum()
        frame = (
            ((p <= 0) & (q <= 0)).any(1)
            | ((p[:, 0] >= width - 1) & (q[:, 0] >= width - 1))
            | ((p[:, 1] >= height - 1) & (q[:, 1] >= height - 1))
        )
        segs.append(np.c_[at(lab, (p + q) / 2), seg][~frame])
    segs = np.vstack(segs)
    per = {}
    for k, n in enumerate(CLASSES):
        s = segs[segs[:, 0] == k, 1]
        per[n] = float(s[s >= 30].sum() / s.sum()) if s.sum() >= 200 else None
    return (raw / smooth - 1, straight / total, per) if total else (None, None, per)


@functools.lru_cache(maxsize=1)
def spectrum(h: int, w: int) -> tuple[Any, Any, Any]:
    """(ring index per rfft2 bin, bins per ring, the 3-24 px pitch mask) of an h x w frame."""
    f = np.hypot(np.fft.rfftfreq(w)[None, :], np.fft.fftfreq(h)[:, None])
    ring = np.round(f * max(h, w)).astype(int)
    return (
        ring,
        np.maximum(np.bincount(ring.ravel()), 1),
        (f > 1 / 24) & (f < 0.35),
    )


def texture(g, ink):
    """(grain, period) of the gray inside the ink; None where the interior is too small to say."""
    gf = g.astype(np.float32)
    inner = cv2.erode(ink, np.ones((11, 11), np.uint8)).astype(bool)
    s = gf[inner].std() if inner.sum() >= 1000 else 0
    grain = float(cv2.blur(gf, (5, 5))[inner].std() / s) if s > 0 else None
    core = cv2.erode(ink, np.ones((7, 7), np.uint8)).astype(bool)
    if core.sum() < 5000:
        return grain, None
    p = np.abs(np.fft.rfft2(np.where(core, gf - gf[core].mean(), 0))) ** 2
    ring, bins, band = spectrum(*g.shape)
    level = (np.bincount(ring.ravel(), p.ravel()) / bins)[ring]
    ok = band & (level > 0)
    return grain, float(
        (p[ok] / level[ok]).max() / np.log(core.sum())
    ) if ok.any() else None


def sliver(paper, comps, cls):
    """Median shape of the carved paper inside the ink: area / width^2 of each paper island that does not touch the
    frame edge (6 to 20000 px; width = 2 x its largest distance to ink). Long thin gouge lines score high, chunky
    cuts low; None with no such island. Returns it and {class: the median over the islands centered in that class,
    None under 3}. paper is the uint8 paper mask, comps its 4-connected components with stats."""
    n, lab, st, cen = comps
    x, y, w, h, a = st[1:].T
    keep = (
        (x > 0)
        & (y > 0)
        & (x + w < paper.shape[1])
        & (y + h < paper.shape[0])
        & (a >= 6)
        & (a <= 20000)
    )
    if not keep.any():
        return None, dict.fromkeys(CLASSES)
    width = np.zeros(n)
    np.maximum.at(
        width, lab.ravel(), cv2.distanceTransform(paper, cv2.DIST_L2, 5).ravel()
    )
    i = np.nonzero(keep)[0] + 1
    v, k = a[i - 1] / np.maximum(2 * width[i], 1) ** 2, at(cls, cen[i])
    return float(np.median(v)), {
        c: float(np.median(v[k == j])) if (k == j).sum() >= 3 else None
        for j, c in enumerate(CLASSES)
    }


def cores(ink: Any) -> tuple[Any, Any]:
    """The ink and paper masks, each eroded 2 px."""
    k5 = np.ones((5, 5), np.uint8)
    return (
        cv2.erode(ink.astype(np.uint8), k5).astype(bool),
        cv2.erode((~ink).astype(np.uint8), k5).astype(bool),
    )


def median_rgb(rgb: Any, m: Any) -> list[int] | None:
    return [int(c) for c in np.median(rgb[m], 0)] if m.any() else None


def core_colors(rgb: Any) -> dict[str, list[int] | None]:
    """one()'s ink_rgb and paper_rgb alone."""
    g = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    core_i, core_p = cores(g < decode.modes(g)[2])
    return {"ink_rgb": median_rgb(rgb, core_i), "paper_rgb": median_rgb(rgb, core_p)}


def one(rgb):
    g = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    ink_g, paper_g, threshold, ink_peak, paper_peak = decode.mode_peaks(g)
    ink = g < threshold
    edge = int((ink[:, 1:] != ink[:, :-1]).sum() + (ink[1:] != ink[:-1]).sum())
    mid = int(((g > ink_g + decode.MID) & (g < paper_g - decode.MID)).sum())
    w, pw = ridge_widths(ink), ridge_widths(~ink)
    boxes = captions(ink)
    cls = classes(ink, boxes)
    rough, straight, straight_c = contour_stats(ink, cls)
    paper = (~ink).astype(np.uint8)
    comps = cv2.connectedComponentsWithStats(paper, connectivity=4)
    sliver_all, sliver_c = sliver(paper, comps, cls)
    grain, period = texture(g, ink.astype(np.uint8))
    closed = cv2.morphologyEx(
        ink.astype(np.uint8),
        cv2.MORPH_CLOSE,
        cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)),
    ).astype(bool)
    core_i, core_p = cores(ink)
    flat = None
    if ink.mean() >= 0.5:
        height, width = (
            (g.shape[0] // FLAT_B) * FLAT_B,
            (g.shape[1] // FLAT_B) * FLAT_B,
        )

        def blocks(a):
            return a[:height, :width].reshape(
                height // FLAT_B, FLAT_B, width // FLAT_B, FLAT_B
            )

        inkb = blocks(ink).mean((1, 3)) > 0.5
        flat = float(
            (
                blocks(core_i).all((1, 3))
                & (blocks(g.astype(np.float32)).std((1, 3)) < FLAT_SD)
            ).sum()
            / max(inkb.sum(), 1)
        )
    n, lab, st, _ = cv2.connectedComponentsWithStats(
        ink.astype(np.uint8), connectivity=8
    )
    field = core_i & (lab == 1 + int(np.argmax(st[1:, 4]))) if n > 1 else core_i

    def pct(v, q):
        return float(np.percentile(v, q)) if len(v) else None

    def sd(m):
        return float(g[m].std()) if m.any() else None

    return dict(
        ink=float(ink.mean()),
        soft=mid / edge if edge else None,
        w10=pct(w, 10),
        w50=pct(w, 50),
        w90=pct(w, 90),
        pw50=pct(pw, 50),
        rough=rough,
        straight=straight,
        specks=islands(st, ink.size),
        gaps=islands(comps[2], ink.size),
        holes=float((closed & ~ink).sum() / closed.sum()) if closed.any() else None,
        ink_sd=sd(core_i),
        paper_sd=sd(core_p),
        field_sd=sd(field),
        flat=flat,
        grain=grain,
        period=period,
        sliver=sliver_all,
        **{f"straight_{c}": v for c, v in straight_c.items()},
        **{f"sliver_{c}": v for c, v in sliver_c.items()},
        ink_rgb=median_rgb(rgb, core_i),
        paper_rgb=median_rgb(rgb, core_p),
        edge=edge,
        T=threshold,
        mask=ink,
        anchor=cls < 2,
        has_border=bool(ink[cls == 0].mean() >= PRESENT),
        has_caption=bool(boxes),
        size=[g.shape[1], g.shape[0]],
        peak=float(min(ink_peak, paper_peak)),
    )


def boil(a, b):
    """Edge displacement over the anchor (border and caption) of consecutive drawings a, b; None when the anchor
    changes or has too few edges to say."""
    m = a["anchor"] | b["anchor"]

    def edges(ink):
        return int(
            (ink[:, 1:] != ink[:, :-1])[m[:, 1:]].sum()
            + (ink[1:] != ink[:-1])[m[1:]].sum()
        )

    e = max(edges(a["mask"]), edges(b["mask"]))
    if e < 500 or abs(a["mask"][m].mean() - b["mask"][m].mean()) >= 0.01:
        return None
    return float((a["mask"] ^ b["mask"])[m].sum() / e)


def measure(film, fps=BASE_FPS, region=None, window=None):
    """Per-drawing rows: every statistic above plus t (start) and hold (s). film is a path or an iterable of
    (rgb, t) frames."""
    rows, prev = [], None
    for rgb, t in drawings(film, fps, region, window):
        if rows:
            rows[-1]["hold"] = t - rows[-1]["t"]
        if rgb is None:
            break
        r = one(rgb)
        r["t"] = t
        r["boil"] = boil(prev, r) if prev else None
        prev = r
        rows.append({k: v for k, v in r.items() if k not in ("mask", "anchor")})
    if not rows:
        sys.exit(
            f"inkstats: no drawings in {film}"
            + (f" between {window[0]} and {window[1]} s" if window else "")
        )
    return rows


def duration(rows: Any) -> float:
    return rows[-1]["t"] + rows[-1]["hold"] - rows[0]["t"]


def edges(rows, cuts=None, seg=SEG):
    """Segment boundaries in film seconds: the given cuts, else every seg seconds."""
    t0, t1 = rows[0]["t"], rows[-1]["t"] + rows[-1]["hold"]
    inner = (
        [c for c in cuts if t0 < c < t1]
        if cuts
        else list(np.arange(t0 + seg, t1 - 1e-6, seg))
    )
    return [t0, *inner, t1]


def segment(rows, e):
    """Rows split at boundaries e."""
    return [[r for r in rows if a <= r["t"] < b] for a, b in itertools.pairwise(e)]


def median(rows, s):
    v = [r[s] for r in rows if r[s] is not None]
    return round(float(np.median(v)), 4) if v else None


def hold_frames(rows, base_fps=BASE_FPS):
    """Each drawing's hold in frames at the base rate (a style pack's knobs.frame_rate.base_fps)."""
    return np.array([max(1, round(r["hold"] * base_fps)) for r in rows])


def offstep(rows, base_fps=BASE_FPS):
    """Share of consecutive drawing pairs whose holds do not add up to twice the most common hold."""
    f = hold_frames(rows, base_fps)
    return (
        round(float((f[:-1] + f[1:] != 2 * np.bincount(f).argmax()).mean()), 4)
        if len(f) > 1
        else None
    )


def summary(rows, cuts=None, seg=SEG, base_fps=BASE_FPS):
    def pcts(v):
        v = [x for x in v if x is not None]
        return (
            dict(
                zip(
                    ("p10", "p50", "p90"),
                    (round(float(np.percentile(v, q)), 4) for q in (10, 50, 90)),
                    strict=True,
                )
            )
            if v
            else None
        )

    dur = duration(rows)
    f = hold_frames(rows, base_fps)
    e = edges(rows, cuts, seg)
    return dict(
        drawings=len(rows),
        duration=round(dur, 3),
        per_second=round(len(rows) / dur, 3),
        holds={f"on{n}s": round(float((f == n).mean()), 3) for n in (1, 2, 3)}
        | {"on4s+": round(float((f >= 4).mean()), 3)},
        offstep=offstep(rows, base_fps),
        held=round(float(np.mean([r["boil"] is not None for r in rows[1:]])), 3)
        if len(rows) > 1
        else 0,
        stats={s: pcts([r[s] for r in rows]) for s in STATS},
        **{
            k: (
                [int(c) for c in np.median(v, 0)]
                if (v := [r[k] for r in rows if r[k]])
                else None
            )
            for k in ("ink_rgb", "paper_rgb")
        },
        T=float(np.median([r["T"] for r in rows])),
        present={
            c: round(float(np.mean([r[f"has_{c}"] for r in rows])), 3) for c in CLASSES
        },
        segments=[
            dict(
                t0=round(a, 3),
                t1=round(b, 3),
                n=len(sr),
                per_second=round(len(sr) / (b - a), 3),
                **{s: median(sr, s) for s in STATS},
            )
            for (a, b), sr in zip(itertools.pairwise(e), segment(rows, e), strict=True)
            if sr
        ],
    )


def film_value(m, s):
    return m[s] if s in m else m["stats"][s]["p50"] if m["stats"].get(s) else None


def distance(v, ref, lo, hi):
    """|v - ref| over |band edge - ref| on v's side of ref: 0 at the source value, 1 at either band edge."""
    if v is None:
        return None
    side = hi - ref if v >= ref else ref - lo
    return abs(v - ref) / side if side > 0 else 0.0 if v == ref else float("inf")


def check(m, pack):
    """Rows (name, value, band, distance): each `check` statistic's film value against its band and the source value
    `ref`, then the largest ink or paper RGB channel difference from the palette (distance = difference / tolerance).
    A row passes at distance <= 1; distance None (n/a) is a statistic the film leaves undefined. A content-class row
    the film leaves undefined although it has that class (boil: border or caption) fails at distance inf: the class
    is there but shows none of what the source's does."""
    out = []
    for s in pack["check"]:
        lo, hi = pack["bands"][s]
        v = film_value(m, s)
        d = distance(v, pack["ref"][s], lo, hi)
        cs = CLASSES if s == "boil" else [c for c in CLASSES if s.endswith("_" + c)]
        if v is None and any(m.get("present", {}).get(c) for c in cs):
            d = float("inf")
        out.append((s, v, (lo, hi), d))
    for s in ("ink_rgb", "paper_rgb"):
        want, tol = pack["palette"][s[:-4]].lstrip("#"), pack["palette"]["tolerance"]
        v = (
            max(abs(c - int(want[2 * i : 2 * i + 2], 16)) for i, c in enumerate(m[s]))
            if m[s]
            else None
        )
        out.append((s, v, (0, tol), distance(v, 0, 0, tol)))
    return out


def load_pack(p):
    p = Path(p)
    target = p / "style.json" if p.is_dir() else p
    return json.loads(target.read_text(encoding="utf-8"))


def nums(s, n=None):
    v = [float(x) for x in s.replace("-", ",").split(",")] if s else None
    if v and n and len(v) != n:
        sys.exit(f"inkstats: expected {n} numbers, got {s!r}")
    return v


def parse_cuts(s):
    """Shot boundaries: a comma list of seconds, or a produce shots.json (each shot's t0)."""
    if not s:
        return None
    path = Path(s)
    if path.is_file():
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            return [float(shot["t0"]) for shot in data["shots"]]
        except (OSError, json.JSONDecodeError, KeyError, TypeError, ValueError):
            sys.exit(f"inkstats: {s} is not a shots.json with numeric t0 values")
    return nums(s)


def na(v: float | None, spec: str) -> str:
    return "n/a" if v is None else format(v, spec)


def report(m, pack, name, size=None):
    """Print the check table; return the margin: the largest row distance minus 1, so a film passes at margin <= 0. size, the film's [w, h], warns when it differs from the pack's measured_from.size:
    every statistic is in pixels, so a film at another size is judged partly on scale."""
    out = check(m, pack)
    want = pack.get("measured_from", {}).get("size")
    if size and want and list(size) != list(want):
        print(
            f"\nwarning: the film is {size[0]}x{size[1]}, the pack was measured at {want[0]}x{want[1]}; its pixel "
            f"statistics shift with scale, so a row can pass or fail on size alone"
        )
    print(
        f"\ncheck against {name}\n\n| check | film | band | distance | pass |\n|---|---|---|---|---|"
    )
    for s, v, (lo, hi), d in out:
        print(
            f"| {s} | {na(v, '.4g')} | {lo:.4g}-{hi:.4g} | "
            f"{na(d, '.2f')} | {'n/a' if d is None else 'yes' if d <= 1 else 'NO'} |"
        )
    for s in pack.get("measured_only", []):
        v = film_value(m, s)
        print(
            f"| {s} | {na(v, '.4g')} | source {pack['ref'][s]:.4g} | - | measured only |"
        )
    ds = [r[3] for r in out if r[3] is not None]
    stat_ds = [r[3] for r in out[: len(pack["check"])] if r[3] is not None]
    dist = float(np.mean(stat_ds)) if stat_ds else None
    margin = max(ds) - 1 if ds else None
    print(
        f"{sum(d <= 1 for d in ds)}/{len(ds)} pass, {len(out) - len(ds)} n/a; distance to source "
        f"{na(dist, '.3f')} over {len(stat_ds)}/{len(pack['check'])} statistics; "
        f"margin {na(margin, '+.2f')}"
    )
    return margin


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("film")
    ap.add_argument("--fps", type=float)
    ap.add_argument("--seg", type=float, default=SEG)
    ap.add_argument("--cuts")
    ap.add_argument("--region")
    ap.add_argument("--t")
    ap.add_argument("--json", type=Path)
    ap.add_argument("--rows", type=Path)
    ap.add_argument("--pack", type=Path)
    a = ap.parse_args(argv)
    pack = load_pack(a.pack) if a.pack else None
    region = [int(v) for v in nums(a.region, 4)] if a.region else None
    meta = Path(a.film) / "render.json"
    fps = (
        a.fps
        or (
            json.loads(meta.read_text(encoding="utf-8"))["fps"]
            if meta.is_file()
            else None
        )
        or BASE_FPS
    )
    rows = measure(a.film, fps, region, nums(a.t, 2))
    base = pack["knobs"]["frame_rate"]["base_fps"] if pack else fps
    m = summary(rows, parse_cuts(a.cuts), a.seg, base)
    if a.json:
        a.json.write_text(json.dumps(m, indent=1) + "\n", encoding="utf-8")
    if a.rows:
        a.rows.write_text(json.dumps(rows) + "\n", encoding="utf-8")
    print(
        f"{a.film}{f' region {region}' if region else ''}: {m['drawings']} drawings, {m['duration']} s, "
        f"{m['per_second']}/s, holds {m['holds']}, offstep {m['offstep']}, held pairs {m['held']}"
    )
    print(
        "| stat | p10 | p50 | p90 | "
        + " | ".join(f"{g['t0']:g}-{g['t1']:g} s" for g in m["segments"])
        + " |"
    )
    print("|---|---|---|---|" + "---|" * len(m["segments"]))
    for s, v in m["stats"].items():
        print(
            f"| {s} | "
            + (
                " | ".join(f"{v[q]:.4g}" for q in ("p10", "p50", "p90"))
                if v
                else "- | - | -"
            )
            + " | "
            + " | ".join("-" if g[s] is None else f"{g[s]:.4g}" for g in m["segments"])
            + " |"
        )
    weak = sum(r["peak"] < WEAK_PEAK for r in rows)
    if weak:
        print(
            f"note: {weak}/{len(rows)} drawings have a weak ink or paper mode (under {WEAK_PEAK:.1%} of the frame at "
            f"the modal gray); every statistic assumes two flat tones, so these may be measured wrong"
        )
    if not pack:
        return 0
    margin = report(m, pack, a.pack, None if region else rows[0]["size"])
    return 1 if margin is None or margin > 0 else 0


if __name__ == "__main__":
    sys.exit(main())
