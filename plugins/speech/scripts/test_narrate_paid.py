# test-scope: plugins/speech/scripts/*.py
from __future__ import annotations

import email.message
import io
import json
import shutil
import subprocess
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
import key_wrapper  # noqa: E402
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


class WrappedBackends(unittest.TestCase):
    """End-to-end tests for run_wrapped_backend, error mapping, and single-level retries."""

    out: Path

    def setUp(self) -> None:
        self.out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.out, True)

    def test_openai_backend_runs_wrapped_when_key_unset_and_picks_up_outputs(
        self,
    ) -> None:
        seen: dict[str, Any] = {}
        expected_words = [
            {"word": "Hi", "start": 0.0, "end": 0.4},
            {"word": "there.", "start": 0.4, "end": 1.0},
        ]

        def fake_run_wrapped(
            wrapper_raw: str | None,
            env_var: str,
            child_argv: list[str],
            probe: key_wrapper.ProbeEnv | None = None,
            timeout: float | None = None,
        ) -> subprocess.CompletedProcess[str]:
            seen.update(
                wrapper_raw=wrapper_raw,
                env_var=env_var,
                child_argv=list(child_argv),
                probe=probe,
                timeout=timeout,
            )
            child_out = Path(child_argv[child_argv.index("--out") + 1])
            _silent_wav(child_out / "narration.wav")
            (child_out / "words.json").write_text(
                json.dumps({"words": expected_words}), encoding="utf-8"
            )
            return subprocess.CompletedProcess(child_argv, 0, "", "")

        b = narrate.openai_backend(
            {},
            model="gpt-4o-mini-tts",
            instructions="Speak calmly.",
            wrapper='["vault-wrap", "--"]',
        )
        with mock.patch.object(key_wrapper, "run_wrapped", fake_run_wrapped):
            wav_path, words = b.voice("Hi there.", self.out, "cedar", 30.0)

        self.assertEqual(wav_path, self.out / "narration.wav")
        self.assertEqual(words, expected_words)
        self.assertEqual(seen["env_var"], "OPENAI_API_KEY")
        self.assertEqual(seen["wrapper_raw"], '["vault-wrap", "--"]')
        self.assertEqual(seen["timeout"], 30.0)
        argv: list[str] = seen["child_argv"]
        self.assertEqual(argv[argv.index("--backend-chain") + 1], "openai")
        self.assertIn("--allow-paid-voice", argv)
        self.assertEqual(argv[argv.index("--voice") + 1], "openai:cedar")
        self.assertEqual(argv[argv.index("--openai-model") + 1], "gpt-4o-mini-tts")
        inst_path = Path(argv[argv.index("--openai-instructions-file") + 1])
        self.assertEqual(inst_path, self.out / "openai-instructions.txt")
        self.assertEqual(inst_path.read_text(encoding="utf-8"), "Speak calmly.")

    def test_elevenlabs_backend_runs_wrapped_when_key_unset_and_picks_up_outputs(
        self,
    ) -> None:
        seen: dict[str, Any] = {}
        expected_words = [
            {"word": "Hi", "start": 0.0, "end": 0.5},
            {"word": "there.", "start": 0.5, "end": 1.0},
        ]

        def fake_run_wrapped(
            wrapper_raw: str | None,
            env_var: str,
            child_argv: list[str],
            probe: key_wrapper.ProbeEnv | None = None,
            timeout: float | None = None,
        ) -> subprocess.CompletedProcess[str]:
            del wrapper_raw, probe, timeout
            seen["env_var"] = env_var
            seen["child_argv"] = list(child_argv)
            child_out = Path(child_argv[child_argv.index("--out") + 1])
            _silent_wav(child_out / "narration.wav")
            (child_out / "words.json").write_text(
                json.dumps({"words": expected_words}), encoding="utf-8"
            )
            return subprocess.CompletedProcess(child_argv, 0, "", "")

        data_dir = str(self.out / "data")
        b = narrate.elevenlabs_backend({}, data_dir, wrapper='["vault-wrap", "--"]')
        with mock.patch.object(key_wrapper, "run_wrapped", fake_run_wrapped):
            wav_path, words = b.voice("Hi there.", self.out, "voice123", 45.0)

        self.assertEqual(wav_path, self.out / "narration.wav")
        self.assertEqual(words, expected_words)
        self.assertEqual(seen["env_var"], "ELEVENLABS_API_KEY")
        argv: list[str] = seen["child_argv"]
        self.assertEqual(argv[argv.index("--backend-chain") + 1], "elevenlabs")
        self.assertIn("--allow-paid-voice", argv)
        self.assertEqual(argv[argv.index("--voice") + 1], "elevenlabs:voice123")
        self.assertEqual(argv[argv.index("--data-dir") + 1], data_dir)

    def test_wrapped_failure_maps_child_statuses_and_wrapper_errors(self) -> None:
        cases: tuple[tuple[str, dict[str, Any] | None, str, type[Exception]], ...] = (
            (
                "timeout",
                {"attempts": [{"status": "timeout", "error": "timed out"}]},
                "",
                narrate.CallTimeout,
            ),
            (
                "unavailable",
                {"attempts": [{"status": "unavailable", "error": "voice rejected"}]},
                "",
                narrate.Unavailable,
            ),
            (
                "failed",
                {"attempts": [{"status": "failed", "error": "HTTP 503"}]},
                "",
                RuntimeError,
            ),
            (
                "missing-voice-json",
                None,
                "vault is locked",
                narrate.Unavailable,
            ),
        )

        def make_fake(
            doc: dict[str, Any] | None, err: str
        ) -> Callable[..., subprocess.CompletedProcess[str]]:
            def fake_run_wrapped(
                _wrapper_raw: str | None,
                _env_var: str,
                child_argv: list[str],
                _probe: key_wrapper.ProbeEnv | None = None,
                timeout: float | None = None,
            ) -> subprocess.CompletedProcess[str]:
                del timeout
                child_out = Path(child_argv[child_argv.index("--out") + 1])
                if doc is not None:
                    (child_out / "voice.json").write_text(
                        json.dumps(doc), encoding="utf-8"
                    )
                return subprocess.CompletedProcess(child_argv, 5, "", err)

            return fake_run_wrapped

        b = narrate.openai_backend({}, wrapper='["vault-wrap", "--"]')
        for label, voice_doc, stderr, expected_exc in cases:
            with self.subTest(label=label):
                work = self.out / label
                work.mkdir()
                with (
                    mock.patch.object(
                        key_wrapper, "run_wrapped", make_fake(voice_doc, stderr)
                    ),
                    self.assertRaises(expected_exc) as raised,
                ):
                    b.voice("Hi there.", work, "cedar", 10.0)
                if stderr:
                    self.assertIn(stderr, str(raised.exception))

        def raise_timeout(*_args: object, **_kwargs: object) -> Any:
            raise subprocess.TimeoutExpired(["vault-wrap"], 10.0)

        with (
            mock.patch.object(key_wrapper, "run_wrapped", raise_timeout),
            self.assertRaises(narrate.CallTimeout),
        ):
            b.voice("Hi there.", self.out, "cedar", 10.0)

        def raise_invalid(*_args: object, **_kwargs: object) -> Any:
            raise key_wrapper.InvalidWrapperError("bad wrapper")

        with (
            mock.patch.object(key_wrapper, "run_wrapped", raise_invalid),
            self.assertRaises(narrate.Unavailable),
        ):
            b.voice("Hi there.", self.out, "cedar", 10.0)

    def test_wrapped_paid_backend_retries_at_one_level_only(self) -> None:
        child_env_base = {key_wrapper.CHILD_VAR: "1", "OPENAI_API_KEY": "sk-test"}
        self.assertEqual(narrate.openai_backend(child_env_base).retry_delays_s, ())
        self.assertEqual(
            narrate.elevenlabs_backend(
                {key_wrapper.CHILD_VAR: "1", elevenlabs.KEY_VAR: "sk-test"}, None
            ).retry_delays_s,
            (),
        )

        billed_requests = 0
        parent_slept: list[float] = []
        child_slept: list[float] = []

        def failing_urlopen(_req: Any, timeout: float = 0.0) -> Any:
            nonlocal billed_requests
            del timeout
            billed_requests += 1
            raise urllib.error.HTTPError(
                "https://api.openai.com/v1/audio/speech",
                503,
                "service unavailable",
                email.message.Message(),
                io.BytesIO(b"{}"),
            )

        def simulated_wrapped_child(
            _wrapper_raw: str | None,
            _env_var: str,
            child_argv: list[str],
            probe: key_wrapper.ProbeEnv | None = None,
            timeout: float | None = None,
        ) -> subprocess.CompletedProcess[str]:
            child_out = Path(child_argv[child_argv.index("--out") + 1])
            script_path = Path(child_argv[child_argv.index("--script") + 1])
            model = child_argv[child_argv.index("--openai-model") + 1]
            _, _, voice_name = child_argv[child_argv.index("--voice") + 1].partition(
                ":"
            )
            base_env = dict(probe.env) if probe and probe.env else {}
            child_env = {
                **base_env,
                key_wrapper.CHILD_VAR: "1",
                "OPENAI_API_KEY": "sk-test",
            }
            child_backends = narrate.registry(
                narrate.RegistryOptions(env=child_env, openai={"model": model})
            )
            rc: int = narrate.run_chain(
                script_path.read_text(encoding="utf-8"),
                child_out,
                ["openai"],
                child_backends,
                voices={"openai": voice_name},
                timeout=float(timeout or narrate.DEFAULT_TIMEOUT_S),
                allow_paid=True,
                env=child_env,
                sleep=child_slept.append,
                scan=_no_scan,
            )
            return subprocess.CompletedProcess(child_argv, rc, "", "")

        parent_openai = narrate.openai_backend(
            {},
            model="gpt-4o-mini-tts",
            wrapper='["vault-wrap", "--"]',
        )
        nxt = _FakeVoice()
        kokoro = narrate.Backend(
            "kokoro", nxt, default_voice="kokoro-voice", online=False, paid=False
        )
        with (
            mock.patch.object(key_wrapper, "run_wrapped", simulated_wrapped_child),
            mock.patch("urllib.request.urlopen", failing_urlopen),
        ):
            code: int = narrate.run_chain(
                "Hi there.",
                self.out,
                ["openai", "kokoro"],
                {"openai": parent_openai, "kokoro": kokoro},
                allow_paid=True,
                env={},
                sleep=parent_slept.append,
                scan=_no_scan,
            )

        max_single_level = len(narrate.RETRY_DELAYS_S) + 1
        self.assertEqual(
            billed_requests,
            max_single_level,
            f"wrapped paid backend must never exceed {max_single_level} billed requests",
        )
        self.assertEqual(child_slept, [])
        self.assertEqual(parent_slept, list(narrate.RETRY_DELAYS_S))
        self.assertEqual(code, 0)
        voice_doc: dict[str, Any] = json.loads(
            (self.out / "voice.json").read_text(encoding="utf-8")
        )
        self.assertEqual(
            [(str(a["backend"]), str(a["status"])) for a in voice_doc["attempts"]],
            [("openai", "failed")] * max_single_level + [("kokoro", "ok")],
        )
        self.assertEqual(nxt.calls, ["kokoro-voice"])


if __name__ == "__main__":
    unittest.main()
