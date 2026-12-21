import atexit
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


try:
    import numpy as np
    from PIL import Image, ImageDraw

    HAVE_DEPS = (
        shutil.which("ffmpeg") is not None and shutil.which("ffprobe") is not None
    )
except ImportError:
    HAVE_DEPS = False

REQUIRE_DEPS = os.environ.get("DEMO_VIDEO_REQUIRE_DEPS") == "1"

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
                "digest": hashlib.md5(cache[key], usedforsecurity=False).hexdigest(),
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
    return subprocess.run(  # noqa: S603  # test invokes local demo-video script via sys.executable
        [sys.executable, *map(str, args)], capture_output=True, text=True, cwd=HERE
    )


def rewrite(src: Path, dst: Path, fn: Any) -> None:
    ffmpeg = shutil.which("ffmpeg") or "ffmpeg"
    dec = subprocess.Popen(  # noqa: S603  # fixed ffmpeg decoder over test video
        [
            ffmpeg,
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
    enc = subprocess.Popen(  # noqa: S603  # fixed ffmpeg encoder for test video
        [
            ffmpeg,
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


_BASE: list[Path] = []


def base_plan() -> Path:
    """A directory holding the drawn capture, its script and the plan built from them, made once per process."""
    if not _BASE:
        base = Path(tempfile.mkdtemp(prefix="demo-video-base-"))
        if not os.environ.get("DEMO_VIDEO_KEEP"):
            atexit.register(shutil.rmtree, base, ignore_errors=True)
        make_capture(base / "capture")
        (base / "script.json").write_text(json.dumps(SCRIPT))
        r = run(
            "build_edl.py", base / "capture", base / "script.json", base / "edl.json"
        )
        if r.returncode != 0:
            raise RuntimeError(r.stdout + r.stderr)
        _BASE.append(base)
    return _BASE[0]


class PipelineCase(unittest.TestCase):
    """A drawn capture, its script and the plan built from them, with the pipeline's stages as helpers."""

    tmp: Path
    edl: Path

    @classmethod
    def setUpClass(cls) -> None:
        if not HAVE_DEPS:
            raise AssertionError(
                "numpy, Pillow, ffmpeg or ffprobe missing and DEMO_VIDEO_REQUIRE_DEPS=1"
            )
        cls.tmp = Path(tempfile.mkdtemp(prefix="demo-video-"))
        base = base_plan()
        shutil.copytree(base / "capture", cls.tmp / "capture")
        for name in ("script.json", "edl.json"):
            shutil.copy(base / name, cls.tmp / name)
        cls.edl = cls.tmp / "edl.json"

    @classmethod
    def tearDownClass(cls) -> None:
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
        ffprobe = shutil.which("ffprobe") or "ffprobe"
        out = subprocess.run(  # noqa: S603  # fixed ffprobe check on test video
            [
                ffprobe,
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


@unittest.skipUnless(
    HAVE_DEPS or REQUIRE_DEPS,
    "needs numpy, Pillow, ffmpeg and ffprobe (set DEMO_VIDEO_REQUIRE_DEPS=1 to fail instead)",
)
class RenderedVideo(PipelineCase):
    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        cls.video = cls.tmp / "demo.mp4"
        r = run("produce.py", cls.edl, cls.video, "--preset", "veryfast")
        if r.returncode != 0:
            raise RuntimeError(r.stdout + r.stderr)
        cls.fps = 30

    def test_produced_video_passes_quality_control(self):
        r, report = self.quality_control(self.video)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.failed(report), set())
        share = next(c for c in report["checks"] if c["check"] == "zoom-share")
        self.assertEqual(share["status"], "PASS")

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

    def test_larger_output_renders_every_layer_at_its_size(self):
        capture = self.variant_capture("capture-dsf4", lambda _ev: None, dsf=4)
        big = {}
        for f in sorted((capture / "frames").iterdir()):
            data = f.read_bytes()
            key = hashlib.md5(data, usedforsecurity=False).hexdigest()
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
        video, frames = self.render("scale2")
        self.assertEqual(
            {tuple(f["caption"]) for f in frames if "caption" in f},
            {tuple(round(v * 2) for v in c["box"]) for c in edl["captions"]},
        )
        self.assertEqual(self.frame_size(video), [W * 2, H * 2])
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-scale2.json", name="quality-control-scale2"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)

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

        r, _edl = self.build(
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

    def test_crossfade_across_the_cut_fails(self):
        edl = json.loads(self.edl.read_text())
        c = round(edl["nav_cuts"][0] * self.fps)
        frames = {}

        def keep(i, _prev, cur, _nxt):
            if i in (c - 3, c + 3):
                frames[i] = cur
            return cur

        rewrite(self.video, self.tmp / "probe.mp4", keep)
        a, b = frames[c - 3], frames[c + 3]

        def fade(i, _prev, cur, _nxt):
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
        k = round(5.0 * self.fps)
        rewrite(
            self.video,
            self.tmp / "white.mp4",
            lambda i, _p, cur, _n: np.full_like(cur, 255) if i == k else cur,
        )
        r, report = self.quality_control(
            self.tmp / "white.mp4", name="quality-control-white"
        )
        self.assertEqual(r.returncode, 1)
        self.assertIn("blank", self.failed(report))

    def test_frozen_stretch_fails(self):
        start = round(6.0 * self.fps)
        held = {}

        def freeze(i, _prev, cur, _nxt):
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


@unittest.skipUnless(
    HAVE_DEPS or REQUIRE_DEPS,
    "needs numpy, Pillow, ffmpeg and ffprobe (set DEMO_VIDEO_REQUIRE_DEPS=1 to fail instead)",
)
class FrameSeekVideo(unittest.TestCase):
    """quality_control.py's frame grab on a real 339-frame, 30 fps H.264 video, whose last frame, 338, is one the
    old fi / fps seek missed: each grabbed frame is byte-identical to the frame ffmpeg selects by index."""

    N, FW, FH = 339, 320, 180

    @classmethod
    def setUpClass(cls):
        if not HAVE_DEPS:
            raise AssertionError(
                "numpy, Pillow, ffmpeg or ffprobe missing and DEMO_VIDEO_REQUIRE_DEPS=1"
            )
        cls.tmp = Path(tempfile.mkdtemp(prefix="frame-seek-"))
        cls.addClassCleanup(shutil.rmtree, cls.tmp, ignore_errors=True)
        cls.video = cls.tmp / "testsrc.mp4"
        ffmpeg = shutil.which("ffmpeg") or "ffmpeg"
        subprocess.run(  # noqa: S603  # fixed ffmpeg test fixture command
            [
                ffmpeg,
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
        ffmpeg = shutil.which("ffmpeg") or "ffmpeg"
        return subprocess.run(  # noqa: S603  # fixed ffmpeg frame-select check
            [
                ffmpeg,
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
        ffprobe = shutil.which("ffprobe") or "ffprobe"
        r = subprocess.run(  # noqa: S603  # fixed ffprobe frame-count check
            [
                ffprobe,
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


if __name__ == "__main__":
    unittest.main()
