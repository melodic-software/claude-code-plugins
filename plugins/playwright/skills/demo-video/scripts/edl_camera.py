"""Camera track assembly, stillness-drift synthesis, caption placement, and EDL rule checks."""

from __future__ import annotations

import itertools
import math
from dataclasses import dataclass
from typing import Any


@dataclass(frozen=True)
class CameraHelpers:
    """Injected geometry and analysis callables from build_edl/demo_common."""

    focus_rect: Any
    focus_page: Any
    focus_request: Any
    move_duration: Any
    in_shot: Any
    edge_ink: Any
    ink_cls: Any
    union_ink: Any
    pill_width: Any
    anchor_box: Any
    smooth: Any
    cursor_point: Any
    source_rules: Any
    camera_rules: Any


def rect_at(cam: list[dict[str, Any]], t: float, smooth_fn: Any) -> list[float]:
    for p, q in itertools.pairwise(cam):
        if p["t"] <= t <= q["t"]:
            u = 0 if q["t"] == p["t"] else smooth_fn((t - p["t"]) / (q["t"] - p["t"]))
            return [p["rect"][j] + (q["rect"][j] - p["rect"][j]) * u for j in range(4)]
    return cam[-1]["rect"]


def cursor_at(
    moves: list[dict[str, Any]], st: float, cursor_point_fn: Any
) -> tuple[float, ...]:
    pos: tuple[float, ...] = (moves[0]["from"]["x"], moves[0]["from"]["y"])
    for m in moves:
        if st < m["t"]:
            break
        if st <= m["t1"]:
            return cursor_point_fn(
                m["from"],
                m["to"],
                m.get("bow"),
                (st - m["t"]) / max(m["t1"] - m["t"], 1e-9),
            )
        pos = (m["to"]["x"], m["to"]["y"])
    return pos


def build_base_camera(
    ctx: Any,
    segments: list[dict[str, Any]],
    line: Any,
    state_cuts: list[float],
    helpers: CameraHelpers,
) -> list[dict[str, Any]]:
    p_cfg, mot_cfg = ctx.cfg["pacing"], ctx.cfg["motion"]
    plan: list[tuple[float, list[float], str]] = []
    for k, stp in enumerate(ctx.steps):
        t_move = line.step_start(k) if k else segments[0]["out0"]
        if not stp["click_held"]:
            plan.append((t_move, stp["click_shot"] or ctx.full, "click"))
        if stp.get("type_rect"):
            md: list[int] = line.seg_idx(stp["id"], "modal")
            open_idx: list[int] = line.seg_idx(stp["id"], "open")
            t_type: float = (
                segments[md[0]]["out0"] + ctx.still
                if md
                else segments[open_idx[0]]["out0"]
            )
            plan.append((t_type, stp["type_rect"], "type"))
        if stp["navigates"]:
            ex: list[int] = line.seg_idx(stp["id"], "exit")
            if ex and (stp["type_rect"] or stp["click_shot"]):
                plan.append((segments[ex[0]]["out0"], ctx.full, "exit"))
            if stp.get("land_rect"):
                plan.append(
                    (
                        line.hold_seg(k)["out0"] + p_cfg["after_cut"],
                        stp["land_rect"],
                        "land",
                    )
                )
    cam: list[dict[str, Any]] = [{"t": 0.0, "rect": ctx.full}]
    cur, t_free = ctx.full, 0.0
    for t0, rect, _kind in plan:
        if rect == cur:
            continue
        d = helpers.move_duration(cur, rect, 0.0, ctx.width, mot_cfg)
        t0 = max(t0, t_free + (ctx.still if t_free > 0 else 0.0))
        for s in state_cuts:
            if t0 - ctx.still < s < t0 + d + ctx.still:
                t0 = s + ctx.still
        cam += [{"t": round(t0, 4), "rect": cur}, {"t": round(t0 + d, 4), "rect": rect}]
        cur, t_free = rect, t0 + d
    return cam


def _ink_over(ctx: Any, line: Any, a0: float, a1: float, helpers: CameraHelpers) -> Any:
    """Union of the content ink of every capture shown in output span [a0, a1]."""
    keys: list[tuple[Any, Any]] = []
    t = a0
    while t <= a1 + 1e-9:
        s_t = line.src_of(t)
        keys.append((ctx.capture_at(s_t), ctx.mask_at(s_t)))
        t += 0.1
    return helpers.union_ink(keys, ctx.width, ctx.height, ctx.cfg["camera"]["word_gap"])


def _anchor_clear(
    ctx: Any,
    line: Any,
    spans: tuple[tuple[Any, Any], tuple[float, float], tuple[float, float]],
    pw: int,
    helpers: CameraHelpers,
) -> bool:
    """Whether one caption anchor stays on empty page across [a0, a1]."""
    (r0, r1), (m0, m1), (a0, a1) = spans
    cam_cfg, cap_cfg = ctx.cfg["camera"], ctx.cfg["captions"]
    occ: dict[str, float] = dict.fromkeys(cap_cfg["anchors"], 0.0)
    t = a0
    while t <= a1 + 1e-9:
        u = helpers.smooth((t - m0) / (m1 - m0))
        r = [p + (q - p) * u for p, q in zip(r0, r1, strict=True)]
        s_t = line.src_of(t)
        key = (ctx.capture_at(s_t), tuple(ctx.mask_at(s_t) or ()) or None)
        if key not in ctx.inks:
            ctx.inks[key] = helpers.ink_cls(
                key[0], ctx.width, ctx.height, cam_cfg["word_gap"], key[1]
            )
        for name in occ:
            occ[name] = max(
                occ[name], ctx.inks[key].count(*ctx.anchor_area(r, name, pw))
            )
        t += 0.1
    return min(occ.values()) <= cam_cfg["edge_ink"]


def _try_move_span(line: Any, m: dict[str, Any]) -> tuple[float, float] | None:
    if m["from"] == m["to"]:
        return None
    try:
        return line.out_of(m["t"]), line.out_of(m["t1"])
    except ValueError:
        return None


def _keeps_direction(rb: list[float], r: list[float], cand: list[float]) -> bool:
    """A drift continues the move that brought the camera to r (rb -> r)."""

    def center(q: list[float]) -> tuple[float, float]:
        return q[0] + q[2] / 2, q[1] + q[3] / 2

    dz0, dz1 = math.log(rb[2] / r[2]), math.log(r[2] / cand[2])
    (x0, y0), (x1, y1), (x2, y2) = center(rb), center(r), center(cand)
    return dz0 * dz1 >= 0 and (x1 - x0) * (x2 - x1) + (y1 - y0) * (y2 - y1) >= 0


def _drift_ranges(z: float, cam_cfg: dict[str, Any]) -> list[tuple[float, float]]:
    ranges = [
        (zz - 0.02, zz + 0.02)
        for zz in (
            min(max(z * f**s, 1.0), cam_cfg["zmax"])
            for f in (
                cam_cfg["drift"],
                cam_cfg["drift"] ** 0.5,
                cam_cfg["drift"] ** 1.5,
            )
            for s in (1, -1)
        )
        if abs(zz - z) >= 0.02
    ]
    if z * cam_cfg["drift"] < cam_cfg["landing_zoom"]:
        ranges.append((z * cam_cfg["drift"], cam_cfg["landing_zoom"]))
    return ranges


def _longest_still(travel: list[tuple[float, float]], a0: float, a1: float) -> float:
    t, best = a0, 0.0
    for m0, m1 in travel:
        if m1 > a0 and m0 < a1:
            best, t = max(best, m0 - t), max(t, m1)
    return max(best, a1 - t)


def _breathe(
    ctx: Any,
    cam: list[dict[str, Any]],
    timeline_data: tuple[Any, list[dict[str, Any]]],
    spec: tuple[
        list[float], float, float, list[tuple[float, float]], tuple[float, float]
    ],
    helpers: CameraHelpers,
) -> None:
    """Push in and ease back before the next caption starts on a cut-anchored hold."""
    line, captions = timeline_data
    r, a0, a1, ranges, center = spec
    cam_cfg, mot_cfg = ctx.cfg["camera"], ctx.cfg["motion"]
    b = min(
        [c["span"][0] for c in captions if a0 + ctx.still < c["span"][0] < a1] or [a1]
    )
    pw = max(
        [
            helpers.pill_width(c["text"], ctx.cfg, ctx.args.font)
            for c in captions
            if c["span"][0] < b and c["span"][1] > a0
        ]
        or [0]
    )
    ink = _ink_over(ctx, line, a0, b, helpers)
    z = ctx.width / r[2]
    targets = [
        s["ck"]["box"] for s in ctx.steps if a0 <= line.out_of(s["ck"]["t"]) <= b
    ]
    for zr in ranges:
        cand = helpers.focus_rect(
            helpers.focus_page(
                ink=ink, size=(ctx.width, ctx.height), cfg=ctx.cfg, pill_w=pw
            ),
            helpers.focus_request(zrange=zr, prefer=center),
        )[0]
        if (
            not cand
            or abs(ctx.width / cand[2] - z) < 0.02
            or not all(
                helpers.in_shot(
                    cand,
                    tb,
                    ctx.width,
                    ctx.height,
                    cam_cfg["safe_margin"] * cand[2] / ctx.width,
                )
                for tb in targets
            )
        ):
            continue
        d_in, d_out = (
            helpers.move_duration(r, cand, 0.0, ctx.width, mot_cfg),
            helpers.move_duration(cand, r, 0.0, ctx.width, mot_cfg),
        )
        t_in, t_out = a0 + ctx.still, b - ctx.still - d_out
        if t_out - (t_in + d_in) < ctx.still:
            continue
        if _anchor_clear(
            ctx, line, ((r, cand), (t_in, t_in + d_in), (a0, t_out)), pw, helpers
        ) and _anchor_clear(
            ctx, line, ((cand, r), (t_out, t_out + d_out), (t_out, b)), pw, helpers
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


def _drift_candidates(
    ctx: Any,
    line: Any,
    span_info: tuple[list[float], float, float, Any, int],
    ranges: list[tuple[float, float]],
    helpers: CameraHelpers,
) -> list[list[float]]:
    r, a0, a1, nxt, pw = span_info
    cam_cfg, mot_cfg = ctx.cfg["camera"], ctx.cfg["motion"]
    ink = _ink_over(ctx, line, a0, a1, helpers)
    z = ctx.width / r[2]
    center = (r[0] + r[2] / 2, r[1] + r[3] / 2)
    t_s, t_e = a0 + ctx.still, a1 - ctx.still
    hold_end = nxt[0] if nxt else line.total
    targets = [
        s["ck"]["box"] for s in ctx.steps if a0 <= line.out_of(s["ck"]["t"]) <= hold_end
    ]
    cands: list[list[float]] = []
    for zr in ranges:
        cand, _, _ = helpers.focus_rect(
            helpers.focus_page(
                ink=ink, size=(ctx.width, ctx.height), cfg=ctx.cfg, pill_w=pw
            ),
            helpers.focus_request(zrange=zr, prefer=center),
        )
        if (
            not cand
            or abs(ctx.width / cand[2] - z) < 0.02
            or t_e - t_s < helpers.move_duration(r, cand, 0.0, ctx.width, mot_cfg)
        ):
            continue
        if not all(
            helpers.in_shot(
                cand,
                tb,
                ctx.width,
                ctx.height,
                cam_cfg["safe_margin"] * cand[2] / ctx.width,
            )
            for tb in targets
        ):
            continue
        if (
            nxt
            and helpers.move_duration(cand, nxt[2], 0.0, ctx.width, mot_cfg)
            > nxt[1] - nxt[0] + 1e-3
        ):
            continue
        if _anchor_clear(ctx, line, ((r, cand), (t_s, t_e), (a0, a1)), pw, helpers):
            cands.append(cand)
    return cands


def _apply_drift_span(
    ctx: Any,
    cam: list[dict[str, Any]],
    span_state: tuple[float, float, float, list[float], Any],
    timeline_data: tuple[
        Any, list[dict[str, Any]], list[tuple[float, float, list[float]]]
    ],
    helpers: CameraHelpers,
) -> list[float]:
    g0, a0, a1, r, rb = span_state
    line, captions, moves_t_short = timeline_data
    cam_cfg, mot_cfg = ctx.cfg["camera"], ctx.cfg["motion"]
    t_s, t_e = a0 + ctx.still, a1 - ctx.still
    if t_e - t_s < mot_cfg["min_move_duration"]:
        return r
    z = ctx.width / r[2]
    center = (r[0] + r[2] / 2, r[1] + r[3] / 2)
    pw = max(
        [
            helpers.pill_width(c["text"], ctx.cfg, ctx.args.font)
            for c in captions
            if c["span"][0] < a1 and c["span"][1] > a0
        ]
        or [0]
    )
    nxt = next(
        ((m0, m1, r1) for m0, m1, r1 in moves_t_short if m0 >= a1 - 1e-6),
        None,
    )
    ranges = _drift_ranges(z, cam_cfg)
    cands = _drift_candidates(ctx, line, (r, a0, a1, nxt, pw), ranges, helpers)
    onward = [c for c in cands if rb is None or a0 != g0 or _keeps_direction(rb, r, c)]
    tgt = (onward or cands or [None])[0]
    if not tgt:
        if rb is None or a0 != g0:
            _breathe(ctx, cam, (line, captions), (r, a0, a1, ranges, center), helpers)
        return r
    cam += [{"t": round(t_s, 4), "rect": r}, {"t": round(t_e, 4), "rect": tgt}]
    for c in cam:
        if (
            t_e + 1e-6 < c["t"] <= (nxt[0] if nxt else line.total) + 1e-6
            and c["rect"] == r
        ):
            c["rect"] = tgt
    return tgt


def add_stillness_drifts(
    ctx: Any,
    cam: list[dict[str, Any]],
    timeline_data: tuple[list[dict[str, Any]], Any, list[dict[str, Any]]],
    cut_and_moves: tuple[
        tuple[list[float], list[float], list[float]], list[dict[str, Any]]
    ],
    helpers: CameraHelpers,
) -> None:
    segments, line, captions = timeline_data
    (cuts, nav_cuts, state_cuts), moves = cut_and_moves
    still_max = ctx.cfg["quality_control"]["still_max"]
    keys = sorted(cam, key=lambda c: c["t"])
    moves_t = [
        (p["t"], q["t"], p["rect"], q["rect"])
        for p, q in itertools.pairwise(keys)
        if p["rect"] != q["rect"]
    ]
    gaps: list[tuple[float, float, list[float], Any]] = []
    prev_end, prev_rect, before = 0.0, ctx.full, None
    for m0, m1, r0, r in [*moves_t, (line.total, line.total, None, None)]:
        gaps.append((prev_end, m0, prev_rect, before))
        prev_end, prev_rect, before = m1, r if r else prev_rect, r0
    moves_t_short = [(m0, m1, r) for m0, m1, _, r in moves_t]
    travel = sorted(
        span
        for m in (moves if ctx.layers["cursor"] else [])
        if (span := _try_move_span(line, m)) is not None
    )
    all_cuts = cuts + state_cuts
    for g0, g1, r, rb in gaps:
        g0 = max(g0, segments[0]["out0"]) if g0 < segments[0]["out0"] - 1e-6 else g0
        bounds = [g0, *sorted(c for c in all_cuts if g0 < c < g1), g1]
        for a0, a1 in itertools.pairwise(bounds):
            if (
                _longest_still(travel, a0, a1) <= still_max - 0.1
                or not ctx.layers["camera"]
                or any(abs(a1 - c) < 1e-3 for c in nav_cuts)
            ):
                continue
            r = _apply_drift_span(
                ctx,
                cam,
                (g0, a0, a1, r, rb),
                (line, captions, moves_t_short),
                helpers,
            )
    cam.sort(key=lambda c: c["t"])


def _caption_mask(ctx: Any, stp: dict[str, Any], s_t: float) -> Any:
    if stp["typ"] and s_t >= stp["ck"]["t"]:
        if not stp["navigates"]:
            return stp["st"].get("modal") or stp["typ"].get("modal")
        if s_t <= ctx.replay.first(stp["id"], "typed")["t"] + 0.05:
            return stp["typ"].get("modal")
    return ctx.mask_at(s_t)


def place_captions(
    ctx: Any,
    cam: list[dict[str, Any]],
    line: Any,
    captions_and_cursor: tuple[
        list[dict[str, Any]], list[dict[str, Any]], float | None
    ],
    helpers: CameraHelpers,
) -> list[str]:
    captions, moves, hidden_from = captions_and_cursor
    cam_cfg, cap_cfg = ctx.cfg["camera"], ctx.cfg["captions"]
    errs: list[str] = []
    for c in captions:
        w = helpers.pill_width(c["text"], ctx.cfg, ctx.args.font)
        stp = next(s for s in ctx.steps if s["id"] == c["step"])
        occ: dict[str, float] = dict.fromkeys(cap_cfg["anchors"], 0.0)
        t = c["span"][0]
        while t <= c["span"][1]:
            r = rect_at(cam, t, helpers.smooth)
            s_t = line.src_of(t)
            ink = helpers.ink_cls(
                ctx.capture_at(s_t),
                ctx.width,
                ctx.height,
                cam_cfg["word_gap"],
                _caption_mask(ctx, stp, s_t),
            )
            for name in cap_cfg["anchors"]:
                x0, y0, x1, y1 = ctx.anchor_area(r, name, w)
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
                    cx, cy = cursor_at(moves, s_t, helpers.cursor_point)
                    if x0 - 20 <= cx <= x1 + 4 and y0 - 30 <= cy <= y1 + 4:
                        hit += 1e3
                occ[name] = max(occ[name], hit)
            t += 0.1
        name = next(
            (n for n in cap_cfg["anchors"] if occ[n] <= cam_cfg["edge_ink"]),
            min(occ, key=lambda anchor: occ[anchor]),
        )
        c["slot"], c["box"], c["anchor_occupancy"] = (
            name,
            list(helpers.anchor_box(name, w, ctx.width, ctx.height, ctx.cfg)),
            {k: round(v, 1) for k, v in occ.items()},
        )
        if ctx.layers["captions"] and occ[name] > cam_cfg["edge_ink"]:
            errs.append(
                f"caption {c['text']!r} has no empty anchor ({c['anchor_occupancy']})"
            )
    return errs


def check_edl_rules(
    ctx: Any,
    cam: list[dict[str, Any]],
    seg_data: tuple[list[dict[str, Any]], list[tuple[float, float]]],
    timing: tuple[Any, list[float], list[float], list[float]],
    helpers: CameraHelpers,
) -> list[str]:
    segments, forbidden = seg_data
    line, cuts, nav_cuts, state_cuts = timing
    cam_cfg = ctx.cfg["camera"]
    errs: list[str] = helpers.source_rules(segments, forbidden) + helpers.camera_rules(
        cam, cuts, state_cuts, ctx.cfg, ctx.width
    )
    for c in nav_cuts:
        r = rect_at(cam, c - 1e-3, helpers.smooth)
        if ctx.layers["camera"] and abs(ctx.width / r[2] - 1.0) > 1e-3:
            errs.append(
                f"navigation cut at {c:.2f}s taken at {ctx.width / r[2]:.2f}x, not 1.0x"
            )
    for stp in ctx.steps:
        r = rect_at(cam, line.out_of(stp["ck"]["t"]), helpers.smooth)
        if ctx.layers["camera"] and not helpers.in_shot(
            r,
            stp["target_box"],
            ctx.width,
            ctx.height,
            cam_cfg["safe_margin"] * r[2] / ctx.width / 2,
        ):
            errs.append(
                f"{stp['id']} click target is not in shot with headroom at its click"
            )
    for stp in ctx.steps:
        for key in ("click_shot", "type_rect", "land_rect"):
            r = stp.get(key)
            if not r:
                continue
            if key == "click_shot":
                mask = ctx.mask_at(stp["ck"]["t"])
            elif key == "type_rect":
                mask = (
                    stp["typ"].get("modal")
                    if stp["navigates"]
                    else stp["st"].get("modal")
                )
            else:
                mask = None
            ink = helpers.ink_cls(
                ctx.capture_at(
                    stp["st"]["t"] if key == "land_rect" else stp["ck"]["t"]
                ),
                ctx.width,
                ctx.height,
                cam_cfg["word_gap"],
                mask,
            )
            bad = {
                e: v
                for e, v in helpers.edge_ink(
                    ink, r, cam_cfg["gutter_band"], (ctx.width, ctx.height)
                ).items()
                if v > cam_cfg["edge_ink"]
            }
            if bad:
                errs.append(f"{stp['id']} {key} cuts content at {bad}")
    return errs
