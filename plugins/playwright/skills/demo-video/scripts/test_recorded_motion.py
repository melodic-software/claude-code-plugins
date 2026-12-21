# test-scope: plugins/playwright/skills/demo-video/scripts/*
"""Steps the recorder captured in a special way, planned and rendered: a hover, and a motion captured frame by frame.

The frame-by-frame capture is record.mjs's own output, fixture/motion/capture. After a change to what record.mjs writes
or to the page beside it, record it again (with playwright-core and Chromium available, as for record.mjs):
node fixture/motion/regenerate.mjs [--playwright-core <dir>]. That script also makes frames with one digest share one
file and takes the local directory out of the page's URL; the recorded numbers stay as they are."""

import json
import shutil
import tempfile
import unittest
from pathlib import Path
from typing import Any

import test_demo_video as pipeline

SAMPLE = Path(__file__).resolve().parent / "fixture/motion/capture"
NEEDS = "needs numpy, Pillow, ffmpeg and ffprobe"


@unittest.skipUnless(pipeline.HAVE_DEPS or pipeline.REQUIRE_DEPS, NEEDS)
class HoverStep(pipeline.PipelineCase):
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
        hold_starts: dict[str, float] = {}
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
                hold_starts[name] = held["out0"]
                self.assertAlmostEqual(held["out1"] - held["out0"], want, places=3)
                self.assertEqual(
                    [c["t"] for c in edl["cursor"]["clicks"]], [1004.15, 1008.75]
                )
                rect = [k["rect"] for k in edl["camera"] if k["t"] <= held["out0"]][-1]
                self.assertLess(rect[2], pipeline.W)
        video, frames = self.render("hover-2.2")
        hold_start = hold_starts["hover-2.2"]
        self.assertFalse(
            [f for f in frames if "ripple" in f and f["t_out"] >= hold_start]
        )
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-hover-2.2.json", name="quality-control-hover"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)


@unittest.skipUnless(pipeline.HAVE_DEPS or pipeline.REQUIRE_DEPS, NEEDS)
class SteppedStep(pipeline.PipelineCase):
    """The sample's `slide` step was captured one frame at a time; each test starts from a copy of the sample."""

    @classmethod
    def setUpClass(cls) -> None:
        if not pipeline.HAVE_DEPS:
            raise AssertionError(
                "numpy, Pillow, ffmpeg or ffprobe missing and DEMO_VIDEO_REQUIRE_DEPS=1"
            )
        cls.tmp = Path(tempfile.mkdtemp(prefix="demo-video-"))
        script = {
            "title": "Motion sample",
            "steps": {"slide": {"caption": "Slide"}, "hint": {"caption": "Hint"}},
        }
        (cls.tmp / "script.json").write_text(json.dumps(script))

    def sample(self, name: str, drop: int | None = None) -> tuple[Path, list[Any]]:
        """(a copy of the recorded sample, its stepped frames); `drop` takes that stepped frame off the timeline."""
        dst = self.tmp / name
        shutil.copytree(SAMPLE, dst)
        tl = json.loads((dst / "timeline.json").read_text())
        event = next(e for e in tl["events"] if e["name"] == "stepped")
        end = event["t"] + (event["frames"] - 0.5) / event["fps"]
        stepped = [f for f in tl["frames"] if event["t"] <= f["t"] < end]
        self.assertEqual(len(stepped), event["frames"])
        if drop is not None:
            tl["frames"].remove(stepped[drop])
            (dst / "timeline.json").write_text(json.dumps(tl))
        return dst, stepped

    def test_a_stepped_step_plays_one_captured_frame_per_output_frame(self) -> None:
        capture, stepped = self.sample("capture-stepped")
        r, edl = self.build(capture, "stepped")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        seg = next(s for s in edl["segments"] if s["kind"] == "stepped")
        video, frames = self.render("stepped")
        shown = [
            f["captures"][0]
            for f in frames
            if seg["out0"] - 1e-3 <= f["t_out"] < seg["out1"] - 1e-3
        ]
        self.assertEqual(shown, [round(f["t"], 4) for f in stepped])
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-stepped.json", name="quality-control-stepped"
        )
        self.assertEqual(self.failed(report), set(), r.stdout)
        check = next(c for c in report["checks"] if c["check"] == "stepped-frames")
        self.assertEqual(check["status"], "PASS")

    def test_a_dropped_stepped_frame_fails_quality_control(self) -> None:
        """The frame is on the slow tail of the ease-out: a gap in its fast part is also a visible jump, which moves
        the camera."""
        capture, _ = self.sample("capture-dropped", drop=8)
        r, _ = self.build(capture, "dropped")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        video, _ = self.render("dropped")
        r, report = self.quality_control(
            video, edl=self.tmp / "edl-dropped.json", name="quality-control-dropped"
        )
        self.assertEqual(self.failed(report), {"stepped-frames"}, r.stdout)

    def test_a_stepped_step_recorded_at_another_frame_rate_is_refused(self) -> None:
        cfg = self.tmp / "fps60.json"
        cfg.write_text(json.dumps({"output": {"fps": 60}}))
        capture, _ = self.sample("capture-stepped-fps")
        r, edl = self.build(capture, "stepped-fps", "--config", cfg)
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn(
            "recorded frame by frame at 30 fps, but output.fps is 60", r.stderr
        )


if __name__ == "__main__":
    unittest.main()
