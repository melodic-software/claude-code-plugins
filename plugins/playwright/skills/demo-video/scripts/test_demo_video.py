import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from crop_geometry import crop_box, crop_scale  # noqa: E402
from frame_seek import check_frame, seek_time  # noqa: E402
from ripple_geometry import HALO, SMALL_TARGET, ring  # noqa: E402
from segment_cut import cut_segment  # noqa: E402
from stepped_frames import uneven_frames  # noqa: E402

try:
    import numpy as np
    from PIL import Image, ImageDraw

    HAVE_DEPS = (
        shutil.which("ffmpeg") is not None and shutil.which("ffprobe") is not None
    )
except ImportError:
    HAVE_DEPS = False

W, H = 960, 540
T0 = 1000.0


def _font(size) -> Any:
    from demo_common import font

    return font(size)


def draw_page(name: str, typed: str = "", results: bool = False) -> Any:
    img = Image.new("RGB", (W, H), (255, 255, 255))
    d = ImageDraw.Draw(img)
    small, mid, big = _font(15), _font(20), _font(40)
    d.rectangle([0, 0, W, 44], fill=(245, 246, 248))
    d.text((24, 12), "Fixture", font=mid, fill=(20, 20, 30))
    for k, item in enumerate(("Docs", "API", "Community")):
        d.text((640 + k * 90, 14), item, font=small, fill=(40, 40, 60))
    if name == "home":
        d.text((120, 150), "Ship demos", font=big, fill=(10, 10, 20))
        d.text((120, 200), "that show the change", font=big, fill=(10, 10, 20))
        d.text(
            (120, 262),
            "Record once, replay, and post a produced video.",
            font=mid,
            fill=(60, 60, 70),
        )
        d.rounded_rectangle([120, 310, 280, 352], radius=8, fill=(30, 110, 230))
        d.text((146, 320), "Get started", font=mid, fill=(255, 255, 255))
    else:
        for k, item in enumerate(
            (
                "Introduction",
                "Installation",
                "Writing tests",
                "Trace viewer",
                "Debugging",
            )
        ):
            d.text((24, 80 + k * 32), item, font=small, fill=(40, 40, 60))
        title = "Installation" if name == "docs" else "Trace viewer"
        d.text((260, 70), title, font=big, fill=(10, 10, 20))
        lines = (
            [
                "Install the package and run the first test.",
                "Every command below runs in a terminal.",
                "The configuration file lives at the root.",
            ]
            if name == "docs"
            else [
                "The trace viewer shows every action.",
                "Open a trace to step through the run.",
                "Each step has a snapshot.",
            ]
        )
        for k, line in enumerate(lines):
            d.text((260, 130 + k * 26), line, font=small, fill=(60, 60, 70))
        if name == "docs":
            d.rectangle([260, 230, 620, 266], outline=(150, 150, 160), width=2)
            d.text(
                (272, 238),
                typed or "Search",
                font=small,
                fill=(20, 20, 30) if typed else (160, 160, 170),
            )
            if results:
                for k, line in enumerate(
                    (
                        "Trace viewer: open a trace",
                        "Trace viewer: snapshots",
                        "Tracing API",
                    )
                ):
                    d.text((272, 286 + k * 28), line, font=small, fill=(20, 60, 160))
    return img


MODAL, MODAL_FIELD, MODAL_HIT = (
    [240, 40, 480, 200],
    [256, 56, 448, 36],
    [268, 116, 230, 24],
)
SEARCH_BUTTON = [660, 120, 110, 32]


def draw_docs_with_button():
    img = draw_page("docs")
    d = ImageDraw.Draw(img)
    x, y, w, h = SEARCH_BUTTON
    d.rounded_rectangle([x, y, x + w, y + h], radius=6, fill=(30, 110, 230))
    d.text((x + 28, y + 7), "Search", font=_font(15), fill=(255, 255, 255))
    return img


def draw_modal(typed: str = "", results: bool = False) -> Any:
    img = draw_docs_with_button()
    d = ImageDraw.Draw(img)
    small = _font(15)
    d.rectangle([0, 0, W, H], fill=(101, 108, 133))
    x, y, w, h = MODAL
    d.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=(255, 255, 255))
    fx, fy, fw, fh = MODAL_FIELD
    d.rectangle([fx, fy, fx + fw, fy + fh], outline=(90, 90, 200), width=2)
    d.text(
        (fx + 12, fy + 8),
        typed or "Search docs",
        font=small,
        fill=(20, 20, 30) if typed else (160, 160, 170),
    )
    if results:
        for k, line in enumerate(
            ("Trace viewer: open a trace", "Trace viewer: snapshots", "Tracing API")
        ):
            d.text(
                (MODAL_HIT[0] + 4, MODAL_HIT[1] + 2 + k * 28),
                line,
                font=small,
                fill=(20, 60, 160),
            )
    return img


def state_at(t: float, modal: bool = False) -> Any:
    if modal and 1009.0 <= t < 1015.4:
        key = state_at(t)
        return ("modal", key[1], key[2])
    if t < 1004.4:
        return ("home", "", False)
    if t < 1005.0:
        return ("loading", "", False)
    if t < 1009.3:
        return ("docs", "", False)
    if t < 1010.8:
        n = sum(1 for k in (1009.3, 1009.7, 1010.1) if t >= k)
        return ("docs", "abc"[:n], False)
    if t < 1015.4:
        return ("docs", "abc", True)
    return ("trace", "", False)


def make_capture(out: Path, modal: bool = False) -> None:
    (out / "frames").mkdir(parents=True)
    frames, cache = [], {}
    t = T0
    n = 0
    while t <= 1017.2 + 1e-9:
        key = state_at(t, modal)
        if key not in cache:
            img = (
                Image.new("RGB", (W, H), (255, 255, 255))
                if key[0] == "loading"
                else draw_modal(*key[1:])
                if key[0] == "modal"
                else draw_docs_with_button()
                if modal and key[0] == "docs"
                else draw_page(*key)
            )
            buf = io.BytesIO()
            img.save(buf, "PNG")
            cache[key] = buf.getvalue()
        f = f"frames/{n:05d}.png"
        (out / f).write_bytes(cache[key])
        frames.append(
            {
                "file": f,
                "t": round(t, 4),
                "t0": round(t - 0.05, 4),
                "digest": hashlib.md5(cache[key]).hexdigest(),
            }
        )
        n += 1
        t += 0.2
    button, field, hit = [120, 310, 160, 42], [260, 230, 360, 36], [268, 282, 230, 24]
    url_a, url_b, url_c = "file:///home.html", "file:///docs.html", "file:///trace.html"
    ev = [
        {"name": "start", "t": 1000.6},
        {
            "name": "move",
            "step": "get-started",
            "t": 1001.8,
            "t1": 1003.9,
            "from": {"x": 595, "y": 297},
            "to": {"x": 200, "y": 331},
        },
        {
            "name": "click",
            "step": "get-started",
            "t": 1004.15,
            "x": 200,
            "y": 331,
            "box": button,
            "block": [110, 140, 560, 222],
            "url": url_a,
        },
        {"name": "settled", "step": "get-started", "t": 1005.2, "url": url_b},
        {
            "name": "move",
            "step": "search",
            "t": 1006.4,
            "t1": 1008.5,
            "from": {"x": 200, "y": 331},
            "to": {"x": 440, "y": 248},
        },
        {
            "name": "click",
            "step": "search",
            "t": 1008.75,
            "x": 440,
            "y": 248,
            "box": field,
            "block": [250, 222, 380, 150],
            "url": url_b,
        },
        {
            "name": "type",
            "step": "search",
            "t": 1009.3,
            "box": field,
            "modal": None,
            "text": "abc",
        },
        {"name": "key", "step": "search", "t": 1009.3, "ch": "a"},
        {"name": "key", "step": "search", "t": 1009.7, "ch": "b"},
        {"name": "key", "step": "search", "t": 1010.1, "ch": "c"},
        {"name": "typed", "step": "search", "t": 1010.5},
        {
            "name": "settled",
            "step": "search",
            "t": 1011.2,
            "url": url_b,
            "box": [260, 230, 360, 130],
        },
        {
            "name": "move",
            "step": "open-result",
            "t": 1012.4,
            "t1": 1014.5,
            "from": {"x": 440, "y": 248},
            "to": {"x": 383, "y": 294},
        },
        {
            "name": "click",
            "step": "open-result",
            "t": 1014.75,
            "x": 383,
            "y": 294,
            "box": hit,
            "block": [260, 276, 360, 92],
            "url": url_b,
        },
        {"name": "settled", "step": "open-result", "t": 1015.6, "url": url_c},
        {"name": "end", "t": 1017.2},
    ]
    if modal:
        hx, hy = MODAL_HIT[0] + MODAL_HIT[2] / 2, MODAL_HIT[1] + MODAL_HIT[3] / 2
        bx, by = (
            SEARCH_BUTTON[0] + SEARCH_BUTTON[2] / 2,
            SEARCH_BUTTON[1] + SEARCH_BUTTON[3] / 2,
        )
        for e in ev:
            if e["name"] == "move" and e["step"] == "search":
                e["to"] = {"x": bx, "y": by}
            elif e["name"] == "click" and e["step"] == "search":
                e.update(x=bx, y=by, box=SEARCH_BUTTON, block=None)
            elif e["name"] == "type":
                e.update(box=MODAL_FIELD, modal=MODAL)
            elif e["name"] == "settled" and e["step"] == "search":
                e.update(box=[256, 100, 448, 120], modal=MODAL)
            elif e["name"] == "move" and e["step"] == "open-result":
                e.update({"from": {"x": bx, "y": by}, "to": {"x": hx, "y": hy}})
            elif e["name"] == "click" and e["step"] == "open-result":
                e.update(x=hx, y=hy, box=MODAL_HIT, block=[252, 110, 456, 100])
    (out / "timeline.json").write_text(
        json.dumps({"width": W, "height": H, "dsf": 1, "frames": frames, "events": ev})
    )


SCRIPT = {
    "title": "Fixture tour",
    "subtitle": "Get started  >  Search  >  Trace viewer",
    "steps": {
        "get-started": {"caption": "Open Get started", "outcome": "Installation open"},
        "search": {"caption": "Search the docs"},
        "open-result": {
            "caption": "Open the first result",
            "outcome": "Trace viewer open",
        },
    },
}


def run(*args: object) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, *map(str, args)], capture_output=True, text=True, cwd=HERE
    )


def rewrite(src: Path, dst: Path, fn: Any) -> None:
    dec = subprocess.Popen(
        [
            "ffmpeg",
            "-v",
            "error",
            "-i",
            str(src),
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-",
        ],
        stdout=subprocess.PIPE,
    )
    enc = subprocess.Popen(
        [
            "ffmpeg",
            "-v",
            "error",
            "-y",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-s",
            f"{W}x{H}",
            "-r",
            "30",
            "-i",
            "-",
            "-c:v",
            "libx264",
            "-preset",
            "veryfast",
            "-crf",
            "16",
            "-pix_fmt",
            "yuv420p",
            str(dst),
        ],
        stdin=subprocess.PIPE,
    )
    size = W * H * 3

    def read():
        b = dec.stdout.read(size)
        return (
            np.frombuffer(b, np.uint8).reshape(H, W, 3).astype(np.float32)
            if len(b) == size
            else None
        )

    cur, nxt, prev, i = read(), read(), None, 0
    while cur is not None:
        enc.stdin.write(
            np.clip(fn(i, prev, cur, nxt), 0, 255).astype(np.uint8).tobytes()
        )
        prev, cur, nxt, i = cur, nxt, read(), i + 1
    enc.stdin.close()
    dec.stdout.close()
    enc.wait()
    dec.wait()
    shutil.copy(
        Path(src).with_suffix(".render.json"), Path(dst).with_suffix(".render.json")
    )


@unittest.skipUnless(HAVE_DEPS, "needs numpy, Pillow, ffmpeg and ffprobe")
class DemoPipelineSmoke(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="demo-video-"))
        make_capture(cls.tmp / "capture")
        (cls.tmp / "script.json").write_text(json.dumps(SCRIPT))
        cls.edl = cls.tmp / "edl.json"
        r = run("build_edl.py", cls.tmp / "capture", cls.tmp / "script.json", cls.edl)
        assert r.returncode == 0, r.stdout + r.stderr
        cls.video = cls.tmp / "demo.mp4"
        r = run("produce.py", cls.edl, cls.video, "--preset", "veryfast")
        assert r.returncode == 0, r.stdout + r.stderr
        cls.fps = 30

    @classmethod
    def tearDownClass(cls):
        if not os.environ.get("DEMO_VIDEO_KEEP"):
            shutil.rmtree(cls.tmp, ignore_errors=True)

    def quality_control(
        self, video: Path, edl: Path | None = None, name: str = "quality-control"
    ) -> tuple[Any, Any]:
        r = run("quality_control.py", edl or self.edl, video, self.tmp / name)
        report = (
            json.loads((self.tmp / name / "quality-control.json").read_text())
            if (self.tmp / name / "quality-control.json").exists()
            else None
        )
        return r, report

    def failed(self, report: Any) -> set[str]:
        return {c["check"] for c in report["checks"] if c["status"] == "FAIL"}

    def test_produced_video_passes_quality_control(self):
        r, report = self.quality_control(self.video)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.failed(report), set())
        share = next(c for c in report["checks"] if c["check"] == "zoom-share")
        self.assertEqual(share["status"], "PASS")

    def test_narration_trims_leading_silence_and_fits_the_edit(self):
        audio = self.tmp / "audio"
        clip = audio / "get-started"
        clip.mkdir(parents=True)
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-y",
                "-f",
                "lavfi",
                "-i",
                "anullsrc=r=24000:cl=mono:d=0.35",
                "-f",
                "lavfi",
                "-i",
                "sine=frequency=440:sample_rate=24000:duration=1.0",
                "-filter_complex",
                "[0:a][1:a]concat=n=2:v=0:a=1",
                str(clip / "narration.wav"),
            ],
            check=True,
        )
        (clip / "words.json").write_text(
            json.dumps(
                {
                    "duration": 1.35,
                    "words": [
                        {"word": "Open", "start": 0.35, "end": 0.8},
                        {"word": "it", "start": 0.85, "end": 1.3},
                    ],
                }
            )
        )
        edl_path = self.tmp / "edl-narrated.json"
        r = run(
            "build_edl.py",
            self.tmp / "capture",
            self.tmp / "script.json",
            edl_path,
            "--audio-dir",
            audio,
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        self.assertTrue(edl["layers"]["narration"])
        (entry,) = edl["audio"]
        self.assertAlmostEqual(entry["trim"], 0.30, places=3)
        self.assertAlmostEqual(entry["duration"], 1.05, places=3)
        nav_cut = edl["nav_cuts"][0]
        self.assertLessEqual(entry["end"], nav_cut - 0.3 + 1e-3)
        out = self.tmp / "narrated.mp4"
        r = run("produce.py", edl_path, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        streams = subprocess.run(
            [
                "ffprobe",
                "-v",
                "error",
                "-show_entries",
                "stream=codec_type",
                "-of",
                "csv=p=0",
                str(out),
            ],
            capture_output=True,
            text=True,
            check=True,
        ).stdout.split()
        self.assertEqual(sorted(streams), ["audio", "video"])

    def test_plain_style_drops_camera_title_and_captions(self):
        edl_path = self.tmp / "edl-plain.json"
        r = run(
            "build_edl.py",
            self.tmp / "capture",
            self.tmp / "script.json",
            edl_path,
            "--style",
            "plain",
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        layers = json.loads(edl_path.read_text())["layers"]
        self.assertEqual({k for k, v in layers.items() if v}, {"cursor", "ripple"})

    def variant_capture(self, name: str, edit: Any, **top: object) -> Path:
        """A copy of the fixture capture whose events pass through edit(events), with `top` keys set beside them."""
        dst = self.tmp / name
        shutil.copytree(self.tmp / "capture", dst)
        tl = json.loads((dst / "timeline.json").read_text())
        tl.update(top)
        edit(tl["events"])
        (dst / "timeline.json").write_text(json.dumps(tl))
        return dst

    def build(
        self, capture: Path, name: str, *args: object
    ) -> tuple[subprocess.CompletedProcess[str], Any]:
        """(result, the written EDL or None) of build_edl.py over `capture`."""
        path = self.tmp / f"edl-{name}.json"
        r = run("build_edl.py", capture, self.tmp / "script.json", path, *args)
        return r, json.loads(path.read_text()) if path.exists() else None

    def render(self, name: str, *args: str) -> tuple[Path, Any]:
        """(the video, its render log's frames) of produce.py over the EDL build() wrote for `name`."""
        out = self.tmp / f"{name}.mp4"
        r = run(
            "produce.py",
            self.tmp / f"edl-{name}.json",
            out,
            "--preset",
            "veryfast",
            *args,
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        return out, json.loads(out.with_suffix(".render.json").read_text())["frames"]

    def frame_size(self, video: Path) -> list[int]:
        out = subprocess.run(
            [
                "ffprobe",
                "-v",
                "error",
                "-select_streams",
                "v:0",
                "-show_entries",
                "stream=width,height",
                "-of",
                "csv=p=0",
                str(video),
            ],
            capture_output=True,
            text=True,
            check=True,
        ).stdout
        return [int(v) for v in out.strip().split(",")]

    @staticmethod
    def click_in_place(ev: Any) -> None:
        for e in ev:
            if e["name"] in ("click", "settled") and e["step"] == "open-result":
                e["url"] = "file:///docs.html"

    def test_a_component_crop_shapes_the_frame_and_passes_quality_control(self):
        panel = [250, 222, 380, 150]

        def edit(ev: Any) -> None:
            ev[:] = [
                e for e in ev if e.get("step") != "get-started" or e["name"] == "move"
            ]
            ev.insert(0, {"name": "crop", "t": 1000.5, "box": panel})
            self.click_in_place(ev)

        capture = self.variant_capture("capture-crop", edit)
        tl = json.loads((capture / "timeline.json").read_text())
        tl["frames"] = [f for f in tl["frames"] if f["t"] >= 1005.2]
        (capture / "timeline.json").write_text(json.dumps(tl))
        r, edl = self.build(capture, "crop")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual((edl["width"], edl["height"]), (380 + 2 * 48, 150 + 2 * 48))
        self.assertEqual(edl["crop"], [202.0, 174.0, 476.0, 246.0])
        self.assertEqual(
            {k for k, v in edl["layers"].items() if v}, {"cursor", "ripple"}
        )
        video, _ = self.render("crop")
        self.assertEqual(self.frame_size(video), [476, 246])
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-crop.json", name="quality-control-crop"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)
        self.assertEqual(
            next(c for c in report["checks"] if c["check"] == "capture-match")[
                "status"
            ],
            "PASS",
        )

    def test_a_crop_off_the_page_or_without_its_click_targets_is_refused(self):
        def off_page(ev: Any) -> None:
            ev.insert(0, {"name": "crop", "t": 1000.5, "box": [700, 400, 400, 80]})

        r, edl = self.build(
            self.variant_capture("capture-crop-off", off_page), "crop-off"
        )
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn(
            "crop component [700, 400, 400, 80] is not inside the 960x540 page; scroll it into view in the replay",
            r.stderr,
        )

        def elsewhere(ev: Any) -> None:
            ev.insert(0, {"name": "crop", "t": 1000.5, "box": [250, 222, 380, 150]})

        r, edl = self.build(
            self.variant_capture("capture-crop-elsewhere", elsewhere), "crop-elsewhere"
        )
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn("step get-started: its target is outside the crop", r.stderr)

    def test_larger_output_needs_the_pixels_to_fill_it(self):
        r, edl = self.build(
            self.tmp / "capture", "scale-refused", "--output-scale", "2"
        )
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn(
            "1920x1080 output needs a capture at device scale 3.2 or more", r.stderr
        )
        self.assertIn("DEMO_DSF=4", r.stderr)

    def test_larger_output_renders_every_layer_at_its_size(self):
        capture = self.variant_capture("capture-dsf4", lambda ev: None, dsf=4)
        big = {}
        for f in sorted((capture / "frames").iterdir()):
            data = f.read_bytes()
            key = hashlib.md5(data).hexdigest()
            if key not in big:
                buf = io.BytesIO()
                Image.open(io.BytesIO(data)).resize((W * 4, H * 4), Image.NEAREST).save(
                    buf, "PNG", compress_level=1
                )
                big[key] = buf.getvalue()
            f.write_bytes(big[key])
        r, edl = self.build(capture, "scale2", "--output-scale", "2")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual((edl["width"], edl["height"]), (W * 2, H * 2))
        video, _ = self.render("scale2")
        self.assertEqual(self.frame_size(video), [W * 2, H * 2])
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-scale2.json", name="quality-control-scale2"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)

    def test_output_fps_comes_from_the_config(self):
        cfg = self.tmp / "fps.json"
        cfg.write_text(json.dumps({"output": {"fps": 24}}))
        r, edl = self.build(self.tmp / "capture", "fps", "--config", cfg)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(edl["fps"], 24)

    def test_a_recorded_bow_reaches_the_drawn_cursor(self):
        def edit(ev: Any) -> None:
            next(e for e in ev if e["name"] == "move" and e["step"] == "search")[
                "bow"
            ] = [0.2, 0.2]

        r, edl = self.build(
            self.variant_capture("capture-bow", edit), "bow", "--style", "plain"
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(
            [m.get("bow") for m in edl["cursor"]["moves"]], [None, [0.2, 0.2], None]
        )
        _, frames = self.render("bow")
        seg = next(
            s for s in edl["segments"] if s["step"] == "search" and s["kind"] == "move"
        )
        mid = min(
            frames, key=lambda f: abs(f["t_out"] - (seg["out0"] + seg["out1"]) / 2)
        )
        (x0, y0), (x1, y1) = (200, 331), (440, 248)
        off = (
            abs(
                (x1 - x0) * (y0 - mid["cursor"][1])
                - (x0 - mid["cursor"][0]) * (y1 - y0)
            )
            / ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
        )
        self.assertGreater(off, 20)

    def test_the_drawn_sprite_follows_the_page_s_cursor(self):
        def edit(ev: Any) -> None:
            ev += [
                {"name": "cursor", "t": 1000.1, "kind": "default"},
                {"name": "cursor", "t": 1003.0, "kind": "pointer"},
                {"name": "cursor", "t": 1008.0, "kind": "text"},
                {"name": "cursor", "t": 1013.0, "kind": "grab"},
            ]

        r, edl = self.build(
            self.variant_capture("capture-kinds", edit), "kinds", "--style", "plain"
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        _, frames = self.render("kinds")
        seen = {}
        for f in frames:
            if "sprite" in f:
                seen.setdefault(f["sprite"], []).append(f["src"][0])
        self.assertEqual(set(seen), {"arrow", "hand", "text"})
        self.assertTrue(all(1003.0 <= t < 1008.0 for t in seen["hand"]))
        self.assertTrue(all(1008.0 <= t < 1013.0 for t in seen["text"]))

    def test_a_slowed_step_plays_back_at_real_speed(self):
        def edit(ev: Any) -> None:
            ev.append(
                {"name": "animation", "step": "search", "t": 1008.7, "t1": 1011.3}
            )

        r, edl = self.build(
            self.variant_capture("capture-slow", edit, animation_slow=10), "slow"
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        _, plain = self.build(self.tmp / "capture", "not-slow")
        seen = set()
        for s, p in zip(edl["segments"], plain["segments"], strict=True):
            if s["step"] == "search" and s["kind"] in ("open", "results"):
                seen.add(s["kind"])
                self.assertAlmostEqual(
                    s["out1"] - s["out0"], (s["src1"] - s["src0"]) / 10, delta=1e-3
                )
            elif s["kind"] == "move":
                self.assertAlmostEqual(
                    s["out1"] - s["out0"], p["out1"] - p["out0"], delta=1e-3
                )
        self.assertEqual(seen, {"open", "results"})

    def test_motion_in_a_slowed_step_is_not_judged_as_page_cuts(self):
        dst = self.variant_capture(
            "capture-slow-motion", self.click_in_place, animation_slow=10
        )
        tl = json.loads((dst / "timeline.json").read_text())
        t = next(
            e["t"]
            for e in tl["events"]
            if e["name"] == "click" and e["step"] == "open-result"
        )
        end = t + 4.0
        fading = []
        for k in range(1, 6):
            img = draw_page("docs", "abc", True)
            color = tuple(round(255 + (c - 255) * k / 5) for c in (0, 60, 120))
            ImageDraw.Draw(img).rectangle([430, 280, 690, 380], fill=color)
            img.save(dst / f"frames/m{k}.png")
            at = t + k / 3
            fading.append(
                {"file": f"frames/m{k}.png", "t": at, "t0": at, "digest": f"m{k}"}
            )
        last = fading[-1]
        for e in tl["events"]:
            if e["name"] in ("settled", "end") and e["t"] > t:
                e["t"] = end if e["name"] == "settled" else end + 2
        tl["frames"] = (
            [f for f in tl["frames"] if f["t"] <= t]
            + fading
            + [{**last, "t": end + k, "t0": end + k} for k in range(3)]
        )
        tl["events"].append(
            {"name": "animation", "step": "open-result", "t": t, "t1": end}
        )
        (dst / "timeline.json").write_text(json.dumps(tl))
        r, _ = self.build(dst, "slow-motion")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        video, _ = self.render("slow-motion")
        r, report = self.quality_control(
            video,
            edl=self.tmp / "edl-slow-motion.json",
            name="quality-control-slow-motion",
        )
        self.assertEqual(self.failed(report), set(), r.stdout)

    def test_animate_on_a_navigating_step_is_refused(self):
        def edit(ev: Any) -> None:
            ev.append(
                {"name": "animation", "step": "get-started", "t": 1004.1, "t1": 1005.3}
            )

        r, edl = self.build(
            self.variant_capture("capture-slow-nav", edit, animation_slow=10),
            "slow-nav",
        )
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn(
            "step get-started: animate on a navigating step shows nothing", r.stderr
        )

    def hover_capture(self, name: str, hold: float | None) -> Path:
        def edit(ev: Any) -> None:
            ev[:] = [
                e
                for e in ev
                if e.get("step") != "open-result" or e["name"] in ("move", "click")
            ]
            for e in ev:
                if e["name"] == "click" and e["step"] == "open-result":
                    e["name"] = "hover"
                    e["hold"] = hold
                    del e["url"]

        dst = self.variant_capture(name, edit)
        tl = json.loads((dst / "timeline.json").read_text())
        last = next(f for f in reversed(tl["frames"]) if f["t"] < 1014.75)
        for f in tl["frames"]:
            if f["t"] >= 1014.75:
                f.update(file=last["file"], digest=last["digest"])
        (dst / "timeline.json").write_text(json.dumps(tl))
        return dst

    def test_a_hover_step_holds_its_shot_with_no_ripple(self):
        for hold, want in ((2.2, 2.2), (None, 1.5)):
            with self.subTest(hold=hold):
                name = f"hover-{want}"
                r, edl = self.build(self.hover_capture(f"capture-{name}", hold), name)
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
                held = next(
                    s
                    for s in edl["segments"]
                    if s["step"] == "open-result" and s["kind"] == "hold"
                )
                self.assertAlmostEqual(held["out1"] - held["out0"], want, places=3)
                self.assertEqual(
                    [c["t"] for c in edl["cursor"]["clicks"]], [1004.15, 1008.75]
                )
                rect = [k["rect"] for k in edl["camera"] if k["t"] <= held["out0"]][-1]
                self.assertLess(rect[2], W)
        video, frames = self.render("hover-2.2")
        self.assertFalse(
            [f for f in frames if "ripple" in f and f["t_out"] >= held["out0"]]
        )
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-hover-2.2.json", name="quality-control-hover"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)

    def test_a_step_with_neither_click_nor_hover_is_refused(self):
        def edit(ev: Any) -> None:
            ev[:] = [
                e for e in ev if not (e["name"] == "click" and e["step"] == "search")
            ]

        r, edl = self.build(self.variant_capture("capture-no-click", edit), "no-click")
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn("step search: no click event", r.stderr)

    STEPPED = 13

    def stepped_capture(self, name: str, drop: int | None = None) -> Path:
        """The fixture with its last step in place and recorded frame by frame: a panel slides in on an ease-out
        curve over STEPPED frames at 30 fps. `drop` leaves that stepped frame out of the timeline."""
        dst = self.variant_capture(name, self.click_in_place)
        tl = json.loads((dst / "timeline.json").read_text())
        t = next(
            e["t"]
            for e in tl["events"]
            if e["name"] == "click" and e["step"] == "open-result"
        )
        stepped = []
        for k in range(self.STEPPED):
            u = k / (self.STEPPED - 1)
            img = draw_page("docs", "abc", True)
            x = 640 - 100 * (1 - (1 - u) ** 3)
            ImageDraw.Draw(img).rectangle([x, 300, x + 60, 360], fill=(30, 110, 230))
            img.save(dst / f"frames/s{k:02d}.png")
            stepped.append(
                {
                    "file": f"frames/s{k:02d}.png",
                    "t": t + k / 30,
                    "t0": t + k / 30,
                    "digest": f"s{k}",
                    "progress": [u],
                }
            )
        rest = [
            {**f, "file": stepped[-1]["file"], "digest": stepped[-1]["digest"]}
            for f in tl["frames"]
            if f["t"] >= t + self.STEPPED / 30
        ]
        tl["frames"] = (
            [f for f in tl["frames"] if f["t"] < t]
            + [f for k, f in enumerate(stepped) if k != drop]
            + rest
        )
        tl["events"].append(
            {
                "name": "stepped",
                "step": "open-result",
                "t": t,
                "fps": 30,
                "frames": self.STEPPED,
            }
        )
        (dst / "timeline.json").write_text(json.dumps(tl))
        return dst

    def test_a_stepped_step_plays_one_captured_frame_per_output_frame(self):
        r, edl = self.build(self.stepped_capture("capture-stepped"), "stepped")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        seg = next(s for s in edl["segments"] if s["kind"] == "stepped")
        video, frames = self.render("stepped")
        shown = [
            f["captures"][0]
            for f in frames
            if seg["out0"] - 1e-3 <= f["t_out"] < seg["out1"] - 1e-3
        ]
        self.assertEqual(
            shown, [round(1014.75 + k / 30, 4) for k in range(self.STEPPED)]
        )
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-stepped.json", name="quality-control-stepped"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)
        self.assertEqual(
            next(c for c in report["checks"] if c["check"] == "stepped-frames")[
                "status"
            ],
            "PASS",
        )

    def test_a_dropped_stepped_frame_fails_quality_control(self):
        r, _ = self.build(self.stepped_capture("capture-dropped", drop=5), "dropped")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        video, _ = self.render("dropped")
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-dropped.json", name="quality-control-dropped"
        )
        self.assertEqual(self.failed(report), {"stepped-frames"}, r.stdout)

    def test_a_stepped_step_recorded_at_another_frame_rate_is_refused(self):
        cfg = self.tmp / "fps60.json"
        cfg.write_text(json.dumps({"output": {"fps": 60}}))
        r, edl = self.build(
            self.stepped_capture("capture-stepped-fps"), "stepped-fps", "--config", cfg
        )
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn(
            "recorded frame by frame at 30 fps, but output.fps is 60", r.stderr
        )

    def test_move_only_step_is_cursor_travel(self):
        def edit(ev: Any) -> None:
            k = next(
                i
                for i, e in enumerate(ev)
                if e["name"] == "move" and e["step"] == "search"
            )
            ev[k]["from"] = {"x": 700, "y": 60}
            ev.insert(
                k,
                {
                    "name": "move",
                    "step": "point-at-nav",
                    "t": 1005.4,
                    "t1": 1006.2,
                    "from": {"x": 200, "y": 331},
                    "to": {"x": 700, "y": 60},
                },
            )

        capture = self.variant_capture("capture-move-only", edit)
        edl_path = self.tmp / "edl-move-only.json"
        r = run("build_edl.py", capture, self.tmp / "script.json", edl_path)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        self.assertEqual(
            [s["id"] for s in edl["steps"]], ["get-started", "search", "open-result"]
        )
        self.assertIn({"x": 700, "y": 60}, [m["to"] for m in edl["cursor"]["moves"]])

    def test_typed_step_that_changes_url_is_a_navigation(self):
        def edit(ev: Any) -> None:
            for e in ev:
                if (
                    e["name"] == "settled"
                    and e["step"] == "search"
                    or e["name"] == "click"
                    and e["step"] == "open-result"
                ):
                    e["url"] = "file:///docs.html?q=abc"

        capture = self.variant_capture("capture-typed-nav", edit)
        edl_path = self.tmp / "edl-typed-nav.json"
        r = run("build_edl.py", capture, self.tmp / "script.json", edl_path)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        self.assertTrue(
            next(s for s in edl["steps"] if s["id"] == "search")["navigates"]
        )
        self.assertEqual(len(edl["nav_cuts"]), 3)
        self.assertNotIn(
            ("search", "results"), {(sg["step"], sg["kind"]) for sg in edl["segments"]}
        )
        self.assertIn([1010.551, 1011.2], edl["forbidden_source"])
        for c in edl["nav_cuts"]:
            before = [k for k in edl["camera"] if k["t"] <= c]
            self.assertEqual(before[-1]["rect"], [0.0, 0.0, float(W), float(H)])

    def test_edl_plan_keeps_navigation_cuts_at_one_x(self):
        edl = json.loads(self.edl.read_text())
        self.assertEqual(len(edl["nav_cuts"]), 2)
        for c in edl["nav_cuts"]:
            before = [k for k in edl["camera"] if k["t"] <= c]
            self.assertEqual(before[-1]["rect"], [0.0, 0.0, float(W), float(H)])

    def test_modal_opening_after_the_click_passes_quality_control(self):
        capture = self.tmp / "capture-modal"
        make_capture(capture, modal=True)
        edl_path = self.tmp / "edl-modal.json"
        r = run("build_edl.py", capture, self.tmp / "script.json", edl_path)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        out = self.tmp / "modal.mp4"
        r = run("produce.py", edl_path, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        r, report = self.quality_control(
            out, edl=edl_path, name="quality-control-modal"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)

    def test_click_at_the_page_edge_gets_a_zoomed_shot(self):
        def edit(ev: Any) -> None:
            for e in ev:
                if e["name"] == "move" and e["step"] == "search":
                    e["to"] = {"x": 868, "y": 22}
                elif e["name"] == "click" and e["step"] == "search":
                    e.update(x=868, y=22, box=[830, 8, 76, 28], block=None)

        capture = self.variant_capture("capture-edge-target", edit)
        edl_path = self.tmp / "edl-edge-target.json"
        r = run("build_edl.py", capture, self.tmp / "script.json", edl_path)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        click = next(s["click_out"] for s in edl["steps"] if s["id"] == "search")
        rect = [k["rect"] for k in edl["camera"] if k["t"] <= click][-1]
        self.assertLess(rect[2], W / 1.2, rect)

    def test_refused_plan_removes_the_earlier_edl(self):
        cfg = self.tmp / "refuse.json"
        cfg.write_text(json.dumps({"camera": {"edge_ink": -1}}))
        edl_path = self.tmp / "edl-refused.json"
        shutil.copy(self.edl, edl_path)
        r = run(
            "build_edl.py",
            self.tmp / "capture",
            self.tmp / "script.json",
            edl_path,
            "--config",
            cfg,
        )
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertFalse(edl_path.exists())
        self.assertTrue(edl_path.with_suffix(".rejected.json").exists())

    def test_refusal_names_the_steps_whose_shot_search_found_nothing(self):
        cfg = self.tmp / "refuse-shots.json"
        cfg.write_text(json.dumps({"camera": {"edge_ink": -1}}))
        r = run(
            "build_edl.py",
            self.tmp / "capture",
            self.tmp / "script.json",
            self.tmp / "edl-noshot.json",
            "--config",
            cfg,
        )
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn(
            "shot search: no click shot passed for get-started, search, open-result",
            r.stdout,
        )

    def test_an_outcome_hold_lasts_its_reading_time_and_passes_stillness_with_the_camera_off(
        self,
    ):
        per_word = json.loads((HERE / "defaults.json").read_text())["captions"][
            "seconds_per_word"
        ]
        script = json.loads(json.dumps(SCRIPT))
        script["steps"]["search"]["outcome"] = (
            "Three results for abc, the first one is open"
        )
        script["steps"]["open-result"]["outcome"] = (
            "Trace viewer open, every panel in view now"
        )
        path = self.tmp / "script-read.json"
        path.write_text(json.dumps(script))
        edl_path = self.tmp / "edl-read.json"
        r = run(
            "build_edl.py",
            self.tmp / "capture",
            path,
            edl_path,
            "--layers",
            "camera=false",
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        outcomes = {c["step"]: c for c in edl["captions"] if c["kind"] == "outcome"}
        for step in ("search", "open-result"):
            a, b = outcomes[step]["span"]
            self.assertGreaterEqual(
                b - a,
                per_word * len(script["steps"][step]["outcome"].split()) - 1e-3,
                step,
            )
        out = self.tmp / "read.mp4"
        r = run("produce.py", edl_path, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        r, report = self.quality_control(out, edl=edl_path, name="quality-control-read")
        self.assertEqual(self.failed(report), set(), r.stdout)
        details = {c["check"]: c["detail"] for c in report["checks"]}
        self.assertEqual(details["zoom-share"], "camera layer off")
        self.assertIn("to read an outcome", details["stillness"])

    def own_lines_end_with_the_step_caption(self, name, capture, step, outcome, clips):
        """Narrate step (an in-place step given outcome) with clips {clip name: seconds}; its caption gives way to
        the outcome when the hold starts, so its own lines must end by then, and the video passes quality control."""
        script = json.loads(json.dumps(SCRIPT))
        script["steps"][step]["outcome"] = outcome
        path = self.tmp / f"script-{name}.json"
        path.write_text(json.dumps(script))
        audio = self.tmp / f"audio-{name}"
        audio.mkdir()
        for clip, seconds in clips.items():
            subprocess.run(
                [
                    "ffmpeg",
                    "-v",
                    "error",
                    "-y",
                    "-f",
                    "lavfi",
                    "-i",
                    f"sine=frequency=440:sample_rate=24000:duration={seconds}",
                    str(audio / f"{clip}.wav"),
                ],
                check=True,
            )
        edl_path = self.tmp / f"edl-{name}.json"
        r = run("build_edl.py", capture, path, edl_path, "--audio-dir", audio)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        self.assertFalse(next(s for s in edl["steps"] if s["id"] == step)["navigates"])
        caption = next(
            c for c in edl["captions"] if c["step"] == step and c["kind"] == "step"
        )
        own = [x for x in edl["audio"] if x["step"] == step and x["kind"] != "outcome"]
        self.assertEqual(len(own), len(clips))
        for x in own:
            self.assertLessEqual(x["end"], caption["span"][1] + 1e-3, x["kind"])
        out = self.tmp / f"{name}.mp4"
        r = run("produce.py", edl_path, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        r, report = self.quality_control(
            out, edl=edl_path, name=f"quality-control-{name}"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)

    def test_a_typed_in_place_step_s_narration_ends_before_its_outcome_replaces_its_caption(
        self,
    ):
        self.own_lines_end_with_the_step_caption(
            "inplace-typed",
            self.tmp / "capture",
            "search",
            "Three results",
            {"search": 3.0, "search.results": 2.0},
        )

    def test_a_clicked_in_place_step_s_narration_ends_before_its_outcome_replaces_its_caption(
        self,
    ):
        def edit(ev: Any) -> None:
            for e in ev:
                if e["name"] in ("click", "settled") and e["step"] == "open-result":
                    e["url"] = "file:///docs.html"

        capture = self.variant_capture("capture-click-inplace", edit)
        self.own_lines_end_with_the_step_caption(
            "inplace-click",
            capture,
            "open-result",
            "Trace viewer open",
            {"open-result": 4.0},
        )

    def test_an_outcome_hold_gets_no_reading_time_with_the_captions_off(self):
        script = json.loads(json.dumps(SCRIPT))
        script["steps"]["search"]["outcome"] = (
            "Three results for abc, the first one is open"
        )
        path = self.tmp / "script-nocap.json"
        path.write_text(json.dumps(script))
        edl_path = self.tmp / "edl-nocap.json"
        r = run(
            "build_edl.py",
            self.tmp / "capture",
            path,
            edl_path,
            "--layers",
            "captions=false",
        )
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        holds = [
            sg
            for sg in json.loads(edl_path.read_text())["segments"]
            if sg.get("kind") == "hold"
        ]
        self.assertEqual([sg["read"] for sg in holds], [0.0] * len(holds))

    def test_crossfade_across_the_cut_fails(self):
        edl = json.loads(self.edl.read_text())
        c = int(round(edl["nav_cuts"][0] * self.fps))
        frames = {}

        def keep(i, prev, cur, nxt):
            if i in (c - 3, c + 3):
                frames[i] = cur
            return cur

        rewrite(self.video, self.tmp / "probe.mp4", keep)
        a, b = frames[c - 3], frames[c + 3]

        def fade(i, prev, cur, nxt):
            if c - 2 <= i <= c + 2:
                w = (i - (c - 3)) / 6
                return a * (1 - w) + b * w
            return cur

        rewrite(self.video, self.tmp / "xfade.mp4", fade)
        r, report = self.quality_control(
            self.tmp / "xfade.mp4", name="quality-control-xfade"
        )
        self.assertEqual(r.returncode, 1)
        self.assertIn("crossfade", self.failed(report))

    def test_white_frame_fails(self):
        k = int(round(5.0 * self.fps))
        rewrite(
            self.video,
            self.tmp / "white.mp4",
            lambda i, p, cur, n: np.full_like(cur, 255) if i == k else cur,
        )
        r, report = self.quality_control(
            self.tmp / "white.mp4", name="quality-control-white"
        )
        self.assertEqual(r.returncode, 1)
        self.assertIn("blank", self.failed(report))

    def test_frozen_stretch_fails(self):
        start = int(round(6.0 * self.fps))
        held = {}

        def freeze(i, prev, cur, nxt):
            if i == start:
                held["f"] = cur
            return held["f"] if start <= i < start + 60 else cur

        rewrite(self.video, self.tmp / "frozen.mp4", freeze)
        r, report = self.quality_control(
            self.tmp / "frozen.mp4", name="quality-control-frozen"
        )
        self.assertEqual(r.returncode, 1)
        self.assertIn("stillness", self.failed(report))

    def test_full_frame_render_under_zoomed_edl_fails_zoom_share(self):
        flat = self.tmp / "flat.mp4"
        r = run("produce.py", self.edl, flat, "--preset", "veryfast", "--off", "camera")
        self.assertEqual(r.returncode, 0, r.stderr)
        r, report = self.quality_control(flat, name="quality-control-flat")
        self.assertEqual(r.returncode, 1)
        self.assertIn("zoom-share", self.failed(report))

    def test_zoom_rect_cutting_text_fails_edge_clip(self):
        edl = json.loads(self.edl.read_text())
        bad = [330.0, 100.0, 640.0, 360.0]
        for k in edl["camera"]:
            if k["rect"] != [0.0, 0.0, float(W), float(H)]:
                k["rect"] = bad
        path = self.tmp / "edl-clip.json"
        path.write_text(json.dumps(edl))
        out = self.tmp / "clip.mp4"
        r = run("produce.py", path, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        r, report = self.quality_control(out, edl=path, name="quality-control-clip")
        self.assertEqual(r.returncode, 1)
        self.assertIn("edge-clip", self.failed(report))

    def test_zoomed_url_cut_fails_even_with_clean_edges(self):
        edl = json.loads(self.edl.read_text())
        cut = edl["nav_cuts"][0]
        zoomed = [0.0, 0.0, 784.0, 441.0]
        for k in edl["camera"]:
            if cut - 2.0 < k["t"] < cut + 1.3:
                k["rect"] = zoomed
        url_edl = self.tmp / "edl-zoomed-cut.json"
        url_edl.write_text(json.dumps(edl))
        out = self.tmp / "zoomed-cut.mp4"
        r = run("produce.py", url_edl, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        r, report = self.quality_control(
            out, edl=url_edl, name="quality-control-zoomed-url-cut"
        )
        self.assertIn("nav-cuts", self.failed(report), r.stdout)
        self.assertNotIn("edge-clip", self.failed(report), r.stdout)

        edl["nav_cuts"] = edl["nav_cuts"][1:]
        state_edl = self.tmp / "edl-zoomed-state-cut.json"
        state_edl.write_text(json.dumps(edl))
        r, report = self.quality_control(
            out, edl=state_edl, name="quality-control-zoomed-state-cut"
        )
        self.assertNotIn("nav-cuts", self.failed(report), r.stdout)


class FrameSeek(unittest.TestCase):
    """The seek time and short-read check quality_control.py's rgb() uses; standard library only, so they run on CI."""

    def test_seek_time_pins_the_first_and_last_frame(self):
        self.assertEqual(seek_time(0, 30), "0.0000")
        self.assertEqual(seek_time(338, 30), "11.2500")

    def test_seek_time_lands_in_the_gap_before_every_frame(self):
        for fi in range(1000):
            t = float(seek_time(fi, 30))
            self.assertTrue((fi - 1) / 30 < t <= fi / 30, f"frame {fi}: seek {t}")

    def test_short_read_names_the_frame_and_its_timestamp(self):
        for raw in (b"", b"\0" * (320 * 180 * 3 - 1)):
            with self.assertRaises(ValueError) as ctx:
                check_frame(raw, 338, 30, 320, 180)
            self.assertIn("frame 338", str(ctx.exception))
            self.assertIn("11.2667s", str(ctx.exception))
            self.assertNotIn("not enough image data", str(ctx.exception))

    def test_full_read_passes_through(self):
        raw = b"\0" * (320 * 180 * 3)
        self.assertIs(check_frame(raw, 338, 30, 320, 180), raw)


@unittest.skipUnless(HAVE_DEPS, "needs numpy, Pillow, ffmpeg and ffprobe")
class FrameSeekVideo(unittest.TestCase):
    """quality_control.py's frame grab on a real 339-frame, 30 fps H.264 video, whose last frame, 338, is one the
    old fi / fps seek missed: each grabbed frame is byte-identical to the frame ffmpeg selects by index."""

    N, FW, FH = 339, 320, 180

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="frame-seek-"))
        cls.addClassCleanup(shutil.rmtree, cls.tmp, ignore_errors=True)
        cls.video = cls.tmp / "testsrc.mp4"
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-y",
                "-f",
                "lavfi",
                "-i",
                f"testsrc=size={cls.FW}x{cls.FH}:rate=30",
                "-frames:v",
                str(cls.N),
                "-c:v",
                "libx264",
                "-pix_fmt",
                "yuv420p",
                str(cls.video),
            ],
            check=True,
        )

    def selected(self, fi):
        return subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-i",
                str(self.video),
                "-vf",
                f"select=eq(n\\,{fi})",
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

    def test_the_fixture_has_339_frames(self):
        r = subprocess.run(
            [
                "ffprobe",
                "-v",
                "error",
                "-select_streams",
                "v:0",
                "-count_frames",
                "-show_entries",
                "stream=nb_read_frames",
                "-of",
                "csv=p=0",
                str(self.video),
            ],
            capture_output=True,
            text=True,
            check=True,
        )
        self.assertEqual(r.stdout.strip(), str(self.N))

    def test_grab_returns_the_exact_frame(self):
        from quality_control import grab_rgb

        for fi in (0, 170, self.N - 1):
            with self.subTest(frame=fi):
                want = self.selected(fi)
                self.assertEqual(len(want), self.FW * self.FH * 3)
                if fi + 1 < self.N:
                    self.assertNotEqual(
                        hashlib.sha256(self.selected(fi + 1)).hexdigest(),
                        hashlib.sha256(want).hexdigest(),
                    )
                got = grab_rgb(self.video, fi, 30, self.FW, self.FH)
                self.assertEqual(
                    hashlib.sha256(got).hexdigest(), hashlib.sha256(want).hexdigest()
                )

    def test_grab_past_the_end_names_the_frame(self):
        from quality_control import grab_rgb

        with self.assertRaises(ValueError) as ctx:
            Image.frombytes(
                "RGB",
                (self.FW, self.FH),
                grab_rgb(self.video, self.N, 30, self.FW, self.FH),
            )
        self.assertIn(f"frame {self.N} at 11.3000s", str(ctx.exception))
        self.assertNotIn("not enough image data", str(ctx.exception))


class SteppedFrames(unittest.TestCase):
    """The evenness check on a step recorded frame by frame; standard library only, so it runs on CI."""

    def test_an_eased_curve_at_even_times_passes(self):
        progress = {k / 30: [(k / 12) ** 3] for k in range(13)}
        self.assertEqual(uneven_frames(sorted(progress), progress, 30), [])

    def test_a_repeated_and_a_skipped_frame_are_named(self):
        progress = {k / 30: [k / 12] for k in range(13)}
        shown = sorted(progress)
        shown[5] = shown[4]
        self.assertEqual([i for i, _ in uneven_frames(shown, progress, 30)], [5, 6])

    def test_a_frame_held_after_the_motion_ended_passes(self):
        progress = {0.0: ["finished"], 1 / 30: ["finished"]}
        self.assertEqual(uneven_frames([0.0, 0.0, 1 / 30], progress, 30), [])


class SegmentCut(unittest.TestCase):
    """Cutting a loading or navigation window out of a segment; standard library only, so it runs on CI."""

    def test_a_paced_segment_keeps_its_duration_across_the_parts(self):
        self.assertEqual(
            cut_segment((0, 4), [(1, 3)], 0.5), [(0, 1, 0.25), (3, 4, 0.25)]
        )

    def test_a_slowed_segment_plays_what_is_left_at_real_speed(self):
        self.assertEqual(
            cut_segment((0, 40), [(10, 30)], 4.0, slow=10),
            [(0, 10, 1.0), (30, 40, 1.0)],
        )

    def test_a_slowed_segment_keeps_its_shortest_length(self):
        self.assertEqual(
            cut_segment((0, 4), [(1, 3)], 0.6, slow=10, floor=0.6),
            [(0, 1, 0.3), (3, 4, 0.3)],
        )
        parts = cut_segment((0, 8), [(1, 3), (5, 7)], 0.8, slow=10, floor=0.8)
        self.assertEqual([(p, q) for p, q, _ in parts], [(0, 1), (3, 5), (7, 8)])
        self.assertAlmostEqual(sum(d for *_, d in parts), 0.8)

    def test_a_segment_wholly_inside_the_cut_is_gone(self):
        self.assertEqual(cut_segment((1, 2), [(0, 3)], 0.5), [])

    def test_a_segment_no_cut_touches_is_unchanged(self):
        self.assertEqual(cut_segment((1, 2), [(2, 3)], 0.5, slow=10), [(1, 2, 0.5)])
        self.assertEqual(cut_segment((1, 1), [(0, 3)], 0.5), [(1, 1, 0.5)])


class CropGeometry(unittest.TestCase):
    """The component crop's box; standard library only, so it runs on CI."""

    PW, PH, PAD = 1920, 1080, 48

    def test_an_interior_component_gets_the_padding_on_every_side(self):
        rect, w, h = crop_box([600, 400, 300, 120], self.PW, self.PH, self.PAD)
        self.assertEqual((rect, w, h), ([552, 352, 396, 216], 396, 216))

    def test_a_component_near_an_edge_stops_at_the_page(self):
        rect, w, h = crop_box([10, 400, 301, 120], self.PW, self.PH, self.PAD)
        self.assertEqual(rect[0], 0)
        self.assertEqual(w, 360)
        self.assertGreaterEqual(rect[0] + rect[2] - 311, self.PAD)

    def test_an_odd_width_puts_the_surplus_on_the_open_side(self):
        rect, w, _ = crop_box(
            [self.PW - 301, 400, 301, 120], self.PW, self.PH, self.PAD
        )
        self.assertEqual(w, 350)
        self.assertEqual(rect[0] + rect[2], self.PW)
        self.assertEqual(self.PW - 301 - rect[0], self.PAD + 1)

    def test_a_full_width_component_on_an_odd_page_rounds_down_centered(self):
        rect, w, _ = crop_box([0, 400, 1081, 120], 1081, self.PH, self.PAD)
        self.assertEqual((w, rect[0], rect[2]), (1080, 0.5, 1080))

    def test_every_position_and_scale_stays_inside_even_and_padded(self):
        for scale in (1.0, 1.37, 2.0, 4.0):
            for x in range(0, self.PW - 301, 97):
                for y in range(0, self.PH - 121, 83):
                    (rx, ry, rw, rh), w, h = crop_box(
                        [x, y, 301, 121], self.PW, self.PH, self.PAD, scale
                    )
                    at = (scale, x, y)
                    self.assertTrue(
                        rx >= 0
                        and ry >= 0
                        and rx + rw <= self.PW + 1e-6
                        and ry + rh <= self.PH + 1e-6,
                        at,
                    )
                    self.assertEqual((w % 2, h % 2), (0, 0), at)
                    self.assertAlmostEqual(rw * h, rh * w, places=4)
                    for edge, gap in (
                        (rx, x - rx),
                        (ry, y - ry),
                        (self.PW - rx - rw, rx + rw - x - 301),
                        (self.PH - ry - rh, ry + rh - y - 121),
                    ):
                        self.assertTrue(
                            edge < 1e-6 or gap >= self.PAD / scale - 1e-6, at
                        )

    def test_the_scale_fills_the_page_size_and_never_exceeds_the_capture(self):
        self.assertEqual(crop_scale([0, 0, 300, 120], self.PW, self.PH, self.PAD, 2), 2)
        self.assertEqual(
            crop_scale([0, 0, 1216, 120], self.PW, self.PH, self.PAD, 2), 1.5
        )
        self.assertEqual(
            crop_scale([0, 0, 1920, 1080], self.PW, self.PH, self.PAD, 2), 1
        )


@unittest.skipUnless(HAVE_DEPS and shutil.which("node"), "needs numpy, Pillow and node")
class RecorderAgreement(unittest.TestCase):
    """The recorder is JavaScript and the edit is Python: both sides of each shared rule give the same answer."""

    def node(self, module: str, code: str, *args: object) -> Any:
        source = f"import * as m from {json.dumps((HERE / module).as_uri())};\n{code}"
        return subprocess.run(
            ["node", "--input-type=module", "-e", source, *map(str, args)],
            capture_output=True,
            text=True,
        )

    def test_the_cursor_path_is_the_same_point_in_both_languages(self):
        from demo_common import cursor_point

        cases = [
            [{"x": a, "y": b}, {"x": c, "y": d}, bow, u / 8]
            for a, b, c, d in (
                (595, 297, 200, 331),
                (0.5, -10.5, 300.5, 40),
                (-20, -30, -400.25, 12.5),
                (50.5, 60, 50.5, 60),
            )
            for bow in ([0.045, 0.02], [-0.045, -0.02], [0, 0], None)
            for u in range(-1, 10)
        ]
        r = self.node(
            "cursor_path.mjs",
            "console.log(JSON.stringify(JSON.parse(process.argv[1]).map((c) => m.cursorPoint(...c))));",
            json.dumps(cases),
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        for case, js in zip(cases, json.loads(r.stdout), strict=True):
            x, y = cursor_point(*case)
            self.assertAlmostEqual(x, js["x"], delta=1e-9, msg=case)
            self.assertAlmostEqual(y, js["y"], delta=1e-9, msg=case)
            if case[0] == case[1]:
                self.assertAlmostEqual(x, case[0]["x"], delta=1e-9)
        straight = cursor_point({"x": 0, "y": 0}, {"x": 100, "y": 50}, None, 0.25)
        self.assertEqual(straight, (6.25, 3.125))

    def test_the_bow_side_is_the_parity_of_the_floored_endpoints(self):
        table = [
            ([0.5, 0, 0, 0], 1),
            ([1.5, 0, 0, 0], -1),
            ([-0.5, 0, 0, 0], -1),
            ([-1.5, 0, 0, 0], 1),
            ([100.5, 200.5, 300.5, 400.5], 1),
        ]
        r = self.node(
            "cursor_path.mjs",
            "console.log(JSON.stringify(JSON.parse(process.argv[1]).map(([a, b, c, d]) => "
            "m.bowSide({ x: a, y: b }, { x: c, y: d }))));",
            json.dumps([c for c, _ in table]),
        )
        self.assertEqual(json.loads(r.stdout), [side for _, side in table], r.stderr)

    def test_the_bow_stays_on_the_page(self):
        table = [
            ([200, 24, 1401, 24], [0.045, 0.02]),
            ([200, 1060, 1401, 1060], [-0.045, -0.02]),
            ([200, 500, 1401, 500], [-0.045, -0.02]),
            ([200, 500, 1400, 500], [0.045, 0.02]),
        ]
        r = self.node(
            "cursor_path.mjs",
            "console.log(JSON.stringify(JSON.parse(process.argv[1]).map(([a, b, c, d]) => "
            "m.bowInside({ x: a, y: b }, { x: c, y: d }, [0.045, 0.02], 1920, 1080))));",
            json.dumps([c for c, _ in table]),
        )
        self.assertEqual(json.loads(r.stdout), [bow for _, bow in table], r.stderr)
        r = self.node(
            "cursor_path.mjs",
            "console.log(JSON.stringify(m.bowInside({ x: 10, y: 2 }, { x: 1800, y: 2 }, [0.045, 0.02], 1920, 4)));",
        )
        self.assertEqual(json.loads(r.stdout), [0, 0], r.stderr)

    def test_both_config_readers_take_an_override_and_refuse_unknown_keys(self):
        from demo_common import load_config

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "c.json"
            code = "try { console.log(JSON.stringify(m.loadConfig(process.argv[1]))); } catch (e) { console.error(e.message); process.exit(1); }"
            path.write_text('{"cursor": {"bow_start": 0}}')
            r = self.node("demo_config.mjs", code, path)
            self.assertEqual(json.loads(r.stdout), load_config(path), r.stderr)
            self.assertEqual(json.loads(r.stdout)["cursor"]["bow_start"], 0)
            for bad, name in (
                ('{"cursor": {"bowl": 1}}', "bowl"),
                ('{"toString": {}}', "toString"),
                ('{"output": {"fps": 0}}', "output.fps"),
            ):
                path.write_text(bad)
                r = self.node("demo_config.mjs", code, path)
                self.assertEqual(r.returncode, 1, r.stdout)
                self.assertIn(name, r.stderr)
                with self.assertRaises(SystemExit) as ctx:
                    load_config(path)
                self.assertIn(name, str(ctx.exception))

    def test_the_animation_slow_factor_is_bounded_and_the_environment_wins(self):
        code = (
            "try { console.log(m.animationSlow({ capture: { animation_slow: 10 } }, JSON.parse(process.argv[1]))); } "
            "catch (e) { console.error(e.message); process.exit(1); }"
        )
        for env, want in (({}, "10"), ({"DEMO_ANIMATION_SLOW": "4"}, "4")):
            r = self.node("demo_config.mjs", code, json.dumps(env))
            self.assertEqual(r.stdout.strip(), want, r.stderr)
        for bad in ("0", "0.5", "fast", "1e7"):
            r = self.node(
                "demo_config.mjs", code, json.dumps({"DEMO_ANIMATION_SLOW": bad})
            )
            self.assertEqual(r.returncode, 1, bad)
            self.assertIn("DEMO_ANIMATION_SLOW", r.stderr)


@unittest.skipUnless(shutil.which("node"), "needs node")
class PageMotion(unittest.TestCase):
    """The recorder's clock and seek helpers against stand-ins for the page."""

    def node(self, code: str) -> Any:
        source = f"import * as m from {json.dumps((HERE / 'page_motion.mjs').as_uri())};\n{code}"
        r = subprocess.run(
            ["node", "--input-type=module", "-e", source],
            capture_output=True,
            text=True,
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    HELD_PAGE = """
        const asked = [], clocks = [100, 140];
        const frames = clocks.map((_, i) => ({ evaluate: async () => clocks[i] }));
        frames.push({ evaluate: async () => { throw new Error('detached'); } });
        const page = { context: () => ({ pages: () => [{ frames: () => frames }] }), clock: { pauseAt: async (t) => {
          asked.push(t);
          if (refuse(asked.length)) { clocks[1] += 16; throw new Error('Cannot fast-forward to the past'); }
        } } };
        const error = await m.holdClock(page).then(() => null, (e) => e.message);
        console.log(JSON.stringify({ asked, error }));"""

    def test_a_clock_that_moved_on_before_the_pause_is_paused_ahead_of_every_frame(
        self,
    ):
        got = self.node("const refuse = (n) => n === 1;" + self.HELD_PAGE)
        self.assertEqual(got, {"asked": [140, 176], "error": None})

    def test_a_clock_that_never_pauses_is_reported(self):
        got = self.node("const refuse = () => true;" + self.HELD_PAGE)
        self.assertEqual(
            (len(got["asked"]), got["error"]), (5, "Cannot fast-forward to the past")
        )

    def test_a_throwing_page_timer_does_not_stop_the_stepping(self):
        got = self.node("""
            const asked = [];
            const page = { clock: { runFor: async (ms) => { asked.push(ms); throw new Error('page bug'); } } };
            await m.stepClock(page, 16);
            await m.stepClock(page, 17);
            console.log(JSON.stringify(asked));""")
        self.assertEqual(got, [16, 17])

    def test_the_quiet_stretch_is_300_ms_of_page_time_up_to_ten_seconds(self):
        self.assertEqual(
            self.node("console.log(JSON.stringify([1, 10, 100].map(m.quietSeconds)));"),
            [0.3, 3, 10],
        )

    def test_a_page_is_still_once_its_unchanged_run_spans_the_quiet_stretch(self):
        got = self.node("""
            const run = (n, change = 0) => Array.from({ length: n }, (_, i) => ({ t0: i / 10, digest: i < change ? 'a' : 'b' }));
            const at = (...a) => m.stillFrom(...a)?.t0 ?? null;
            console.log(JSON.stringify([at(run(3), 0, 0), at(run(4), 0, 0), at(run(30), 0, 3), at(run(31), 0, 3),
              at(run(35, 5), 0, 3), at(run(36, 5), 0, 3), at(run(40), 1, 2), at([], 0, 0)]));""")
        self.assertEqual(got, [None, 0, None, 0, None, 0.5, 1, None])

    def test_seeking_leaves_an_animation_the_page_cancelled_alone(self):
        got = self.node("""
            class DocumentTimeline {}
            globalThis.DocumentTimeline = DocumentTimeline;
            globalThis.window = globalThis;
            const anim = () => ({ playState: 'running', playbackRate: 1, currentTime: 0, timeline: new DocumentTimeline(), calls: [],
              effect: { getComputedTiming() { return { endTime: 1000, progress: 0.5 }; } },
              pause() { this.playState = 'paused'; this.calls.push('pause'); },
              play() { this.playState = 'running'; this.calls.push('play'); },
              finish() { this.playState = 'finished'; this.calls.push('finish'); } });
            const kept = anim(), gone = anim(), late = anim();
            globalThis.document = { getAnimations: () => [kept, gone, late].filter((a) => a.playState !== 'idle') };
            m.installSeek();
            const first = window.__demoSeek(0).length;
            gone.playState = 'idle';
            gone.calls.length = 0;
            const second = window.__demoSeek(100).length;
            late.playState = 'idle';
            late.calls.length = 0;
            window.__demoRelease();
            console.log(JSON.stringify({ first, second, at: kept.currentTime, kept: kept.calls.at(-1), gone: gone.calls, late: late.calls }));""")
        self.assertEqual(
            got,
            {
                "first": 3,
                "second": 2,
                "at": 100,
                "kept": "play",
                "gone": [],
                "late": [],
            },
        )

    def test_an_animation_the_page_starts_again_is_followed_from_its_new_start(self):
        got = self.node("""
            class DocumentTimeline {}
            globalThis.DocumentTimeline = DocumentTimeline;
            globalThis.window = globalThis;
            const a = { playState: 'running', playbackRate: 1, currentTime: 0, timeline: new DocumentTimeline(),
              effect: { getComputedTiming: () => ({ endTime: 100, progress: a.currentTime / 100 }) },
              pause() { this.playState = 'paused'; }, play() { this.playState = 'running'; }, finish() { this.playState = 'finished'; } };
            globalThis.document = { getAnimations: () => [a] };
            m.installSeek();
            const at = (ms) => window.__demoSeek(ms)[0];
            const seen = [at(50), at(100)];
            a.currentTime = 0;
            a.play();
            seen.push(at(150), at(180));
            console.log(JSON.stringify(seen));""")
        self.assertEqual(got, [0.5, "finished", 0, 0.3])


class RippleGeometry(unittest.TestCase):
    """The click ring produce.py draws; standard library only, so it runs on CI. Today's ring, unscaled, has
    stroke 3z and gap (3 + 9 grow)z."""

    FW, FH = 1920, 1080
    SMALL = (900, 500, 60, 30)

    def test_a_near_edge_limits_only_its_own_side(self):
        z, box = 1.6, (5, 400, 200, 60)
        self.assertGreaterEqual(box[2], SMALL_TARGET)
        g = ring(box, 1.0, z, (self.FW, self.FH))
        self.assertLess(g.gaps[0], 12 * z)
        for side in g.gaps[1:]:
            self.assertAlmostEqual(side, 12 * z)

    def test_a_small_target_at_zoom_1_gets_a_larger_ring_inside_the_frame(self):
        for grow in (0.0, 0.5, 1.0):
            g = ring(self.SMALL, grow, 1.0, (self.FW, self.FH))
            self.assertGreater(g.stroke, 3.0)
            for side in g.gaps:
                self.assertGreater(side, 3 + 9 * grow)
            for clipped, drawn in zip(g.outer, g.bbox):
                self.assertAlmostEqual(clipped, drawn, delta=0.06)
            self.assertTrue(
                1 <= g.outer[0] < g.outer[2] <= self.FW - 1
                and 1 <= g.outer[1] < g.outer[3] <= self.FH - 1
            )

    def test_a_target_at_zoom_above_1_is_unchanged(self):
        for z in (1.1, 1.3, 1.6):
            for box in (self.SMALL, (700, 400, 400, 80)):
                for grow in (0.25, 0.5, 1.0):
                    g = ring(box, grow, z, (self.FW, self.FH))
                    self.assertAlmostEqual(g.stroke, 3 * z)
                    for side in g.gaps:
                        self.assertAlmostEqual(side, (3 + 9 * grow) * z)

    def test_a_larger_output_scales_the_ring_with_the_page(self):
        g1 = ring(self.SMALL, 0.5, 1.0, (self.FW, self.FH))
        g2 = ring(
            tuple(2 * v for v in self.SMALL),
            0.5,
            2.0,
            (2 * self.FW, 2 * self.FH),
            zoom=1.0,
        )
        self.assertAlmostEqual(g2.stroke, 2 * g1.stroke)
        for a, b in zip(g1.gaps, g2.gaps, strict=True):
            self.assertAlmostEqual(b, 2 * a)

    def test_a_small_target_near_an_edge_never_has_the_ring_over_it(self):
        w, h = self.SMALL[2:]
        for d in range(9):
            for box in ((self.FW - w - d, d, w, h), (d, self.FH - h - d, w, h)):
                for grow in (0.0, 0.1, 0.3, 0.6, 1.0):
                    g = ring(box, grow, 1.0, (self.FW, self.FH))
                    self.assertIsNotNone(g)
                    inset = (HALO - 0.5) * g.stroke
                    self.assertLessEqual(
                        g.line[0] + inset, box[0] - 1 + 1e-9, (d, box, grow)
                    )
                    self.assertLessEqual(
                        g.line[1] + inset, box[1] - 1 + 1e-9, (d, box, grow)
                    )
                    self.assertGreaterEqual(
                        g.line[2] - inset, box[0] + w + 1 - 1e-9, (d, box, grow)
                    )
                    self.assertGreaterEqual(
                        g.line[3] - inset, box[1] + h + 1 - 1e-9, (d, box, grow)
                    )

    def test_the_small_target_scale_holds_through_a_zoom_change(self):
        cssw, cssh = 115, 30
        strokes = [
            ring((900, 500, cssw * z, cssh * z), 0.5, z, (self.FW, self.FH)).stroke / z
            for z in (1.0, 1.02, 1.04, 1.05)
        ]
        self.assertEqual(strokes, sorted(strokes, reverse=True))
        self.assertGreater(strokes[-1], 3.0)


if __name__ == "__main__":
    unittest.main()
