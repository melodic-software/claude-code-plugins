# test-scope: plugins/playwright/skills/demo-video/scripts/cursor_path.mjs plugins/playwright/skills/demo-video/scripts/demo_config.mjs
"""The recorder's JavaScript helpers: the ones it shares a rule with the edit for, and the clock, seek and
stillness helpers against stand-ins for the page."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from typing import Any

import test_demo_video as pipeline

HERE = Path(__file__).resolve().parent
REQUIRE_NODE = (
    os.environ.get("PLUGIN_TEST_REQUIRE_NODE") == "1" or pipeline.REQUIRE_DEPS
)


@unittest.skipUnless(
    (pipeline.HAVE_DEPS and shutil.which("node")) or pipeline.REQUIRE_DEPS,
    "needs numpy, Pillow and node (set DEMO_VIDEO_REQUIRE_DEPS=1 to fail instead)",
)
class RecorderAgreement(unittest.TestCase):
    """The recorder is JavaScript and the edit is Python: both sides of each shared rule give the same answer."""

    def setUp(self) -> None:
        self.assertTrue(
            pipeline.HAVE_DEPS and shutil.which("node"),
            "numpy, Pillow, ffmpeg, ffprobe or node missing and DEMO_VIDEO_REQUIRE_DEPS=1",
        )

    def node(self, module: str, code: str, *args: object) -> Any:
        source = f"import * as m from {json.dumps((HERE / module).as_uri())};\n{code}"
        node_bin = shutil.which("node") or "node"
        return subprocess.run(  # noqa: S603  # test invokes node on local .mjs helper
            [node_bin, "--input-type=module", "-e", source, *map(str, args)],
            capture_output=True,
            text=True,
        )

    def answer(self, module: str, code: str, *args: object) -> Any:
        r = self.node(module, code, *args)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def test_the_cursor_path_is_the_same_point_in_both_languages(self):
        from demo_common import cursor_point

        cases: list[Any] = [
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
        got = self.answer(
            "cursor_path.mjs",
            "console.log(JSON.stringify(JSON.parse(process.argv[1]).map((c) => m.cursorPoint(...c))));",
            json.dumps(cases),
        )
        for case, js in zip(cases, got, strict=True):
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
        got = self.answer(
            "cursor_path.mjs",
            "console.log(JSON.stringify(JSON.parse(process.argv[1]).map(([a, b, c, d]) => "
            "m.bowSide({ x: a, y: b }, { x: c, y: d }))));",
            json.dumps([c for c, _ in table]),
        )
        self.assertEqual(got, [side for _, side in table])

    def test_the_bow_stays_on_the_page(self):
        table = [
            ([200, 24, 1401, 24], [0.045, 0.02]),
            ([200, 1060, 1401, 1060], [-0.045, -0.02]),
            ([200, 500, 1401, 500], [-0.045, -0.02]),
            ([200, 500, 1400, 500], [0.045, 0.02]),
        ]
        got = self.answer(
            "cursor_path.mjs",
            "console.log(JSON.stringify(JSON.parse(process.argv[1]).map(([a, b, c, d]) => "
            "m.bowInside({ x: a, y: b }, { x: c, y: d }, [0.045, 0.02], 1920, 1080))));",
            json.dumps([c for c, _ in table]),
        )
        self.assertEqual(got, [bow for _, bow in table])
        got = self.answer(
            "cursor_path.mjs",
            "console.log(JSON.stringify(m.bowInside({ x: 10, y: 2 }, { x: 1800, y: 2 }, [0.045, 0.02], 1920, 4)));",
        )
        self.assertEqual(got, [0, 0])

    def test_both_config_readers_take_an_override_and_refuse_unknown_keys(self):
        from demo_common import load_config

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "c.json"
            code = "try { console.log(JSON.stringify(m.loadConfig(process.argv[1]))); } catch (e) { console.error(e.message); process.exit(1); }"
            path.write_text('{"cursor": {"bow_start": 0}}')
            got = self.answer("demo_config.mjs", code, path)
            self.assertEqual(got, load_config(path))
            self.assertEqual(got["cursor"]["bow_start"], 0)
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


@unittest.skipUnless(shutil.which("node") or REQUIRE_NODE, "needs node")
class PageMotion(unittest.TestCase):
    """The recorder's clock and seek helpers against stand-ins for the page."""

    def setUp(self) -> None:
        self.assertIsNotNone(
            shutil.which("node"),
            "node missing and PLUGIN_TEST_REQUIRE_NODE=1 or DEMO_VIDEO_REQUIRE_DEPS=1",
        )

    def node(self, code: str) -> Any:
        source = f"import * as m from {json.dumps((HERE / 'page_motion.mjs').as_uri())};\n{code}"
        node_bin = shutil.which("node") or "node"
        r = subprocess.run(  # noqa: S603  # test invokes node on local .mjs helper
            [node_bin, "--input-type=module", "-e", source],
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


if __name__ == "__main__":
    unittest.main()


@unittest.skipUnless(shutil.which("node") or REQUIRE_NODE, "needs node")
class RecordedActions(unittest.TestCase):
    """What record.mjs does to the page, and writes down, for each acting step, against a stand-in for Playwright."""

    PLAYWRIGHT = """
        const later = (ms, v) => new Promise((res) => setTimeout(() => res(v), ms));
        const calls = [];
        process.on('exit', () => require('fs').writeFileSync(process.env.CALLS, JSON.stringify(calls)));
        const page = {
          mouse: { move: async () => { if (calls.at(-1) !== 'move') calls.push('move'); },
                   down: async () => { calls.push('down'); }, up: async () => { calls.push('up'); } },
          clock: { install: async () => {}, resume: async () => {}, runFor: async () => {}, pauseAt: async () => {} },
          context: () => ({ pages: () => [{ frames: () => [{ evaluate: async () => 0 }] }] }),
          locator: (name) => ({ first: () => ({ boundingBox: async () => {
            calls.push(`box ${name}`);
            return name === 'block' ? { x: 5, y: 6, width: 70, height: 80 } : { x: 10, y: 20, width: 30, height: 40 };
          } }) }),
          url: () => 'https://page.test/', goto: async () => {}, evaluate: async () => {}, waitForLoadState: async () => {},
          screenshot: () => later(5, Buffer.from('still')),
          waitForTimeout: (ms) => { if (ms === 60 || ms === 250) calls.push(ms); return later(1); },
        };
        const context = { addInitScript: async () => {}, exposeBinding: async () => {}, newPage: async () => page,
          newCDPSession: async () => ({ send: async () => {} }) };
        module.exports = { chromium: { launch: async () => ({ newContext: async () => context, close: async () => {} }) } };
    """

    def test_each_acting_step_arrives_then_acts(self) -> None:
        tmp = Path(tempfile.mkdtemp(prefix="demo-video-record-"))
        self.addCleanup(shutil.rmtree, tmp, ignore_errors=True)
        (tmp / "pw").mkdir()
        (tmp / "pw" / "index.js").write_text(self.PLAYWRIGHT)
        (tmp / "replay.mjs").write_text("""export default async (demo) => {
            await demo.goto('https://page.test/', { clock: true });
            await demo.click('c', 'target', { block: 'block' });
            await demo.hover('h', 'target', { hold: 0 });
            await demo.animate('a', { target: 'target', ms: 100 });
        };""")
        r = subprocess.run(  # noqa: S603  # test invokes node on the recorder with a stand-in browser
            [
                shutil.which("node") or "node",
                str(HERE / "record.mjs"),
                "--playwright-core",
                str(tmp / "pw"),
                str(tmp / "replay.mjs"),
                str(tmp / "capture"),
            ],
            capture_output=True,
            text=True,
            env={**os.environ, "CALLS": str(tmp / "calls.json")},
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(
            json.loads((tmp / "calls.json").read_text()),
            [
                *("move", "box target", "box block", "move", 250, "down", 60, "up"),
                *("box target", "move", 250),
                *("box target", "move", 250, "down", 60, "up", 60),
            ],
        )
        events = json.loads((tmp / "capture" / "timeline.json").read_text())["events"]
        acted = [e for e in events if e["name"] in ("click", "hover")]
        common = {"x": 25, "y": 40, "box": [10, 20, 30, 40]}
        url = {"url": "https://page.test/"}
        self.assertEqual(
            [{k: v for k, v in e.items() if k != "t"} for e in acted],
            [
                {
                    "name": "click",
                    "step": "c",
                    **common,
                    "block": [5, 6, 70, 80],
                    **url,
                },
                {"name": "hover", "step": "h", **common, "block": None, "hold": 0},
                {"name": "click", "step": "a", **common, "block": None, **url},
            ],
        )
        self.assertEqual(
            [list(e) for e in acted],
            [
                ["name", "t", "step", "x", "y", "box", "block", "url"],
                ["name", "t", "step", "x", "y", "box", "block", "hold"],
                ["name", "t", "step", "x", "y", "box", "block", "url"],
            ],
        )
