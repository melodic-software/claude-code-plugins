# test-scope: plugins/animation/requirements.in
"""inkstats hold timing: a rotoscope work dir's last drawing uses d/index.json t1, not one frame.

Standard library only at module level so collection works without numpy; the tests skip, naming what is
missing, when numpy or opencv is absent.
"""

import itertools
import json
import os
import shutil
import struct
import sys
import tempfile
import unittest
from importlib import import_module
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

try:
    import cv2
    import inkstats
    import numpy as np
    import workdir
except ImportError as e:
    MISSING = str(e)
else:
    MISSING = None

FPS = 24
REQUIRED = os.environ.get("ANIMATION_REQUIRE_DEPS") == "1"


def holds_of(film, fps=FPS):
    times = [t for _, t in inkstats.drawings(film, fps)]
    return [b - a for a, b in itertools.pairwise(times)]


def write_png(path, gray):
    path.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(path), np.full((48, 64, 3), gray, np.uint8))


def write_work(root, starts, duration, grays):
    """A work dir whose drawings start at `starts` and whose last t1 is `duration`."""
    t1s = [*starts[1:], duration]
    drawings = []
    for k, (t, t1, g) in enumerate(zip(starts, t1s, grays, strict=True)):
        write_png(workdir.source(root, k), g)
        drawings.append([k, t, t1])
    workdir.traces_dir(root).mkdir(parents=True, exist_ok=True)
    workdir.index(root).write_text(
        json.dumps({"w": 64, "h": 48, "duration": duration, "drawings": drawings}),
        encoding="utf-8",
    )
    return root


@unittest.skipUnless(
    not MISSING or REQUIRED,
    f"numpy/opencv missing: {MISSING} (set ANIMATION_REQUIRE_DEPS=1 to fail instead)",
)
class WorkDirFinalHold(unittest.TestCase):
    def setUp(self):
        self.assertIsNone(
            MISSING, f"numpy/opencv missing and ANIMATION_REQUIRE_DEPS=1: {MISSING}"
        )

    def test_last_drawing_uses_index_t1_not_one_frame(self):
        starts = [0.0, 3 / FPS, 5 / FPS]
        duration = 9 / FPS
        want = [3 / FPS, 2 / FPS, 4 / FPS]
        with tempfile.TemporaryDirectory() as tmp:
            work = write_work(Path(tmp) / "work", starts, duration, (16, 200, 80))
            got = holds_of(work)
            self.assertEqual(len(got), 3)
            for h, w in zip(got, want, strict=True):
                self.assertAlmostEqual(h, w, places=6)
            self.assertNotAlmostEqual(got[-1], 1 / FPS, places=6)
            self.assertEqual(
                list(inkstats.hold_frames([{"hold": h} for h in got], FPS)), [3, 2, 4]
            )
            self.assertAlmostEqual(inkstats.film_end(work, starts[-1], FPS), duration)

    def test_lone_drawing_holds_until_index_duration(self):
        with tempfile.TemporaryDirectory() as tmp:
            work = write_work(Path(tmp) / "work", [0.0], 1.0, (16,))
            got = holds_of(work)
            self.assertEqual(len(got), 1)
            self.assertAlmostEqual(got[0], 1.0, places=6)

    def test_frame_folder_last_hold_is_still_one_frame(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp) / "frames"
            for i, g in enumerate((16, 200, 80)):
                write_png(folder / f"f{i:04d}.png", g)
            got = holds_of(folder)
            self.assertEqual(len(got), 3)
            for h in got:
                self.assertAlmostEqual(h, 1 / FPS, places=6)

    def test_t_window_clips_the_final_hold(self):
        starts = [0.0, 3 / FPS, 5 / FPS]
        duration = 9 / FPS
        with tempfile.TemporaryDirectory() as tmp:
            work = write_work(Path(tmp) / "work", starts, duration, (16, 200, 80))
            times = [t for _, t in inkstats.drawings(work, FPS, window=(0.0, 6 / FPS))]
            self.assertAlmostEqual(times[-1], 6 / FPS, places=6)
            self.assertAlmostEqual(times[-1] - times[-2], 1 / FPS, places=6)


@unittest.skipUnless(not MISSING, f"numpy/opencv missing: {MISSING}")
class Offstep(unittest.TestCase):
    """The docstring's reading: a 2 then a 4 on 3s is one on-step pair; a lone 2 or 4 counts in both its pairs."""

    @staticmethod
    def rows(frames):
        return [{"hold": n / FPS} for n in frames]

    def test_a_two_then_four_pair_is_not_counted_but_its_neighbors_are(self):
        self.assertEqual(inkstats.offstep(self.rows([3, 3, 2, 4, 3, 3]), FPS), 0.4)

    def test_a_lone_two_counts_in_both_of_its_pairs(self):
        self.assertEqual(inkstats.offstep(self.rows([3, 3, 2, 3, 3]), FPS), 0.5)


@unittest.skipUnless(not MISSING, f"numpy/opencv missing: {MISSING}")
class ShotsJsonCuts(unittest.TestCase):
    def test_shots_json_t0_values_are_the_cut_list(self):
        with tempfile.TemporaryDirectory() as tmp:
            work = write_work(Path(tmp) / "work", [0.0, 1.0, 2.0], 3.0, (16, 200, 80))
            shots = Path(tmp) / "shots.json"
            shots.write_text(
                json.dumps(
                    {
                        "shots": [
                            {"t0": 0},
                            {"t0": 1.5},
                        ]
                    }
                ),
                encoding="utf-8",
            )
            cuts = inkstats.parse_cuts(str(shots))
            self.assertEqual(cuts, [0.0, 1.5])
            rows = inkstats.measure(work)
            segments = inkstats.summary(rows, cuts)["segments"]
            self.assertEqual([round(g["t0"], 3) for g in segments], [0.0, 1.5])
            self.assertEqual(inkstats.parse_cuts("0,1.5"), [0.0, 1.5])


@unittest.skipUnless(
    not MISSING and shutil.which("ffmpeg") and shutil.which("ffprobe"),
    f"numpy/opencv/ffmpeg missing: {MISSING}",
)
class VideoFiles(unittest.TestCase):
    def test_a_rotated_video_decodes_at_its_displayed_size(self):
        one = 1 << 16
        upright = struct.pack(">9i", one, 0, 0, 0, one, 0, 0, 0, 1 << 30)
        quarter_turn = struct.pack(">9i", 0, one, 0, -one, 0, 0, 0, 0, 1 << 30)
        numpy, encoder, decoder = (
            cast("Any", import_module(n)) for n in ("numpy", "render", "decode")
        )
        image = numpy.zeros((48, 96, 3), numpy.uint8)
        image[:, :48] = 255
        with tempfile.TemporaryDirectory() as tmp:
            film = Path(tmp) / "film.mp4"
            encoder.encode([image] * 3, "mp4", FPS, film)
            head, tail = film.read_bytes().rsplit(upright, 1)
            film.write_bytes(head + quarter_turn + tail)
            shown = [frame[0] for frame in decoder.frames(film, None)]
        self.assertEqual([f.shape for f in shown], [(96, 48, 3)] * 3)
        halves = [shown[0][:40].mean(), shown[0][56:].mean()]
        self.assertGreater(abs(halves[0] - halves[1]), 200)

    def test_a_transport_stream_keeps_its_size(self):
        numpy, encoder, decoder = (
            cast("Any", import_module(n)) for n in ("numpy", "render", "decode")
        )
        noise = numpy.random.default_rng(0).integers(0, 256, (48, 90, 3), numpy.uint8)
        with tempfile.TemporaryDirectory() as tmp:
            film = encoder.encode([noise] * 12, "mp4", FPS, Path(tmp) / "film.ts")
            shapes = [frame[0].shape for frame in decoder.frames(film, None)]
        self.assertEqual(shapes, [(48, 90, 3)] * 12)


if __name__ == "__main__":
    unittest.main()
