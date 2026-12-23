import base64
import io
import json
import os
import pathlib
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib
from contextlib import contextmanager, redirect_stderr, redirect_stdout
from types import SimpleNamespace
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import capture
import embed

ROOT = pathlib.Path(__file__).resolve().parents[1]
CAMPFIRE = ROOT / "examples" / "campfire"


def _predict_filter4(left: int, up: int, up_left: int) -> int:
    estimate = left + up - up_left
    if abs(estimate - left) <= abs(estimate - up) and abs(estimate - left) <= abs(
        estimate - up_left
    ):
        return left
    if abs(estimate - up) <= abs(estimate - up_left):
        return up
    return up_left


def _unfilter_png_row(
    filt: int, row: bytearray, prev: bytearray, channels: int
) -> None:
    for x in range(len(row)):
        left = row[x - channels] if x >= channels else 0
        up = prev[x]
        up_left = prev[x - channels] if x >= channels else 0
        if filt == 1:
            row[x] = (row[x] + left) & 255
        elif filt == 2:
            row[x] = (row[x] + up) & 255
        elif filt == 3:
            row[x] = (row[x] + ((left + up) // 2)) & 255
        elif filt == 4:
            row[x] = (row[x] + _predict_filter4(left, up, up_left)) & 255


def _expand_rgb_row(row: bytearray) -> bytearray:
    expanded = bytearray()
    for x in range(0, len(row), 3):
        expanded.extend(row[x : x + 3])
        expanded.append(255)
    return expanded


def png_rgba(path):
    data = pathlib.Path(path).read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a png")
    pos = 8
    width = height = None
    channels = None
    idat = b""
    while pos < len(data):
        length, tag = struct.unpack(">I4s", data[pos : pos + 8])
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if tag == b"IHDR":
            width, height, bit_depth, color_type = struct.unpack(">IIBB", chunk[:10])
            if bit_depth != 8 or color_type not in (2, 6):
                raise ValueError(f"unsupported png {bit_depth} {color_type}")
            channels = 4 if color_type == 6 else 3
        elif tag == b"IDAT":
            idat += chunk
        elif tag == b"IEND":
            break
    raw = zlib.decompress(idat)
    stride = width * channels
    rows = []
    index = 0
    prev = bytearray(stride)
    for _ in range(height):
        filt = raw[index]
        index += 1
        row = bytearray(raw[index : index + stride])
        index += stride
        _unfilter_png_row(filt, row, prev, channels)
        prev = row
        rows.append(_expand_rgb_row(row) if channels == 3 else row)
    return width, height, rows


def count_tunic(rows):
    """VP8 shifts exact palette colors, so match the tunic's blue cluster."""
    found = 0
    for row in rows:
        for x in range(0, len(row), 4):
            red, green, blue, alpha = row[x : x + 4]
            if alpha and blue > 140 and blue > red + 40 and blue > green:
                found += 1
    return found


PNG_URL = "data:image/png;base64," + base64.b64encode(b"\x89PNG fake").decode()


class FakeDevTools:
    """Answers the readiness probe, then returns the canned capture payload."""

    def __init__(self, payload, probes=()):
        self.payload = payload
        self.probes = list(probes)
        self.calls = []
        self.ws = SimpleNamespace(sock=SimpleNamespace(close=lambda: None))

    def call(self, method, params=None, timeout=None):
        del timeout
        self.calls.append((method, params))
        if method == "Page.navigate":
            return {"frameId": "f"}
        if (params or {}).get("expression") == capture.SCENE_PROBE:
            probe = self.probes.pop(0) if self.probes else {"ready": True}
            if isinstance(probe, Exception):
                raise probe
            return {"result": {"value": probe}}
        return {"result": {"value": self.payload}}


@contextmanager
def fake_browser(payload=None, setup_error=None, probes=()):
    """Patch every browser touchpoint of capture_scene; yield what the fakes saw."""
    seen = {}
    devtools = FakeDevTools(payload, probes)
    seen["devtools"] = devtools

    def serve(directory):
        seen["served"] = pathlib.Path(directory)
        seen["served_files"] = sorted(p.name for p in seen["served"].iterdir())
        return SimpleNamespace(
            server_address=("127.0.0.1", 1),
            shutdown=lambda: None,
            server_close=lambda: None,
        )

    def devtools_port(profile, proc):
        del profile, proc
        if setup_error:
            raise setup_error
        return 1

    proc = SimpleNamespace(poll=lambda: 0, pid=0)
    with (
        mock.patch.object(capture, "find_browser", return_value="chrome"),
        mock.patch.object(capture, "_serve", serve),
        mock.patch.object(capture.subprocess, "Popen", return_value=proc),
        mock.patch.object(capture, "_devtools_port", devtools_port),
        mock.patch.object(
            capture, "_open_page", return_value={"webSocketDebuggerUrl": "ws://x"}
        ),
        mock.patch.object(capture, "_ws_connect", return_value=None),
        mock.patch.object(capture, "DevTools", lambda _ws: devtools),
    ):
        yield seen


class BrowserSocketTest(unittest.TestCase):
    def test_masks_text_and_pong_frames(self):
        mask = bytes([1, 2, 3, 4])
        sent = []
        incoming = b"\x89\x02hi" + b"\x8a\x00" + b"\x81\x02ok"
        client = capture.BrowserSocket(SimpleNamespace(sendall=sent.append), incoming)
        with mock.patch.object(capture.os, "urandom", return_value=mask):
            self.assertEqual(client.recv_text(), "ok")
            for size in (2, 126, 65536):
                client.send_text("a" * size)

        def masked(payload):
            return bytes(b ^ mask[i % 4] for i, b in enumerate(payload))

        self.assertEqual(
            [bytes(frame) for frame in sent],
            [
                b"\x8a\x82" + mask + masked(b"hi"),
                b"\x81\x82" + mask + masked(b"aa"),
                b"\x81\xfe\x00\x7e" + mask + masked(b"a" * 126),
                b"\x81\xff" + struct.pack(">Q", 65536) + mask + masked(b"a" * 65536),
            ],
        )


class CaptureTest(unittest.TestCase):
    def scene_and_out(self, tmp):
        scene = pathlib.Path(tmp) / "src" / "scene.html"
        scene.parent.mkdir()
        scene.write_text("<!doctype html>")
        (scene.parent / "sibling.txt").write_text("private")
        return scene, pathlib.Path(tmp) / "out"

    def test_parse_at(self):
        self.assertEqual(capture.parse_at("0, 1.5, 6"), [0.0, 1.5, 6.0])
        for bad in ("inf", "nan", "-1"):
            with self.assertRaises(ValueError):
                capture.parse_at(bad)

    def test_mux_without_ffmpeg_stays_video_only_and_ffmpeg_failure_stays_video_only(
        self,
    ):
        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(capture.shutil, "which", return_value=None),
        ):
            self.assertIsNone(capture._mux_audio(b"v", b"a", 1, pathlib.Path(tmp)))
        if not shutil.which("ffmpeg"):
            self.skipTest(
                "video-only path checked; ffmpeg absent, so the mux failure is unchecked"
            )
        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(capture.shutil, "which", return_value="ffmpeg"),
        ):
            with redirect_stderr(io.StringIO()) as err:
                self.assertIsNone(
                    capture._mux_audio(
                        b"not a webm", b"not a wav", 1, pathlib.Path(tmp)
                    )
                )
            self.assertIn("could not mux", err.getvalue())
        for name, effect in (
            ("timeout", subprocess.TimeoutExpired("ffmpeg", 1)),
            ("empty output", SimpleNamespace(returncode=0, stderr="")),
        ):
            with (
                self.subTest(name),
                tempfile.TemporaryDirectory() as tmp,
                mock.patch.object(capture.shutil, "which", return_value="ffmpeg"),
                mock.patch.object(
                    capture.subprocess,
                    "run",
                    side_effect=effect if isinstance(effect, Exception) else None,
                    return_value=effect,
                ),
                redirect_stderr(io.StringIO()) as err,
            ):
                self.assertIsNone(capture._mux_audio(b"v", b"a", 1, pathlib.Path(tmp)))
                self.assertIn("could not mux", err.getvalue())

    def test_run_without_ffmpeg_prints_video_only_note_and_records_no_audio(self):
        payload = {
            "shots": [{"t": 0, "png": PNG_URL}],
            "webm": {"b64": base64.b64encode(b"webm").decode(), "audio": False},
            "wav": base64.b64encode(b"wav").decode(),
        }
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            stderr = io.StringIO()
            with (
                fake_browser(payload),
                mock.patch.object(capture.shutil, "which", return_value=None),
                redirect_stdout(io.StringIO()),
                redirect_stderr(stderr),
            ):
                self.assertEqual(
                    capture.main(
                        [str(scene), "--at", "0", "--record", "1", "--out", str(out)]
                    ),
                    0,
                )
            self.assertIn("video-only", stderr.getvalue())
            self.assertEqual((out / "scene.webm").read_bytes(), b"webm")
            self.assertIs(
                json.loads((out / "manifest.json").read_text())["audio"], False
            )

    def test_non_finite_record_is_rejected_before_any_capture(self):
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            for bad in ("inf", "-inf", "nan", "-1"):
                with (
                    mock.patch.object(
                        capture,
                        "find_browser",
                        side_effect=AssertionError("browser looked up"),
                    ),
                    mock.patch.object(
                        capture,
                        "capture_scene",
                        side_effect=AssertionError("capture ran"),
                    ),
                ):
                    code = capture.main(
                        [str(scene), f"--record={bad}", "--out", str(out)]
                    )
                self.assertEqual(code, 2, bad)

    def test_setup_failure_cleans_stale_artifacts_and_temp_dirs(self):
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            out.mkdir()
            stale = ["shot-0.png", "shot-7.png", "scene.webm", "manifest.json"]
            for name in stale:
                (out / name).write_bytes(b"old")
            with (
                fake_browser(setup_error=RuntimeError("no devtools")) as seen,
                self.assertRaisesRegex(RuntimeError, "no devtools"),
            ):
                capture.capture_scene(
                    scene,
                    out,
                    capture.CaptureOptions(
                        times=[0], record=0, scale=1, browser="chrome"
                    ),
                )
            for name in stale:
                self.assertFalse((out / name).exists(), name)
            self.assertFalse((out / ".chrome-profile").exists())
            self.assertFalse(seen["served"].exists())

    def test_default_record_skips_video(self):
        payload = {"shots": [{"t": 0, "png": PNG_URL}]}
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            with fake_browser(payload), redirect_stdout(io.StringIO()):
                self.assertEqual(
                    capture.main([str(scene), "--at", "0", "--out", str(out)]), 0
                )
            manifest = json.loads((out / "manifest.json").read_text())
            self.assertIsNone(manifest["video"])
            self.assertFalse(manifest["audio"])
            self.assertEqual([s["file"] for s in manifest["shots"]], ["shot-0.png"])
            self.assertFalse((out / "scene.webm").exists())

    def test_recording_failure_keeps_shots_and_fails_the_run(self):
        payload = {
            "shots": [{"t": 0, "png": PNG_URL}, {"t": 1, "png": PNG_URL}],
            "error": "recorder died",
        }
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            with fake_browser(payload):
                with self.assertRaisesRegex(
                    RuntimeError, r"recorder died \(2 shots written\)"
                ):
                    capture.capture_scene(
                        scene,
                        out,
                        capture.CaptureOptions(
                            times=[0, 1], record=2, scale=1, browser="chrome"
                        ),
                    )
                self.assertEqual(
                    capture.main(
                        [str(scene), "--at", "0,1", "--record", "2", "--out", str(out)]
                    ),
                    1,
                )
            self.assertEqual(
                sorted(p.name for p in out.glob("shot-*.png")),
                ["shot-0.png", "shot-1.png"],
            )
            self.assertFalse((out / "manifest.json").exists())

    def test_a_timed_out_wait_names_its_step_and_fails_the_run(self):
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            err = io.StringIO()
            with (
                fake_browser({"shots": []}),
                mock.patch.object(
                    capture, "_open_page", side_effect=TimeoutError("timed out")
                ),
                redirect_stderr(err),
            ):
                self.assertEqual(
                    capture.main([str(scene), "--at", "0", "--out", str(out)]), 1
                )
            self.assertEqual(
                err.getvalue(), "capture.py: opening the scene page: timed out\n"
            )

    def test_scene_is_served_from_a_temp_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            scene, out = self.scene_and_out(tmp)
            with fake_browser({"shots": [{"t": 0, "png": PNG_URL}]}) as seen:
                capture.capture_scene(
                    scene,
                    out,
                    capture.CaptureOptions(
                        times=[0], record=0, scale=1, browser="chrome"
                    ),
                )
            self.assertNotEqual(seen["served"], scene.parent)
            self.assertEqual(seen["served_files"], ["scene.html"])

    def test_an_error_page_mid_load_is_loaded_again(self):
        error_page = {
            "ready": False,
            "href": "chrome-error://chromewebdata/",
            "state": "complete",
        }
        probes = [
            RuntimeError("Runtime.evaluate: context destroyed"),
            error_page,
            {"ready": True},
        ]
        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(capture.time, "sleep"),
        ):
            scene, out = self.scene_and_out(tmp)
            with fake_browser(
                {"shots": [{"t": 0, "png": PNG_URL}]}, probes=probes
            ) as seen:
                capture.capture_scene(
                    scene,
                    out,
                    capture.CaptureOptions(
                        times=[0], record=0, scale=1, browser="chrome"
                    ),
                )
            navigations = [
                params
                for method, params in seen["devtools"].calls
                if method == "Page.navigate"
            ]
            self.assertEqual(navigations, [{"url": "http://127.0.0.1:1/scene.html"}])
            self.assertTrue((out / "manifest.json").is_file())

    def test_an_error_page_that_persists_fails_after_bounded_reloads(self):
        clock = [0.0]

        def sleep(seconds):
            clock[0] += seconds

        error_page = {
            "ready": False,
            "href": "chrome-error://chromewebdata/",
            "state": "complete",
        }
        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(capture.time, "time", lambda: clock[0]),
            mock.patch.object(capture.time, "sleep", sleep),
        ):
            scene, out = self.scene_and_out(tmp)
            with (
                fake_browser({"shots": []}, probes=[error_page] * 1000) as seen,
                self.assertRaisesRegex(
                    RuntimeError, r"chrome-error://chromewebdata/.*2 reloads"
                ),
            ):
                capture.capture_scene(
                    scene,
                    out,
                    capture.CaptureOptions(
                        times=[0], record=0, scale=1, browser="chrome"
                    ),
                )
            methods = [method for method, _ in seen["devtools"].calls]
            self.assertEqual(methods.count("Page.navigate"), capture.SCENE_RELOADS)

    def test_debugger_wait_outlasts_a_slow_cold_start_but_not_an_exited_browser(self):
        clock = [0.0]

        def sleep(seconds):
            clock[0] += seconds
            if clock[0] >= 30:
                (profile / "DevToolsActivePort").write_text(
                    "4321\n/devtools/browser/x\n"
                )

        with (
            tempfile.TemporaryDirectory() as tmp,
            mock.patch.object(capture.time, "time", lambda: clock[0]),
            mock.patch.object(capture.time, "sleep", sleep),
        ):
            profile = pathlib.Path(tmp)
            self.assertEqual(
                capture._devtools_port(profile, SimpleNamespace(poll=lambda: None)),
                4321,
            )
            (profile / "DevToolsActivePort").unlink()
            clock[0] = 0.0
            with self.assertRaisesRegex(
                RuntimeError, "exited 1 before the debugger opened"
            ):
                capture._devtools_port(
                    profile, SimpleNamespace(poll=lambda: 1, returncode=1)
                )
            self.assertEqual(clock[0], 0.0)

    def test_example_exposes_capture_contract(self):
        text = (CAMPFIRE / "scene.html").read_text()
        self.assertIn("window.__pixelScene", text)
        self.assertIn("seek(seconds)", text)
        self.assertIn("frameDataURL", text)

    def test_missing_browser_is_visually_unreviewed(self):
        with tempfile.TemporaryDirectory() as tmp:
            scene = pathlib.Path(tmp) / "scene.html"
            scene.write_text("<!doctype html><canvas id='screen'></canvas>")
            saved = os.environ.get("PATH")
            override = os.environ.pop("CAPTURE_BROWSER", None)
            os.environ["PATH"] = str(pathlib.Path(tmp) / "empty")
            try:
                code = capture.main(
                    [str(scene), "--at", "0", "--out", str(pathlib.Path(tmp) / "out")]
                )
            finally:
                os.environ["PATH"] = saved
                if override is not None:
                    os.environ["CAPTURE_BROWSER"] = override
            self.assertEqual(code, 3)

    @unittest.skipUnless(capture.find_browser(), "no local browser")
    def test_campfire_shots_and_video_timing(self):
        with tempfile.TemporaryDirectory() as tmp:
            work = pathlib.Path(tmp)
            shutil.copy(CAMPFIRE / "hero_mz.py", work / "hero_mz.py")
            shutil.copy(CAMPFIRE / "scene.html", work / "scene.html")
            shutil.copy(CAMPFIRE / "campfire.wav", work / "campfire.wav")
            subprocess.check_call(  # noqa: S603  # runs example generator under test with sys.executable
                [sys.executable, str(work / "hero_mz.py")], cwd=work
            )
            embed.embed(work / "scene.html", work / "campfire.html")
            out = work / "capture"
            err = io.StringIO()
            with redirect_stderr(err):
                code = capture.main(
                    [
                        str(work / "campfire.html"),
                        "--at",
                        "0,3",
                        "--record",
                        "4",
                        "--scale",
                        "2",
                        "--out",
                        str(out),
                    ]
                )
            log = out / "browser.log"
            self.assertEqual(
                code, 0, err.getvalue() + (log.read_text() if log.is_file() else "")
            )
            early = count_tunic(png_rgba(out / "shot-0.png")[2])
            later = count_tunic(png_rgba(out / "shot-1.png")[2])
            self.assertEqual(early, 0)
            self.assertGreater(later, 20)
            webm = out / "scene.webm"
            self.assertGreater(webm.stat().st_size, 1000)
            ffprobe = shutil.which("ffprobe")
            ffmpeg = shutil.which("ffmpeg")
            if not (ffprobe and ffmpeg):
                self.skipTest(
                    "shots checked; ffprobe/ffmpeg absent, so video timing is unchecked"
                )
            kinds = subprocess.run(  # noqa: S603  # resolved ffprobe checking test webm streams
                [
                    ffprobe,
                    "-v",
                    "error",
                    "-show_entries",
                    "stream=codec_type",
                    "-of",
                    "csv=p=0",
                    str(webm),
                ],
                check=True,
                capture_output=True,
                text=True,
            ).stdout.split()
            self.assertEqual(kinds.count("audio"), 1)
            self.assertTrue(json.loads((out / "manifest.json").read_text())["audio"])
            probe = subprocess.run(  # noqa: S603  # resolved ffprobe checking test webm timestamps
                [
                    ffprobe,
                    "-v",
                    "error",
                    "-select_streams",
                    "v:0",
                    "-show_entries",
                    "frame=best_effort_timestamp_time",
                    "-of",
                    "csv=p=0",
                    str(webm),
                ],
                check=True,
                capture_output=True,
                text=True,
            )
            stamps = [float(line) for line in probe.stdout.splitlines() if line.strip()]
            self.assertGreater(len(stamps), 30)
            self.assertGreater(stamps[-1], 3.0)
            self.assertLess(stamps[-1], 5.5)
            audio_packets = subprocess.run(  # noqa: S603  # resolved ffprobe checking test webm audio packets
                [
                    ffprobe,
                    "-v",
                    "error",
                    "-select_streams",
                    "a:0",
                    "-show_entries",
                    "packet=pts_time,duration_time",
                    "-of",
                    "csv=p=0",
                    str(webm),
                ],
                check=True,
                capture_output=True,
                text=True,
            ).stdout.split()
            last_pts, last_duration = (
                float(v) for v in audio_packets[-1].split(",")[:2]
            )
            audio_seconds = last_pts + last_duration
            self.assertAlmostEqual(audio_seconds, stamps[-1], delta=0.5)
            self.assertAlmostEqual(audio_seconds, 4.0, delta=0.5)
            for index, name in (
                (0, "frame-first.png"),
                (len(stamps) - 1, "frame-last.png"),
            ):
                subprocess.check_call(  # noqa: S603  # resolved ffmpeg extracting test webm frames
                    [
                        ffmpeg,
                        "-y",
                        "-i",
                        str(webm),
                        "-vf",
                        f"select=eq(n\\,{index})",
                        "-frames:v",
                        "1",
                        str(out / name),
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
            video_first = count_tunic(png_rgba(out / "frame-first.png")[2])
            video_last = count_tunic(png_rgba(out / "frame-last.png")[2])
            self.assertLessEqual(video_first, 10)
            self.assertGreater(video_last, 10)


if __name__ == "__main__":
    unittest.main()
