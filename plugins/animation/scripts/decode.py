#!/usr/bin/env python3
import json
import shutil
import subprocess
import sys
from pathlib import Path

import prereq
import workdir

prereq.require(["numpy", "opencv"])
import cv2  # noqa: E402  # outside-limit: the check above must run first, so a missing package gets its remedy
import numpy as np  # noqa: E402  # outside-limit: the check above must run first, so a missing package gets its remedy

DUP_PX = 50
CAL_SIZE = (1762, 982)
MID = 16
TOOLS = ["ffmpeg", "ffprobe", "ffmpeg-version"]


def _ffprobe(video, entries, layout="csv=p=0"):
    ffprobe = shutil.which("ffprobe")
    if ffprobe is None:
        sys.exit("decode: ffprobe not found on PATH")
    return subprocess.run(  # noqa: S603  # false-positive: ffprobe from PATH, fixed options, the film is its only variable operand
        [
            ffprobe,
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            entries,
            "-of",
            layout,
            str(video),
        ],
        capture_output=True,
        text=True,
        check=True,
    ).stdout


def probe(video):
    prereq.require(TOOLS)
    entries = "stream=width,height:stream_side_data=rotation"
    stream = json.loads(_ffprobe(video, entries, "json"))["streams"][0]
    w, h = stream["width"], stream["height"]
    sides = stream.get("side_data_list", [])
    if any(s.get("rotation", 0) % 180 == 90 for s in sides):
        w, h = h, w
    pts = _ffprobe(video, "frame=pts_time")
    return w, h, [float(t) for t in pts.replace(",", " ").split()]


def end(video):
    prereq.require(TOOLS)
    last = _ffprobe(video, "frame=pts_time,duration_time").split()[-1]
    pts, duration = last.split(",")[:2]
    return float(pts) + float(duration)


def frames(film, fps):
    if not isinstance(film, (str, Path)):
        yield from film
        return
    film = Path(film)
    if workdir.src(film).is_dir():
        for k, t, *_ in workdir.drawings(film):
            yield (
                cv2.cvtColor(
                    cv2.imread(str(workdir.source(film, k))), cv2.COLOR_BGR2RGB
                ),
                t,
            )
    elif film.is_dir():
        for i, f in enumerate(workdir.frames(film)):
            yield cv2.cvtColor(cv2.imread(str(f)), cv2.COLOR_BGR2RGB), i / fps
    else:
        w, h, pts = probe(film)
        ffmpeg = shutil.which("ffmpeg")
        if ffmpeg is None:
            sys.exit("decode: ffmpeg not found on PATH")
        p = subprocess.Popen(  # noqa: S603  # false-positive: ffmpeg from PATH with fixed options; the film follows -i
            [
                ffmpeg,
                "-v",
                "error",
                "-i",
                str(film),
                "-map",
                "0:v:0",
                "-fps_mode",
                "passthrough",
                "-f",
                "rawvideo",
                "-pix_fmt",
                "rgb24",
                "-",
            ],
            stdout=subprocess.PIPE,
        )
        try:
            for i, t in enumerate(pts):
                buf = p.stdout.read(w * h * 3)
                if len(buf) < w * h * 3:
                    sys.exit(
                        f"decode: ffmpeg stopped after {i} of {len(pts)} frames of {film} (exit {p.wait()})"
                    )
                yield np.frombuffer(buf, np.uint8).reshape(h, w, 3), t
            p.stdout.read()
            if p.wait():
                sys.exit(f"decode: ffmpeg failed decoding {film} (exit {p.returncode})")
        finally:
            p.kill()
            p.wait()


def per_area(px, shape):
    return px * shape[0] * shape[1] / (CAL_SIZE[0] * CAL_SIZE[1])


def is_repeat(prev, rgb):
    return prev is not None and (
        np.abs(rgb.astype(np.int16) - prev) > 64
    ).sum() < per_area(DUP_PX, rgb.shape[:2])


def mode_peaks(gray):
    h = np.bincount(gray.ravel(), minlength=256)
    ink_g, paper_g = int(np.argmax(h[:128])), 128 + int(np.argmax(h[128:]))
    return (
        ink_g,
        paper_g,
        (ink_g + paper_g) / 2,
        h[ink_g] / gray.size,
        h[paper_g] / gray.size,
    )


def modes(gray):
    return mode_peaks(gray)[:3]
