# test-scope: plugins/speech/scripts/*.py plugins/speech/scripts/fixtures/realtime-events.json plugins/speech/vendor/gitleaks/gitleaks-rules.json
import asyncio
import base64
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
import wave
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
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

    def __call__(self, script, out_dir, voice, _timeout):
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
        kw.setdefault("scan", lambda _text: [])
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

        def hang(_script, _out_dir, voice, _timeout):
            calls.append(voice)
            time.sleep(30)

        backends = {"slow": backend("slow", hang), "kokoro": backend("kokoro", Fake())}
        start = time.monotonic()
        self.assertEqual(self.run_chain(["slow", "kokoro"], backends, timeout=0.2), 0)
        self.assertLess(time.monotonic() - start, 15)
        self.assertEqual((len(calls), self.voice_json()["backend"]), (1, "kokoro"))

    def test_a_planted_secret_reaches_no_online_backend(self):
        online = Fake()
        backends = {"online": backend("online", online, online=True)}
        token = "ghp_" + "a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8"
        code = narrate.run_chain(
            f"Read this {token} aloud.",
            self.out,
            ["online"],
            backends,
            sleep=self.slept.append,
            env={},
        )
        self.assertEqual(code, 4)
        self.assertEqual(online.calls, [], "no text was sent")
        self.assertEqual(self.voice_json()["attempts"][0]["status"], "scan")

    def test_a_clean_script_does_reach_the_online_backend(self):
        online = Fake()
        backends = {"online": backend("online", online, online=True)}
        code = narrate.run_chain(
            "The cache is warm now.",
            self.out,
            ["online"],
            backends,
            sleep=self.slept.append,
            env={},
            scan=lambda _text: [],
        )
        self.assertEqual((code, online.calls), (0, ["online-voice"]))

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
        def boom(_text):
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
            "online": backend("online", online, online=True),
            "kokoro": backend("kokoro", local),
        }
        code = self.run_chain(
            ["online", "kokoro"], backends, env={"SPEECH_EGRESS_FLOOR": "local"}
        )
        self.assertEqual((code, online.calls, local.calls), (0, [], ["kokoro-voice"]))
        self.assertEqual(self.voice_json()["attempts"][0]["status"], "forbidden")

    def test_an_unavailable_backend_is_not_retried(self):
        def missing(_script, _out_dir, _voice, _timeout):
            raise narrate.Unavailable("espeak-ng was not found")

        backends = {"kokoro": backend("kokoro", missing), "b": backend("b", Fake())}
        self.assertEqual(self.run_chain(["kokoro", "b"], backends), 0)
        self.assertEqual(
            [a["status"] for a in self.voice_json()["attempts"]], ["unavailable", "ok"]
        )
        self.assertEqual(self.slept, [])

    def test_words_that_do_not_cover_the_script_fail_the_attempt(self):
        def partial(_script, out_dir, _voice, _timeout):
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


class _FakeSocket:
    def __init__(self, fake, handshake_status, connect_error):
        self._fake = fake
        self._handshake_status = handshake_status
        self._connect_error = connect_error

    async def __aenter__(self):
        if self._handshake_status:
            raise self._fake.WSServerHandshakeError(self._handshake_status)
        if self._connect_error:
            raise self._fake.ClientConnectorError("connection refused")
        return self

    async def __aexit__(self, *exc):
        return False

    async def send_json(self, event):
        self._fake.sent.append(event)

    async def __aiter__(self):
        if self._fake.delay:
            await asyncio.sleep(self._fake.delay)
        for event in self._fake.reply:
            yield types.SimpleNamespace(type="text", data=json.dumps(event))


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

        class ClientSession:
            async def __aenter__(self):
                return self

            async def __aexit__(self, *exc):
                return False

            def ws_connect(self, url, headers, **_kwargs):
                fake.urls.append(url)
                fake.headers.append(headers)
                return _FakeSocket(fake, handshake_status, connect_error)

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

    def fake_urlopen(self, req, **_kw):
        self.posts.append(req)
        return io.BytesIO(bytes(4800))

    def main(self, *args):
        env = {k: v for k, v in os.environ.items() if k != narrate.FLOOR_VAR}
        env["OPENAI_API_KEY"] = "sk-test"
        with (
            mock.patch.dict(os.environ, env, clear=True),
            mock.patch.dict(sys.modules, {"aiohttp": self.aiohttp}),
            mock.patch.object(narrate, "scan_script", lambda _text, _extra=(): []),
            mock.patch.object(
                narrate,
                "run_chain",
                functools.partial(narrate.run_chain, sleep=lambda _s: None),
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
        with (
            mock.patch.dict(sys.modules, {"aiohttp": self.aiohttp}),
            self.assertRaises(narrate.Unavailable),
        ):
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
                sleep=lambda _s: None,
                scan=lambda _text: [],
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
        said = "hello world it\u2019s twenty one done"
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


class Cli(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.script = self.dir / "script.txt"
        self.script.write_text(SCRIPT, encoding="utf-8")
        self.writer = self.dir / "writer.py"
        self.writer.write_text(WAV_WRITER, encoding="utf-8")

    def main(self, *args, scan=lambda _text, _extra=(): []):
        with (
            mock.patch.object(
                narrate,
                "run_chain",
                functools.partial(narrate.run_chain, sleep=lambda _s: None),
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
            scan=lambda _text, extra=(): seen.append(list(extra)) or [],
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
            scan=lambda text, _extra=(): seen.append(text) or [],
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
            scan=lambda text, _extra=(): seen.append(text) or [],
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

    def test_registry_lists_supported_backends(self):
        self.assertEqual(
            list(narrate.registry()), ["kokoro", "openai", "elevenlabs", "command"]
        )

    def test_an_unknown_backend_exits_1(self):
        self.assertEqual(self.main("--backend-chain", "kokoro,piper"), 1)

    def test_a_voice_without_its_backend_exits_1_in_chain_mode(self):
        self.assertEqual(
            self.main("--backend-chain", "kokoro", "--voice", "af_heart"), 1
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


if __name__ == "__main__":
    unittest.main()
