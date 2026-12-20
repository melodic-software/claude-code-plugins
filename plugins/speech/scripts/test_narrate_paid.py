# test-scope: plugins/speech/scripts/*.py
from __future__ import annotations

import email.message
import io
import json
import shutil
import sys
import tempfile
import time
import unittest
import urllib.error
import wave
from collections.abc import Callable
from pathlib import Path
from typing import Any
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import elevenlabs as _elevenlabs  # noqa: E402
import narrate as _narrate  # noqa: E402

elevenlabs: Any = _elevenlabs
narrate: Any = _narrate

SCRIPT = (
    "First line of the script.\nSecond line, with a comma.\n\nThird paragraph — last."
)


def _silent_wav(path: Path, seconds: float = 1.0, rate: int = 24000) -> Path:
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(bytes(2 * int(rate * seconds)))
    return path


class _FakeVoice:
    def __init__(self) -> None:
        self.calls: list[str] = []

    def __call__(
        self, script: str, out_dir: Path, voice: str, _timeout: float
    ) -> tuple[Path, list[dict[str, Any]]]:
        self.calls.append(voice)
        wav = _silent_wav(out_dir / "narration.wav")
        return wav, narrate.estimate_words(script, 1.0)


def _no_scan(_text: str) -> list[str]:
    return []


class PaidTimeouts(unittest.TestCase):
    """A paid backend that passes the chain timeout goes to the next backend at once: no retry of a billed call, and
    no billed request started after the deadline. urlopen is replaced; nothing reaches the network."""

    out: Path

    def setUp(self) -> None:
        self.out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.out, True)

    def chain(
        self, name: str, b: Any, timeout: float = float(narrate.DEFAULT_TIMEOUT_S)
    ) -> tuple[int, list[tuple[str, str]], list[float], list[str]]:
        slept: list[float] = []
        nxt = _FakeVoice()
        kokoro = narrate.Backend(
            "kokoro", nxt, default_voice="kokoro-voice", online=False, paid=False
        )
        code: int = narrate.run_chain(
            SCRIPT,
            self.out,
            [name, "kokoro"],
            {name: b, "kokoro": kokoro},
            timeout=timeout,
            allow_paid=True,
            env={},
            sleep=slept.append,
            scan=_no_scan,
        )
        voice_doc: dict[str, Any] = json.loads(
            (self.out / "voice.json").read_text(encoding="utf-8")
        )
        attempts: list[dict[str, Any]] = voice_doc["attempts"]
        summary = [(str(a["backend"]), str(a["status"])) for a in attempts]
        return code, summary, slept, nxt.calls

    def test_an_openai_socket_timeout_is_one_request_then_the_next_backend(
        self,
    ) -> None:
        b = narrate.openai_backend({"OPENAI_API_KEY": "sk-test"}, "gpt-4o-mini-tts")
        errors: tuple[Exception, ...] = (
            TimeoutError("timed out"),
            urllib.error.URLError(TimeoutError("timed out")),
        )
        for error in errors:
            with self.subTest(error=repr(error)):
                opens: list[str] = []

                def fake(
                    req: Any,
                    timeout: float = 0.0,
                    seen: list[str] = opens,
                    err: Exception = error,
                ) -> Any:
                    del timeout
                    seen.append(str(req.full_url))
                    raise err

                with mock.patch("urllib.request.urlopen", fake):
                    code, attempts, slept, nxt = self.chain("openai", b)
                self.assertEqual(
                    len(opens), 1, "a timed-out paid request is not sent again"
                )
                self.assertEqual(attempts, [("openai", "timeout"), ("kokoro", "ok")])
                self.assertEqual((code, slept, nxt), (0, [], ["kokoro-voice"]))

    def elevenlabs_chain(
        self,
        post: Callable[[], io.BytesIO],
        get_seconds: float = 0.0,
        timeout: float = 0.5,
    ) -> tuple[list[tuple[str, str]], list[float], list[float], list[float]]:
        """The elevenlabs backend in a chain, with the subscription GET taking get_seconds and every TTS POST
        answered by post(); returns (attempts, posts, urlopen timeouts, sleeps inside elevenlabs.py)."""
        posts: list[float] = []
        timeouts: list[float] = []
        sleeps: list[float] = []
        wait = time.sleep

        def fake(req: Any, timeout: float) -> io.BytesIO:
            timeouts.append(timeout)
            if req.get_method() == "GET":
                wait(get_seconds)
                return io.BytesIO(
                    json.dumps(
                        {"character_count": 0, "character_limit": 10000}
                    ).encode()
                )
            posts.append(time.monotonic())
            return post()

        data = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, data, True)
        b = narrate.elevenlabs_backend({elevenlabs.KEY_VAR: "sk-test"}, str(data))
        start = time.monotonic()
        with (
            mock.patch("urllib.request.urlopen", fake),
            mock.patch.object(elevenlabs.time, "sleep", sleeps.append),
        ):
            _, attempts, _, _ = self.chain("elevenlabs", b, timeout)
        return attempts, [p - start for p in posts], timeouts, sleeps

    def test_a_slow_elevenlabs_quota_lookup_past_the_deadline_sends_no_tts_request(
        self,
    ) -> None:
        def post() -> io.BytesIO:
            raise AssertionError("a TTS request started after the deadline")

        attempts, posts, timeouts, _ = self.elevenlabs_chain(
            post, get_seconds=0.8, timeout=0.3
        )
        self.assertEqual(posts, [], "no billed request starts after the deadline")
        self.assertEqual(attempts, [("elevenlabs", "timeout"), ("kokoro", "ok")])
        self.assertTrue(
            timeouts and max(timeouts) <= 0.3,
            f"each urlopen is capped by the chain timeout: {timeouts}",
        )

    def test_an_elevenlabs_rate_limit_waiting_past_the_deadline_is_not_retried(
        self,
    ) -> None:
        def post() -> io.BytesIO:
            headers = email.message.Message()
            headers["Retry-After"] = "60"
            raise urllib.error.HTTPError(
                "https://api.elevenlabs.io/x",
                429,
                "busy",
                headers,
                io.BytesIO(b"{}"),
            )

        attempts, posts, _, sleeps = self.elevenlabs_chain(post, timeout=0.5)
        self.assertEqual(
            len(posts),
            1,
            "a 60 s Retry-After past a 0.5 s deadline sends no second request",
        )
        self.assertEqual(
            sleeps,
            [],
            "nothing waits through a Retry-After that ends past the deadline",
        )
        self.assertEqual(attempts, [("elevenlabs", "timeout"), ("kokoro", "ok")])

    def test_elevenlabs_without_a_deadline_keeps_its_300_s_request_timeout(
        self,
    ) -> None:
        timeouts: list[float] = []

        def fake(_req: Any, timeout: float) -> io.BytesIO:
            timeouts.append(timeout)
            return io.BytesIO(b'{"character_count": 0, "character_limit": 1}')

        with mock.patch("urllib.request.urlopen", fake):
            elevenlabs.subscription("sk-test")
        self.assertEqual(
            timeouts, [300], "the /speech:narrate path keeps its 300 s request timeout"
        )


if __name__ == "__main__":
    unittest.main()
