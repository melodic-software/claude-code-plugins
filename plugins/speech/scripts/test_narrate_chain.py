import asyncio
import base64
import contextlib
import copy
import functools
import io
import json
import os
import shlex
import shutil
import sys
import tempfile
import time
import types
import unittest
import urllib.error
import wave
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import elevenlabs  # noqa: E402
import key_wrapper  # noqa: E402
import narrate  # noqa: E402
import openai_voice  # noqa: E402

SCRIPT = (
    "First line of the script.\nSecond line, with a comma.\n\nThird paragraph — last."
)
TOKENS = SCRIPT.split()
WAV_WRITER = (
    "import sys, wave\n"
    'with wave.open(sys.argv[1], "wb") as w:\n'
    "    w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000); w.writeframes(bytes(2 * 24000))\n"
)


def silent_wav(
    path: io.BytesIO | Path | str, seconds: float = 1.0, rate: int = 24000
) -> io.BytesIO | Path | str:
    with wave.open(path if isinstance(path, io.BytesIO) else str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(bytes(2 * int(rate * seconds)))
    return path


class Fake:
    """A backend that records each call and voices the whole script as one second of silence."""

    def __init__(self, fail=0):
        self.calls, self.scripts, self.fail = [], [], fail

    def __call__(self, script, out_dir, voice, timeout):
        self.calls.append(voice)
        self.scripts.append(script)
        if len(self.calls) <= self.fail:
            raise RuntimeError("fake failure")
        wav = silent_wav(out_dir / "narration.wav")
        return wav, narrate.estimate_words(script, 1.0)


def backend(name, fn, online=False, paid=False):
    return narrate.Backend(
        name, fn, default_voice=f"{name}-voice", online=online, paid=paid
    )


class Chain(unittest.TestCase):
    def setUp(self):
        self.out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.out, True)
        self.slept = []

    def run_chain(self, chain, backends, **kw):
        kw.setdefault("scan", lambda text: [])
        kw.setdefault("env", {})
        return narrate.run_chain(
            SCRIPT, self.out, chain, backends, sleep=self.slept.append, **kw
        )

    def voice_json(self):
        return json.loads((self.out / "voice.json").read_text(encoding="utf-8"))

    def test_a_command_failing_every_line_hands_the_whole_script_to_the_next_backend(
        self,
    ):
        nxt = Fake()
        backends = {
            "command": backend(
                "command", narrate.command_backend("false {script} {out}").voice
            ),
            "kokoro": backend("kokoro", nxt),
        }
        self.assertEqual(self.run_chain(["command", "kokoro"], backends), 0)
        record = json.loads((self.out / "words.json").read_text(encoding="utf-8"))
        self.assertEqual([w["word"] for w in record["words"]], TOKENS)
        self.assertEqual(record["backend"], "kokoro")
        v = self.voice_json()
        self.assertEqual((v["backend"], v["voice"]), ("kokoro", "kokoro-voice"))
        self.assertEqual(
            [(a["backend"], a["status"]) for a in v["attempts"]],
            [("command", "failed")] * 4 + [("kokoro", "ok")],
        )
        self.assertEqual(self.slept, [1, 2, 4], "retries wait 1, 2 and 4 seconds")
        self.assertEqual(
            nxt.calls,
            ["kokoro-voice"],
            "the next backend voices the script once, whole",
        )

    def test_every_backend_failing_exits_5_with_no_audio(self):
        backends = {"a": backend("a", Fake(fail=99)), "b": backend("b", Fake(fail=99))}
        self.assertEqual(self.run_chain(["a", "b"], backends), 5)
        self.assertFalse((self.out / "narration.wav").exists())
        v = self.voice_json()
        self.assertEqual((v["backend"], v["voice"]), (None, None))
        self.assertEqual(len(v["attempts"]), 8)

    def test_a_hanging_backend_times_out_then_the_next_backend_voices(self):
        if not shutil.which("sleep"):
            self.skipTest("no sleep command")
        backends = {
            "command": backend("command", narrate.command_backend("sleep 30").voice),
            "kokoro": backend("kokoro", Fake()),
        }
        start = time.monotonic()
        self.assertEqual(
            self.run_chain(["command", "kokoro"], backends, timeout=0.5), 0
        )
        self.assertLess(
            time.monotonic() - start, 15, "a 0.5 s timeout, not a 30 s sleep"
        )
        self.assertEqual(
            [a["status"] for a in self.voice_json()["attempts"]],
            ["timeout", "ok"],
            "a timed-out backend is not retried",
        )
        self.assertEqual(self.slept, [])

    def test_an_in_process_backend_that_hangs_is_called_once_then_abandoned(self):
        calls = []

        def hang(script, out_dir, voice, timeout):
            calls.append(voice)
            time.sleep(30)

        backends = {"slow": backend("slow", hang), "kokoro": backend("kokoro", Fake())}
        start = time.monotonic()
        self.assertEqual(self.run_chain(["slow", "kokoro"], backends, timeout=0.2), 0)
        self.assertLess(time.monotonic() - start, 15)
        self.assertEqual((len(calls), self.voice_json()["backend"]), (1, "kokoro"))

    def test_a_planted_secret_reaches_no_online_backend(self):
        online = Fake()
        backends = {"edge-tts": backend("edge-tts", online, online=True)}
        token = "ghp_" + "a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8"
        code = narrate.run_chain(
            f"Read this {token} aloud.",
            self.out,
            ["edge-tts"],
            backends,
            sleep=self.slept.append,
            env={},
        )
        self.assertEqual(code, 4)
        self.assertEqual(online.calls, [], "no text was sent")
        self.assertEqual(self.voice_json()["attempts"][0]["status"], "scan")

    def test_a_clean_script_does_reach_the_online_backend(self):
        online = Fake()
        backends = {"edge-tts": backend("edge-tts", online, online=True)}
        code = narrate.run_chain(
            "The cache is warm now.",
            self.out,
            ["edge-tts"],
            backends,
            sleep=self.slept.append,
            env={},
            scan=lambda text: [],
        )
        self.assertEqual((code, online.calls), (0, ["edge-tts-voice"]))

    def test_the_real_scan_passes_plain_narration(self):
        self.assertEqual(
            narrate.scan_script("This change adds a retry to the upload step."), []
        )

    def test_a_scan_pattern_adds_to_the_real_floor(self):
        self.assertEqual(
            narrate.scan_script("Ship it under codename BLUEJAY.", [r"\bBLUEJAY\b"]),
            ["config-pattern"],
        )

    def test_a_local_backend_runs_without_a_scan(self):
        def boom(text):
            raise AssertionError("scanned for a local backend")

        self.assertEqual(
            self.run_chain(
                ["kokoro"], {"kokoro": backend("kokoro", Fake())}, scan=boom
            ),
            0,
        )

    def test_a_paid_backend_without_the_allowance_exits_3_and_calls_nothing(self):
        paid = Fake()
        backends = {"openai": backend("openai", paid, online=True, paid=True)}
        self.assertEqual(self.run_chain(["openai"], backends), 3)
        self.assertEqual(paid.calls, [])
        self.assertEqual(self.voice_json()["attempts"][0]["status"], "paid-gate")

    def test_the_allowance_lets_a_paid_backend_voice(self):
        paid = Fake()
        backends = {"openai": backend("openai", paid, online=True, paid=True)}
        self.assertEqual(self.run_chain(["openai"], backends, allow_paid=True), 0)
        self.assertEqual(paid.calls, ["openai-voice"])

    def test_the_egress_floor_skips_online_backends_for_local_ones(self):
        online, local = Fake(), Fake()
        backends = {
            "edge-tts": backend("edge-tts", online, online=True),
            "kokoro": backend("kokoro", local),
        }
        code = self.run_chain(
            ["edge-tts", "kokoro"], backends, env={"SPEECH_EGRESS_FLOOR": "local"}
        )
        self.assertEqual((code, online.calls, local.calls), (0, [], ["kokoro-voice"]))
        self.assertEqual(self.voice_json()["attempts"][0]["status"], "forbidden")

    def test_an_unavailable_backend_is_not_retried(self):
        def missing(script, out_dir, voice, timeout):
            raise narrate.Unavailable("espeak-ng was not found")

        backends = {"kokoro": backend("kokoro", missing), "b": backend("b", Fake())}
        self.assertEqual(self.run_chain(["kokoro", "b"], backends), 0)
        self.assertEqual(
            [a["status"] for a in self.voice_json()["attempts"]], ["unavailable", "ok"]
        )
        self.assertEqual(self.slept, [])

    def test_words_that_do_not_cover_the_script_fail_the_attempt(self):
        def partial(script, out_dir, voice, timeout):
            return silent_wav(out_dir / "narration.wav"), narrate.estimate_words(
                "First line", 1.0
            )

        backends = {"p": backend("p", partial), "b": backend("b", Fake())}
        self.assertEqual(self.run_chain(["p", "b"], backends), 0)
        self.assertEqual(self.voice_json()["backend"], "b")

    def test_a_voice_per_backend(self):
        a = Fake(fail=99)
        b = Fake()
        backends = {"a": backend("a", a), "b": backend("b", b)}
        self.assertEqual(
            self.run_chain(["a", "b"], backends, voices={"a": "x", "b": "y"}), 0
        )
        self.assertEqual((set(a.calls), b.calls), ({"x"}, ["y"]))

    def test_a_voice_list_tries_the_backup_voice_before_the_next_backend(self):
        def first_fails(script, out_dir, voice, timeout):
            if voice == "cedar":
                raise narrate.Unavailable("voice rejected")
            return Fake()(script, out_dir, voice, timeout)

        nxt = Fake()
        backends = {"o": backend("o", first_fails), "b": backend("b", nxt)}
        self.assertEqual(
            self.run_chain(["o", "b"], backends, voices={"o": " cedar, marin "}), 0
        )
        v = self.voice_json()
        self.assertEqual((v["backend"], v["voice"]), ("o", "marin"))
        self.assertEqual(
            [(a["voice"], a["status"]) for a in v["attempts"]],
            [("cedar", "unavailable"), ("marin", "ok")],
        )
        self.assertEqual(nxt.calls, [], "the next backend never ran")


class PaidTimeouts(unittest.TestCase):
    """A paid backend that passes the chain timeout goes to the next backend at once: no retry of a billed call, and
    no billed request started after the deadline. urlopen is replaced; nothing reaches the network."""

    def setUp(self):
        self.out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.out, True)

    def chain(self, name, b, timeout=narrate.DEFAULT_TIMEOUT_S):
        slept, nxt = [], Fake()
        code = narrate.run_chain(
            SCRIPT,
            self.out,
            [name, "kokoro"],
            {name: b, "kokoro": backend("kokoro", nxt)},
            timeout=timeout,
            allow_paid=True,
            env={},
            sleep=slept.append,
            scan=lambda text: [],
        )
        attempts = json.loads((self.out / "voice.json").read_text(encoding="utf-8"))[
            "attempts"
        ]
        return code, [(a["backend"], a["status"]) for a in attempts], slept, nxt.calls

    def test_an_openai_socket_timeout_is_one_request_then_the_next_backend(self):
        b = narrate.openai_backend({"OPENAI_API_KEY": "sk-test"}, "gpt-4o-mini-tts")
        for error in (
            TimeoutError("timed out"),
            urllib.error.URLError(TimeoutError("timed out")),
        ):
            with self.subTest(error=repr(error)):
                opens = []

                def fake(req, timeout):
                    opens.append(req.full_url)
                    raise error

                with mock.patch("urllib.request.urlopen", fake):
                    code, attempts, slept, nxt = self.chain("openai", b)
                self.assertEqual(
                    len(opens), 1, "a timed-out paid request is not sent again"
                )
                self.assertEqual(attempts, [("openai", "timeout"), ("kokoro", "ok")])
                self.assertEqual((code, slept, nxt), (0, [], ["kokoro-voice"]))

    def elevenlabs_chain(self, post, get_seconds=0.0, timeout=0.5):
        """The elevenlabs backend in a chain, with the subscription GET taking get_seconds and every TTS POST
        answered by post(); returns (attempts, posts, urlopen timeouts, sleeps inside elevenlabs.py)."""
        posts, timeouts, sleeps, wait = [], [], [], time.sleep

        def fake(req, timeout):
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
    ):
        def post():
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

    def test_an_elevenlabs_rate_limit_waiting_past_the_deadline_is_not_retried(self):
        def post():
            raise urllib.error.HTTPError(
                "https://api.elevenlabs.io/x",
                429,
                "busy",
                {"Retry-After": "60"},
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

    def test_elevenlabs_without_a_deadline_keeps_its_300_s_request_timeout(self):
        timeouts = []

        def fake(req, timeout):
            timeouts.append(timeout)
            return io.BytesIO(b'{"character_count": 0, "character_limit": 1}')

        with mock.patch("urllib.request.urlopen", fake):
            elevenlabs.subscription("sk-test")
        self.assertEqual(
            timeouts, [300], "the /speech:narrate path keeps its 300 s request timeout"
        )


CAPTURED = json.loads(
    (HERE / "fixtures" / "realtime-events.json").read_text(encoding="utf-8")
)


def realtime_reply(pcm, transcript):
    """The captured gpt-realtime-2.1-mini success stream, with its audio and transcript deltas carrying pcm and
    transcript instead; every other event, field and the event order stay as the service sent them."""
    events = copy.deepcopy(CAPTURED["success"])
    audio = [e for e in events if e["type"] == "response.output_audio.delta"]
    said = [e for e in events if e["type"] == "response.output_audio_transcript.delta"]
    half = len(pcm) // 2 // 2 * 2
    audio[0]["delta"] = base64.b64encode(pcm[:half]).decode()
    audio[-1]["delta"] = base64.b64encode(pcm[half:]).decode()
    for i, e in enumerate(said):
        e["delta"] = transcript if i == 0 else ""
    return events


def captured_error(**error):
    """The captured invalid-voice stream, its error event's fields replaced by the given ones."""
    events = copy.deepcopy(CAPTURED["invalid_voice"])
    events[-1]["error"].update(error)
    return events


def captured_done(status):
    """The captured success stream cut at its response.done, with that response's status replaced."""
    events = copy.deepcopy(CAPTURED["success"])
    events[-1]["response"]["status"] = status
    return events


class FakeAiohttp(types.ModuleType):
    """Stands in for aiohttp: records the URL, headers and client events, and answers the given server events."""

    def __init__(self, reply=(), handshake_status=None, connect_error=False, delay=0.0):
        super().__init__("aiohttp")
        self.reply, self.delay = list(reply), delay
        self.urls, self.headers, self.sent = [], [], []

        class ClientError(Exception):
            pass

        class WSServerHandshakeError(ClientError):
            def __init__(self, status):
                super().__init__(f"handshake {status}")
                self.status = status

        self.ClientError = ClientError
        self.WSServerHandshakeError = WSServerHandshakeError
        self.ClientConnectorError = type("ClientConnectorError", (ClientError,), {})
        self.WSMsgType = types.SimpleNamespace(TEXT="text", CLOSED="closed")
        fake = self

        class Socket:
            async def __aenter__(self):
                if handshake_status:
                    raise WSServerHandshakeError(handshake_status)
                if connect_error:
                    raise fake.ClientConnectorError("connection refused")
                return self

            async def __aexit__(self, *exc):
                return False

            async def send_json(self, event):
                fake.sent.append(event)

            async def __aiter__(self):
                if fake.delay:
                    await asyncio.sleep(fake.delay)
                for event in fake.reply:
                    yield types.SimpleNamespace(type="text", data=json.dumps(event))

        class ClientSession:
            async def __aenter__(self):
                return self

            async def __aexit__(self, *exc):
                return False

            def ws_connect(self, url, headers, max_msg_size):
                fake.urls.append(url)
                fake.headers.append(headers)
                return Socket()

        self.ClientSession = ClientSession


class OpenAIRequest(unittest.TestCase):
    """The openai backend end to end through main(): urlopen and aiohttp are replaced, nothing reaches the network."""

    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.script = self.dir / "script.txt"
        self.script.write_text("Hi there.", encoding="utf-8")
        self.posts = []
        self.aiohttp = FakeAiohttp(realtime_reply(bytes(4800), "Hi there."))

    def fake_urlopen(self, req, timeout):
        self.posts.append(req)
        return io.BytesIO(bytes(4800))

    def main(self, *args):
        env = {k: v for k, v in os.environ.items() if k != narrate.FLOOR_VAR}
        env["OPENAI_API_KEY"] = "sk-test"
        with (
            mock.patch.dict(os.environ, env, clear=True),
            mock.patch.dict(sys.modules, {"aiohttp": self.aiohttp}),
            mock.patch.object(narrate, "scan_script", lambda text, extra=(): []),
            mock.patch.object(
                narrate,
                "run_chain",
                functools.partial(narrate.run_chain, sleep=lambda s: None),
            ),
            mock.patch("urllib.request.urlopen", self.fake_urlopen),
        ):
            code = narrate.main(
                [
                    "--script",
                    str(self.script),
                    "--out",
                    str(self.dir / "out"),
                    "--backend-chain",
                    "openai,command",
                    "--command",
                    "false",
                    "--allow-paid-voice",
                    *args,
                ]
            )
        voice = json.loads((self.dir / "out" / "voice.json").read_text("utf-8"))
        return code, voice, [(a["backend"], a["status"]) for a in voice["attempts"]]

    def test_the_speech_model_body_with_no_instructions_is_byte_identical_to_the_old_request(
        self,
    ):
        """A pin: the literal is the body the backend sent before the options existed, with today's default voice."""
        code, voice, _ = self.main(
            "--openai-model",
            "gpt-4o-mini-tts",
            "--openai-voice",
            " ",
            "--openai-instructions",
            "${user_config.openai_instructions}",
        )
        self.assertEqual(code, 0)
        self.assertEqual(
            self.posts[0].data,
            b'{"model": "gpt-4o-mini-tts", "input": "Hi there.", '
            b'"voice": "cedar", "response_format": "pcm"}',
        )
        self.assertEqual(
            self.posts[0].full_url, "https://api.openai.com/v1/audio/speech"
        )
        self.assertEqual((voice["voice"], voice["model"]), ("cedar", "gpt-4o-mini-tts"))
        self.assertEqual(
            self.aiohttp.urls, [], "a speech model opens no Realtime session"
        )

    def test_speech_model_options_reach_the_body(self):
        code, voice, _ = self.main(
            "--openai-model",
            "tts-1-hd",
            "--openai-voice",
            "cedar",
            "--openai-instructions",
            "Calm and unhurried.",
        )
        self.assertEqual(code, 0)
        self.assertEqual(
            json.loads(self.posts[0].data),
            {
                "model": "tts-1-hd",
                "input": "Hi there.",
                "voice": "cedar",
                "response_format": "pcm",
                "instructions": "Calm and unhurried.",
            },
        )
        self.assertEqual((voice["voice"], voice["model"]), ("cedar", "tts-1-hd"))

    def test_by_default_one_realtime_session_on_gpt_realtime_2_1_mini_voices_the_script(
        self,
    ):
        code, voice, attempts = self.main(
            "--openai-model", "${user_config.openai_model}"
        )
        self.assertEqual((code, attempts), (0, [("openai", "ok")]))
        self.assertEqual(self.posts, [], "no /v1/audio/speech request")
        self.assertEqual(
            self.aiohttp.urls,
            ["wss://api.openai.com/v1/realtime?model=gpt-realtime-2.1-mini"],
        )
        self.assertEqual(self.aiohttp.headers, [{"Authorization": "Bearer sk-test"}])
        update, create = self.aiohttp.sent
        self.assertEqual(update["type"], "session.update")
        self.assertEqual(update["session"]["type"], "realtime")
        self.assertEqual(update["session"]["output_modalities"], ["audio"])
        self.assertEqual(
            update["session"]["audio"]["output"],
            {"format": {"type": "audio/pcm", "rate": 24000}, "voice": "cedar"},
        )
        self.assertNotIn("Delivery:", update["session"]["instructions"])
        self.assertEqual(create["type"], "response.create")
        self.assertEqual(create["response"]["conversation"], "none")
        self.assertEqual(
            create["response"]["input"],
            [
                {
                    "type": "message",
                    "role": "user",
                    "content": [{"type": "input_text", "text": "Hi there."}],
                }
            ],
        )
        self.assertEqual(
            (voice["backend"], voice["voice"], voice["model"]),
            ("openai", "cedar", "gpt-realtime-2.1-mini"),
        )
        with wave.open(str(self.dir / "out" / "narration.wav"), "rb") as w:
            self.assertEqual(
                (w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()),
                (24000, 1, 2, 2400),
            )
        words = json.loads((self.dir / "out" / "words.json").read_text("utf-8"))
        self.assertEqual([w["word"] for w in words["words"]], ["Hi", "there."])

    def test_realtime_voice_and_instructions_reach_the_session(self):
        code, _, _ = self.main(
            "--openai-voice",
            "cedar",
            "--openai-instructions",
            "Calm and unhurried.",
            "--voice",
            "openai:ash",
        )
        session = self.aiohttp.sent[0]["session"]
        self.assertEqual(code, 0)
        self.assertEqual(session["audio"]["output"]["voice"], "ash", "--voice wins")
        self.assertTrue(
            session["instructions"].endswith(" Delivery: Calm and unhurried.")
        )

    def test_a_preface_the_script_lacks_fails_every_attempt_then_the_chain_moves_on(
        self,
    ):
        self.aiohttp.reply = realtime_reply(
            bytes(4800), "Sure, let me read that out exactly as written. Hi there."
        )
        code, voice, attempts = self.main()
        self.assertEqual(
            attempts, [("openai", "failed")] * 4 + [("command", "failed")] * 4
        )
        self.assertEqual((code, voice["backend"]), (5, None))
        self.assertIn("verbatim", voice["attempts"][0]["error"])

    def test_realtime_failures_map_as_http_failures_do(self):
        for name, fake, statuses in (
            ("401 handshake", FakeAiohttp(handshake_status=401), ["unavailable"] * 2),
            ("429 handshake", FakeAiohttp(handshake_status=429), ["failed"] * 4),
            ("503 handshake", FakeAiohttp(handshake_status=503), ["failed"] * 4),
            ("network error", FakeAiohttp(connect_error=True), ["failed"] * 4),
            (
                "rejected voice",
                FakeAiohttp(captured_error()),
                ["unavailable"] * 2,
            ),
            (
                "server error event",
                FakeAiohttp(captured_error(type="server_error", code="server_error")),
                ["failed"] * 4,
            ),
            (
                "incomplete response",
                FakeAiohttp(captured_done("incomplete")),
                ["failed"] * 4,
            ),
            (
                "closed early",
                FakeAiohttp(copy.deepcopy(CAPTURED["success"][:2])),
                ["failed"] * 4,
            ),
            ("aiohttp missing", None, ["unavailable"] * 2),
        ):
            with self.subTest(name):
                self.aiohttp = fake
                code, _, attempts = self.main()
                self.assertEqual(
                    attempts,
                    [("openai", s) for s in statuses] + [("command", "failed")] * 4,
                )
                self.assertEqual(code, 5)

    def test_a_missing_key_is_unavailable_without_a_session(self):
        b = narrate.openai_backend({})
        with mock.patch.dict(sys.modules, {"aiohttp": self.aiohttp}):
            with self.assertRaises(narrate.Unavailable):
                b.voice("Hi there.", self.dir, "marin", 5)
        self.assertEqual(self.aiohttp.urls, [])

    def test_a_silent_realtime_session_times_out_once_then_the_next_backend(self):
        b = narrate.openai_backend({"OPENAI_API_KEY": "sk-test"})
        self.aiohttp = FakeAiohttp(realtime_reply(bytes(4800), "Hi there."), delay=30)
        nxt = Fake()
        start = time.monotonic()
        with mock.patch.dict(sys.modules, {"aiohttp": self.aiohttp}):
            code = narrate.run_chain(
                "Hi there.",
                self.dir / "out",
                ["openai", "kokoro"],
                {"openai": b, "kokoro": backend("kokoro", nxt)},
                timeout=0.3,
                allow_paid=True,
                env={},
                sleep=lambda s: None,
                scan=lambda text: [],
            )
        self.assertLess(time.monotonic() - start, 15)
        attempts = json.loads((self.dir / "out" / "voice.json").read_text("utf-8"))
        self.assertEqual(
            [(a["backend"], a["status"]) for a in attempts["attempts"]],
            [("openai", "timeout"), ("kokoro", "ok")],
        )
        self.assertEqual((code, len(self.aiohttp.urls)), (0, 1))


class Verbatim(unittest.TestCase):
    def test_case_and_punctuation_do_not_count(self) -> None:
        script = "Hello, world. It's twenty-one — done!"
        said = "hello world it’s twenty one done"
        words = openai_voice.spoken_words(script)
        self.assertEqual(
            words,
            ["hello", "world", "it's", "twenty", "one", "done"],
        )
        self.assertEqual(words, openai_voice.spoken_words(said))
        self.assertIsNone(openai_voice.check_verbatim(script, said))

    def test_an_added_dropped_or_changed_word_fails(self):
        for said in (
            "Sure. Hello world.",
            "Hello.",
            "Hello there world.",
            "Hello word.",
        ):
            with self.subTest(said=said), self.assertRaises(RuntimeError):
                openai_voice.check_verbatim("Hello world.", said)


LONG = "One two three.\n\nFour five.\n\n\nSix seven eight nine.\n\nTen."
LONG_PARAGRAPHS = ["One two three.", "Four five.", "Six seven eight nine.", "Ten."]
WORD_S, SPOKEN_S = 0.25, 0.2
FAKE_FFMPEG = (
    "import shutil, sys\n"
    'shutil.copyfile(sys.argv[sys.argv.index("-i") + 1], sys.argv[-1])\n'
)


@unittest.skipUnless(os.name == "posix", "the fake ffmpeg is a shebang script")
class EdgePerParagraph(unittest.TestCase):
    """The real edge-tts backend over a fake edge_tts package and a fake ffmpeg; nothing reaches the network."""

    def setUp(self):
        self.out = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.out, True)
        tools = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tools, True)
        self.ffmpeg = tools / "ffmpeg"
        self.ffmpeg.write_text(f"#!{sys.executable}\n{FAKE_FFMPEG}", encoding="utf-8")
        self.ffmpeg.chmod(0o755)
        self.requests, self.slept = [], []

    def fake_edge_tts(self, fail_text=None, seconds=0.0):
        requests = self.requests

        class Communicate:
            def __init__(self, text, voice, boundary, receive_timeout):
                requests.append(text)
                self.text = text

            async def stream(self):
                await asyncio.sleep(seconds)
                if self.text == fail_text:
                    raise ConnectionResetError("the service closed the connection")
                words = self.text.split()
                buf = io.BytesIO()
                silent_wav(buf, WORD_S * len(words))
                yield {"type": "audio", "data": buf.getvalue()}
                for i, word in enumerate(words):
                    yield {
                        "type": "WordBoundary",
                        "text": word.strip("."),
                        "offset": round(i * WORD_S * 1e7),
                        "duration": round(SPOKEN_S * 1e7),
                    }

        return types.SimpleNamespace(Communicate=Communicate)

    def chain(self, fake, timeout=narrate.DEFAULT_TIMEOUT_S, nxt=None):
        which = shutil.which
        backends = {
            "edge-tts": narrate.edge_backend(),
            "kokoro": backend("kokoro", nxt or Fake()),
        }
        with (
            mock.patch.dict(sys.modules, {"edge_tts": fake}),
            mock.patch.object(
                narrate.shutil,
                "which",
                lambda n: str(self.ffmpeg) if n == "ffmpeg" else which(n),
            ),
        ):
            return narrate.run_chain(
                LONG,
                self.out,
                ["edge-tts", "kokoro"],
                backends,
                timeout=timeout,
                env={},
                sleep=self.slept.append,
                scan=lambda text: [],
            )

    def test_a_long_script_is_voiced_one_paragraph_per_request_on_one_timeline(self):
        self.assertEqual(self.chain(self.fake_edge_tts(seconds=0.2), timeout=0.5), 0)
        self.assertEqual(self.requests, LONG_PARAGRAPHS)
        record = json.loads((self.out / "words.json").read_text(encoding="utf-8"))
        self.assertEqual(
            (record["backend"], record["sample_rate"], record["duration"]),
            ("edge-tts", 24000, 2.5),
        )
        starts = [0.0, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25]
        self.assertEqual(
            record["words"],
            [
                {"word": t, "start": s, "end": round(s + SPOKEN_S, 3)}
                for t, s in zip(LONG.split(), starts)
            ],
        )
        with wave.open(str(self.out / "narration.wav"), "rb") as w:
            self.assertEqual(
                (w.getnchannels(), w.getframerate(), w.getnframes()), (1, 24000, 60000)
            )
        v = json.loads((self.out / "voice.json").read_text(encoding="utf-8"))
        self.assertEqual(
            [(a["backend"], a["status"], a["paragraph"]) for a in v["attempts"]],
            [("edge-tts", "ok", n) for n in (1, 2, 3, 4)],
        )
        self.assertEqual(
            [p.name for p in self.out.iterdir() if p.name.startswith(".voice-")], []
        )

    def test_one_paragraph_that_keeps_failing_hands_the_whole_script_to_the_next_backend(
        self,
    ):
        nxt = Fake()
        self.assertEqual(
            self.chain(self.fake_edge_tts(fail_text="Six seven eight nine."), nxt=nxt),
            0,
        )
        self.assertEqual(
            self.requests,
            LONG_PARAGRAPHS[:2] + LONG_PARAGRAPHS[2:3] * 4,
            "the failing paragraph is retried, and nothing after it is sent",
        )
        self.assertEqual(
            self.slept, [5, 20, 60], "edge-tts retries wait 5, 20 and 60 seconds"
        )
        self.assertEqual(
            nxt.scripts,
            [LONG],
            "the next backend voices the whole script, not the rest of it",
        )
        record = json.loads((self.out / "words.json").read_text(encoding="utf-8"))
        self.assertEqual(
            (record["backend"], record["duration"]),
            ("kokoro", 1.0),
            "narration.wav is the next backend's one second, with no edge-tts audio in it",
        )
        self.assertEqual([w["word"] for w in record["words"]], LONG.split())
        v = json.loads((self.out / "voice.json").read_text(encoding="utf-8"))
        self.assertEqual(v["backend"], "kokoro")
        self.assertEqual(
            [(a["backend"], a["status"], a.get("paragraph")) for a in v["attempts"]],
            [("edge-tts", "ok", 1), ("edge-tts", "ok", 2)]
            + [("edge-tts", "failed", 3)] * 4
            + [("kokoro", "ok", None)],
        )
        self.assertEqual(
            [p.name for p in self.out.iterdir() if p.name.startswith(".voice-")], []
        )

    def test_a_paragraph_past_its_timeout_hands_the_whole_script_on_without_a_retry(
        self,
    ):
        nxt = Fake()
        self.assertEqual(
            self.chain(self.fake_edge_tts(seconds=2.0), timeout=0.3, nxt=nxt), 0
        )
        self.assertEqual(
            (self.requests, self.slept, nxt.scripts), (LONG_PARAGRAPHS[:1], [], [LONG])
        )


class Cli(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.script = self.dir / "script.txt"
        self.script.write_text(SCRIPT, encoding="utf-8")
        self.writer = self.dir / "writer.py"
        self.writer.write_text(WAV_WRITER, encoding="utf-8")

    def main(self, *args, scan=lambda text, extra=(): []):
        with (
            mock.patch.object(
                narrate,
                "run_chain",
                functools.partial(narrate.run_chain, sleep=lambda s: None),
            ),
            mock.patch.object(narrate, "scan_script", scan),
        ):
            return narrate.main(
                ["--script", str(self.script), "--out", str(self.dir / "out"), *args]
            )

    def test_scan_patterns_reach_the_floor(self):
        seen = []
        template = (
            f"{shlex.quote(sys.executable)} {shlex.quote(str(self.writer))} {{out}}"
        )
        self.main(
            "--backend-chain",
            "command",
            "--command",
            template,
            "--scan-pattern",
            "A",
            "--scan-pattern",
            "B",
            scan=lambda text, extra=(): seen.append(list(extra)) or [],
        )
        self.assertEqual(seen, [["A", "B"]])

    def test_openai_instructions_reach_the_floor(self):
        seen = []
        template = (
            f"{shlex.quote(sys.executable)} {shlex.quote(str(self.writer))} {{out}}"
        )
        self.main(
            "--backend-chain",
            "command",
            "--command",
            template,
            "--openai-instructions",
            "speak slowly",
            scan=lambda text, extra=(): seen.append(text) or [],
        )
        self.assertEqual(len(seen), 1)
        self.assertIn("speak slowly", seen[0])
        self.assertIn(SCRIPT.strip(), seen[0])

    def test_openai_instructions_file_carries_an_apostrophe(self):
        seen = []
        instructions = self.dir / "instructions.txt"
        instructions.write_text("Don't rush.\n", encoding="utf-8")
        template = (
            f"{shlex.quote(sys.executable)} {shlex.quote(str(self.writer))} {{out}}"
        )
        self.main(
            "--backend-chain",
            "command",
            "--command",
            template,
            "--openai-instructions-file",
            str(instructions),
            scan=lambda text, extra=(): seen.append(text) or [],
        )
        self.assertIn("Don't rush.", seen[0])

    def test_a_custom_command_voices_the_script(self):
        template = (
            f"{shlex.quote(sys.executable)} {shlex.quote(str(self.writer))} {{out}}"
        )
        self.assertEqual(
            self.main("--backend-chain", "command", "--command", template), 0
        )
        record = json.loads(
            (self.dir / "out" / "words.json").read_text(encoding="utf-8")
        )
        self.assertEqual([w["word"] for w in record["words"]], TOKENS)
        self.assertEqual(
            (record["duration"], record["words"][-1]["end"], record["timing"]),
            (1.0, 1.0, "estimated"),
        )
        v = json.loads((self.dir / "out" / "voice.json").read_text(encoding="utf-8"))
        self.assertEqual((v["backend"], v["model"]), ("command", None))

    def test_no_backend_producing_audio_exits_5(self):
        self.assertEqual(
            self.main("--backend-chain", "command", "--command", "false"), 5
        )

    def test_an_unknown_backend_exits_1(self):
        self.assertEqual(self.main("--backend-chain", "edge-tts,piper"), 1)

    def test_a_voice_without_its_backend_exits_1_in_chain_mode(self):
        self.assertEqual(
            self.main("--backend-chain", "edge-tts", "--voice", "en-US-AndrewNeural"), 1
        )


class Words(unittest.TestCase):
    def test_estimated_words_share_the_duration_by_length(self):
        self.assertEqual(
            narrate.estimate_words("ab cdef", 1.0),
            [
                {"word": "ab", "start": 0.0, "end": 0.375},
                {"word": "cdef", "start": 0.375, "end": 1.0},
            ],
        )

    def test_boundaries_map_onto_every_script_token(self):
        marks = [
            ("Hello", 0.1, 0.5),
            ("world", 0.6, 1.0),
            ("A", 1.2, 1.3),
            ("42", 1.5, 2.0),
        ]
        self.assertEqual(
            narrate.align_boundaries("Hello, world. A — 42!", marks),
            [
                {"word": "Hello,", "start": 0.1, "end": 0.5},
                {"word": "world.", "start": 0.6, "end": 1.0},
                {"word": "A", "start": 1.2, "end": 1.3},
                {"word": "—", "start": 1.3, "end": 1.3},
                {"word": "42!", "start": 1.5, "end": 2.0},
            ],
        )

    def test_no_boundary_matching_the_script_is_an_error(self):
        with self.assertRaises(RuntimeError):
            narrate.align_boundaries("Hello world", [("Bonjour", 0.0, 1.0)])


class CheckKeyMode(unittest.TestCase):
    def test_check_key_openai_reports_present_or_missing_without_printing_key(self):
        sample_key = "sk-openai-never-print"
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, {"OPENAI_API_KEY": sample_key}, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = narrate.main(["--check-key", "openai"])
        self.assertEqual(code, 0)
        self.assertEqual(out.getvalue().strip(), "present")
        self.assertNotIn(sample_key, out.getvalue() + err.getvalue())

        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, {}, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = narrate.main(["--check-key", "openai"])
        self.assertEqual(code, 2)
        self.assertEqual(out.getvalue().strip(), "missing")

    def test_check_key_rejects_shell_metacharacters(self):
        out, err = io.StringIO(), io.StringIO()
        with (
            mock.patch.dict(os.environ, {}, clear=True),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            code = narrate.main(
                ["--check-key", "openai", "--key-wrapper", "wrap && whoami"]
            )
        self.assertEqual(code, 2)
        self.assertEqual(out.getvalue().strip(), "missing")
        self.assertIn("key_wrapper", err.getvalue())

    @unittest.skipUnless(os.name == "posix", "shebang fake wrapper")
    def test_prerequisites_probe_reports_present_with_key_wrapper_and_missing_without(
        self,
    ):
        node = shutil.which("node")
        if not node:
            self.skipTest("node not on PATH")
        sample_key = "sk-el-wrapper-never-print"
        speech_root = HERE.parent
        with tempfile.TemporaryDirectory() as tmp:
            bindir = Path(tmp)
            wrapper = bindir / "inject-el"
            wrapper.write_text(
                f"#!{sys.executable}\n"
                "import os, subprocess, sys\n"
                "sep = sys.argv.index('--')\n"
                "env = dict(os.environ)\n"
                f"env['ELEVENLABS_API_KEY'] = {sample_key!r}\n"
                "sys.exit(subprocess.run(sys.argv[sep + 1:], env=env).returncode)\n",
                encoding="utf-8",
            )
            wrapper.chmod(0o755)
            base_env = {
                k: v
                for k, v in os.environ.items()
                if k
                not in (
                    "ELEVENLABS_API_KEY",
                    "OPENAI_API_KEY",
                    "CLAUDE_PLUGIN_OPTION_KEY_WRAPPER",
                )
            }
            base_env["PATH"] = (
                f"{bindir}:{Path(sys.executable).parent}:{base_env.get('PATH', '')}"
            )
            runner = key_wrapper.ProbeEnv().run_child
            without = runner(
                [
                    node,
                    str(speech_root / "lib" / "prerequisites.mjs"),
                    "report",
                    "--plugin-root",
                    str(speech_root),
                ],
                env=base_env,
                capture_output=True,
                text=True,
            )
            self.assertIn(
                "\televenlabs-api-key\tsystem-lib\toptional\tmissing\t",
                without.stdout,
            )
            with_wrap = runner(
                [
                    node,
                    str(speech_root / "lib" / "prerequisites.mjs"),
                    "report",
                    "--plugin-root",
                    str(speech_root),
                ],
                env={
                    **base_env,
                    "CLAUDE_PLUGIN_OPTION_KEY_WRAPPER": '["inject-el", "--env", "{env}={secret}", "--"]',
                },
                capture_output=True,
                text=True,
            )
            self.assertIn(
                "\televenlabs-api-key\tsystem-lib\toptional\tpresent\t",
                with_wrap.stdout,
            )
            self.assertNotIn(sample_key, with_wrap.stdout + with_wrap.stderr)


if __name__ == "__main__":
    unittest.main()
