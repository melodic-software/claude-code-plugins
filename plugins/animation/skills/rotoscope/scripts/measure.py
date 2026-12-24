#!/usr/bin/env python3
import argparse
import dataclasses
import datetime
import json
import sys
from pathlib import Path
from typing import Any

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))
import render
import workdir
from decode import MID

HERE = Path(__file__).resolve().parent
FLOOR_GRAY, FLOOR_X, SSIM_MIN, SSIME_MIN = 4, 1.2, 0.980, 0.980
BRUSH = json.loads((HERE / "brush.json").read_text(encoding="utf-8"))


def replicas(
    work: Any, ks: Any, rep_dir: Any, options: render.RenderOptions | None = None
) -> None:
    render.render(
        HERE / "roto.js",
        rep_dir,
        dataclasses.replace(
            options or render.RenderOptions(), drawings=ks, roots=(work,)
        ),
    )


def ssim_map(a: Any, b: Any) -> Any:
    a, b = a.astype(np.float64), b.astype(np.float64)

    def f(x: Any) -> Any:
        return cv2.GaussianBlur(x, (11, 11), 1.5)

    c1, c2 = (0.01 * 255) ** 2, (0.03 * 255) ** 2
    ma, mb = f(a), f(b)
    va, vb, cab = f(a * a) - ma**2, f(b * b) - mb**2, f(a * b) - ma * mb
    return ((2 * ma * mb + c1) * (2 * cab + c2)) / (
        (ma**2 + mb**2 + c1) * (va + vb + c2)
    )


def paper(src: Any, rep: Any, threshold: float) -> tuple[float, Any]:
    pm = cv2.cvtColor(src, cv2.COLOR_BGR2GRAY) > threshold + MID
    if not pm.any():
        return 0.0, np.zeros(3)
    pd = rep[pm].astype(float)[:, ::-1] - src[pm].astype(float)[:, ::-1]
    return float(np.abs(pd).mean()), pd.mean(0)


def load_pair(k: int, work: Path, out: Path) -> tuple[Any, ...]:
    d = json.loads(workdir.trace(work, k).read_text(encoding="utf-8"))
    src, rep = (
        cv2.imread(str(workdir.source(work, k))),
        cv2.imread(str(workdir.drawing(out / "rep", k))),
    )
    gs, gr = (
        cv2.cvtColor(src, cv2.COLOR_BGR2GRAY),
        cv2.cvtColor(rep, cv2.COLOR_BGR2GRAY),
    )
    return d, src, rep, gs, gr, gs < d["T"], gr < d["T"]


def heatmap(ms: Any, mr: Any) -> Any:
    heat = np.full((*ms.shape, 3), 255, np.uint8)
    heat[ms & mr] = (200, 200, 200)
    heat[mr & ~ms] = (0, 0, 255)
    heat[ms & ~mr] = (255, 0, 0)
    return heat


def measure(k, work, out, images=True):
    d, src, rep, gs, gr, ms, mr = load_pair(k, work, out)
    x = ms ^ mr
    sm = ssim_map(gs, gr)
    ker, m8 = np.ones((5, 5), np.uint8), ms.astype(np.uint8)
    band = (cv2.dilate(m8, ker) ^ cv2.erode(m8, ker)).astype(bool)
    if images:
        cv2.imwrite(str(workdir.drawing(out / "heat", k)), heatmap(ms, mr))
        cv2.imwrite(str(workdir.drawing(out / "ab", k)), np.vstack([src, rep]))
    pe, pd = paper(src, rep, d["T"])
    return {
        "k": k,
        "pts": d["pts"],
        "xor": x.mean() * 100,
        "floor": (np.abs(gs.astype(float) - d["T"]) < FLOOR_GRAY).mean() * 100,
        "rep_only": int((mr & ~ms).sum()),
        "src_only": int((ms & ~mr).sum()),
        "paper_err": pe,
        "paper_d": pd,
        "ssim": float(sm.mean()),
        "ssim_e": float(sm[band].mean()) if band.any() else 1.0,
    }


def ok(r):
    return (
        r["xor"] <= FLOOR_X * r["floor"]
        and r["ssim"] >= SSIM_MIN
        and r["ssim_e"] >= SSIME_MIN
    )


def xor_floor(r):
    return r["xor"] / max(r["floor"], 1e-9)


def table(tag, rows):
    def rgb(v):
        return ",".join(f"{c:+.2f}" for c in v)

    def mean(f):
        return sum(r[f] for r in rows) / len(rows)

    lines = [
        f"# {tag} {workdir.name(rows[0]['k'])}-{workdir.name(rows[-1]['k'])}  target: xor <= {FLOOR_X} x floor, ssim >= {SSIM_MIN}, "
        f"ssim_e >= {SSIME_MIN}",
        "",
        "| k | pts | xor % | floor % | xor/floor | replica-only px | source-only px | ssim | ssim_e | paper_err | paper_d R,G,B | pass |",
        "|---|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    lines += [
        f"| {r['k']} | {r['pts']:.3f} | {r['xor']:.3f} | {r['floor']:.3f} | {xor_floor(r):.2f} | "
        f"{r['rep_only']} | {r['src_only']} | {r['ssim']:.4f} | {r['ssim_e']:.4f} | {r['paper_err']:.2f} | "
        f"{rgb(r['paper_d'])} | {'yes' if ok(r) else 'NO'} |"
        for r in rows
    ]
    lines.append(
        f"| mean | | {mean('xor'):.3f} | {mean('floor'):.3f} | | | | {mean('ssim'):.4f} | {mean('ssim_e'):.4f} | "
        f"{mean('paper_err'):.2f} | {rgb(mean('paper_d'))} | {sum(map(ok, rows))}/{len(rows)} |"
    )
    return lines


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("work", type=Path)
    ap.add_argument("--only", help="K0-K1 or k,k,...")
    ap.add_argument("--tag")
    ap.add_argument("--mode", default="b")
    ap.add_argument("--brush", default="")
    ap.add_argument("--brushes", help='JSON file {"k": {brush}} inside <work>')
    ap.add_argument(
        "--no-render",
        action="store_true",
        help="measure the replicas an earlier run left under the tag",
    )
    ap.add_argument("--workers", type=int, default=render.WORKERS)
    ap.add_argument("--playwright-core", type=render.prereq.playwright_dir)
    a = ap.parse_args(argv)
    work = a.work.resolve()
    ks: list[int] = [k for k, *_ in workdir.drawings(work)]
    if a.only and "-" in a.only:
        k0, k1 = workdir.only_range(a.only)
        ks = [k for k in ks if k0 <= k <= k1]
    elif a.only:
        ks = [int(k) for k in a.only.split(",")]
    tag = a.tag or a.mode
    out = workdir.out(work, tag)
    for sub in ("rep", "heat", "ab"):
        (out / sub).mkdir(parents=True, exist_ok=True)
    if not a.no_render:
        q = (
            f"mode={a.mode}"
            + (f"&brush={a.brush}" if a.brush else "")
            + (f"&brushes={a.brushes}" if a.brushes else "")
        )
        replicas(
            work,
            ks,
            out / "rep",
            render.RenderOptions(
                query=q, workers=a.workers, playwright_core=a.playwright_core
            ),
        )
    rows: list[dict[str, Any]] = [measure(k, work, out) for k in ks]
    lines = table(tag, rows)
    (out / f"table-{ks[0]:03d}-{ks[-1]:03d}.md").write_text(
        "\n".join(lines) + "\n", encoding="utf-8"
    )
    print("\n".join(lines))
    worst = sorted(rows, key=lambda r: -xor_floor(r))[:3]
    with workdir.learnings(work).open("a", encoding="utf-8") as f:
        today = datetime.datetime.now(tz=datetime.timezone.utc).astimezone().date()
        f.write(
            f"- {today} measure {tag} {workdir.name(ks[0])}-{workdir.name(ks[-1])}: {sum(map(ok, rows))}/{len(rows)} pass; "
            f"mean xor {np.mean([r['xor'] for r in rows]):.3f}%, ssim {np.mean([r['ssim'] for r in rows]):.4f}; worst xor/floor "
            + ", ".join(f"{workdir.name(r['k'])} {xor_floor(r):.2f}" for r in worst)
            + "\n"
        )
    return 0 if all(map(ok, rows)) else 1


if __name__ == "__main__":
    sys.exit(main())
