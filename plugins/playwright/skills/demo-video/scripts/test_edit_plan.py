"""The edit plan build_edl.py writes or refuses, with no video rendered."""

import json
import shutil
import unittest
from typing import Any

import test_demo_video as pipeline


@unittest.skipUnless(
    pipeline.HAVE_DEPS or pipeline.REQUIRE_DEPS,
    "needs numpy, Pillow, ffmpeg and ffprobe (set DEMO_VIDEO_REQUIRE_DEPS=1 to fail instead)",
)
class EditPlan(pipeline.PipelineCase):
    def test_plain_style_drops_camera_title_and_captions(self):
        edl_path = self.tmp / "edl-plain.json"
        r = pipeline.run(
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

    def test_a_crop_to_a_collapsed_component_is_refused(self) -> None:
        for box in ([250, 222, 0, 150], [250, 222, 380, 0]):
            with self.subTest(box=box):
                name = f"crop-{box[2]}x{box[3]}"

                def collapsed(ev: Any, box: list[int] = box) -> None:
                    ev.insert(0, {"name": "crop", "t": 1000.5, "box": box})

                r, edl = self.build(
                    self.variant_capture(f"capture-{name}", collapsed), name
                )
                self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
                self.assertIn(f"crop component {box} has no size", r.stderr)

    def test_larger_output_needs_the_pixels_to_fill_it(self):
        r, edl = self.build(
            self.tmp / "capture", "scale-refused", "--output-scale", "2"
        )
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn(
            "1920x1080 output needs a capture at device scale 3.2 or more", r.stderr
        )
        self.assertIn("DEMO_DSF=4", r.stderr)

    def test_output_fps_comes_from_the_config(self):
        cfg = self.tmp / "fps.json"
        cfg.write_text(json.dumps({"output": {"fps": 24}}))
        r, edl = self.build(self.tmp / "capture", "fps", "--config", cfg)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(edl["fps"], 24)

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
        seen: set[str] = set()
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

    def test_a_step_with_neither_click_nor_hover_is_refused(self):
        def edit(ev: Any) -> None:
            ev[:] = [
                e for e in ev if not (e["name"] == "click" and e["step"] == "search")
            ]

        r, edl = self.build(self.variant_capture("capture-no-click", edit), "no-click")
        self.assertEqual((r.returncode, edl), (1, None), r.stdout + r.stderr)
        self.assertIn("step search: no click event", r.stderr)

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
        r = pipeline.run("build_edl.py", capture, self.tmp / "script.json", edl_path)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        self.assertEqual(
            [s["id"] for s in edl["steps"]], ["get-started", "search", "open-result"]
        )
        self.assertIn({"x": 700, "y": 60}, [m["to"] for m in edl["cursor"]["moves"]])

    def test_typed_step_that_changes_url_is_a_navigation(self):
        def edit(ev: Any) -> None:
            for e in ev:
                if (e["name"] == "settled" and e["step"] == "search") or (
                    e["name"] == "click" and e["step"] == "open-result"
                ):
                    e["url"] = "file:///docs.html?q=abc"

        capture = self.variant_capture("capture-typed-nav", edit)
        edl_path = self.tmp / "edl-typed-nav.json"
        r = pipeline.run("build_edl.py", capture, self.tmp / "script.json", edl_path)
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
            self.assertEqual(
                before[-1]["rect"], [0.0, 0.0, float(pipeline.W), float(pipeline.H)]
            )

    def test_a_loading_capture_the_video_never_shows_does_not_refuse_the_plan(self):
        def edit(ev: Any) -> None:
            settled = next(
                e for e in ev if e["name"] == "settled" and e["step"] == "search"
            )
            settled["t"] = 1011.13
            ev.append({"name": "loading", "step": "search", "t": 1010.75, "t1": 1010.9})

        capture = self.variant_capture("capture-loading", edit)
        pillow: Any = pipeline
        stripes = pillow.Image.new("RGB", (pipeline.W, pipeline.H), (255, 255, 255))
        draw = pillow.ImageDraw.Draw(stripes)
        for x in range(0, pipeline.W, 8):
            draw.rectangle([x, 0, x + 3, pipeline.H], fill=(0, 0, 0))
        stripes.save(capture / "frames" / "loading.png")
        tl = json.loads((capture / "timeline.json").read_text())
        for f in tl["frames"]:
            if 1010.6 <= f["t"] < 1011.1:
                f.update(file="frames/loading.png", digest="loading")
        (capture / "timeline.json").write_text(json.dumps(tl))
        r, edl = self.build(capture, "loading")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn([1010.55, 1011.1], edl["forbidden_source"])

    def test_a_typing_shot_is_checked_against_the_page_it_shows(self):
        capture = self.tmp / "capture-unmarked-modal"
        pipeline.make_capture(capture, modal=True)
        tl = json.loads((capture / "timeline.json").read_text())
        for e in tl["events"]:
            e.pop("modal", None)
        (capture / "timeline.json").write_text(json.dumps(tl))
        r, _ = self.build(capture, "unmarked-modal")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_edl_plan_keeps_navigation_cuts_at_one_x(self):
        edl = json.loads(self.edl.read_text())
        self.assertEqual(len(edl["nav_cuts"]), 2)
        for c in edl["nav_cuts"]:
            before = [k for k in edl["camera"] if k["t"] <= c]
            self.assertEqual(
                before[-1]["rect"], [0.0, 0.0, float(pipeline.W), float(pipeline.H)]
            )

    def test_click_at_the_page_edge_gets_a_zoomed_shot(self):
        def edit(ev: Any) -> None:
            for e in ev:
                if e["name"] == "move" and e["step"] == "search":
                    e["to"] = {"x": 868, "y": 22}
                elif e["name"] == "click" and e["step"] == "search":
                    e.update(x=868, y=22, box=[830, 8, 76, 28], block=None)

        capture = self.variant_capture("capture-edge-target", edit)
        edl_path = self.tmp / "edl-edge-target.json"
        r = pipeline.run("build_edl.py", capture, self.tmp / "script.json", edl_path)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        edl = json.loads(edl_path.read_text())
        click = next(s["click_out"] for s in edl["steps"] if s["id"] == "search")
        rect = [k["rect"] for k in edl["camera"] if k["t"] <= click][-1]
        self.assertLess(rect[2], pipeline.W / 1.2, rect)

    def test_refused_plan_removes_the_earlier_edl(self):
        cfg = self.tmp / "refuse.json"
        cfg.write_text(json.dumps({"camera": {"edge_ink": -1}}))
        edl_path = self.tmp / "edl-refused.json"
        shutil.copy(self.edl, edl_path)
        r = pipeline.run(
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
        r = pipeline.run(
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

    def test_an_outcome_hold_gets_no_reading_time_with_the_captions_off(self):
        script = json.loads(json.dumps(pipeline.SCRIPT))
        script["steps"]["search"]["outcome"] = (
            "Three results for abc, the first one is open"
        )
        path = self.tmp / "script-nocap.json"
        path.write_text(json.dumps(script))
        edl_path = self.tmp / "edl-nocap.json"
        r = pipeline.run(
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


if __name__ == "__main__":
    unittest.main()
