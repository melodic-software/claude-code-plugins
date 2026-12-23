#!/usr/bin/env python3
"""Render a scene module to a frame folder (and optionally encode it): the one entry point for every render.

usage: render.py <scene.js> <out dir> (--fps N | --drawings K0-K1|k,k,...) [--query Q] [--root DIR ...]
                 [--shots shots.json] [--backend native] [--encode none|mp4|webm|gif] [--workers N]
                 [--playwright-core DIR]
Serves, over one loopback server on an OS-chosen port, the scene's directory, then this scripts/ directory
(render.html, ink.js), then each --root in order; a path resolves to the first root holding it. Opens
render.html?scene=<scene file>&<query> in headless Chromium through capture.mjs and writes
  --fps N        every frame of the film, fNNNN.png (frame i shows t = i / N)
  --drawings     one dNNN.png per drawing through window.renderDrawing(k)
Capture starts once the scene module, its top-level awaits included, has finished loading (render.html's
window.sceneReady). --shots compares the film's render.json with that shot list (fps, size, duration, frame count)
before anything is encoded.
plus render.json {scene, adapter, adapter_version, browser_build, fps, size, frames, duration}. --encode writes the
frame folder to <out dir>.<fmt> beside it. --playwright-core is forwarded to capture.mjs; an empty value or an
unsubstituted ${...} placeholder counts as unset.
exit 0  every requested frame written, render.json written
exit 1  the scene failed: a page error, a missing or non-positive DURATION, a missing renderDrawing, or a film that
        does not match --shots
exit 2  a prerequisite is missing (the remedy is printed)
Backends, the selection rule and the license notice a non-native backend must print: reference/backends.md.
"""

import argparse
import functools
import http.server
import itertools
import json
import os
import shutil
import subprocess
import sys
import threading
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import media_encode
import prereq
import produce
import workdir

HERE = Path(__file__).resolve().parent
WORKERS = min(8, os.cpu_count() or 1)
FORMATS = {fmt: f"animation-{fmt}" for fmt in ("mp4", "webm", "gif")}


class Roots(http.server.SimpleHTTPRequestHandler):
    """Serve several directories as one: a path resolves to the first root that holds it."""

    def __init__(self, *a, roots, **kw):
        self.roots = roots
        super().__init__(*a, directory=roots[0], **kw)

    def translate_path(self, path):
        candidates = []
        for r in self.roots:
            self.directory = r
            candidates.append(super().translate_path(path))
        return next((p for p in candidates if Path(p).exists()), candidates[-1])

    def list_directory(self, path):
        del path
        self.send_error(403)

    def log_message(self, *a):
        pass


def ks(spec):
    """K0-K1 or k,k,... -> list of drawing numbers."""
    if "-" in spec:
        k0, k1 = map(int, spec.split("-"))
        return list(range(k0, k1 + 1))
    return [int(k) for k in spec.split(",")]


@dataclass(frozen=True)
class RenderOptions:
    fps: float | None = None
    drawings: list[int] | None = None
    query: str = ""
    roots: tuple[Path | str, ...] = ()
    workers: int = WORKERS
    playwright_core: str | None = None


def render(scene, out, options=None):
    """Capture a scene into out; return the render.json dict. Exits 1 when the scene fails, 2 when a tool is missing."""
    opts = options or RenderOptions()
    fps, drawings = opts.fps, opts.drawings
    prereq.require(["node"])
    scene, out = Path(scene).resolve(), Path(out)
    for f in (
        workdir.frames(out)
        if drawings is None
        else [workdir.drawing(out, k) for k in drawings]
    ):
        f.unlink(missing_ok=True)
    served = [str(scene.parent), str(HERE), *map(str, opts.roots)]
    srv = http.server.ThreadingHTTPServer(
        ("127.0.0.1", 0), functools.partial(Roots, roots=served)
    )
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        url = f"http://127.0.0.1:{srv.server_address[1]}/render.html?scene={scene.name}&{opts.query}"
        sel = (
            ["--fps", f"{fps:g}"]
            if drawings is None
            else [",".join(map(str, drawings))]
        )
        pw = ["--playwright-core", opts.playwright_core] if opts.playwright_core else []
        node = shutil.which("node")
        if node is None:
            sys.exit("render: node not found on PATH")
        r = subprocess.run(  # noqa: S603  # resolved node binary running bundled capture.mjs
            [
                node,
                str(HERE / "capture.mjs"),
                *pw,
                url,
                str(out),
                *sel,
                str(opts.workers),
            ],
            stdout=subprocess.PIPE,
            text=True,
        )
    finally:
        srv.shutdown()
        srv.server_close()
    if r.returncode:
        sys.stderr.write(f"render: {scene.name} failed\n")
        sys.exit(r.returncode if r.returncode == 2 else 1)
    cap = json.loads(r.stdout.strip().splitlines()[-1])
    plugin = json.loads(
        (HERE.parent / ".claude-plugin/plugin.json").read_text(encoding="utf-8")
    )
    meta: dict[str, Any] = {
        "scene": str(scene),
        "adapter": "native",
        "adapter_version": plugin["version"],
        "browser_build": cap["browser_build"],
        "fps": int(fps) if fps and fps == int(fps) else fps,
        "size": cap["size"],
        "frames": cap["frames"],
        "duration": cap["duration"],
    }
    (out / "render.json").write_text(
        json.dumps(meta, indent=1) + "\n", encoding="utf-8"
    )
    return meta


def encoders(fmt):
    """The prereq rows fmt's profile names: the encoders prereq checks ffmpeg for (mp4's H.264 encoder)."""
    return [
        arg
        for arg in media_encode.PROFILES[FORMATS[fmt]]["video"]
        if arg in prereq.ROWS
    ]


def encode(frames, fmt, fps, out):
    """The one ffmpeg write path: pipe BGR images (an iterable, each held as many frames as it repeats) as rawvideo
    bgr24 at fps into out; return out."""
    prereq.require(["ffmpeg", *encoders(fmt)])
    frames = iter(frames)
    first = next(frames)
    h, w = first.shape[:2]
    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg is None:
        sys.exit("render: ffmpeg not found on PATH")
    p = subprocess.Popen(  # noqa: S603  # resolved ffmpeg binary with profile encoding args
        [
            ffmpeg,
            "-v",
            "error",
            "-y",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "bgr24",
            "-s",
            f"{w}x{h}",
            "-framerate",
            f"{fps:g}",
            "-i",
            "-",
            *media_encode.PROFILES[FORMATS[fmt]]["video"],
            str(out),
        ],
        stdin=subprocess.PIPE,
    )
    pipe = p.stdin
    if pipe is None:
        raise RuntimeError("ffmpeg stdin pipe unavailable")
    try:
        for img in itertools.chain([first], frames):
            pipe.write(img.tobytes())
        pipe.close()
    except BrokenPipeError:
        p.wait()
        sys.exit(f"render: ffmpeg exited {p.returncode} while encoding {out}")
    if p.wait():
        sys.exit(f"render: ffmpeg failed encoding {out}")
    return out


def folder(out):
    """The frame folder's fNNNN.png images in frame order, read as BGR."""
    import cv2

    for f in workdir.frames(out):
        yield cv2.imread(str(f))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("scene", type=Path)
    ap.add_argument("out", type=Path)
    sel = ap.add_mutually_exclusive_group(required=True)
    sel.add_argument("--fps", type=float)
    sel.add_argument("--drawings", type=ks)
    ap.add_argument("--query", default="")
    ap.add_argument("--root", type=Path, action="append", default=[])
    ap.add_argument("--shots", type=Path, help="shots.json the film must match")
    ap.add_argument("--backend", choices=["native"], default="native")
    ap.add_argument("--encode", choices=["none", *FORMATS], default="none")
    ap.add_argument("--workers", type=int, default=WORKERS)
    ap.add_argument("--playwright-core", type=prereq.playwright_dir)
    a = ap.parse_args(argv)
    if a.encode != "none" and not a.fps:
        ap.error("--encode needs --fps (a film, not drawings)")
    if a.fps is not None and not a.fps > 0:
        ap.error("--fps must be a positive number")
    if a.shots and not a.fps:
        ap.error("--shots needs --fps (a film, not drawings)")
    shots = None
    if a.shots:
        shots, err = produce.load_json(a.shots)
        last = (shots.get("shots") or [None])[-1] if isinstance(shots, dict) else None
        if (
            err
            or not isinstance(last, dict)
            or "t1" not in last
            or not {"fps", "size"} <= set(shots)
        ):
            ap.error(
                f"--shots {a.shots}: {err or 'needs fps, size and shots ending in a t1'}; "
                "run produce.py shots on it first"
            )
    if a.encode != "none":
        prereq.require(["ffmpeg", "numpy", "opencv", *encoders(a.encode)])
    meta = render(
        a.scene,
        a.out,
        RenderOptions(
            fps=a.fps,
            drawings=a.drawings,
            query=a.query,
            roots=tuple(r.resolve() for r in a.root),
            workers=a.workers,
            playwright_core=a.playwright_core,
        ),
    )
    problems = produce.render_problems(meta, shots) if shots else []
    for p in problems:
        sys.stderr.write(f"render: {p}\n")
    if problems:
        return 1
    if a.encode != "none":
        out = a.out.resolve()
        dest = out.parent / f"{out.name}.{a.encode}"
        encode(folder(a.out), a.encode, a.fps, dest)
        print(dest)
    print(
        f"render: {meta['frames']} frames, {meta['size'][0]}x{meta['size'][1]}, {a.out}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
