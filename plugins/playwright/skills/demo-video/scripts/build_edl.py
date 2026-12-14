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
from pathlib import Path
from typing import Any, NoReturn

import numpy as np

from crop_geometry import crop_box, crop_scale
from demo_common import (
    SMOOTH_PEAK_A,
    SMOOTH_PEAK_V,
    Ink,
    anchor_box,
    clip_duration,
    cursor_point,
    edge_ink,
    load_config,
    move_duration,
    page_change,
    pill_width,
    smooth,
)
from segment_cut import cut_segment

LAYERS = ("title", "camera", "cursor", "ripple", "captions", "narration")
STYLE_OFF = {"produced": set(), "plain": {"title", "camera", "captions"}}
CROP_OFF = ("title", "camera", "captions")


def parse_layers(style, spec, audio_dir=None):
    """The style decides which layers exist (plain has no title, camera or captions); a toggle set to
    off or false removes its layer in either style, and on or true keeps the style's choice.
    Narration exists when there is an audio directory to play."""
    layers = {k: k not in STYLE_OFF[style] for k in LAYERS}
    layers["narration"] = bool(audio_dir)
    for item in filter(None, (spec or "").split(",")):
        name, _, value = item.partition("=")
        if name not in LAYERS or value not in ("on", "off", "true", "false"):
            raise SystemExit(
                f"--layers: expected NAME=on|off with NAME in {LAYERS}, got {item!r}"
            )
        if value in ("off", "false"):
            layers[name] = False
    return layers


def counts(integ: Any, x0: Any, y0: Any, x1: Any, y1: Any, W: int, H: int) -> Any:
    """Vectorized area counts on an integral image; x*/y* broadcast to one shape."""
    x0 = np.clip(np.floor(x0), 0, W).astype(int)
    x1 = np.clip(np.ceil(x1), 0, W).astype(int)
    y0 = np.clip(np.floor(y0), 0, H).astype(int)
    y1 = np.clip(np.ceil(y1), 0, H).astype(int)
    return integ[y1, x1] - integ[y0, x1] - integ[y1, x0] + integ[y0, x0]


def move_seconds(
    origin: Any, z: float, X: Any, Y: Any, W: int, H: int, motion: Any
) -> Any:
    """move_duration from `origin` to every candidate rect (zoom z, top-left X, Y), vectorized."""
    z0 = W / origin[2]
    dz = abs(math.log(z / z0))
    c0x, c0y = origin[0] + origin[2] / 2, origin[1] + origin[3] / 2
    dp = np.hypot(X + W / z / 2 - c0x, Y + H / z / 2 - c0y) * max(z0, z) / W
    zr, pr, za, pa = (
        motion["max_zoom_rate"],
        motion["max_pan_speed"],
        motion["max_zoom_accel"],
        motion["max_pan_accel"],
    )
    V, A = SMOOTH_PEAK_V, SMOOTH_PEAK_A
    t = np.maximum.reduce(
        [
            np.full_like(dp, motion["min_move_duration"]),
            np.full_like(dp, V * dz / zr),
            V * dp / pr,
            np.full_like(dp, math.sqrt(A * dz / za)),
            np.sqrt(A * dp / pa),
        ]
    )
    f = motion["combined_fraction"]
    both = (V * dz / t > f * zr) & (V * dp / t > f * pr)
    t = np.where(both, np.maximum(t, V * np.minimum(dz / (f * zr), dp / (f * pr))), t)
    return t * 1.02


def read_seconds(text, captions):
    """Time to read text on screen: seconds_per_word a word, never under min_seconds."""
    return max(
        captions["min_seconds"], captions["seconds_per_word"] * len(text.split())
    )


def focus_rect(
    ink,
    block,
    target,
    W,
    H,
    cfg,
    pill_w,
    zrange,
    prefer=None,
    origin=None,
    budget=None,
    exit_budget=None,
):
    """The shot for a block: highest zoom in zrange (aspect W:H) that holds the block with safe-margin
    headroom on every edge that is not the page boundary, puts every other edge in a gutter, leaves a
    caption anchor (primary first, else the fallback) on empty page, and, with `budget`, is reachable
    from `origin` in that many seconds inside the motion limits. Among those, the one nearest the
    preferred center (block center pulled halfway toward the target, or `prefer`).
    Returns (rect, zoom, anchor) or (None, 1.0, None)."""
    cam, cap = cfg["camera"], cfg["captions"]
    zmin, zmax = zrange
    if block is not None:
        bx, by, bw, bh = block
        cx, cy = bx + bw / 2, by + bh / 2
        if target is not None:
            cx += (target[0] + target[2] / 2 - cx) * 0.5
            cy += (target[1] + target[3] / 2 - cy) * 0.5
    else:
        cx, cy = prefer if prefer else (W / 2, H / 2)
    band, limit, step = cam["gutter_band"], cam["edge_ink"], cam["search_step"]
    clear = cap["clear"] + 8
    integ = ink.integ
    best_by_zoom = []
    for z in np.arange(zmax, zmin - 1e-6, -0.05):
        z = float(z)
        w, h = W / z, H / z
        m = cam["safe_margin"] / z
        xs = np.unique(np.append(np.arange(0.0, W - w, step), W - w))
        ys = np.unique(np.append(np.arange(0.0, H - h, step), H - h))
        X, Y = np.meshgrid(xs, ys)
        ok = np.ones_like(X, bool)
        if block is not None:
            lo_x = (X < 0.5) & (bx >= 0) | (bx - X >= m)
            hi_x = (X + w > W - 0.5) & (bx + bw <= W) | (X + w - (bx + bw) >= m)
            lo_y = (Y < 0.5) & (by >= 0) | (by - Y >= m)
            hi_y = (Y + h > H - 0.5) & (by + bh <= H) | (Y + h - (by + bh) >= m)
            ok &= lo_x & hi_x & lo_y & hi_y
        left = np.where(X > 0.5, counts(integ, X - band, Y, X + band, Y + h, W, H), 0)
        right = np.where(
            X + w < W - 0.5,
            counts(integ, X + w - band, Y, X + w + band, Y + h, W, H),
            0,
        )
        top = np.where(Y > 0.5, counts(integ, X, Y - band, X + w, Y + band, W, H), 0)
        bottom = np.where(
            Y + h < H - 0.5,
            counts(integ, X, Y + h - band, X + w, Y + h + band, W, H),
            0,
        )
        ok &= (left <= limit) & (right <= limit) & (top <= limit) & (bottom <= limit)
        if budget is not None and origin is not None:
            ok &= move_seconds(origin, z, X, Y, W, H, cfg["motion"]) <= budget
        if exit_budget is not None:
            ok &= (
                move_seconds([0.0, 0.0, W, H], z, X, Y, W, H, cfg["motion"])
                <= exit_budget
            )
        if not ok.any():
            continue
        dist = np.abs(X + w / 2 - cx) + np.abs(Y + h / 2 - cy)
        for anchor in cap["anchors"]:
            ax, ay, aw, ah = anchor_box(anchor, pill_w, W, H, cfg)
            area = counts(
                integ,
                X + (ax - clear) / z,
                Y + (ay - clear) / z,
                X + (ax + aw + clear) / z,
                Y + (ay + ah + clear) / z,
                W,
                H,
            )
            good = ok & (area <= limit)
            if good.any():
                k = np.unravel_index(np.where(good, dist, np.inf).argmin(), dist.shape)
                x0, y0 = float(X[k]), float(Y[k])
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


def union_ink(keys, W, H, word_gap):
    """One Ink holding the content of every (capture, content box) in keys, duplicates skipped."""
    keys = list(dict.fromkeys((str(p), tuple(m) if m else None) for p, m in keys))
    ink = Ink(keys[0][0], W, H, word_gap, keys[0][1])
    for path, mb in keys[1:]:
        ink.mask |= Ink(path, W, H, word_gap, mb).mask
    ink.integ = np.pad(
        ink.mask.astype(np.float64).cumsum(0).cumsum(1), ((1, 0), (1, 0))
    )
    return ink


def in_shot(r: Any, tb: Any, W: int, H: int, margin: float) -> bool:
    """quality_control.py's target-headroom test: the box is inside rect r with `margin` on every side that is
    not the page boundary."""
    return (
        (tb[0] >= r[0] + margin or r[0] < 1)
        and (tb[1] >= r[1] + margin or r[1] < 1)
        and (tb[0] + tb[2] <= r[0] + r[2] - margin or r[0] + r[2] > W - 1)
        and (tb[1] + tb[3] <= r[1] + r[3] - margin or r[1] + r[3] > H - 1)
    )


def contains(outer, inner, margin=0.0):
    return (
        inner[0] >= outer[0] + margin
        and inner[1] >= outer[1] + margin
        and inner[0] + inner[2] <= outer[0] + outer[2] - margin
        and inner[1] + inner[3] <= outer[1] + outer[3] - margin
    )


def load_clip(audio_dir, name):
    """(file, trim, duration) for a narration clip, or None. With words.json the leading silence
    before the first word is trimmed (Kokoro pads each clip) and the clip ends after the last word."""
    d = Path(audio_dir)
    f = d / name / "narration.wav"
    if f.exists():
        total = clip_duration(f)
        words_file = f.with_name("words.json")
        if words_file.exists():
            words = json.loads(words_file.read_text()).get("words") or []
            if words:
                trim = max(0.0, words[0]["start"] - 0.05)
                end = min(total, words[-1]["end"] + 0.15)
                return str(f.resolve()), round(trim, 3), round(end - trim, 3)
        return str(f.resolve()), 0.0, round(total, 3)
    for ext in (".wav", ".m4a", ".mp3"):
        f = d / f"{name}{ext}"
        if f.exists():
            return str(f.resolve()), 0.0, round(clip_duration(f), 3)
    return None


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
    P, CAM, MOT, CAP, NAR = (
        cfg["pacing"],
        cfg["camera"],
        cfg["motion"],
        cfg["captions"],
        cfg["narration"],
    )
    still, fps = MOT["min_still_between_moves"], cfg["output"]["fps"]
    layers = parse_layers(a.style, a.layers, a.audio_dir)
    cap = Path(a.capture).resolve()
    tl = json.loads((cap / "timeline.json").read_text())
    script = json.loads(Path(a.script).read_text())
    W, H, dsf = tl["width"], tl["height"], tl.get("dsf", 1)
    ev, frames = tl["events"], tl["frames"]
    ftimes = [f["t"] for f in frames]
    full = [0.0, 0.0, float(W), float(H)]
    errs = []

    def refuse(problem: str, rules: list[str]) -> NoReturn:
        Path(a.out).unlink(missing_ok=True)
        raise SystemExit(problem + ":\n  " + "\n  ".join(rules))

    out_scale = a.output_scale
    if out_scale < 1:
        refuse("output scale", [f"--output-scale must be 1 or more, got {out_scale}"])
    crops = [e["box"] for e in ev if e["name"] == "crop"]
    crop, out_w, out_h = None, W * out_scale, H * out_scale
    if crops:
        if len(crops) > 1:
            refuse("crop", ["a replay crops to one component: call demo.crop once"])
        if not contains(full, crops[0]):
            refuse(
                "crop",
                [
                    f"crop component {crops[0]} is not inside the {W}x{H} page; scroll it into view in the replay"
                ],
            )
        out_scale = crop_scale(crops[0], out_w, out_h, CAM["crop_padding"], dsf)
        crop, out_w, out_h = crop_box(crops[0], W, H, CAM["crop_padding"], out_scale)
        layers.update(dict.fromkeys(CROP_OFF, False))
    elif out_scale > 1:
        need = out_scale * (CAM["zmax"] if layers["camera"] else 1)
        if dsf < need:
            refuse(
                "output scale",
                [
                    f"{out_w}x{out_h} output needs a capture at device scale {need:g} or more (output scale x "
                    f"camera.zmax), got {dsf:g}; record again with DEMO_DSF={math.ceil(need)}"
                ],
            )

    def capture_at(t):
        return cap / frames[max(0, bisect.bisect_right(ftimes, t) - 1)]["file"]

    order = []
    for e in ev:
        if e.get("step") and e["name"] != "move" and e["step"] not in order:
            order.append(e["step"])
    by = {s: [e for e in ev if e.get("step") == s] for s in order}

    def first(s, name):
        return next((e for e in by[s] if e["name"] == name), None)

    def last(s, name):
        return next((e for e in reversed(by[s]) if e["name"] == name), None)

    start_t = next(e["t"] for e in ev if e["name"] == "start")
    end_t = next(e["t"] for e in ev if e["name"] == "end")
    moves = [e for e in ev if e["name"] == "move"]
    for s in order:
        hover = first(s, "hover")
        if hover and first(s, "click"):
            errs.append(
                f"step {s}: mixes a hover with a click (a hover is a step of its own)"
            )
        for need in ("move",) if hover else ("move", "click", "settled"):
            if first(s, need) is None:
                errs.append(
                    f"step {s}: no {need} event (each step is a demo.click or demo.animate ... demo.settle, or one demo.hover)"
                )
        stepped = first(s, "stepped")
        if stepped and stepped["fps"] != fps:
            errs.append(
                f"step {s}: recorded frame by frame at {stepped['fps']} fps, but output.fps is {fps}; record again with "
                "the same --config"
            )
    if errs:
        refuse("capture is not a demo replay", errs)
    slow = tl.get("animation_slow", 1)
    animated = {e["step"] for e in ev if e["name"] == "animation"}

    infos = {s: script.get("steps", {}).get(s, {}) for s in order}
    steps = []
    for i, s in enumerate(order):
        hover = first(s, "hover")
        ck, st, typ = (
            (hover, {"t": hover["t"]}, None)
            if hover
            else (first(s, "click"), last(s, "settled"), first(s, "type"))
        )
        mv = next(
            (e for e in reversed(by[s]) if e["name"] == "move" and e["t"] <= ck["t"]),
            first(s, "move"),
        )
        nav = (ck.get("url") or "") != (st.get("url") or ck.get("url") or "")
        steps.append(
            {
                "id": s,
                "mv": mv,
                "ck": ck,
                "st": st,
                "typ": typ,
                "navigates": nav,
                "hover": hover,
                "stepped": first(s, "stepped"),
                "caption": infos[s].get("caption", s),
                "outcome": infos[s].get("outcome"),
                "target_box": ck["box"],
                "block": ck.get("block"),
            }
        )

    unseen = [
        s["id"]
        for s in steps
        if s["navigates"] and (s["id"] in animated or s["stepped"])
    ]
    if unseen:
        refuse(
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
            refuse(
                "crop",
                [
                    f"step {s}: its target is outside the crop {[round(v, 1) for v in crop]}"
                    for s in outside
                ],
            )

    change_min = cfg["quality_control"]["nav_change_min"]

    def modal_settled(stp):
        """Source time of the first capture after the click from which the page matches the one typing
        starts on, or None when the click changes nothing quality control would count."""
        ck_t, typ_t = stp["ck"]["t"], stp["typ"]["t"]
        ref = capture_at(typ_t)
        win = [f["t"] for f in frames if ck_t < f["t"] <= typ_t]
        s = None
        for t in reversed(win):
            if page_change(capture_at(t), ref) >= change_min:
                break
            s = t
        if s is None or (
            s == win[0] and page_change(capture_at(ck_t), ref) < change_min
        ):
            return None
        return s

    for stp in steps:
        stp["modal_at"] = modal_settled(stp) if stp["typ"] else None

    content_masks = [
        {
            "src0": s["modal_at"] or s["typ"]["t"],
            "src1": steps[k + 1]["ck"]["t"] + 0.05 if k + 1 < len(steps) else end_t,
            "box": s["st"]["modal"],
        }
        for k, s in enumerate(steps)
        if s["typ"] and not s["navigates"] and s["st"].get("modal")
    ] + [
        {
            "src0": s["modal_at"] or s["typ"]["t"],
            "src1": first(s["id"], "typed")["t"] + 0.05,
            "box": s["typ"]["modal"],
        }
        for s in steps
        if s["typ"] and s["navigates"] and s["typ"].get("modal")
    ]

    def mask_at(t):
        return next(
            (m["box"] for m in content_masks if m["src0"] <= t <= m["src1"]), None
        )

    zr_shot = (CAM["zmin_shot"], CAM["zmax"])
    zr_land = (CAM["zmin_shot"], CAM["landing_zoom"] + 0.1)

    def pad_block(box):
        x0, y0 = max(box[0] - 120, 0.0), max(box[1] - 80, 0.0)
        return [
            x0,
            y0,
            min(box[0] + box[2] + 120, W) - x0,
            min(box[1] + box[3] + 80, H) - y0,
        ]

    cur = full
    for k, stp in enumerate(steps):
        ck, st, typ = stp["ck"], stp["st"], stp["typ"]
        pw = max(
            pill_width(stp["caption"], cfg, a.font),
            pill_width(stp["outcome"] or "", cfg, a.font),
        )
        tb = ck["box"]
        budget = P["move"] + P["pre_click"] + (P["lead_in"] if k == 0 else 0.0)
        if layers["camera"]:
            t_end = stp["modal_at"] or ck["t"]
            ink = union_ink(
                [(capture_at(ck["t"]), mask_at(ck["t"]))]
                + [
                    (cap / f["file"], mask_at(f["t"]))
                    for f in frames
                    if ck["t"] < f["t"] <= t_end
                ],
                W,
                H,
                CAM["word_gap"],
            )
        held = (
            layers["camera"]
            and cur != full
            and contains(cur, tb, CAM["safe_margin"] * cur[2] / W)
            and all(
                v <= CAM["edge_ink"]
                for v in edge_ink(ink, cur, CAM["gutter_band"], W, H).values()
            )
        )
        if held:
            shot = cur
        elif not layers["camera"]:
            shot = None
        else:
            fr = [ink, stp["block"] or pad_block(tb), tb, W, H, cfg, pw, zr_shot]
            exit_b = 1.0 if stp["navigates"] else None
            shot = focus_rect(*fr, origin=cur, budget=budget, exit_budget=exit_b)[0]
            if shot is None:
                shot = focus_rect(*fr, origin=cur, exit_budget=exit_b)[0]
                if shot:
                    stp["travel"] = (
                        move_duration(cur, shot, 0.0, W, MOT) - budget + P["move"]
                    )
        stp["click_held"], stp["click_shot"] = held, shot
        cur = shot or full
        stp["type_rect"] = stp["land_rect"] = None
        if typ and layers["camera"]:
            if stp["navigates"]:
                res_box, modal = typ.get("modal") or typ["box"], typ.get("modal")
                ink_r = Ink(
                    capture_at(first(stp["id"], "typed")["t"]),
                    W,
                    H,
                    CAM["word_gap"],
                    modal,
                )
            else:
                res_box = (
                    st.get("modal") or st.get("box") or typ.get("modal") or typ["box"]
                )
                ink_r = Ink(capture_at(st["t"]), W, H, CAM["word_gap"], st.get("modal"))
            r = focus_rect(
                ink_r,
                res_box,
                typ["box"],
                W,
                H,
                cfg,
                pw,
                zr_shot,
                origin=cur,
                budget=P["open_modal"] + 0.35,
                exit_budget=1.0 if stp["navigates"] else None,
            )[0]
            stp["type_rect"] = r
            stp["type_move"] = move_duration(cur, r, 0.0, W, MOT) if r else 0.0
            cur = r or cur
        if stp["navigates"]:
            cur = full
            nxt = steps[k + 1] if k + 1 < len(steps) else None
            if layers["camera"]:
                ink_l = Ink(capture_at(st["t"]), W, H, CAM["word_gap"])
                lpw = max(pw, pill_width(nxt["caption"], cfg, a.font)) if nxt else pw
                if nxt:
                    nb = nxt["ck"].get("block") or pad_block(nxt["ck"]["box"])
                    r = focus_rect(
                        ink_l,
                        nb,
                        nxt["ck"]["box"],
                        W,
                        H,
                        cfg,
                        lpw,
                        zr_land,
                        origin=full,
                        budget=1.0,
                    )[0]
                else:
                    r = focus_rect(
                        ink_l,
                        None,
                        None,
                        W,
                        H,
                        cfg,
                        lpw,
                        zr_land,
                        prefer=ink_l.centroid(),
                        origin=full,
                        budget=1.0,
                    )[0]
                stp["land_rect"] = r
                cur = r or full

    segments, forbidden = [], []
    floors = {s["id"]: still + s.get("type_move", 0.0) for s in steps}

    def seg(src0: float, src1: float, dur: float, step: str, kind: str) -> None:
        segments.append(
            {"src0": src0, "src1": src1, "dur": dur, "step": step, "kind": kind}
        )

    seg(start_t, steps[0]["mv"]["t"], P["lead_in"], steps[0]["id"], "lead")
    for k, stp in enumerate(steps):
        s, mv, ck, st, typ = stp["id"], stp["mv"], stp["ck"], stp["st"], stp["typ"]

        def real(
            src0: float,
            src1: float,
            paced: float,
            floor: float = 0.0,
            slowed: bool = s in animated,
        ) -> float:
            """Output seconds of a post-click segment: its pacing value, or its own length at real speed when
            the step was slowed for capture."""
            return max((src1 - src0) / slow if slowed else paced, floor)

        seg(mv["t"], mv["t1"], max(P["move"], stp.get("travel", 0.0)), s, "move")
        seg(mv["t1"], ck["t"], P["pre_click"], s, "pre-click")
        if typ:
            typed = first(s, "typed")
            ms = stp["modal_at"]
            if ms is None:
                seg(
                    ck["t"],
                    typ["t"],
                    real(ck["t"], typ["t"], P["open_modal"]),
                    s,
                    "open",
                )
            else:
                frac = (ms - ck["t"]) / max(typ["t"] - ck["t"], 1e-9)
                seg(ck["t"], ms, real(ck["t"], ms, P["open_modal"] * frac), s, "open")
                seg(
                    ms,
                    typ["t"],
                    real(ms, typ["t"], P["open_modal"] * (1 - frac), floors[s]),
                    s,
                    "modal",
                )
            keys = [e["t"] for e in by[s] if e["name"] == "key"] or [typ["t"]]
            bounds = [typ["t"]] + keys[1:] + [typed["t"]]
            for k0, k1 in zip(bounds, bounds[1:]):
                seg(k0, k1, 1 / P["type_cps"], s, "type")
        if stp["navigates"]:
            t_act = typed["t"] if typ else ck["t"]
            press = t_act + 0.05
            seg(t_act, press, P["nav_press"], s, "press")
            r = stp["type_rect"] or stp["click_shot"]
            out_d = move_duration(r, full, 0.0, W, MOT) if r else 0.0
            seg(press, press, out_d + P["cam_clear"], s, "exit")
            stp["exit_ease"] = out_d
            forbidden.append((press + 1e-3, st["t"]))
        elif typ:
            seg(
                typed["t"],
                st["t"],
                real(typed["t"], st["t"], P["typed_to_settle"]),
                s,
                "results",
            )
        elif stp["stepped"]:
            sp = stp["stepped"]
            mid = sp["t"] + 0.5 / fps
            end = mid + sp["frames"] / fps
            segments[-1]["src1"] = mid
            seg(mid, end, sp["frames"] / fps, s, "stepped")
            seg(end, max(st["t"], end), P["typed_to_settle"], s, "settle")
        elif not stp["hover"]:
            seg(
                ck["t"],
                st["t"],
                real(ck["t"], st["t"], P["typed_to_settle"]),
                s,
                "settle",
            )
        nxt_mv = steps[k + 1]["mv"]["t"] if k + 1 < len(steps) else None
        lr = stp.get("land_rect")
        in_d = move_duration(full, lr, 0.0, W, MOT) if lr else 0.0
        stp["land_ease"] = in_d
        if stp["hover"]:
            held = stp["hover"].get("hold")
            dur = P["hold"] if held is None else held
        elif nxt_mv is None:
            dur = (P["after_cut"] + in_d if stp["navigates"] else 0.0) + P["end_hold"]
        elif stp["navigates"]:
            dur = max(P["hold"], P["after_cut"] + in_d + 1.0)
        else:
            longest_undrifted_hold = (
                cfg["quality_control"]["still_max"] - P["typed_to_settle"]
            )
            dur = min(P["hold"], longest_undrifted_hold) if crop else P["hold"]
        read = (
            read_seconds(stp["outcome"], CAP)
            if stp["outcome"] and layers["captions"]
            else 0.0
        )
        dur = max(dur, P["after_cut"] + in_d + read)
        seg(
            st["t"],
            nxt_mv if nxt_mv else min(st["t"] + (dur if stp["hover"] else 1.5), end_t),
            dur,
            s,
            "hold",
        )
        segments[-1]["read"] = round(read, 4)
    for e in ev:
        if e["name"] == "loading":
            forbidden.append((e["t"] - 0.2, e["t1"] + 0.2))
    segments[:] = [
        {**sg, "src0": p, "src1": q, "dur": d}
        for sg in segments
        for p, q, d in cut_segment(
            (sg["src0"], sg["src1"]),
            forbidden,
            sg["dur"],
            slow
            if sg["step"] in animated
            and sg["kind"] in ("open", "modal", "results", "settle")
            else None,
            floors[sg["step"]] if sg["kind"] == "modal" else 0.0,
        )
    ]

    def seg_idx(s, kind):
        return [
            j for j, sg in enumerate(segments) if sg["step"] == s and sg["kind"] == kind
        ]

    def retime():
        o = P["title"] if layers["title"] else 0.0
        for j, sg in enumerate(segments):
            sg["out0"] = round(o, 4)
            o += sg["dur"]
            if j + 1 < len(segments) and segments[j + 1]["kind"] == "stepped":
                o = math.ceil(o * fps - 1e-6) / fps
            sg["out1"] = round(o, 4)
            jump = j > 0 and abs(sg["src0"] - segments[j - 1]["src1"]) > 1e-3
            sg["transition_in"] = {"type": "cut"} if jump else None
        if layers["title"]:
            segments[0]["transition_in"] = {
                "type": "dip",
                "duration": P["title_dip"],
                "from": "title",
            }
        return o

    def step_start(k):
        return (
            segments[0]["out0"]
            if k == 0
            else segments[seg_idx(steps[k]["id"], "move")[0]]["out0"]
        )

    def hold_seg(k):
        return segments[seg_idx(steps[k]["id"], "hold")[0]]

    def caption_spans(total):
        caps = []
        for k, stp in enumerate(steps):
            nxt = step_start(k + 1) if k + 1 < len(steps) else total
            hs = hold_seg(k)
            end = hs["out0"] if stp["navigates"] or stp["outcome"] else nxt
            caps.append(
                {
                    "step": stp["id"],
                    "kind": "step",
                    "badge": str(k + 1),
                    "text": stp["caption"],
                    "span": [round(step_start(k), 4), round(end, 4)],
                }
            )
            if stp["outcome"]:
                after = P["after_cut"] + stp["land_ease"]
                caps.append(
                    {
                        "step": stp["id"],
                        "kind": "outcome",
                        "badge": "check",
                        "text": stp["outcome"],
                        "span": [round(hs["out0"] + after, 4), round(nxt, 4)],
                        "hold_through_end": k + 1 == len(steps),
                    }
                )
        return caps

    clips = {}
    if a.audio_dir and layers["narration"]:
        for stp in steps:
            for kind, name in (
                ("step", stp["id"]),
                ("outcome", f"{stp['id']}.outcome"),
                ("results", f"{stp['id']}.results"),
            ):
                c = load_clip(a.audio_dir, name)
                if c:
                    clips[(stp["id"], kind)] = c
    audio = []
    total = retime()
    captions = caption_spans(total)
    for _ in range(40):
        total = retime()
        captions = caption_spans(total)
        audio, prev_end = [], None
        for ci, c in enumerate(captions):
            lines = [(c["kind"], c["span"][0] + NAR["caption_lead"])]
            if c["kind"] == "step":
                rs = seg_idx(c["step"], "results")
                if rs:
                    lines.append(("results", segments[rs[0]]["out0"]))
            for kind, earliest in lines:
                clip = clips.get((c["step"], kind))
                if not clip:
                    continue
                f, trim, d = clip
                t0 = (
                    earliest
                    if prev_end is None
                    else max(earliest, prev_end + NAR["gap"])
                )
                audio.append(
                    {
                        "caption": ci,
                        "step": c["step"],
                        "kind": kind,
                        "file": f,
                        "trim": trim,
                        "start": round(t0, 4),
                        "duration": d,
                        "end": round(t0 + d, 4),
                    }
                )
                prev_end = t0 + d
        stretched = False
        for k, stp in enumerate(steps):
            mine = [x for x in audio if x["step"] == stp["id"]]
            if not mine:
                continue
            own = [x for x in mine if x["kind"] != "outcome"]
            if (stp["navigates"] or stp["outcome"]) and own:
                need = max(x["end"] for x in own) - (hold_seg(k)["out0"] - NAR["pad"])
                if need > 1e-3:
                    grow = seg_idx(stp["id"], "results") or seg_idx(stp["id"], "move")
                    segments[grow[0]]["dur"] += need
                    stretched = True
                    break
            limit = (
                total - NAR["end_pad"]
                if k + 1 == len(steps)
                else step_start(k + 1) - NAR["pad"]
            )
            need = max(x["end"] for x in mine) - limit
            if need > 1e-3:
                hold_seg(k)["dur"] += need
                stretched = True
                break
        if not stretched:
            break
    first_clip = {}
    for x in audio:
        first_clip.setdefault(x["caption"], x)
    for ci, x in first_clip.items():
        c = captions[ci]
        c["span"][0] = round(
            min(max(c["span"][0], x["start"] - NAR["caption_lead"]), c["span"][1]), 4
        )
    segments[:] = [sg for sg in segments if sg["dur"] > 1e-6]
    total = retime()

    def out_of(t: float, kind: str | None = None, step: str | None = None) -> float:
        for sg in segments:
            if (kind is None or (sg["kind"] == kind and sg["step"] == step)) and sg[
                "src0"
            ] <= t <= sg["src1"]:
                return sg["out0"] + (sg["out1"] - sg["out0"]) * (t - sg["src0"]) / max(
                    sg["src1"] - sg["src0"], 1e-9
                )
        raise ValueError(t)

    def src_of(t_out):
        sg = next((s for s in segments if t_out < s["out1"]), segments[-1])
        u = min(
            max((t_out - sg["out0"]) / max(sg["out1"] - sg["out0"], 1e-9), 0.0), 1.0
        )
        return sg["src0"] + (sg["src1"] - sg["src0"]) * u

    cuts = [
        sg["out0"]
        for sg in segments[1:]
        if sg["transition_in"] and sg["transition_in"]["type"] == "cut"
    ]
    nav_cuts = [hold_seg(k)["out0"] for k, stp in enumerate(steps) if stp["navigates"]]

    def capture_idx(st):
        i = max(0, bisect.bisect_right(ftimes, st) - 1)
        for a0, a1 in forbidden:
            if a0 < ftimes[i] < a1:
                i = min(bisect.bisect_left(ftimes, a1), len(frames) - 1)
        return i

    state_cuts, prev = [], None
    for fi in range(
        math.ceil(segments[0]["out0"] * fps - 1e-6), math.ceil(total * fps)
    ):
        t = fi / fps
        i = capture_idx(src_of(t))
        if (
            prev is not None
            and i != prev
            and not any(t - 1 / fps < c <= t + 1e-6 for c in cuts)
            and (
                frames[i].get("digest") is None
                or frames[i].get("digest") != frames[prev].get("digest")
            )
            and page_change(cap / frames[i]["file"], cap / frames[prev]["file"])
            >= change_min
        ):
            state_cuts.append(t)
        prev = i

    def ink_over(a0, a1, step=0.1):
        """Union of the content ink of every capture shown in output span [a0, a1], sampled as the
        caption check samples it."""
        keys, t = [], a0
        while t <= a1 + 1e-9:
            s_t = src_of(t)
            keys.append((capture_at(s_t), mask_at(s_t)))
            t += step
        return union_ink(keys, W, H, CAM["word_gap"])

    inks = {}

    def anchor_area(r, name, pw):
        """The page area (x0, y0, x1, y1) under caption anchor `name`, padded by captions.clear, while the
        camera shows rect r."""
        ax, ay, aw, ah = anchor_box(name, pw, W, H, cfg)
        z, k_ = W / r[2], CAP["clear"]
        return (
            r[0] + (ax - k_) / z,
            r[1] + (ay - k_) / z,
            r[0] + (ax + aw + k_) / z,
            r[1] + (ay + ah + k_) / z,
        )

    def anchor_clear(r0, r1, m0, m1, a0, a1, pw, step=0.1):
        """Whether one caption anchor stays on empty page at every caption sample of [a0, a1] while
        the camera holds r0, eases to r1 over [m0, m1] and holds r1."""
        occ = dict.fromkeys(CAP["anchors"], 0.0)
        t = a0
        while t <= a1 + 1e-9:
            u = smooth((t - m0) / (m1 - m0))
            r = [p + (q - p) * u for p, q in zip(r0, r1)]
            s_t = src_of(t)
            key = (capture_at(s_t), tuple(mask_at(s_t) or ()) or None)
            if key not in inks:
                inks[key] = Ink(key[0], W, H, CAM["word_gap"], key[1])
            for name in occ:
                occ[name] = max(occ[name], inks[key].count(*anchor_area(r, name, pw)))
            t += step
        return min(occ.values()) <= CAM["edge_ink"]

    plan = []
    for k, stp in enumerate(steps):
        t_move = step_start(k) if k else segments[0]["out0"]
        if not stp["click_held"]:
            plan.append((t_move, stp["click_shot"] or full, "click"))
        if stp.get("type_rect"):
            md = seg_idx(stp["id"], "modal")
            t_type = (
                segments[md[0]]["out0"] + still
                if md
                else segments[seg_idx(stp["id"], "open")[0]]["out0"]
            )
            plan.append((t_type, stp["type_rect"], "type"))
        if stp["navigates"]:
            ex = seg_idx(stp["id"], "exit")
            if ex and (stp["type_rect"] or stp["click_shot"]):
                plan.append((segments[ex[0]]["out0"], full, "exit"))
            if stp.get("land_rect"):
                plan.append(
                    (hold_seg(k)["out0"] + P["after_cut"], stp["land_rect"], "land")
                )
    cam = [{"t": 0.0, "rect": full}]
    cur, t_free = full, 0.0
    for t0, rect, kind in plan:
        if rect == cur:
            continue
        d = move_duration(cur, rect, 0.0, W, MOT)
        t0 = max(t0, t_free + (still if t_free > 0 else 0.0))
        for s in state_cuts:
            if t0 - still < s < t0 + d + still:
                t0 = s + still
        cam += [{"t": round(t0, 4), "rect": cur}, {"t": round(t0 + d, 4), "rect": rect}]
        cur, t_free = rect, t0 + d

    def breathe(r, a0, a1, ranges, center):
        """A hold no move leads into (it starts at a cut, so a push-in reverses nothing) where no drift
        can hold until the next move (a wider caption arrives meanwhile, say): push in, and ease back
        to r before the next caption starts, so the following shots are unchanged."""
        b = min(
            [c["span"][0] for c in captions if a0 + still < c["span"][0] < a1] or [a1]
        )
        pw = max(
            [
                pill_width(c["text"], cfg, a.font)
                for c in captions
                if c["span"][0] < b and c["span"][1] > a0
            ]
            or [0]
        )
        ink = ink_over(a0, b)
        z = W / r[2]
        targets = [s["ck"]["box"] for s in steps if a0 <= out_of(s["ck"]["t"]) <= b]
        for zr in ranges:
            cand = focus_rect(ink, None, None, W, H, cfg, pw, zr, prefer=center)[0]
            if (
                not cand
                or abs(W / cand[2] - z) < 0.02
                or not all(
                    in_shot(cand, tb, W, H, CAM["safe_margin"] * cand[2] / W)
                    for tb in targets
                )
            ):
                continue
            d_in, d_out = (
                move_duration(r, cand, 0.0, W, MOT),
                move_duration(cand, r, 0.0, W, MOT),
            )
            t_in, t_out = a0 + still, b - still - d_out
            if t_out - (t_in + d_in) < still:
                continue
            if anchor_clear(r, cand, t_in, t_in + d_in, a0, t_out, pw) and anchor_clear(
                cand, r, t_out, t_out + d_out, t_out, b, pw
            ):
                cam.extend(
                    {"t": round(t, 4), "rect": q}
                    for t, q in (
                        (t_in, r),
                        (t_in + d_in, cand),
                        (t_out, cand),
                        (t_out + d_out, r),
                    )
                )
                return

    still_max = cfg["quality_control"]["still_max"]
    keys = sorted(cam, key=lambda c: c["t"])
    moves_t = [
        (p["t"], q["t"], p["rect"], q["rect"])
        for p, q in zip(keys, keys[1:])
        if p["rect"] != q["rect"]
    ]
    gaps, prev_end, prev_rect, before = [], 0.0, full, None
    for m0, m1, r0, r in moves_t + [(total, total, None, None)]:
        gaps.append((prev_end, m0, prev_rect, before))
        prev_end, prev_rect, before = m1, r if r else prev_rect, r0
    moves_t = [(m0, m1, r) for m0, m1, _, r in moves_t]
    travel = []
    for m in moves if layers["cursor"] else []:
        try:
            if m["from"] != m["to"]:
                travel.append((out_of(m["t"]), out_of(m["t1"])))
        except ValueError:
            continue

    def longest_still(a0, a1):
        t, best = a0, 0.0
        for m0, m1 in sorted(travel):
            if m1 > a0 and m0 < a1:
                best, t = max(best, m0 - t), max(t, m1)
        return max(best, a1 - t)

    def keeps_direction(rb, r, cand):
        """A drift continues the move that brought the camera to r (rb -> r): it never reverses
        its zoom or its pan within one hold."""

        def c(q):
            return q[0] + q[2] / 2, q[1] + q[3] / 2

        dz0, dz1 = math.log(rb[2] / r[2]), math.log(r[2] / cand[2])
        (x0, y0), (x1, y1), (x2, y2) = c(rb), c(r), c(cand)
        return dz0 * dz1 >= 0 and (x1 - x0) * (x2 - x1) + (y1 - y0) * (y2 - y1) >= 0

    for g0, g1, r, rb in gaps:
        if g0 < segments[0]["out0"] - 1e-6:
            g0 = segments[0]["out0"]
        bounds = [g0] + sorted(c for c in cuts + state_cuts if g0 < c < g1) + [g1]
        for a0, a1 in zip(bounds, bounds[1:]):
            if (
                longest_still(a0, a1) <= still_max - 0.1
                or not layers["camera"]
                or any(abs(a1 - c) < 1e-3 for c in nav_cuts)
            ):
                continue
            ink = ink_over(a0, a1)
            z = W / r[2]
            center = (r[0] + r[2] / 2, r[1] + r[3] / 2)
            pw = max(
                [
                    pill_width(c["text"], cfg, a.font)
                    for c in captions
                    if c["span"][0] < a1 and c["span"][1] > a0
                ]
                or [0]
            )
            t_s, t_e = a0 + still, a1 - still
            if t_e - t_s < MOT["min_move_duration"]:
                continue
            nxt = next(
                ((m0, m1, r1) for m0, m1, r1 in moves_t if m0 >= a1 - 1e-6), None
            )
            ranges = [
                (zz - 0.02, zz + 0.02)
                for zz in (
                    min(max(z * f**s, 1.0), CAM["zmax"])
                    for f in (CAM["drift"], CAM["drift"] ** 0.5, CAM["drift"] ** 1.5)
                    for s in (1, -1)
                )
                if abs(zz - z) >= 0.02
            ]
            if z * CAM["drift"] < CAM["landing_zoom"]:
                ranges.append((z * CAM["drift"], CAM["landing_zoom"]))
            hold_end = nxt[0] if nxt else total
            targets = [
                s["ck"]["box"] for s in steps if a0 <= out_of(s["ck"]["t"]) <= hold_end
            ]
            cands = []
            for zr in ranges:
                cand, _, _ = focus_rect(
                    ink, None, None, W, H, cfg, pw, zr, prefer=center
                )
                if (
                    not cand
                    or abs(W / cand[2] - z) < 0.02
                    or t_e - t_s < move_duration(r, cand, 0.0, W, MOT)
                ):
                    continue
                if not all(
                    in_shot(cand, tb, W, H, CAM["safe_margin"] * cand[2] / W)
                    for tb in targets
                ):
                    continue
                if (
                    nxt
                    and move_duration(cand, nxt[2], 0.0, W, MOT)
                    > nxt[1] - nxt[0] + 1e-3
                ):
                    continue
                if anchor_clear(r, cand, t_s, t_e, a0, a1, pw):
                    cands.append(cand)
            onward = [
                c for c in cands if rb is None or a0 != g0 or keeps_direction(rb, r, c)
            ]
            tgt = (onward or cands or [None])[0]
            if not tgt:
                if rb is None or a0 != g0:
                    breathe(r, a0, a1, ranges, center)
                continue
            cam += [{"t": round(t_s, 4), "rect": r}, {"t": round(t_e, 4), "rect": tgt}]
            for c in cam:
                if (
                    t_e + 1e-6 < c["t"] <= (nxt[0] if nxt else total) + 1e-6
                    and c["rect"] == r
                ):
                    c["rect"] = tgt
            r = tgt
    cam.sort(key=lambda c: c["t"])

    def rect_at(t):
        for p, q in zip(cam, cam[1:]):
            if p["t"] <= t <= q["t"]:
                u = 0 if q["t"] == p["t"] else smooth((t - p["t"]) / (q["t"] - p["t"]))
                return [
                    p["rect"][j] + (q["rect"][j] - p["rect"][j]) * u for j in range(4)
                ]
        return cam[-1]["rect"]

    last_nav = steps[-1]["navigates"]
    hidden_from = hold_seg(len(steps) - 1)["out0"] if last_nav else None

    def cursor_at(st):
        pos = (moves[0]["from"]["x"], moves[0]["from"]["y"])
        for m in moves:
            if st < m["t"]:
                break
            if st <= m["t1"]:
                return cursor_point(
                    m["from"],
                    m["to"],
                    m.get("bow"),
                    (st - m["t"]) / max(m["t1"] - m["t"], 1e-9),
                )
            pos = (m["to"]["x"], m["to"]["y"])
        return pos

    def caption_mask(stp, s_t):
        """A typing step's modal is the only content from the click that opens it (the camera frames
        the modal from then on); otherwise whatever content mask is open at s_t."""
        if stp["typ"] and s_t >= stp["ck"]["t"]:
            if not stp["navigates"]:
                return stp["st"].get("modal") or stp["typ"].get("modal")
            if s_t <= first(stp["id"], "typed")["t"] + 0.05:
                return stp["typ"].get("modal")
        return mask_at(s_t)

    for c in captions:
        w = pill_width(c["text"], cfg, a.font)
        stp = next(s for s in steps if s["id"] == c["step"])
        occ = {name: 0.0 for name in CAP["anchors"]}
        t = c["span"][0]
        while t <= c["span"][1]:
            r = rect_at(t)
            s_t = src_of(t)
            ink = Ink(capture_at(s_t), W, H, CAM["word_gap"], caption_mask(stp, s_t))
            for name in CAP["anchors"]:
                x0, y0, x1, y1 = anchor_area(r, name, w)
                hit = ink.count(x0, y0, x1, y1)
                if c["kind"] == "step":
                    tb = stp["target_box"]
                    if not (
                        tb[0] + tb[2] < x0
                        or tb[0] > x1
                        or tb[1] + tb[3] < y0
                        or tb[1] > y1
                    ):
                        hit += 1e3
                if hidden_from is None or t < hidden_from:
                    cx, cy = cursor_at(s_t)
                    if x0 - 20 <= cx <= x1 + 4 and y0 - 30 <= cy <= y1 + 4:
                        hit += 1e3
                occ[name] = max(occ[name], hit)
            t += 0.1
        name = next(
            (n for n in CAP["anchors"] if occ[n] <= CAM["edge_ink"]),
            min(occ, key=occ.get),
        )
        c["slot"], c["box"], c["anchor_occupancy"] = (
            name,
            list(anchor_box(name, w, W, H, cfg)),
            {k: round(v, 1) for k, v in occ.items()},
        )
        if layers["captions"] and occ[name] > CAM["edge_ink"]:
            errs.append(
                f"caption {c['text']!r} has no empty anchor ({c['anchor_occupancy']})"
            )

    for sg in segments:
        for a0, a1 in forbidden:
            if (
                sg["src1"] > sg["src0"]
                and sg["src0"] < a1 - 1e-6
                and sg["src1"] > a0 + 1e-6
            ):
                errs.append(
                    f"{sg['kind']}/{sg['step']} shows source inside a navigation or loading window"
                )
    cmoves = [
        (p["t"], q["t"], p["rect"], q["rect"])
        for p, q in zip(cam, cam[1:])
        if p["rect"] != q["rect"]
    ]
    for m0, m1, r0, r1 in cmoves:
        if m1 - m0 < move_duration(r0, r1, 0.0, W, MOT) / 1.02 - 1e-3:
            errs.append(
                f"camera move {m0:.2f}-{m1:.2f}s is faster than the motion limits allow"
            )
    for (_, a1, _, _), (b0, _, _, _) in zip(cmoves, cmoves[1:]):
        if b0 - a1 < still - 1e-3:
            errs.append(
                f"camera rests only {b0 - a1:.2f}s between moves at {a1:.2f}s (min {still})"
            )
    for c in cuts:
        for m0, m1, _, _ in cmoves:
            if m0 < c - 1e-6 and m1 > c - P["cam_clear"] + 1e-3:
                errs.append(f"cut at {c:.2f}s while the camera moves")
    for s in state_cuts:
        for m0, m1, _, _ in cmoves:
            if m0 < s + 2.5 / fps and m1 > s - 3.5 / fps:
                errs.append(
                    f"camera moves {m0:.2f}-{m1:.2f}s across the in-page change at {s:.2f}s"
                )
    for c in nav_cuts:
        r = rect_at(c - 1e-3)
        if layers["camera"] and abs(W / r[2] - 1.0) > 1e-3:
            errs.append(
                f"navigation cut at {c:.2f}s taken at {W / r[2]:.2f}x, not 1.0x"
            )
    for stp in steps:
        r = rect_at(out_of(stp["ck"]["t"]))
        if layers["camera"] and not in_shot(
            r, stp["target_box"], W, H, CAM["safe_margin"] * r[2] / W / 2
        ):
            errs.append(
                f"{stp['id']} click target is not in shot with headroom at its click"
            )
    for stp in steps:
        for key in ("click_shot", "type_rect", "land_rect"):
            r = stp.get(key)
            if r:
                if key == "click_shot":
                    mask = mask_at(stp["ck"]["t"])
                elif key == "type_rect":
                    mask = (
                        stp["typ"].get("modal")
                        if stp["navigates"]
                        else stp["st"].get("modal")
                    )
                else:
                    mask = None
                ink = Ink(
                    capture_at(
                        stp["st"]["t"] if key == "land_rect" else stp["ck"]["t"]
                    ),
                    W,
                    H,
                    CAM["word_gap"],
                    mask,
                )
                bad = {
                    e: v
                    for e, v in edge_ink(ink, r, CAM["gutter_band"], W, H).items()
                    if v > CAM["edge_ink"]
                }
                if bad:
                    errs.append(f"{stp['id']} {key} cuts content at {bad}")
    for stp in steps:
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
        "fps": fps,
        "dsf": dsf,
        "output_scale": round(out_scale, 6),
        "crop": crop,
        "total": round(total, 4),
        "style": a.style,
        "layers": layers,
        "config": cfg,
        "forbidden_source": [[round(x, 4), round(y, 4)] for x, y in forbidden],
        "content_masks": content_masks,
        "title": {
            "text": script.get("title", ""),
            "subtitle": script.get("subtitle", ""),
            "duration": P["title"] if layers["title"] else 0.0,
        },
        "caption_style": {
            "height": CAP["pill_h"],
            "fade": CAP["fade"],
            "font_size": CAP["font_size"],
            "font": a.font,
            "background": [17, 20, 28],
            "text": [255, 255, 255],
            "margin": CAP["margin"],
        },
        "segments": [{k: v for k, v in sg.items() if k != "dur"} for sg in segments],
        "cuts": [round(c, 4) for c in cuts],
        "nav_cuts": [round(c, 4) for c in nav_cuts],
        "camera": cam,
        "cursor": {
            "start": moves[0]["from"],
            "moves": [
                {k: e[k] for k in ("t", "t1", "from", "to", "bow") if k in e}
                for e in moves
            ],
            "kinds": [
                {"t": e["t"], "kind": e["kind"]} for e in ev if e["name"] == "cursor"
            ],
            "clicks": [
                {"t": e["t"], "x": e["x"], "y": e["y"], "box": e["box"]}
                for e in ev
                if e["name"] == "click"
            ],
            "hidden_from": hidden_from,
        },
        "captions": captions,
        "audio": audio,
        "steps": [
            {
                "id": s["id"],
                "caption": s["caption"],
                "outcome": s["outcome"],
                "navigates": s["navigates"],
                "target_box": s["target_box"],
                "click_t": s["ck"]["t"],
                "click_out": round(out_of(s["ck"]["t"]), 4),
            }
            for s in steps
        ],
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
        unshot = [s["id"] for s in steps if layers["camera"] and not s["click_shot"]]
        if unshot:
            print(
                f"shot search: no click shot passed for {', '.join(unshot)} at any zoom from {CAM['zmin_shot']}x "
                f"to {CAM['zmax']}x (every candidate rect crosses content at an edge, leaves no empty caption "
                "anchor or is out of reach), so the camera stays at 1.0x for those clicks"
            )
        return 1
    Path(a.out).write_text(json.dumps(edl, indent=1))
    print(
        f"edl: {len(steps)} steps, {len(segments)} segments, {len(cam)} camera keys, {total:.2f}s -> {a.out}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
