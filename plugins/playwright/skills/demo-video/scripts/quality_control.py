"""Frame-level quality control for a rendered demo: decodes the MP4 and measures every acceptance rule from the
rendered frames. The camera rect of each frame is estimated by registering the frame against the
capture it samples (normalized cross-correlation over scale and position), never read from the EDL,
so a producer's own numbers cannot pass a video the frames contradict.

Checks (thresholds: defaults.json "quality_control" and "motion", overridable with --config):
  capture-match   every page frame matches its capture at some zoom (registration is trustworthy)
  zoom-share      share of runtime (title excluded) at >= zoom_threshold, at least zoom_share_min
  edge-clip       a settled zoomed frame cuts no text: every frame edge that is not the page
                  boundary lies in a gutter of the capture under it
  target-headroom each click target is in shot with safe-margin headroom at its click
  caption-anchor  captions sit only at the primary anchor or the one fixed fallback
  stillness       no still stretch (caption band masked) longer than still_max plus one frame, plus the
                  reading time of the outcome in a hold that shows one (the EDL hold's 'read')
  motion          every camera move within the zoom/pan speed and acceleration caps
  nav-cuts        each page cut is taken with the camera still; one that changes the URL (the EDL's
                  nav_cuts say where) at 1.0x, an in-page state cut at 1.0x or with clean edges
  crossfade       no frame is a blend of the frames around a page change
  blank           no white, black or flat frame after the title
  stepped-frames  a step recorded frame by frame plays its captures 1/fps apart, none twice while the
                  animation moves on (reported only when the capture has such a step)
Camera-dependent checks report SKIP when the EDL's camera layer is off (the plain style, or the camera
toggle off).

usage: quality_control.py EDL.json VIDEO.mp4 OUT_DIR [--config FILE]
exit: 0 every check passed, 1 a check failed, 2 the inputs could not be read
Writes OUT_DIR/quality-control.json, sheet-key-moments.png (page cuts, zoom peaks, longest still) and, for each
failing check, sheet-fail-<check>.png with up to six frames it failed on, for the independent reviewer.
"""

import argparse
import json
import math
import subprocess
import sys
from functools import lru_cache
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageOps

from frame_seek import check_frame, seek_time
from stepped_frames import uneven_frames
from demo_common import (
    SMOOTH_10_90,
    SMOOTH_PEAK_A,
    SMOOTH_PEAK_V,
    Ink,
    anchor_box,
    edge_ink,
    font,
    load_config,
    page_change,
)

AW, AH = 240, 135
SW, SH = 480, 270


def decode(video, w, h):
    raw = subprocess.run(
        [
            "ffmpeg",
            "-v",
            "error",
            "-i",
            str(video),
            "-vf",
            f"scale={w}:{h}:flags=area",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "gray",
            "-",
        ],
        capture_output=True,
        check=True,
    ).stdout
    return np.frombuffer(raw, np.uint8).reshape(-1, h, w).astype(np.float32)


def grab_rgb(video: str | Path, fi: int, fps: int, w: int, h: int) -> bytes:
    """Frame fi of video as rgb24 bytes, for a contact-sheet tile."""
    raw = subprocess.run(
        [
            "ffmpeg",
            "-v",
            "error",
            "-ss",
            seek_time(fi, fps),
            "-i",
            str(video),
            "-frames:v",
            "1",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-",
        ],
        capture_output=True,
        check=True,
    ).stdout
    return check_frame(raw, fi, fps, w, h)


def ncc_valid(img, T):
    """Normalized cross-correlation of template T over every position where it fits inside img."""
    th, tw = T.shape
    ih, iw = img.shape
    T0 = T - T.mean()
    tn = math.sqrt(float((T0**2).sum())) or 1.0
    shape = (ih, iw)
    corr = np.fft.irfft2(
        np.fft.rfft2(img) * np.fft.rfft2(T0[::-1, ::-1], s=shape), s=shape
    )[th - 1 : ih, tw - 1 : iw]
    S1 = np.pad(img.cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    S2 = np.pad((img * img).cumsum(0).cumsum(1), ((1, 0), (1, 0)))

    def box(S):
        return S[th:, tw:] - S[:-th, tw:] - S[th:, :-tw] + S[:-th, :-tw]

    n = th * tw
    var = np.maximum(box(S2) - box(S1) ** 2 / n, 0.05 * tn * tn + 1e-6)
    return corr / (tn * np.sqrt(var))


class Registrar:
    """Finds where a rendered frame sits in its capture. The caption band at the bottom is left out
    of the template (rows >= `rows`): a caption pill is drawn there, not part of the page. `crop` is the part of
    the capture the video shows, in capture px, or None for all of it."""

    def __init__(
        self, W: int, H: int, zmax: float, rows: int, crop: Any = None
    ) -> None:
        self.W, self.H, self.zmax, self.rows = W, H, zmax, rows
        self.full = lru_cache(maxsize=8)(
            lambda p: Image.open(p).crop(crop).convert("L")
        )
        self.scaled = lru_cache(maxsize=256)(self._scaled)

    def _scaled(self, path, zq):
        z = zq / 1000
        return np.asarray(
            self.full(path).resize((round(AW * z), round(AH * z)), Image.BOX),
            np.float32,
        )

    def score(self, frame, path, z):
        img = self.scaled(path, int(round(z * 1000)))
        if img.shape[0] < AH or img.shape[1] < AW:
            return -1.0, (0, 0)
        r = ncc_valid(img[: img.shape[0] - (AH - self.rows)], frame[: self.rows])
        k = np.unravel_index(int(r.argmax()), r.shape)
        return float(r[k]), (int(k[1]), int(k[0]))

    def estimate(self, frame, path, hint=None):
        """(zoom, rect in CSS px, score) for a frame showing part of the capture at `path`."""

        def scan(zs):
            return [(float(z),) + self.score(frame, path, z) for z in zs]

        res = []
        if hint:
            res = scan(np.arange(max(1.0, hint - 0.03), hint + 0.0301, 0.01))
        if not res or max(r[1] for r in res) < 0.7:
            res = scan(np.arange(1.0, self.zmax + 0.15, 0.04))
            zb = max(res, key=lambda r: r[1])[0]
            res = scan(np.arange(max(1.0, zb - 0.04), zb + 0.0401, 0.01))
        res.sort()
        j = max(range(len(res)), key=lambda i: res[i][1])
        z, s, (px, py) = res[j]
        if 0 < j < len(res) - 1:
            a, b, c = res[j - 1][1], s, res[j + 1][1]
            den = a - 2 * b + c
            if den < 0:
                z += 0.5 * (a - c) / den * (res[j + 1][0] - res[j][0])
        k = self.W / AW
        w = self.W / z
        return z, [px / res[j][0] * k, py / res[j][0] * k, w, self.H / z], s


def sheet(frames_rgb, items, path):
    cols, tw, th = 3, 640, 360
    rows = max(1, (len(items) + cols - 1) // cols)
    img = Image.new("RGB", (cols * tw, rows * (th + 30)), (255, 255, 255))
    d = ImageDraw.Draw(img)
    f = font(18)
    for n, (fi, label) in enumerate(items):
        x, y = (n % cols) * tw, (n // cols) * (th + 30)
        img.paste(
            ImageOps.contain(frames_rgb(fi), (tw, th), Image.LANCZOS), (x, y + 30)
        )
        d.text((x + 6, y + 5), label, font=f, fill=(0, 0, 0))
    img.save(path)


def spans(idx, fps):
    """Frame indices -> 't0-t1s' spans for messages."""
    runs = []
    for i in idx:
        if runs and i == runs[-1][1]:
            runs[-1][1] = i + 1
        else:
            runs.append([i, i + 1])
    return [f"{a / fps:.2f}-{b / fps:.2f}s" for a, b in runs]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("edl")
    ap.add_argument("video")
    ap.add_argument("out")
    ap.add_argument("--config")
    a = ap.parse_args(argv)
    try:
        edl = json.loads(Path(a.edl).read_text(encoding="utf-8"))
        log = json.loads(
            Path(a.video).with_suffix(".render.json").read_text(encoding="utf-8")
        )["frames"]
        tl = json.loads((Path(edl["capture"]) / "timeline.json").read_text())
    except (OSError, ValueError, KeyError) as e:
        print(f"quality control: cannot read inputs: {e}", file=sys.stderr)
        return 2
    cfg = load_config(a.config) if a.config else edl.get("config") or load_config()
    Q, MOT, CAM, CAP = (
        cfg["quality_control"],
        cfg["motion"],
        cfg["camera"],
        cfg["captions"],
    )
    out_w, out_h, fps = edl["width"], edl["height"], edl["fps"]
    crop = edl.get("crop")
    W, H = crop[2:] if crop else (tl["width"], tl["height"])
    cap_dir = Path(edl["capture"])
    by_t = {round(f["t"], 4): str(cap_dir / f["file"]) for f in tl["frames"]}
    camera_on = edl["layers"].get("camera", True)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    results, fail_frames = [], {}

    def check(name, status, detail, frames=()):
        """Record a result; `frames` are the output frames a FAIL is seen on, for its contact sheet."""
        results.append({"check": name, "status": status, "detail": detail})
        if status == "FAIL":
            fail_frames[name] = sorted(set(frames))[:6]

    reg_frames = decode(a.video, AW, AH)
    small = decode(a.video, SW, SH)
    n = min(len(reg_frames), len(small), len(log))
    runtime = [
        i
        for i in range(n)
        if log[i]["captures"] and not any(isinstance(s, str) for s in log[i]["src"])
    ]
    if not runtime:
        print("quality control: no page frames found", file=sys.stderr)
        return 2

    band_top = H if crop else H - CAP["margin"] - CAP["pill_h"] - CAP["clear"]
    rows = int(band_top * AH / H)
    dsf = edl.get("dsf", 1)
    shown = crop and [
        round(v * dsf) for v in (crop[0], crop[1], crop[0] + W, crop[1] + H)
    ]
    reg = Registrar(W, H, CAM["zmax"], rows, shown)
    est = {}
    prev = None
    for i in runtime:
        path = by_t.get(round(log[i]["captures"][-1], 4))
        if path is None:
            print(
                f"quality control: frame {i} names a capture not in the timeline",
                file=sys.stderr,
            )
            return 2
        if (
            prev is not None
            and est[prev][3] == path
            and np.abs(reg_frames[i] - reg_frames[prev]).max() < 2
        ):
            est[i] = est[prev]
        else:
            z, rect, s = reg.estimate(
                reg_frames[i], path, est[prev][0] if prev is not None else None
            )
            est[i] = (z, rect, s, path)
        prev = i
    poor = [i for i in runtime if est[i][2] < Q["match_min"]]
    check(
        "capture-match",
        "FAIL" if poor else "PASS",
        f"min NCC {min(est[i][2] for i in runtime):.3f} (floor {Q['match_min']})"
        + (f"; poor at {spans(poor, fps)[:6]}" if poor else ""),
        poor,
    )

    lnz = np.log(np.array([est[i][0] for i in runtime]))
    cx = np.array([est[i][1][0] + est[i][1][2] / 2 for i in runtime])
    cy = np.array([est[i][1][1] + est[i][1][3] / 2 for i in runtime])
    good = np.array([est[i][2] >= Q["match_min"] for i in runtime])
    if good.any() and not good.all():
        at = np.arange(len(runtime))
        lnz, cx, cy = (np.interp(at, at[good], v[good]) for v in (lnz, cx, cy))

    def med5(v):
        p = np.pad(v, 2, mode="edge")
        return np.median(np.stack([p[k : k + len(v)] for k in range(5)]), axis=0)

    lnz, cx, cy = (med5(v) for v in (lnz, cx, cy))
    zf = np.exp(lnz)

    def view(j):
        z = zf[j]
        return [cx[j] - W / z / 2, cy[j] - H / z / 2, W / z, H / z]

    dz = np.abs(np.diff(lnz, prepend=lnz[0]))
    dp = np.hypot(np.diff(cx, prepend=cx[0]), np.diff(cy, prepend=cy[0])) * zf / W
    moving = (dz > 0.002) | (dp > 0.002)
    k = Q["settled_frames"]
    settled = np.array(
        [
            not moving[max(0, j - k // 2) : j + k // 2 + 1].any()
            for j in range(len(runtime))
        ]
    )

    if camera_on:
        zoomed = zf >= Q["zoom_threshold"] - 0.005
        share = float(zoomed.mean())
        check(
            "zoom-share",
            "PASS" if share >= Q["zoom_share_min"] else "FAIL",
            f"{share:.0%} of {len(runtime) / fps:.2f}s runtime at >= {Q['zoom_threshold']}x (min {Q['zoom_share_min']:.0%}); "
            f"{zoomed.sum() / fps:.2f}s zoomed",
            [
                runtime[j]
                for j in np.flatnonzero(~zoomed)[:: max(1, int((~zoomed).sum()) // 6)]
            ],
        )
    else:
        check("zoom-share", "SKIP", "camera layer off")

    masks = edl.get("content_masks", [])

    @lru_cache(maxsize=32)
    def ink_for(path, src_key):
        mb = next(
            (tuple(m["box"]) for m in masks if m["src0"] <= src_key <= m["src1"]), None
        )
        return Ink(path, W, H, CAM["word_gap"], mb)

    clipped = {}
    for j, i in enumerate(runtime):
        if crop or not settled[j] or zf[j] < 1.02:
            continue
        rect = view(j)
        rect[0] = min(max(rect[0], 0.0), W - rect[2])
        rect[1] = min(max(rect[1], 0.0), H - rect[3])
        prec = W / AW / zf[j]
        ink = ink_for(est[i][3], log[i]["captures"][-1])
        least = None
        for d in np.arange(-prec, prec + 1e-6, 1.0):
            e = edge_ink(
                ink,
                [rect[0] + d, rect[1] + d, rect[2], rect[3]],
                Q["edge_band"],
                (W, H),
                2 * prec,
            )
            least = (
                e
                if least is None
                else {k2: min(least.get(k2, v), v) for k2, v in e.items()}
            )
        bad = {
            k2: round(v, 1) for k2, v in (least or {}).items() if v > Q["edge_ink_max"]
        }
        if bad:
            clipped[i] = bad
    if camera_on:
        detail = "no settled zoomed frame cuts text"
        if clipped:
            first = next(iter(clipped))
            detail = f"text cut at {spans(sorted(clipped), fps)[:6]}; first {first / fps:.2f}s edges {clipped[first]}"
        check("edge-clip", "FAIL" if clipped else "PASS", detail, clipped)
    else:
        check("edge-clip", "SKIP", "camera layer off")

    if camera_on:
        bad, bad_at = [], []
        for s in edl.get("steps", []):
            fi = int(round(s["click_out"] * fps))
            j = next((j for j, i in enumerate(runtime) if i >= fi), None)
            if j is None:
                continue
            r = view(j)
            tb, m = s["target_box"], CAM["safe_margin"] / zf[j] / 2
            inside = (
                (tb[0] >= r[0] + m or r[0] < 1)
                and (tb[1] >= r[1] + m or r[1] < 1)
                and (tb[0] + tb[2] <= r[0] + r[2] - m or r[0] + r[2] > W - 1)
                and (tb[1] + tb[3] <= r[1] + r[3] - m or r[1] + r[3] > H - 1)
            )
            if not inside:
                bad.append(f"{s['id']}@{s['click_out']:.2f}s")
                bad_at.append(runtime[j])
        check(
            "target-headroom",
            "FAIL" if bad else "PASS",
            f"targets out of shot or at the frame edge: {bad}"
            if bad
            else "every click target in shot with headroom",
            bad_at,
        )
    else:
        check("target-headroom", "SKIP", "camera layer off")

    if edl["layers"].get("captions"):
        allowed = CAP["anchors"][:2]
        off = [
            c
            for c in edl.get("captions", [])
            if c.get("slot") not in allowed
            or list(c["box"]) != list(anchor_box(c["slot"], c["box"][2], W, H, cfg))
        ]
        bad = [c["text"] for c in off]
        check(
            "caption-anchor",
            "FAIL" if bad else "PASS",
            f"off-anchor captions: {bad}"
            if bad
            else f"primary or fallback only ({allowed})",
            [min(int(sum(c["span"]) / 2 * fps), n - 1) for c in off],
        )
    else:
        check("caption-anchor", "SKIP", "captions layer off")

    band0 = int(band_top * SH / H)
    band1 = int(math.ceil((H - CAP["margin"] + CAP["clear"]) * SH / H))
    sm = small.copy()
    sm[:, band0:band1, :] = 0
    diff = (
        np.abs(sm[1:] - sm[:-1])
        .reshape(len(sm) - 1, SH // 15, 15, SW // 16, 16)
        .mean(axis=(2, 4))
        .max(axis=(1, 2))
    )
    rset = set(runtime)
    stepped = [
        [i for i in runtime if sg["out0"] - 1e-3 <= i / fps < sg["out1"] - 1e-3]
        for sg in edl["segments"]
        if sg.get("kind") == "stepped"
    ]
    in_motion = {i for frames in stepped for i in frames}
    slowed = {e["step"] for e in tl["events"] if e["name"] == "animation"}
    in_motion |= {
        i
        for sg in edl["segments"]
        if sg["step"] in slowed
        and sg.get("kind") in ("open", "modal", "results", "settle")
        for i in runtime
        if sg["out0"] - 1e-3 <= i / fps < sg["out1"] + 1 / fps
    }
    runs, run_start = [], None
    for i in range(1, n):
        if i in rset and (i - 1) in rset and diff[i - 1] < Q["still_block_delta"]:
            run_start = i - 1 if run_start is None else run_start
            last = i
        elif run_start is not None:
            runs.append((run_start, last))
            run_start = None
    if run_start is not None:
        runs.append((run_start, last))
    reads = [
        (sg["out0"], sg["out1"], sg["read"])
        for sg in edl["segments"]
        if sg.get("kind") == "hold" and sg.get("read")
    ]

    def read_in(r):
        a0, a1 = r[0] / fps, (r[1] + 1) / fps
        return max(
            [seconds for start, end, seconds in reads if start < a1 and end > a0]
            or [0.0]
        )

    def span(r):
        return (r[1] - r[0] + 1) / fps

    over = [r for r in runs if span(r) > Q["still_max"] + read_in(r) + 1 / fps]
    worst = (
        max(over, key=lambda r: span(r) - read_in(r))
        if over
        else max(runs, key=span, default=None)
    )
    read = read_in(worst) if worst else 0.0
    still_limit = Q["still_max"] + read + 1 / fps
    check(
        "stillness",
        "FAIL" if over else "PASS",
        f"{'still' if over else 'longest still'} {span(worst) if worst else 0:.3f}s (limit {still_limit:.3f}s: "
        f"still_max {Q['still_max']}s{f' plus {read:.2f}s to read an outcome' if read else ''} plus one frame)"
        + (f" at {worst[0] / fps:.2f}-{(worst[1] + 1) / fps:.2f}s" if worst else ""),
        [worst[0], (worst[0] + worst[1]) // 2, worst[1]] if worst else [],
    )

    tol = 1 + Q["motion_tolerance"]
    moves, j = [], 0
    while j < len(runtime):
        if moving[j]:
            s0 = j
            while j < len(runtime) and (
                moving[j] or (j + 1 < len(runtime) and moving[j + 1])
            ):
                j += 1
            moves.append((max(s0 - 1, 0), min(j, len(runtime) - 1)))
        j += 1
    over, over_at = [], []
    for s0, s1 in moves:
        if runtime[s1] - runtime[s0] != s1 - s0:
            continue
        dl = lnz[s1] - lnz[s0]
        pv = np.hypot(cx - cx[s0], cy - cy[s0])
        dpan = float(pv[s1]) * max(zf[s0], zf[s1]) / W
        for name, delta, prog, lim_v, lim_a in (
            (
                "zoom",
                abs(dl),
                (lnz[s0 : s1 + 1] - lnz[s0]) / dl if abs(dl) > 0.02 else None,
                MOT["max_zoom_rate"],
                MOT["max_zoom_accel"],
            ),
            (
                "pan",
                dpan,
                pv[s0 : s1 + 1] / pv[s1] if dpan > 0.02 else None,
                MOT["max_pan_speed"],
                MOT["max_pan_accel"],
            ),
        ):
            if prog is None:
                continue
            t, mono = np.arange(len(prog)) / fps, np.maximum.accumulate(prog)
            t10, t90 = float(np.interp(0.1, mono, t)), float(np.interp(0.9, mono, t))
            T = max((t90 - t10) / SMOOTH_10_90, 1 / fps)
            v, acc = SMOOTH_PEAK_V * delta / T, SMOOTH_PEAK_A * delta / T**2
            if v > lim_v * tol or acc > lim_a * tol:
                over.append(
                    f"{name} {runtime[s0] / fps:.2f}-{runtime[s1] / fps:.2f}s: {v:.2f}/s (cap {lim_v}), {acc:.2f}/s^2 (cap {lim_a}), T {T:.2f}s"
                )
                over_at += [runtime[s0], runtime[(s0 + s1) // 2]]
    check(
        "motion",
        "FAIL" if over else "PASS",
        over[:6] if over else f"{len(moves)} camera moves within the caps",
        over_at,
    )

    pos = {i: j for j, i in enumerate(runtime)}
    url_frames = {int(round(c * fps)) for c in edl.get("nav_cuts", [])}
    cuts, bad_cuts, bad_cut_at = [], [], []
    for i in runtime[1:]:
        if (i - 1) not in rset or est[i][3] == est[i - 1][3]:
            continue
        url = bool({i - 1, i, i + 1} & url_frames)
        changed = page_change(est[i][3], est[i - 1][3])
        if not url and changed < Q["nav_change_min"]:
            continue
        j = pos[i]
        still = not (moving[max(0, j - 2) : j].any() or moving[j + 1 : j + 3].any())
        if not url and i in in_motion:
            if not still:
                bad_cuts.append(
                    f"camera moves across the animation's change at {i / fps:.2f}s"
                )
                bad_cut_at += [i - 1, i]
            continue
        cuts.append(i)
        url_frames -= {i - 1, i, i + 1}
        at_one = zf[j - 1] <= Q["nav_zoom_max"] and zf[j] <= Q["nav_zoom_max"]
        clean = (i not in clipped) and ((i - 1) not in clipped)
        if not (still and (at_one or (clean and not url))):
            bad_cuts.append(
                f"{'URL' if url else 'state'} cut {i / fps:.2f}s zoom {zf[j - 1]:.2f}->{zf[j]:.2f} still={still}"
            )
            bad_cut_at += [i - 1, i]
    bad_cuts += [
        f"URL cut at {f / fps:.2f}s shows no page change in the frames"
        for f in sorted(url_frames)
    ]
    check(
        "nav-cuts",
        "FAIL" if bad_cuts else "PASS",
        bad_cuts
        or f"{len(cuts)} page cuts, camera still; URL changes at 1.0x, state cuts at 1.0x or with clean edges",
        bad_cut_at + [f for f in url_frames if f < n],
    )

    blends = []
    near_cut = sorted({c + d for c in cuts for d in range(-4, 5)} & rset - in_motion)
    for i in near_cut:
        if (i - 1) not in rset or (i + 1) not in rset:
            continue
        A, B, F = sm[i - 1], sm[i + 1], sm[i]
        d = A - B
        if float(np.abs(d).mean()) < 0.5:
            continue
        alpha = float(((F - B) * d).sum() / max((d * d).sum(), 1e-6))
        resid = float(np.abs(F - (alpha * A + (1 - alpha) * B)).mean())
        nearest = min(float(np.abs(F - A).mean()), float(np.abs(F - B).mean()))
        if (
            0.15 < alpha < 0.85
            and nearest > 0.3
            and resid < Q["crossfade_gain"] * nearest
        ):
            blends.append(i)
    check(
        "crossfade",
        "FAIL" if blends else "PASS",
        f"blended frames at {spans(blends, fps)[:6]}"
        if blends
        else "every page change is a hard cut",
        blends,
    )

    flat = [
        i
        for i in runtime
        if small[i].std() < Q["blank_std"]
        or (small[i].mean() > Q["white_luma"] and small[i].std() < 3 * Q["blank_std"])
    ]
    check(
        "blank",
        "FAIL" if flat else "PASS",
        f"flat or white frames at {spans(flat, fps)[:6]}"
        if flat
        else "no flat or white frame",
        flat,
    )

    if stepped:
        progress = {
            round(f["t"], 4): f["progress"] for f in tl["frames"] if "progress" in f
        }
        uneven = [
            (frames[k], reason)
            for frames in stepped
            for k, reason in uneven_frames(
                [log[i]["captures"][-1] for i in frames], progress, fps
            )
        ]
        check(
            "stepped-frames",
            "FAIL" if uneven else "PASS",
            [f"the frame at {i / fps:.2f}s {reason}" for i, reason in uneven[:6]]
            if uneven
            else f"{sum(map(len, stepped))} frames recorded one by one play 1/{fps}s apart",
            [i for i, _ in uneven],
        )

    @lru_cache(maxsize=64)
    def rgb(fi):
        raw = grab_rgb(a.video, fi, fps, out_w, out_h)
        return Image.frombytes("RGB", (out_w, out_h), raw)

    peaks = sorted(runtime, key=lambda i: -zf[pos[i]])[:3]
    items = [(i, f"cut {i / fps:.2f}s") for i in cuts[:6]] + [
        (i, f"zoom {zf[pos[i]]:.2f}x {i / fps:.2f}s") for i in peaks
    ]
    if worst:
        items.append((worst[0], f"still from {worst[0] / fps:.2f}s"))
    sheet(rgb, items, out / "sheet-key-moments.png")
    for stale in out.glob("sheet-fail-*.png"):
        stale.unlink()
    for name, idx in fail_frames.items():
        idx = [min(i, n - 1) for i in idx] or [runtime[0]]
        sheet(
            rgb,
            [(i, f"{name} {i / fps:.2f}s") for i in idx],
            out / f"sheet-fail-{name}.png",
        )
    report = {
        "video": str(a.video),
        "runtime_s": round(len(runtime) / fps, 3),
        "checks": results,
        "zoom_series": [
            [round(runtime[j] / fps, 3), round(float(zf[j]), 3)]
            for j in range(len(runtime))
        ],
    }
    (out / "quality-control.json").write_text(json.dumps(report, indent=1))
    for r in results:
        print(f"{r['status']:4} {r['check']}: {r['detail']}")
    failed = [r["check"] for r in results if r["status"] == "FAIL"]
    print(
        f"quality control: {'FAIL ' + ', '.join(failed) if failed else 'all checks passed'} -> {out / 'quality-control.json'}"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
