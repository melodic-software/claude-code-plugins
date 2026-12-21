# test-scope: plugins/playwright/skills/demo-video/scripts/frame_seek.py plugins/playwright/skills/demo-video/scripts/quality_control.py plugins/playwright/skills/demo-video/scripts/stepped_frames.py
"""Narration clips placed in an edit: trimmed, fitted to their steps and over before the caption they belong to."""

import json
import shutil
import subprocess
import unittest
from pathlib import Path
from typing import Any

import test_demo_video as pipeline


@unittest.skipUnless(
    pipeline.HAVE_DEPS or pipeline.REQUIRE_DEPS,
    "needs numpy, Pillow, ffmpeg and ffprobe (set DEMO_VIDEO_REQUIRE_DEPS=1 to fail instead)",
)
class Narration(pipeline.PipelineCase):
    def test_narration_trims_leading_silence_and_fits_the_edit(self):
        audio = self.tmp / "audio"
        clip = audio / "get-started"
        clip.mkdir(parents=True)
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
        r = pipeline.run(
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
        r = pipeline.run("produce.py", edl_path, out, "--preset", "veryfast")
        self.assertEqual(r.returncode, 0, r.stderr)
        ffprobe = shutil.which("ffprobe") or "ffprobe"
        streams = subprocess.run(  # noqa: S603  # fixed ffprobe test check
            [
                ffprobe,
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

    def own_lines_end_with_the_step_caption(
        self, name: str, capture: Path, step: str, line: tuple[str, dict[str, float]]
    ) -> None:
        """Narrate an in-place step; `line` is the outcome it is given and its clips {clip name: seconds}. Its caption
        gives way to the outcome when the hold starts, so its own lines must end by then, and the video passes
        quality control."""
        outcome, clips = line
        script = json.loads(json.dumps(pipeline.SCRIPT))
        script["steps"][step]["outcome"] = outcome
        path = self.tmp / f"script-{name}.json"
        path.write_text(json.dumps(script))
        audio = self.tmp / f"audio-{name}"
        audio.mkdir()
        ffmpeg = shutil.which("ffmpeg") or "ffmpeg"
        for clip, seconds in clips.items():
            subprocess.run(  # noqa: S603  # fixed ffmpeg test fixture command
                [
                    ffmpeg,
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
        r = pipeline.run("build_edl.py", capture, path, edl_path, "--audio-dir", audio)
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
        r = pipeline.run("produce.py", edl_path, out, "--preset", "veryfast")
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
            ("Three results", {"search": 3.0, "search.results": 2.0}),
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
            ("Trace viewer open", {"open-result": 4.0}),
        )


if __name__ == "__main__":
    unittest.main()
