"""Stage 2 of the demo-video pipeline: turn a capture (record.mjs's timeline.json) and a script
(captions, outcomes, narration text) into edl.json, the edit-decision list produce.py renders.
Every editing choice (retiming, holds, cuts, camera keyframes, caption text and placement, audio
placement) lands in the EDL as data, and the plan refuses to write an EDL that breaks a rule.

Camera rules (produced style):
  - each action is framed on its semantic block with safe-margin headroom; every frame edge that
    is not the page boundary lies in a gutter (no text line or block crosses it), and one caption
    anchor (primary, else the one fixed fallback) is empty page;
  - every zoom change is an eased move inside the motion limits (defaults.json "motion");
  - a navigating step (a click, or typing that submits) eases back to 1.0x and the camera is still
    across the hard cut; on the landed page it pushes in on the next action or the content;
  - no move crosses an in-page change quality control counts as a page cut (a modal opening on a click): the
    typing shot's move starts once the modal's first settled capture is shown;
  - a still stretch longer than the quality control limit gets a slow gutter-snapped push-in.
Other rules: nothing between a navigating click (or the end of a navigating step's typing) and the
settled page reaches the output, nor any logged loading state; no transition other than the title
dip (no crossfades).

Narration (--audio-dir DIR): per caption one clip, DIR/<step>[.outcome|.results]/narration.wav with
its words.json (the /speech:narrate output layout) or DIR/<step>[...].wav|.m4a. Leading silence is
trimmed to the first word. A step's cursor travel or hold stretches until its clips fit.

A replay that marks a component (demo.crop) gets a frame shaped by that component instead of the page: the crop
stays fixed, and the title, camera and captions are off, since the component fills the frame.

A step slowed for capture (demo.click with animate) plays its recorded motion back at real speed; a step recorded
frame by frame (demo.animate) plays one captured frame per output frame.

usage: build_edl.py CAPTURE_DIR SCRIPT.json OUT_EDL.json [--audio-dir DIR] [--style produced|plain]
                    [--layers title=on,camera=off,...] [--output-scale N] [--config FILE] [--font FILE]
exit: 0 written, 1 the plan breaks a rule (each broken rule printed)
"""

import argparse
import bisect
import json
import math
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, NoReturn

import numpy as np
from crop_geometry import crop_box, crop_scale
from demo_common import (
    SMOOTH_PEAK_A,
    SMOOTH_PEAK_V,
    Ink,
    anchor_box,
    cursor_point,
    edge_ink,
    load_config,
    move_duration,
    page_change,
    pill_width,
    smooth,
)
from edl_camera import (
    CameraHelpers,
    add_stillness_drifts,
    build_base_camera,
    check_edl_rules,
    place_captions,
)
from edl_document import (
    caption_style,
    cursor_track,
    step_summaries,
    title_card,
)
from edl_focus import (
    CROP_OFF,
    STYLE_OFF,
    FocusPage,
    FocusRequest,
    contains,
    in_shot,
    parse_layers,
)
from edl_rules import camera_rules, source_rules
from edl_segments import PlanOptions, SegmentPlan
from edl_steps import Replay
from edl_timeline import OutputTimeline, load_clips


def counts(integ: Any, box: tuple[Any, Any, Any, Any], size: tuple[int, int]) -> Any:
    """Vectorized area counts on an integral image; x*/y* broadcast to one shape."""
    x0, y0, x1, y1 = box
    width, height = size
    x0 = np.clip(np.floor(x0), 0, width).astype(int)
    x1 = np.clip(np.ceil(x1), 0, width).astype(int)
    y0 = np.clip(np.floor(y0), 0, height).astype(int)
    y1 = np.clip(np.ceil(y1), 0, height).astype(int)
    return integ[y1, x1] - integ[y0, x1] - integ[y1, x0] + integ[y0, x0]


def move_seconds(
    origin: Any, z: float, grid: tuple[Any, Any], size: tuple[int, int], motion: Any
) -> Any:
    """move_duration from `origin` to every candidate rect (zoom z, top-left gx, gy), vectorized."""
    gx, gy = grid
    width, height = size
    z0 = width / origin[2]
    dz = abs(math.log(z / z0))
    c0x, c0y = origin[0] + origin[2] / 2, origin[1] + origin[3] / 2
    dp = (
        np.hypot(gx + width / z / 2 - c0x, gy + height / z / 2 - c0y)
        * max(z0, z)
        / width
    )
    zr, pr, za, pa = (
        motion["max_zoom_rate"],
        motion["max_pan_speed"],
        motion["max_zoom_accel"],
        motion["max_pan_accel"],
    )
    peak_v, peak_a = SMOOTH_PEAK_V, SMOOTH_PEAK_A
    t = np.maximum.reduce(
        [
            np.full_like(dp, motion["min_move_duration"]),
            np.full_like(dp, peak_v * dz / zr),
            peak_v * dp / pr,
            np.full_like(dp, math.sqrt(peak_a * dz / za)),
            np.sqrt(peak_a * dp / pa),
        ]
    )
    f = motion["combined_fraction"]
    both = (peak_v * dz / t > f * zr) & (peak_v * dp / t > f * pr)
    t = np.where(
        both, np.maximum(t, peak_v * np.minimum(dz / (f * zr), dp / (f * pr))), t
    )
    return t * 1.02


def focus_rect(page: FocusPage, req: FocusRequest):
    """The shot for a block: highest zoom in zrange (aspect width:height) that holds the block with safe-margin
    headroom on every edge that is not the page boundary, puts every other edge in a gutter, leaves a
    caption anchor (primary first, else the fallback) on empty page, and, with `budget`, is reachable
    from `origin` in that many seconds inside the motion limits. Among those, the one nearest the
    preferred center (block center pulled halfway toward the target, or `prefer`).
    Returns (rect, zoom, anchor) or (None, 1.0, None)."""
    ink, (width, height), cfg, pill_w = page.ink, page.size, page.cfg, page.pill_w
    block, target, zrange = req.block, req.target, req.zrange
    prefer, origin, budget, exit_budget = (
        req.prefer,
        req.origin,
        req.budget,
        req.exit_budget,
    )
    cam, cap = cfg["camera"], cfg["captions"]
    zmin, zmax = zrange
    if block is not None:
        bx, by, bw, bh = block
        cx, cy = bx + bw / 2, by + bh / 2
        if target is not None:
            cx += (target[0] + target[2] / 2 - cx) * 0.5
            cy += (target[1] + target[3] / 2 - cy) * 0.5
    else:
        cx, cy = prefer if prefer else (width / 2, height / 2)
    band, limit, step = cam["gutter_band"], cam["edge_ink"], cam["search_step"]
    clear = cap["clear"] + 8
    integ = ink.integ
    best_by_zoom = []
    for z in np.arange(zmax, zmin - 1e-6, -0.05):
        z = float(z)
        w, h = width / z, height / z
        m = cam["safe_margin"] / z
        xs = np.unique(np.append(np.arange(0.0, width - w, step), width - w))
        ys = np.unique(np.append(np.arange(0.0, height - h, step), height - h))
        gx, gy = np.meshgrid(xs, ys)
        ok = np.ones_like(gx, bool)
        if block is not None:
            lo_x = (gx < 0.5) & (bx >= 0) | (bx - gx >= m)
            hi_x = (gx + w > width - 0.5) & (bx + bw <= width) | (
                gx + w - (bx + bw) >= m
            )
            lo_y = (gy < 0.5) & (by >= 0) | (by - gy >= m)
            hi_y = (gy + h > height - 0.5) & (by + bh <= height) | (
                gy + h - (by + bh) >= m
            )
            ok &= lo_x & hi_x & lo_y & hi_y
        left = np.where(
            gx > 0.5,
            counts(integ, (gx - band, gy, gx + band, gy + h), (width, height)),
            0,
        )
        right = np.where(
            gx + w < width - 0.5,
            counts(integ, (gx + w - band, gy, gx + w + band, gy + h), (width, height)),
            0,
        )
        top = np.where(
            gy > 0.5,
            counts(integ, (gx, gy - band, gx + w, gy + band), (width, height)),
            0,
        )
        bottom = np.where(
            gy + h < height - 0.5,
            counts(integ, (gx, gy + h - band, gx + w, gy + h + band), (width, height)),
            0,
        )
        ok &= (left <= limit) & (right <= limit) & (top <= limit) & (bottom <= limit)
        if budget is not None and origin is not None:
            ok &= (
                move_seconds(origin, z, (gx, gy), (width, height), cfg["motion"])
                <= budget
            )
        if exit_budget is not None:
            ok &= (
                move_seconds(
                    [0.0, 0.0, width, height],
                    z,
                    (gx, gy),
                    (width, height),
                    cfg["motion"],
                )
                <= exit_budget
            )
        if not ok.any():
            continue
        dist = np.abs(gx + w / 2 - cx) + np.abs(gy + h / 2 - cy)
        for anchor in cap["anchors"]:
            ax, ay, aw, ah = anchor_box(anchor, pill_w, width, height, cfg)
            area = counts(
                integ,
                (
                    gx + (ax - clear) / z,
                    gy + (ay - clear) / z,
                    gx + (ax + aw + clear) / z,
                    gy + (ay + ah + clear) / z,
                ),
                (width, height),
            )
            good = ok & (area <= limit)
            if good.any():
                k = np.unravel_index(np.where(good, dist, np.inf).argmin(), dist.shape)
                x0, y0 = float(gx[k]), float(gy[k])
                off = max(abs(x0 + w / 2 - cx) / w, abs(y0 + h / 2 - cy) / h)
                best_by_zoom.append(
                    (
                        round(float(z), 3),
                        off,
                        [round(x0, 2), round(y0, 2), round(w, 2), round(h, 2)],
                        anchor,
                    )
                )
                break
    if not best_by_zoom:
        return None, 1.0, None
    top = best_by_zoom[0][0]
    centered = [b for b in best_by_zoom if b[1] <= 0.08 and b[0] >= top - 0.15 - 1e-6]
    z, _, rect, anchor = centered[0] if centered else best_by_zoom[0]
    return rect, z, anchor


def union_ink(keys, width, height, word_gap):
    """One Ink holding the content of every (capture, content box) in keys, duplicates skipped."""
    keys = list(dict.fromkeys((str(p), tuple(m) if m else None) for p, m in keys))
    ink = Ink(keys[0][0], width, height, word_gap, keys[0][1])
    for path, mb in keys[1:]:
        ink.mask |= Ink(path, width, height, word_gap, mb).mask
    ink.integ = np.pad(
        ink.mask.astype(np.float64).cumsum(0).cumsum(1), ((1, 0), (1, 0))
    )
    return ink


@dataclass
class _EdlContext:
    args: argparse.Namespace
    cfg: dict[str, Any]
    layers: dict[str, bool]
    cap: Path
    tl: dict[str, Any]
    script: dict[str, Any]
    width: int
    height: int
    dsf: float
    fps: int
    still: float
    ev: list[dict[str, Any]]
    frames: list[dict[str, Any]]
    ftimes: list[float]
    full: list[float]
    replay: Replay
    steps: list[dict[str, Any]] = field(default_factory=list)
    content_masks: list[dict[str, Any]] = field(default_factory=list)
    inks: dict[Any, Any] = field(default_factory=dict)

    def refuse(self, problem: str, rules: list[str]) -> NoReturn:
        Path(self.args.out).unlink(missing_ok=True)
        raise SystemExit(problem + ":\n  " + "\n  ".join(rules))

    def capture_at(self, t: float) -> Path:
        return (
            self.cap
            / self.frames[max(0, bisect.bisect_right(self.ftimes, t) - 1)]["file"]
        )

    def mask_at(self, t: float) -> Any:
        return next(
            (m["box"] for m in self.content_masks if m["src0"] <= t <= m["src1"]),
            None,
        )

    def pad_block(self, box: list[float]) -> list[float]:
        x0, y0 = max(box[0] - 120, 0.0), max(box[1] - 80, 0.0)
        return [
            x0,
            y0,
            min(box[0] + box[2] + 120, self.width) - x0,
            min(box[1] + box[3] + 80, self.height) - y0,
        ]

    def anchor_area(
        self, r: list[float], name: str, pw: int
    ) -> tuple[float, float, float, float]:
        ax, ay, aw, ah = anchor_box(name, pw, self.width, self.height, self.cfg)
        z, k_ = self.width / r[2], self.cfg["captions"]["clear"]
        return (
            r[0] + (ax - k_) / z,
            r[1] + (ay - k_) / z,
            r[0] + (ax + aw + k_) / z,
            r[1] + (ay + ah + k_) / z,
        )


def _resolve_output_geometry(
    ctx: _EdlContext,
) -> tuple[Any, float, int, int]:
    cam_cfg = ctx.cfg["camera"]
    out_scale: float = ctx.args.output_scale
    if out_scale < 1:
        ctx.refuse(
            "output scale", [f"--output-scale must be 1 or more, got {out_scale}"]
        )
    crops = [e["box"] for e in ctx.ev if e["name"] == "crop"]
    crop, out_w, out_h = None, ctx.width * int(out_scale), ctx.height * int(out_scale)
    if crops:
        if len(crops) > 1:
            ctx.refuse("crop", ["a replay crops to one component: call demo.crop once"])
        if min(crops[0][2:]) <= 0:
            ctx.refuse(
                "crop",
                [
                    f"crop component {crops[0]} has no size; call demo.crop while the component is open in the replay"
                ],
            )
        if not contains(ctx.full, crops[0]):
            ctx.refuse(
                "crop",
                [
                    f"crop component {crops[0]} is not inside the {ctx.width}x{ctx.height} page; scroll it into view in the replay"
                ],
            )
        out_scale = crop_scale(crops[0], out_w, out_h, cam_cfg["crop_padding"], ctx.dsf)
        crop, out_w, out_h = crop_box(
            crops[0], ctx.width, ctx.height, cam_cfg["crop_padding"], out_scale
        )
        ctx.layers.update(dict.fromkeys(CROP_OFF, False))
    elif out_scale > 1:
        need = out_scale * (cam_cfg["zmax"] if ctx.layers["camera"] else 1)
        if ctx.dsf < need:
            ctx.refuse(
                "output scale",
                [
                    f"{out_w}x{out_h} output needs a capture at device scale {need:g} or more (output scale x "
                    f"camera.zmax), got {ctx.dsf:g}; record again with DEMO_DSF={math.ceil(need)}"
                ],
            )
    return crop, out_scale, out_w, out_h


def _validate_steps(ctx: _EdlContext, crop: Any) -> list[dict[str, Any]]:
    errs = ctx.replay.problems(ctx.fps)
    if errs:
        ctx.refuse("capture is not a demo replay", errs)
    steps = ctx.replay.steps(ctx.script)
    animated = {e["step"] for e in ctx.ev if e["name"] == "animation"}
    unseen = [
        s["id"]
        for s in steps
        if s["navigates"] and (s["id"] in animated or s["stepped"])
    ]
    if unseen:
        ctx.refuse(
            "animated navigation",
            [
                f"step {s}: animate on a navigating step shows nothing: the source between the press and the "
                "settled page never reaches the video"
                for s in unseen
            ],
        )
    if crop:
        outside = [s["id"] for s in steps if not contains(crop, s["target_box"])]
        if outside:
            ctx.refuse(
                "crop",
                [
                    f"step {s}: its target is outside the crop {[round(v, 1) for v in crop]}"
                    for s in outside
                ],
            )
    return steps


def _modal_settled(ctx: _EdlContext, stp: dict[str, Any], change_min: float) -> Any:
    """Source time of the first capture after the click from which the page matches the one typing
    starts on, or None when the click changes nothing quality control would count."""
    ck_t, typ_t = stp["ck"]["t"], stp["typ"]["t"]
    ref = ctx.capture_at(typ_t)
    win = [f["t"] for f in ctx.frames if ck_t < f["t"] <= typ_t]
    s = None
    for t in reversed(win):
        if page_change(ctx.capture_at(t), ref) >= change_min:
            break
        s = t
    if s is None or (
        s == win[0] and page_change(ctx.capture_at(ck_t), ref) < change_min
    ):
        return None
    return s


def _build_content_masks(ctx: _EdlContext, end_t: float) -> list[dict[str, Any]]:
    change_min = ctx.cfg["quality_control"]["nav_change_min"]
    for stp in ctx.steps:
        stp["modal_at"] = _modal_settled(ctx, stp, change_min) if stp["typ"] else None
    first = ctx.replay.first
    return [
        {
            "src0": s["modal_at"] or s["typ"]["t"],
            "src1": ctx.steps[k + 1]["ck"]["t"] + 0.05
            if k + 1 < len(ctx.steps)
            else end_t,
            "box": s["st"]["modal"],
        }
        for k, s in enumerate(ctx.steps)
        if s["typ"] and not s["navigates"] and s["st"].get("modal")
    ] + [
        {
            "src0": s["modal_at"] or s["typ"]["t"],
            "src1": first(s["id"], "typed")["t"] + 0.05,
            "box": s["typ"]["modal"],
        }
        for s in ctx.steps
        if s["typ"] and s["navigates"] and s["typ"].get("modal")
    ]


def _plan_click_shot(
    ctx: _EdlContext, k: int, stp: dict[str, Any], cur: list[float], pw: int
) -> list[float]:
    p_cfg, cam_cfg, mot_cfg = (
        ctx.cfg["pacing"],
        ctx.cfg["camera"],
        ctx.cfg["motion"],
    )
    zr_shot = (cam_cfg["zmin_shot"], cam_cfg["zmax"])
    ck = stp["ck"]
    tb = ck["box"]
    budget = p_cfg["move"] + p_cfg["pre_click"] + (p_cfg["lead_in"] if k == 0 else 0.0)
    if not ctx.layers["camera"]:
        stp["click_held"], stp["click_shot"] = False, None
        return ctx.full
    t_end = stp["modal_at"] or ck["t"]
    ink = union_ink(
        [
            (ctx.capture_at(ck["t"]), ctx.mask_at(ck["t"])),
            *(
                (ctx.cap / f["file"], ctx.mask_at(f["t"]))
                for f in ctx.frames
                if ck["t"] < f["t"] <= t_end
            ),
        ],
        ctx.width,
        ctx.height,
        cam_cfg["word_gap"],
    )
    held = (
        cur != ctx.full
        and contains(cur, tb, cam_cfg["safe_margin"] * cur[2] / ctx.width)
        and all(
            v <= cam_cfg["edge_ink"]
            for v in edge_ink(
                ink, cur, cam_cfg["gutter_band"], (ctx.width, ctx.height)
            ).values()
        )
    )
    if held:
        shot = cur
    else:
        page = FocusPage(ink=ink, size=(ctx.width, ctx.height), cfg=ctx.cfg, pill_w=pw)
        block = stp["block"] or ctx.pad_block(tb)
        exit_b = 1.0 if stp["navigates"] else None
        shot = focus_rect(
            page,
            FocusRequest(
                zrange=zr_shot,
                block=block,
                target=tb,
                origin=cur,
                budget=budget,
                exit_budget=exit_b,
            ),
        )[0]
        if shot is None:
            shot = focus_rect(
                page,
                FocusRequest(
                    zrange=zr_shot,
                    block=block,
                    target=tb,
                    origin=cur,
                    exit_budget=exit_b,
                ),
            )[0]
            if shot:
                stp["travel"] = (
                    move_duration(cur, shot, 0.0, ctx.width, mot_cfg)
                    - budget
                    + p_cfg["move"]
                )
    stp["click_held"], stp["click_shot"] = held, shot
    return shot or ctx.full


def _plan_type_shot(
    ctx: _EdlContext, stp: dict[str, Any], cur: list[float], pw: int
) -> list[float]:
    p_cfg, cam_cfg, mot_cfg = (
        ctx.cfg["pacing"],
        ctx.cfg["camera"],
        ctx.cfg["motion"],
    )
    typ, st = stp["typ"], stp["st"]
    if stp["navigates"]:
        res_box, modal = typ.get("modal") or typ["box"], typ.get("modal")
        ink_r = Ink(
            ctx.capture_at(ctx.replay.first(stp["id"], "typed")["t"]),
            ctx.width,
            ctx.height,
            cam_cfg["word_gap"],
            modal,
        )
    else:
        res_box = st.get("modal") or st.get("box") or typ.get("modal") or typ["box"]
        ink_r = Ink(
            ctx.capture_at(st["t"]),
            ctx.width,
            ctx.height,
            cam_cfg["word_gap"],
            st.get("modal"),
        )
    r = focus_rect(
        FocusPage(ink=ink_r, size=(ctx.width, ctx.height), cfg=ctx.cfg, pill_w=pw),
        FocusRequest(
            zrange=(cam_cfg["zmin_shot"], cam_cfg["zmax"]),
            block=res_box,
            target=typ["box"],
            origin=cur,
            budget=p_cfg["open_modal"] + 0.35,
            exit_budget=1.0 if stp["navigates"] else None,
        ),
    )[0]
    stp["type_rect"] = r
    stp["type_move"] = move_duration(cur, r, 0.0, ctx.width, mot_cfg) if r else 0.0
    return r or cur


def _plan_land_shot(
    ctx: _EdlContext, k: int, stp: dict[str, Any], pw: int
) -> list[float]:
    cam_cfg = ctx.cfg["camera"]
    nxt = ctx.steps[k + 1] if k + 1 < len(ctx.steps) else None
    if not ctx.layers["camera"]:
        return ctx.full
    ink_l = Ink(
        ctx.capture_at(stp["st"]["t"]), ctx.width, ctx.height, cam_cfg["word_gap"]
    )
    lpw = max(pw, pill_width(nxt["caption"], ctx.cfg, ctx.args.font)) if nxt else pw
    land_page = FocusPage(
        ink=ink_l, size=(ctx.width, ctx.height), cfg=ctx.cfg, pill_w=lpw
    )
    zr_land = (cam_cfg["zmin_shot"], cam_cfg["landing_zoom"] + 0.1)
    if nxt:
        nb = nxt["ck"].get("block") or ctx.pad_block(nxt["ck"]["box"])
        req = FocusRequest(
            zrange=zr_land,
            block=nb,
            target=nxt["ck"]["box"],
            origin=ctx.full,
            budget=1.0,
        )
    else:
        req = FocusRequest(
            zrange=zr_land,
            prefer=ink_l.centroid(),
            origin=ctx.full,
            budget=1.0,
        )
    r = focus_rect(land_page, req)[0]
    stp["land_rect"] = r
    return r or ctx.full


def _plan_all_step_shots(ctx: _EdlContext) -> None:
    cur = ctx.full
    for k, stp in enumerate(ctx.steps):
        pw = max(
            pill_width(stp["caption"], ctx.cfg, ctx.args.font),
            pill_width(stp["outcome"] or "", ctx.cfg, ctx.args.font),
        )
        cur = _plan_click_shot(ctx, k, stp, cur, pw)
        stp["type_rect"] = stp["land_rect"] = None
        if stp["typ"] and ctx.layers["camera"]:
            cur = _plan_type_shot(ctx, stp, cur, pw)
        if stp["navigates"]:
            cur = _plan_land_shot(ctx, k, stp, pw)


def _find_state_cuts(
    ctx: _EdlContext,
    segments: list[dict[str, Any]],
    forbidden: list[tuple[float, float]],
    line: OutputTimeline,
    cuts: list[float],
) -> list[float]:
    change_min = ctx.cfg["quality_control"]["nav_change_min"]

    def capture_idx(st: float) -> int:
        i = max(0, bisect.bisect_right(ctx.ftimes, st) - 1)
        for a0, a1 in forbidden:
            if a0 < ctx.ftimes[i] < a1:
                i = min(bisect.bisect_left(ctx.ftimes, a1), len(ctx.frames) - 1)
        return i

    state_cuts, prev = [], None
    for fi in range(
        math.ceil(segments[0]["out0"] * ctx.fps - 1e-6),
        math.ceil(line.total * ctx.fps),
    ):
        t = fi / ctx.fps
        i = capture_idx(line.src_of(t))
        if (
            prev is not None
            and i != prev
            and not any(t - 1 / ctx.fps < c <= t + 1e-6 for c in cuts)
            and (
                ctx.frames[i].get("digest") is None
                or ctx.frames[i].get("digest") != ctx.frames[prev].get("digest")
            )
            and page_change(
                ctx.cap / ctx.frames[i]["file"], ctx.cap / ctx.frames[prev]["file"]
            )
            >= change_min
        ):
            state_cuts.append(t)
        prev = i
    return state_cuts


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("capture")
    ap.add_argument("script")
    ap.add_argument("out")
    ap.add_argument("--audio-dir")
    ap.add_argument("--style", choices=sorted(STYLE_OFF), default="produced")
    ap.add_argument("--layers", default="")
    ap.add_argument(
        "--output-scale",
        type=int,
        default=1,
        help="output px per page px: 2 renders a 1920x1080 page at 3840x2160 (default 1)",
    )
    ap.add_argument("--config")
    ap.add_argument("--font")
    a = ap.parse_args(argv)
    cfg = load_config(a.config)
    p_cfg, cam_cfg, mot_cfg, cap_cfg = (
        cfg["pacing"],
        cfg["camera"],
        cfg["motion"],
        cfg["captions"],
    )
    layers = parse_layers(a.style, a.layers, a.audio_dir)
    cap = Path(a.capture).resolve()
    tl = json.loads((cap / "timeline.json").read_text(encoding="utf-8"))
    script = json.loads(Path(a.script).read_text(encoding="utf-8"))
    width, height, dsf = tl["width"], tl["height"], tl.get("dsf", 1)
    ev, frames = tl["events"], tl["frames"]
    ctx = _EdlContext(
        args=a,
        cfg=cfg,
        layers=layers,
        cap=cap,
        tl=tl,
        script=script,
        width=width,
        height=height,
        dsf=dsf,
        fps=cfg["output"]["fps"],
        still=mot_cfg["min_still_between_moves"],
        ev=ev,
        frames=frames,
        ftimes=[f["t"] for f in frames],
        full=[0.0, 0.0, float(width), float(height)],
        replay=Replay(ev),
    )
    crop, out_scale, out_w, out_h = _resolve_output_geometry(ctx)
    end_t = next(e["t"] for e in ev if e["name"] == "end")
    moves = [e for e in ev if e["name"] == "move"]
    ctx.steps = _validate_steps(ctx, crop)
    ctx.content_masks = _build_content_masks(ctx, end_t)
    _plan_all_step_shots(ctx)

    planned = SegmentPlan(
        ctx.replay,
        ctx.steps,
        cfg,
        (width, height),
        PlanOptions(
            slow=tl.get("animation_slow", 1),
            captions=layers["captions"],
            cropped=crop is not None,
        ),
    )
    segments, forbidden = planned.segments, planned.forbidden
    line = OutputTimeline(segments, ctx.steps, cfg, title=layers["title"])
    narrated = a.audio_dir and layers["narration"]
    captions, audio = line.fit_narration(
        load_clips(a.audio_dir, ctx.steps) if narrated else {}
    )
    cuts = [
        sg["out0"]
        for sg in segments[1:]
        if sg["transition_in"] and sg["transition_in"]["type"] == "cut"
    ]
    nav_cuts = [
        line.hold_seg(k)["out0"] for k, stp in enumerate(ctx.steps) if stp["navigates"]
    ]
    state_cuts = _find_state_cuts(ctx, segments, forbidden, line, cuts)
    helpers = CameraHelpers(
        focus_rect=focus_rect,
        focus_page=FocusPage,
        focus_request=FocusRequest,
        move_duration=move_duration,
        in_shot=in_shot,
        edge_ink=edge_ink,
        ink_cls=Ink,
        union_ink=union_ink,
        pill_width=pill_width,
        anchor_box=anchor_box,
        smooth=smooth,
        cursor_point=cursor_point,
        source_rules=source_rules,
        camera_rules=camera_rules,
    )
    cam = build_base_camera(ctx, segments, line, state_cuts, helpers)
    add_stillness_drifts(
        ctx,
        cam,
        (segments, line, captions),
        ((cuts, nav_cuts, state_cuts), moves),
        helpers,
    )
    hidden_from = (
        line.hold_seg(len(ctx.steps) - 1)["out0"]
        if ctx.steps[-1]["navigates"]
        else None
    )
    errs = place_captions(ctx, cam, line, (captions, moves, hidden_from), helpers)
    errs += check_edl_rules(
        ctx, cam, (segments, forbidden), (line, cuts, nav_cuts, state_cuts), helpers
    )
    for stp in ctx.steps:
        print(
            f"  step {stp['id']}: click {stp['click_shot']}{' (held)' if stp['click_held'] else ''} type {stp.get('type_rect')} land {stp.get('land_rect')} "
            f"navigates={stp['navigates']}"
        )
    for c in captions:
        print(
            f"  caption {c['kind']} {c['step']} {c['span']}: {c['slot']} {c['anchor_occupancy']}"
        )

    edl = {
        "version": 1,
        "capture": str(cap),
        "width": out_w,
        "height": out_h,
        "fps": ctx.fps,
        "dsf": dsf,
        "output_scale": round(out_scale, 6),
        "crop": crop,
        "total": round(line.total, 4),
        "style": a.style,
        "layers": layers,
        "config": cfg,
        "forbidden_source": [[round(x, 4), round(y, 4)] for x, y in forbidden],
        "content_masks": ctx.content_masks,
        "title": title_card(script, p_cfg, shown=layers["title"]),
        "caption_style": caption_style(cap_cfg, a.font),
        "segments": [{k: v for k, v in sg.items() if k != "dur"} for sg in segments],
        "cuts": [round(c, 4) for c in cuts],
        "nav_cuts": [round(c, 4) for c in nav_cuts],
        "camera": cam,
        "cursor": cursor_track(ev, hidden_from),
        "captions": captions,
        "audio": audio,
        "steps": step_summaries(ctx.steps, line.out_of),
    }
    if errs:
        rejected = Path(a.out).with_suffix(".rejected.json")
        rejected.write_text(json.dumps(edl, indent=1))
        Path(a.out).unlink(missing_ok=True)
        print(
            "EDL breaks rules (plan kept at "
            + str(rejected)
            + "):\n  "
            + "\n  ".join(errs)
        )
        unshot = [
            s["id"] for s in ctx.steps if layers["camera"] and not s["click_shot"]
        ]
        if unshot:
            print(
                f"shot search: no click shot passed for {', '.join(unshot)} at any zoom from {cam_cfg['zmin_shot']}x "
                f"to {cam_cfg['zmax']}x (every candidate rect crosses content at an edge, leaves no empty caption "
                "anchor or is out of reach), so the camera stays at 1.0x for those clicks"
            )
        return 1
    Path(a.out).write_text(json.dumps(edl, indent=1), encoding="utf-8")
    print(
        f"edl: {len(ctx.steps)} steps, {len(segments)} segments, {len(cam)} camera keys, {line.total:.2f}s -> {a.out}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
