# test-scope: plugins/playwright/skills/demo-video/scripts/demo-video-run.sh plugins/playwright/skills/demo-video/scripts/test_*.py
"""The pure arithmetic behind an edit: frame seeking, even stepped frames, segment cuts, the crop box and the
click ring. Standard library only."""

import re
import unittest
from collections.abc import Sequence
from pathlib import Path

from crop_geometry import crop_box, crop_scale
from frame_seek import check_frame, seek_time
from ripple_geometry import HALO, SMALL_TARGET, Ring, ring
from segment_cut import cut_segment
from stepped_frames import uneven_frames


class FrameSeek(unittest.TestCase):
    """The seek time and short-read check quality_control.py's rgb() uses; standard library only."""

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


class SteppedFrames(unittest.TestCase):
    """The evenness check on a step recorded frame by frame; standard library only."""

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
    """Cutting a loading or navigation window out of a segment; standard library only."""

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
    """The component crop's box; standard library only."""

    PW, PH, PAD = 1920, 1080, 48

    def test_an_interior_component_gets_the_padding_on_every_side(self):
        rect, w, h = crop_box([600, 400, 300, 120], self.PW, self.PH, self.PAD)
        self.assertEqual((rect, w, h), ([552, 352, 396, 216], 396, 216))

    def test_a_component_near_an_edge_stops_at_the_page(self):
        rect, w, _ = crop_box([10, 400, 301, 120], self.PW, self.PH, self.PAD)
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


class RippleGeometry(unittest.TestCase):
    """The click ring produce.py draws; standard library only. Today's ring, unscaled, has
    stroke 3z and gap (3 + 9 grow)z."""

    FW, FH = 1920, 1080
    SMALL = (900, 500, 60, 30)

    def drawn(
        self,
        box: Sequence[float],
        grow: float,
        z: float,
        frame: tuple[int, int],
        zoom: float | None = None,
    ) -> Ring:
        g = ring(box, grow, z, frame, zoom)
        if g is None:
            self.fail(f"ring returned None for {(box, grow, z)}")
        return g

    def test_a_near_edge_limits_only_its_own_side(self):
        z, box = 1.6, (5, 400, 200, 60)
        self.assertGreaterEqual(box[2], SMALL_TARGET)
        g = self.drawn(box, 1.0, z, (self.FW, self.FH))
        self.assertLess(g.gaps[0], 12 * z)
        for side in g.gaps[1:]:
            self.assertAlmostEqual(side, 12 * z)

    def test_a_small_target_at_zoom_1_gets_a_larger_ring_inside_the_frame(self):
        for grow in (0.0, 0.5, 1.0):
            g = self.drawn(self.SMALL, grow, 1.0, (self.FW, self.FH))
            self.assertGreater(g.stroke, 3.0)
            for side in g.gaps:
                self.assertGreater(side, 3 + 9 * grow)
            for clipped, drawn in zip(g.outer, g.bbox, strict=True):
                self.assertAlmostEqual(clipped, drawn, delta=0.06)
            self.assertTrue(
                1 <= g.outer[0] < g.outer[2] <= self.FW - 1
                and 1 <= g.outer[1] < g.outer[3] <= self.FH - 1
            )

    def test_a_target_at_zoom_above_1_is_unchanged(self):
        for z in (1.1, 1.3, 1.6):
            for box in (self.SMALL, (700, 400, 400, 80)):
                for grow in (0.25, 0.5, 1.0):
                    g = self.drawn(box, grow, z, (self.FW, self.FH))
                    self.assertAlmostEqual(g.stroke, 3 * z)
                    for side in g.gaps:
                        self.assertAlmostEqual(side, (3 + 9 * grow) * z)

    def test_a_larger_output_scales_the_ring_with_the_page(self):
        g1 = self.drawn(self.SMALL, 0.5, 1.0, (self.FW, self.FH))
        g2 = self.drawn(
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
                    g = self.drawn(box, grow, 1.0, (self.FW, self.FH))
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
            self.drawn(
                (900, 500, cssw * z, cssh * z), 0.5, z, (self.FW, self.FH)
            ).stroke
            / z
            for z in (1.0, 1.02, 1.04, 1.05)
        ]
        self.assertEqual(strokes, sorted(strokes, reverse=True))
        self.assertGreater(strokes[-1], 3.0)


class DemoVideoPartitionContract(unittest.TestCase):
    """Every test_*.py module alongside demo-video-run.sh must belong to a declared part."""

    def test_every_test_module_assigned_in_demo_video_run(self):
        here = Path(__file__).resolve().parent
        runner = (here / "demo-video-run.sh").read_text(encoding="utf-8")
        assigned = set(
            re.findall(r"\[(test_[A-Za-z0-9_]+)\]=(?:pipeline|steps)", runner)
        )
        modules = {p.stem for p in here.glob("test_*.py")}
        self.assertEqual(modules - assigned, set())
        self.assertTrue(modules)


if __name__ == "__main__":
    unittest.main()
