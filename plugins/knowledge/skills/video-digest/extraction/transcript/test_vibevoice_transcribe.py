#!/usr/bin/env python3

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import sys
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location(
    "vibevoice_transcribe", HERE / "vibevoice_transcribe.py"
)
assert SPEC is not None and SPEC.loader is not None
vibevoice_transcribe = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(vibevoice_transcribe)

RATE = 10


class SplitWindowsCase(unittest.TestCase):
    def test_short_audio_is_one_window(self):
        self.assertEqual(
            vibevoice_transcribe.split_windows([1.0] * 50, RATE, 10), [(0, 50)]
        )

    def test_a_split_lands_on_the_quietest_frame_and_loses_no_audio(self):
        audio = [1.0] * 150
        audio[70:72] = [0.0, 0.0]
        self.assertEqual(
            vibevoice_transcribe.split_windows(audio, RATE, 10), [(0, 71), (71, 150)]
        )


class ToSegmentsCase(unittest.TestCase):
    def test_offsets_times_and_keeps_speaker_numbers_unique_across_windows(self):
        segments, next_speaker = vibevoice_transcribe.to_segments(
            [
                {"Start": 0.5, "End": 1, "Speaker": 0, "Content": " Hello. "},
                {"Start": 1, "End": 2, "Speaker": 1, "Content": "Hi."},
            ],
            60.0,
            2,
        )
        self.assertEqual(
            segments,
            [
                {"start": 60.5, "end": 61.0, "text": "Hello.", "speaker": 2},
                {"start": 61.0, "end": 62.0, "text": "Hi.", "speaker": 3},
            ],
        )
        self.assertEqual(next_speaker, 4)

    def test_drops_sound_events_but_keeps_speech_without_a_speaker(self):
        segments, _ = vibevoice_transcribe.to_segments(
            [
                {"Start": 0, "End": 1, "Content": "[Music]"},
                {"Start": 1, "End": 2, "Content": "Both at once."},
                {"Start": 2, "End": 3, "Speaker": 0, "Content": "  "},
            ],
            0.0,
            0,
        )
        self.assertEqual(
            segments, [{"start": 1.0, "end": 2.0, "text": "Both at once."}]
        )


class LoadRuntimeCase(unittest.TestCase):
    def test_a_capable_gpu_without_ffmpeg_is_unavailable(self):
        torch = mock.MagicMock()
        torch.cuda.is_available.return_value = True
        torch.cuda.get_device_properties.return_value.total_memory = (
            vibevoice_transcribe.MIN_GPU_BYTES
        )
        modules = {"torch": torch, "transformers": mock.MagicMock()}
        with (
            mock.patch.dict(sys.modules, modules),
            mock.patch.dict("os.environ"),
            mock.patch("shutil.which", return_value=None),
            self.assertRaisesRegex(
                vibevoice_transcribe.EngineUnavailableError, "ffmpeg"
            ),
        ):
            vibevoice_transcribe.load_runtime()


class MainCase(unittest.TestCase):
    def run_main(self, *argv: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.object(sys, "argv", ["vibevoice_transcribe.py", *argv]),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = vibevoice_transcribe.main()
        return code, out.getvalue(), err.getvalue()

    def test_a_machine_that_cannot_run_it_exits_unavailable_with_the_reason(self):
        with mock.patch.object(
            vibevoice_transcribe,
            "load_runtime",
            side_effect=vibevoice_transcribe.EngineUnavailableError("no GPU here"),
        ):
            for argv in (["--probe"], ["--media", "clip.webm"]):
                with self.subTest(argv=argv):
                    code, out, err = self.run_main(*argv)
                    self.assertEqual(code, vibevoice_transcribe.EXIT_UNAVAILABLE)
                    self.assertEqual(out, "")
                    self.assertIn("no GPU here", err)

    def test_prints_the_result_as_one_json_object(self):
        result: dict[str, object] = {"model": "m", "language": None, "segments": []}
        with mock.patch.object(
            vibevoice_transcribe, "transcribe", return_value=result
        ) as transcribe:
            code, out, _ = self.run_main("--media", "clip.webm", "--terms=a, b")
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(out), result)
        self.assertEqual(transcribe.call_args.args[:2], ("clip.webm", "a, b"))


if __name__ == "__main__":
    unittest.main()
