#!/usr/bin/env python3
"""Text to speech: a script in, narration.wav and words.json out, from kokoro or from a chain of voice backends.

usage: pydeps.py run --data-dir DIR -- narrate.py --data-dir DIR [--model-dir DIR] --script FILE [--out DIR]
       [--voice NAME] [--speed X]
       pydeps.py run --data-dir DIR -- narrate.py ... --backend-chain NAME[,NAME...] [--voice BACKEND:VOICE]...
       [--command TEMPLATE] [--timeout S] [--allow-paid-voice] [--scan-pattern REGEX]...
       [--openai-model M] [--openai-voice V] [--openai-instructions TEXT | --openai-instructions-file FILE]

Every whitespace-separated token of the script is a word in words.json, with a start and end in seconds.

Without --backend-chain the kokoro backend runs alone, as it always has. Its timings come from the model itself: the
Kokoro-82M export in kokoro-assets.json reports how many frames each input token lasts, and a word spans its own
tokens. espeak-ng, installed by the user, turns each word into the phonemes Kokoro reads; the plugin never ships it.
exit codes: 0 written; 2 a prerequisite is missing (espeak-ng, the model files, the Python packages), named with
its remedy; 1 any other failure.

With --backend-chain the backends are tried in order and one of them voices the whole script, so a video never mixes
voices. A failed call (a non-zero exit, a network error) is retried after 1, 2 and 4 seconds (edge-tts: 5, 20 and 60),
then the whole script goes to the next backend. A call that passes its hard timeout (--timeout), or a backend that cannot run at all (a
missing package, model or key), goes to the next backend at once. voice.json records {backend, voice, model, attempts[]};
backend and voice are null when nothing was voiced, model is null for a backend that names none.
A per-paragraph backend sends one request per blank-line separated paragraph, each with its own timeout and retries;
the paragraphs' audio is joined into one narration.wav and their words moved onto its timeline. If any paragraph
fails, everything that backend voiced is discarded and the whole script goes to the next backend. Its attempts
carry the paragraph's number, counted from 1.
  edge-tts    online, free; Microsoft's read-aloud endpoint; default voice en-US-AndrewNeural; needs ffmpeg;
              per paragraph
  kokoro      local; the backend above, with --speed, --data-dir and --model-dir
  openai      online, paid; OPENAI_API_KEY; --openai-model (default gpt-realtime-2.1-mini), --openai-voice (default
              marin) and --openai-instructions (tone and pacing; unset sends none); word times estimated. A tts-1* or
              gpt-4o-mini-tts* model posts /v1/audio/speech; any other model opens one Realtime WebSocket session
              (aiohttp), and the call fails unless the transcript of its audio holds the script's words exactly
  elevenlabs  online, paid; ELEVENLABS_API_KEY in the environment (no vault-exec relaunch in a chain)
  command     --command TEMPLATE run without a shell, {script} the script file, {out} the WAV to write; its egress
              is unknown, so it counts as online; word times estimated
Before the first online backend the script passes the secret and machine-data floor (media_scan.py); nothing lowers it.
--scan-pattern (repeatable) adds a regex the floor also refuses (scan.extra_patterns).
SPEECH_EGRESS_FLOOR=local skips every online backend. A paid backend runs only with --allow-paid-voice, which the
caller passes for an attended run the user approved or when allow_unattended_paid_voice is set.
exit codes: 0 written; 1 a usage error; 3 the chain reached a paid backend without --allow-paid-voice, nothing sent;
4 the scan found a secret or machine data, nothing sent; 5 no backend produced audio.
"""

import argparse
import asyncio
import base64
import difflib
import json
import os
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import wave
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

import assets
import pydeps

SAMPLE_RATE = 24000
MODEL = "onnx/model.onnx"
MAX_TOKENS = 500
DEFAULT_VOICE = "af_heart"
LANGS = {"a": "en-us", "b": "en-gb"}
SENTENCE_END = set(".!?…")
SPACE = " "


class Missing(Exception):
    """A prerequisite is absent: exit 2 with the remedy."""


def espeak_phonemizer(lang):
    """A cached word -> IPA function backed by the user's espeak-ng. One process per distinct word, so each word's
    phonemes are known exactly; phonemizing a whole sentence would merge function words ('of the' -> one token)."""
    exe = shutil.which("espeak-ng")
    if not exe:
        raise Missing(
            "espeak-ng was not found on PATH, so the kokoro backend cannot phonemize the script. "
            "Install it yourself (it is GPL-3.0; this plugin never ships it): run "
            f'python3 "{Path(__file__).with_name("check.py")}" for the install line for this system.'
        )
    cache = {}

    def phonemize(word):
        if word not in cache:
            r = subprocess.run(
                [exe, "-q", "--ipa", "-v", lang],
                input=word,
                capture_output=True,
                text=True,
                encoding="utf-8",
                check=True,
            )
            cache[word] = " ".join(r.stdout.split())
        return cache[word]

    return phonemize


def plan(text, phonemize, vocab):
    words = []
    for token in text.split():
        lead, body, trail = re.fullmatch(r"(\W*)(.*?)(\W*)", token).groups()
        if not body:
            lead, trail = token, ""
        pre = [vocab[c] for c in lead if c in vocab]
        core = [vocab[c] for c in (phonemize(body) if body else "") if c in vocab]
        post = [vocab[c] for c in trail if c in vocab]
        ids = pre + core + post
        span = (len(pre), len(pre) + len(core)) if core else (0, len(ids))
        words.append(
            {
                "word": token,
                "ids": ids,
                "span": span,
                "ends_sentence": token[-1] in SENTENCE_END,
            }
        )
    return words


def chunks(words, limit=MAX_TOKENS):
    """Pack words into model calls of at most `limit` ids, breaking after a sentence when the next would not fit,
    and between words inside a sentence too long for one call."""
    sentences, current = [], []
    for w in words:
        current.append(w)
        if w["ends_sentence"]:
            sentences.append(current)
            current = []
    if current:
        sentences.append(current)

    def cost(ws):
        return sum(len(w["ids"]) for w in ws) + max(len(ws) - 1, 0)

    out, batch = [], []
    for sentence in sentences:
        if batch and cost(batch + sentence) > limit:
            out.append(batch)
            batch = []
        for w in sentence:
            if batch and cost(batch + [w]) > limit:
                out.append(batch)
                batch = []
            if len(w["ids"]) > limit:
                raise ValueError(
                    f"the word {w['word']!r} alone is longer than one model call ({limit} phonemes)"
                )
            batch.append(w)
    if batch:
        out.append(batch)
    return out


def token_edges(durations, samples):
    import numpy as np

    frames = np.concatenate([[0.0], np.cumsum(np.asarray(durations, dtype=np.float64))])
    return np.round(frames * (samples / frames[-1])).astype(np.int64)


def synthesize(batches, session, style_rows, speed, space_id):
    import numpy as np

    audio, spans, offset = [], [], 0
    for batch in batches:
        ids, starts = [], []
        for i, w in enumerate(batch):
            if i:
                ids.append(space_id)
            starts.append(len(ids))
            ids.extend(w["ids"])
        style = style_rows[min(len(ids), len(style_rows) - 1)]
        waveform, durations = session.run(
            None,
            {
                "input_ids": np.array([[0, *ids, 0]], dtype=np.int64),
                "style": np.asarray(style, dtype=np.float32).reshape(1, -1),
                "speed": np.array([speed], dtype=np.float32),
            },
        )
        waveform = np.asarray(waveform, dtype=np.float32).ravel()
        edges = token_edges(np.asarray(durations).ravel(), len(waveform))
        for w, start in zip(batch, starts):
            a, b = w["span"]
            spans.append(
                (offset + int(edges[start + a + 1]), offset + int(edges[start + b + 1]))
            )
        audio.append(waveform)
        offset += len(waveform)
    return (np.concatenate(audio) if audio else np.zeros(0, dtype=np.float32)), spans


def write_wav(path, audio):
    import numpy as np

    pcm = (np.clip(audio, -1.0, 1.0) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes(pcm.tobytes())


def narrate(
    text, out, data, voice=DEFAULT_VOICE, speed=1.0, phonemize=None, model_dir=None
):
    m = assets.manifest()
    known = assets.voices(m)
    if voice not in known:
        raise ValueError(f"unknown voice {voice!r}; choose one of {', '.join(known)}")
    if not 0.5 <= speed <= 2.0:
        raise ValueError(f"speed must be between 0.5 and 2.0, got {speed}")
    gaps = assets.missing(data, m, model_dir)
    if gaps:
        raise Missing(
            f"the Kokoro model files are not downloaded ({len(gaps)} missing, first {gaps[0]}). "
            "Run /speech:setup apply install-model, which downloads them from the pinned revision."
        )
    try:
        import numpy as np
        import onnxruntime as rt
    except ImportError as e:
        raise Missing(
            f"the Python packages do not import ({e}); run the repair line that "
            f'python3 "{Path(__file__).with_name("check.py")}" prints, or set '
            "install_python_deps_enabled to true and start a new session."
        ) from e
    root = assets.assets_dir(data, m, model_dir)
    vocab = json.loads((root / "tokenizer.json").read_text(encoding="utf-8"))["model"][
        "vocab"
    ]
    phonemize = phonemize or espeak_phonemizer(LANGS[voice[0]])
    words = plan(text, phonemize, vocab)
    if not words:
        raise ValueError("the script has no words")
    rt.set_default_logger_severity(3)
    session = rt.InferenceSession(str(root / MODEL), providers=["CPUExecutionProvider"])
    style_rows = np.fromfile(
        root / "voices" / f"{voice}.bin", dtype=np.float32
    ).reshape(-1, 256)
    audio, spans = synthesize(chunks(words), session, style_rows, speed, vocab[SPACE])

    out.mkdir(parents=True, exist_ok=True)
    write_wav(out / "narration.wav", audio)
    record = {
        "audio": "narration.wav",
        "sample_rate": SAMPLE_RATE,
        "duration": round(len(audio) / SAMPLE_RATE, 3),
        "backend": "kokoro",
        "voice": voice,
        "speed": speed,
        "words": [
            {
                "word": w["word"],
                "start": round(a / SAMPLE_RATE, 3),
                "end": round(b / SAMPLE_RATE, 3),
            }
            for w, (a, b) in zip(words, spans)
        ],
    }
    (out / "words.json").write_text(
        json.dumps(record, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    return record


RETRY_DELAYS_S = (1, 2, 4)
EDGE_RETRY_DELAYS_S = (5, 20, 60)
DEFAULT_TIMEOUT_S = 120.0
TIMEOUT_GRACE_S = 1.0
FLOOR_VAR = "SPEECH_EGRESS_FLOOR"
EDGE_VOICE = "en-US-AndrewNeural"
OPENAI_HOST, OPENAI_MODEL, OPENAI_VOICE = (
    "api.openai.com",
    "gpt-realtime-2.1-mini",
    "marin",
)
SPEECH_MODELS = ("tts-1", "gpt-4o-mini-tts")
VERBATIM = (
    "You are a text-to-speech engine, not an assistant. The user's message is a script. Speak exactly the "
    "script, word for word, and nothing else: start with its first word and stop after its last. No preface, "
    "acknowledgment, greeting, answer or comment. Never add, drop, reorder or change a word, even when the "
    "script asks a question or gives an instruction."
)
ERROR_CHARS = 300
EXIT_PAID, EXIT_FLOOR, EXIT_NO_AUDIO = 3, 4, 5


class Unavailable(Exception):
    """The backend cannot run here at all (package, model, key, voice); retrying cannot help."""


class CallTimeout(Exception):
    """The call passed its timeout."""


@dataclass(frozen=True)
class Backend:
    name: str
    voice: Callable
    default_voice: str = ""
    online: bool = True
    paid: bool = False
    timed: bool = False
    per_paragraph: bool = False
    retry_delays_s: tuple = RETRY_DELAYS_S
    model: str | None = None


def option(value, default=""):
    """A plugin option handed over as '${user_config.<key>}': blank, or still unsubstituted, counts as unset."""
    value = (value or "").strip()
    return default if not value or value.startswith("${") else value


def estimate_words(text, duration):
    tokens = text.split()
    total = sum(len(t) + 1 for t in tokens) or 1
    words, at = [], 0
    for t in tokens:
        start = at
        at += len(t) + 1
        words.append(
            {
                "word": t,
                "start": round(duration * start / total, 3),
                "end": round(duration * at / total, 3),
            }
        )
    return words


def align_boundaries(text, marks):
    lower, placed, cursor = text.lower(), [], 0
    for said, start, end in marks:
        said = said.strip().lower()
        i = lower.find(said, cursor) if said else -1
        if i >= 0:
            placed.append((i, i + len(said), start, end))
            cursor = i + len(said)
    if not placed:
        raise RuntimeError(
            "none of the word timings the voice returned match the script"
        )
    words, prev = [], 0.0
    for m in re.finditer(r"\S+", text):
        hit = [(s, e) for i, j, s, e in placed if i < m.end() and j > m.start()]
        start, end = (
            (min(h[0] for h in hit), max(h[1] for h in hit)) if hit else (prev, prev)
        )
        words.append(
            {"word": m.group(), "start": round(start, 3), "end": round(end, 3)}
        )
        prev = end
    return words


def bounded(fn, timeout):
    box = {}

    def run():
        try:
            box["value"] = fn()
        except BaseException as e:
            box["error"] = e

    t = threading.Thread(target=run, daemon=True)
    t.start()
    t.join(timeout + TIMEOUT_GRACE_S)
    if t.is_alive():
        raise CallTimeout(f"no answer within {timeout:g} s")
    if "error" in box:
        raise box["error"]
    return box["value"]


def run_command(argv, timeout):
    """Run argv with no shell; on timeout kill its whole process group, so a child it started cannot hold it open."""
    posix = os.name == "posix"
    try:
        p = subprocess.Popen(
            argv,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            start_new_session=posix,
        )
    except OSError as e:
        raise Unavailable(f"{argv[0]} could not be started ({e})") from None
    try:
        _, err = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        if posix:
            os.killpg(p.pid, signal.SIGKILL)
        else:
            p.kill()
        p.communicate()
        raise CallTimeout(
            f"{Path(argv[0]).name} passed {timeout:g} s and was stopped"
        ) from None
    if p.returncode:
        tail = err.decode("utf-8", "replace").strip()[-ERROR_CHARS:]
        raise RuntimeError(
            f"{Path(argv[0]).name} exited {p.returncode}"
            + (f": {tail}" if tail else "")
        )


def wav_info(path):
    with wave.open(str(path), "rb") as w:
        frames, rate = w.getnframes(), w.getframerate()
    if not frames:
        raise RuntimeError("the voice wrote an empty WAV")
    return rate, round(frames / rate, 3)


def write_pcm_wav(path, pcm, rate=SAMPLE_RATE):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm)
    return path


def command_backend(template):
    def voice(script, out_dir, _voice, timeout):
        if not template:
            raise Unavailable("the command backend needs --command TEMPLATE")
        src, wav = out_dir / "script.txt", out_dir / "narration.wav"
        src.write_text(script, encoding="utf-8")
        argv = [
            a.replace("{script}", str(src)).replace("{out}", str(wav))
            for a in shlex.split(template)
        ]
        run_command(argv, timeout)
        if not wav.is_file():
            raise RuntimeError("the command exited 0 but wrote no WAV at {out}")
        return wav, estimate_words(script, wav_info(wav)[1])

    return Backend("command", voice)


def kokoro_backend(data_flag, model_dir, speed):
    def voice(script, out_dir, name, _timeout):
        try:
            record = narrate(
                script,
                out_dir,
                pydeps.data_dir(data_flag),
                name,
                speed,
                model_dir=model_dir,
            )
        except (Missing, pydeps.Broken, ValueError) as e:
            raise Unavailable(str(e)) from None
        return out_dir / "narration.wav", record["words"]

    return Backend("kokoro", voice, DEFAULT_VOICE, online=False, timed=True)


def edge_backend():
    def voice(script, out_dir, name, timeout):
        try:
            import edge_tts
        except ImportError as e:
            raise Unavailable(
                f"the edge-tts package does not import ({e}); run the repair line from "
                f'python3 "{Path(__file__).with_name("check.py")}", or set '
                "install_python_deps_enabled to true and start a new session"
            ) from None
        ffmpeg = shutil.which("ffmpeg")
        if not ffmpeg:
            raise Unavailable(
                "ffmpeg is not on PATH; edge-tts sends MP3, which ffmpeg turns into narration.wav"
            )
        try:
            talk = edge_tts.Communicate(
                script,
                name,
                boundary="WordBoundary",
                receive_timeout=max(int(timeout), 1),
            )
        except ValueError as e:
            raise Unavailable(f"edge-tts refused the voice {name!r}: {e}") from None

        async def collect():
            audio, marks = bytearray(), []
            async for chunk in talk.stream():
                if chunk["type"] == "audio":
                    audio += chunk["data"]
                elif chunk["type"] == "WordBoundary":
                    marks.append(
                        (
                            chunk["text"],
                            chunk["offset"] / 1e7,
                            (chunk["offset"] + chunk["duration"]) / 1e7,
                        )
                    )
            return bytes(audio), marks

        try:
            audio, marks = asyncio.run(asyncio.wait_for(collect(), timeout))
        except TimeoutError:
            raise CallTimeout(f"edge-tts passed {timeout:g} s") from None
        if not audio:
            raise RuntimeError("edge-tts returned no audio")
        mp3, wav = out_dir / "edge.mp3", out_dir / "narration.wav"
        mp3.write_bytes(audio)
        run_command(
            [
                ffmpeg,
                "-v",
                "error",
                "-y",
                "-i",
                str(mp3),
                "-ac",
                "1",
                "-ar",
                str(SAMPLE_RATE),
                "-c:a",
                "pcm_s16le",
                str(wav),
            ],
            timeout,
        )
        duration = wav_info(wav)[1]
        words = [
            {**w, "start": min(w["start"], duration), "end": min(w["end"], duration)}
            for w in align_boundaries(script, marks)
        ]
        return wav, words

    return Backend(
        "edge-tts",
        voice,
        EDGE_VOICE,
        timed=True,
        per_paragraph=True,
        retry_delays_s=EDGE_RETRY_DELAYS_S,
    )


def speech_pcm(key, model, script, name, instructions, timeout):
    request = {
        "model": model,
        "input": script,
        "voice": name,
        "response_format": "pcm",
    }
    if instructions:
        request["instructions"] = instructions
    req = urllib.request.Request(
        f"https://{OPENAI_HOST}/v1/audio/speech",
        data=json.dumps(request).encode("utf-8"),
        method="POST",
        headers={
            "Authorization": f"Bearer {key}",
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        e.close()
        if e.code == 429 or e.code >= 500:
            raise RuntimeError(f"{OPENAI_HOST} answered HTTP {e.code}") from None
        raise Unavailable(f"{OPENAI_HOST} answered HTTP {e.code}") from None
    except (urllib.error.URLError, OSError) as e:
        reason = getattr(e, "reason", e)
        if isinstance(reason, TimeoutError):
            raise CallTimeout(f"{OPENAI_HOST} passed {timeout:g} s") from None
        raise RuntimeError(f"the request to {OPENAI_HOST} failed: {reason}") from None


def realtime_events(script, name, instructions):
    """The two client events of one Realtime session: configure audio out, then voice the script out of band."""
    return [
        {
            "type": "session.update",
            "session": {
                "type": "realtime",
                "output_modalities": ["audio"],
                "instructions": VERBATIM
                + (f" Delivery: {instructions}" if instructions else ""),
                "audio": {
                    "input": {"turn_detection": None},
                    "output": {
                        "format": {"type": "audio/pcm", "rate": SAMPLE_RATE},
                        "voice": name,
                    },
                },
            },
        },
        {
            "type": "response.create",
            "response": {
                "conversation": "none",
                "output_modalities": ["audio"],
                "input": [
                    {
                        "type": "message",
                        "role": "user",
                        "content": [{"type": "input_text", "text": script}],
                    }
                ],
            },
        },
    ]


def realtime_answer(events):
    """(pcm, transcript) from the server events of one response; raises on an error event or an unfinished response."""
    audio, said = bytearray(), []
    for event in events:
        kind = event.get("type")
        if kind == "response.output_audio.delta":
            audio += base64.b64decode(event.get("delta", ""))
        elif kind == "response.output_audio_transcript.delta":
            said.append(event.get("delta", ""))
        elif kind == "error":
            err = event.get("error") or {}
            why = f"{OPENAI_HOST} sent {err.get('code') or err.get('type')}: {err.get('message', '')}"
            if err.get("type") == "invalid_request_error":
                raise Unavailable(why)
            raise RuntimeError(why)
        elif kind == "response.done":
            response = event.get("response") or {}
            status = response.get("status")
            if status != "completed":
                raise RuntimeError(
                    f"the Realtime response ended {status}: {response.get('status_details')}"
                )
            return bytes(audio), "".join(said)
    raise RuntimeError(f"{OPENAI_HOST} closed the session before the response finished")


def spoken_words(text):
    return re.findall(r"[^\W_]+(?:'[^\W_]+)*", text.lower().replace("’", "'"))


def check_verbatim(script, said):
    """Fail unless the transcript of the audio holds the script's words, in order, with none added or dropped."""
    want, got = spoken_words(script), spoken_words(said)
    if want == got:
        return
    for op, i1, i2, j1, j2 in difflib.SequenceMatcher(
        a=want, b=got, autojunk=False
    ).get_opcodes():
        if op != "equal":
            raise RuntimeError(
                f"the voice did not read the script verbatim: at word {i1 + 1} the script has "
                f"{' '.join(want[i1:i2]) or '(nothing)'!r}, the audio {' '.join(got[j1:j2]) or '(nothing)'!r}"
            )


def realtime_pcm(key, model, script, name, instructions, timeout):
    try:
        import aiohttp
    except ImportError as e:
        raise Unavailable(
            f"the aiohttp package does not import ({e}); run the repair line from "
            f'python3 "{Path(__file__).with_name("check.py")}", or set '
            "install_python_deps_enabled to true and start a new session"
        ) from None

    async def talk():
        async with (
            aiohttp.ClientSession() as http,
            http.ws_connect(
                f"wss://{OPENAI_HOST}/v1/realtime?model={urllib.parse.quote(model)}",
                headers={"Authorization": f"Bearer {key}"},
                max_msg_size=0,
            ) as ws,
        ):
            for event in realtime_events(script, name, instructions):
                await ws.send_json(event)
            events = []
            async for msg in ws:
                if msg.type == aiohttp.WSMsgType.TEXT:
                    events.append(json.loads(msg.data))
                    if events[-1].get("type") in ("response.done", "error"):
                        break
        return realtime_answer(events)

    try:
        pcm, said = asyncio.run(asyncio.wait_for(talk(), timeout))
    except TimeoutError:
        raise CallTimeout(f"{OPENAI_HOST} passed {timeout:g} s") from None
    except aiohttp.WSServerHandshakeError as e:
        if e.status == 429 or e.status >= 500:
            raise RuntimeError(f"{OPENAI_HOST} answered HTTP {e.status}") from None
        raise Unavailable(f"{OPENAI_HOST} answered HTTP {e.status}") from None
    except (aiohttp.ClientError, OSError) as e:
        raise RuntimeError(
            f"the Realtime session with {OPENAI_HOST} failed: {type(e).__name__}"
        ) from None
    check_verbatim(script, said)
    return pcm


def openai_backend(
    env, model=OPENAI_MODEL, default_voice=OPENAI_VOICE, instructions=""
):
    def voice(script, out_dir, name, timeout):
        key = env.get("OPENAI_API_KEY", "").strip()
        if not key:
            raise Unavailable("OPENAI_API_KEY is not set")
        send = speech_pcm if model.startswith(SPEECH_MODELS) else realtime_pcm
        pcm = send(key, model, script, name, instructions, timeout)
        if not pcm or len(pcm) % 2:
            raise RuntimeError(f"{OPENAI_HOST} returned no 16-bit PCM audio")
        wav = write_pcm_wav(out_dir / "narration.wav", pcm)
        return wav, estimate_words(script, wav_info(wav)[1])

    return Backend("openai", voice, default_voice, paid=True, model=model)


def elevenlabs_backend(env, data_flag):
    def voice(script, out_dir, name, timeout):
        import elevenlabs

        try:
            record = elevenlabs.narrate(
                script,
                out_dir,
                name,
                proceed=True,
                env=env,
                say=lambda *_: None,
                cache=elevenlabs.cache_dir(data_flag),
                timeout=timeout,
            )
        except elevenlabs.TimedOut as e:
            raise CallTimeout(str(e)) from None
        except (
            elevenlabs.Missing,
            elevenlabs.Blocked,
            elevenlabs.Failed,
            ValueError,
        ) as e:
            raise Unavailable(str(e)) from None
        return out_dir / "narration.wav", record["words"]

    import elevenlabs

    return Backend("elevenlabs", voice, elevenlabs.DEFAULT_VOICE, paid=True, timed=True)


def registry(
    command="", data_flag=None, model_dir=None, speed=1.0, env=None, openai=None
):
    env = os.environ if env is None else env
    found = (
        edge_backend(),
        kokoro_backend(data_flag, model_dir, speed),
        openai_backend(env, **(openai or {})),
        elevenlabs_backend(env, data_flag),
        command_backend(command),
    )
    return {b.name: b for b in found}


def scan_script(text, extra=()):
    """The finding kinds media_scan reports for the script, or why it could not run; [] when the text may leave."""
    try:
        import media_scan

        result = media_scan.scan({"narration": text}, extra=extra)
    except Exception as e:
        return [f"scan-error: {type(e).__name__}"]
    return (["rules-failed-to-load"] if result.fail_closed else []) + sorted(
        {f["kind"] for f in result.findings}
    )


def paragraphs(text):
    return [p.strip() for p in re.split(r"\n\s*\n", text) if p.split()]


def join_wavs(parts, path):
    fmt, frames, words, offset = None, [], [], 0.0
    for wav, part_words in parts:
        with wave.open(str(wav), "rb") as w:
            params = (w.getnchannels(), w.getsampwidth(), w.getframerate())
            if fmt and params != fmt:
                raise RuntimeError(
                    f"the paragraphs came back in different audio formats: {fmt} and {params}"
                )
            fmt, n = params, w.getnframes()
            frames.append(w.readframes(n))
        length = n / fmt[2]
        words += [
            {
                **x,
                "start": round(offset + min(x["start"], length), 3),
                "end": round(offset + min(x["end"], length), 3),
            }
            for x in part_words
        ]
        offset += length
    with wave.open(str(path), "wb") as w:
        w.setnchannels(fmt[0])
        w.setsampwidth(fmt[1])
        w.setframerate(fmt[2])
        w.writeframes(b"".join(frames))
    return path, words


def run_chain(
    text,
    out,
    chain,
    backends,
    voices=None,
    timeout=DEFAULT_TIMEOUT_S,
    allow_paid=False,
    env=None,
    sleep=time.sleep,
    scan=None,
):
    env = os.environ if env is None else env
    voices, scan = voices or {}, scan or scan_script
    tokens = text.split()
    if not tokens:
        raise ValueError("the script has no words")
    local_only = env.get(FLOOR_VAR, "").strip().lower() not in ("", "any")
    out.mkdir(parents=True, exist_ok=True)
    attempts, winner, code, scanned = [], None, EXIT_NO_AUDIO, False

    def note(name, voice, status, error="", seconds=0.0, paragraph=None):
        attempts.append(
            {
                "backend": name,
                "voice": voice,
                "status": status,
                "seconds": round(seconds, 3),
                **({"paragraph": paragraph} if paragraph else {}),
                **({"error": str(error)[:ERROR_CHARS]} if error else {}),
            }
        )

    def voice_part(b, v, part, paragraph):
        expected = part.split()
        for delay in (0, *b.retry_delays_s):
            if delay:
                sleep(delay)
            work = Path(tempfile.mkdtemp(prefix=f".voice-{b.name}-", dir=out))
            began = time.monotonic()
            try:
                wav, words = bounded(
                    lambda w=work: b.voice(part, w, v, timeout), timeout
                )
                if [w["word"] for w in words] != expected:
                    raise RuntimeError(
                        "the word timings do not cover every word of the script"
                    )
                wav_info(wav)
            except (Unavailable, CallTimeout) as e:
                note(
                    b.name,
                    v,
                    "unavailable" if isinstance(e, Unavailable) else "timeout",
                    e,
                    time.monotonic() - began,
                    paragraph,
                )
                shutil.rmtree(work, ignore_errors=True)
                return None
            except Exception as e:
                note(
                    b.name,
                    v,
                    "failed",
                    str(e) or type(e).__name__,
                    time.monotonic() - began,
                    paragraph,
                )
            else:
                note(b.name, v, "ok", "", time.monotonic() - began, paragraph)
                return wav, words, work
            shutil.rmtree(work, ignore_errors=True)
        return None

    for name in chain:
        b = backends[name]
        v = voices.get(name, b.default_voice)
        if b.online and local_only:
            note(name, v, "forbidden", f"{FLOOR_VAR} allows no online backend")
            continue
        if b.paid and not allow_paid:
            note(name, v, "paid-gate", "a paid backend needs --allow-paid-voice")
            code = EXIT_PAID
            break
        if b.online and not scanned:
            kinds = scan(text)
            if kinds:
                note(
                    name,
                    v,
                    "scan",
                    "the secret and machine-data floor found: " + ", ".join(kinds),
                )
                code = EXIT_FLOOR
                break
            scanned = True
        parts = paragraphs(text) if b.per_paragraph else [text]
        split, voiced = len(parts) > 1, []
        for i, part in enumerate(parts, 1):
            got = voice_part(b, v, part, i if split else None)
            if got is None:
                break
            voiced.append(got)
        else:
            if split:
                works = [work for _, _, work in voiced]
                works.append(Path(tempfile.mkdtemp(prefix=f".voice-{name}-", dir=out)))
                try:
                    wav, words = join_wavs(
                        [(wav, words) for wav, words, _ in voiced],
                        works[-1] / "narration.wav",
                    )
                    rate, duration = wav_info(wav)
                except Exception as e:
                    note(name, v, "failed", str(e) or type(e).__name__)
                    shutil.rmtree(works[-1], ignore_errors=True)
                else:
                    winner = (b, v, wav, words, rate, duration, works)
            else:
                wav, words, work = voiced[0]
                winner = (b, v, wav, words, *wav_info(wav), [work])
        if winner:
            break
        for _, _, work in voiced:
            shutil.rmtree(work, ignore_errors=True)

    if winner:
        b, v, wav, words, rate, duration, works = winner
        os.replace(wav, out / "narration.wav")
        record = {
            "audio": "narration.wav",
            "sample_rate": rate,
            "duration": duration,
            "backend": b.name,
            "voice": v,
            "timing": "measured" if b.timed else "estimated",
            "words": [
                {
                    **w,
                    "start": min(w["start"], duration),
                    "end": min(w["end"], duration),
                }
                for w in words
            ],
        }
        (out / "words.json").write_text(
            json.dumps(record, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
        )
        for work in works:
            shutil.rmtree(work, ignore_errors=True)
        code = 0
    (out / "voice.json").write_text(
        json.dumps(
            {
                "backend": winner[0].name if winner else None,
                "voice": winner[1] if winner else None,
                "model": winner[0].model if winner else None,
                "attempts": attempts,
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )
    return code


def chain_main(a, out):
    instructions = option(a.openai_instructions) or option(
        a.openai_instructions_file.read_text(encoding="utf-8")
        if a.openai_instructions_file
        else ""
    )
    chain = [n.strip() for n in a.backend_chain.split(",") if n.strip()]
    backends = registry(
        a.command,
        a.data_dir,
        a.model_dir,
        a.speed,
        openai={
            "model": option(a.openai_model, OPENAI_MODEL),
            "default_voice": option(a.openai_voice, OPENAI_VOICE),
            "instructions": instructions,
        },
    )
    unknown = [n for n in chain if n not in backends]
    if not chain or unknown:
        sys.stderr.write(
            f"speech: unknown backend {', '.join(unknown) or '(none)'}; choose from "
            f"{', '.join(backends)}\n"
        )
        return 1
    voices = {}
    for spec in a.voice or ():
        name, sep, value = spec.partition(":")
        if not sep or name not in backends or not value:
            sys.stderr.write(
                f"speech: --voice {spec!r} is not BACKEND:VOICE with BACKEND one of "
                f"{', '.join(backends)}\n"
            )
            return 1
        voices[name] = value
    try:
        code = run_chain(
            a.script.read_text(encoding="utf-8"),
            out,
            chain,
            backends,
            voices,
            a.timeout,
            a.allow_paid_voice,
            scan=lambda text: scan_script(
                "\n".join(filter(None, (text, instructions))), a.scan_pattern
            ),
        )
    except (ValueError, OSError) as e:
        sys.stderr.write(f"speech: {e}\n")
        return 1
    voice = json.loads((out / "voice.json").read_text(encoding="utf-8"))
    if code:
        why = {
            EXIT_PAID: "the chain reached a paid backend without --allow-paid-voice; nothing was sent",
            EXIT_FLOOR: "the script failed the secret and machine-data floor; nothing was sent",
            EXIT_NO_AUDIO: "no backend produced audio",
        }[code]
        sys.stderr.write(f"speech: {why}. Attempts are in {out / 'voice.json'}\n")
        return code
    record = json.loads((out / "words.json").read_text(encoding="utf-8"))
    print(
        f"{out / 'narration.wav'}  {record['duration']} s, {len(record['words'])} words, "
        f"{voice['backend']} {voice['voice']}"
    )
    print(out / "words.json")
    print(out / "voice.json")
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument(
        "--script",
        type=Path,
        required=True,
        help="UTF-8 text file holding the words to speak",
    )
    ap.add_argument(
        "--out",
        type=Path,
        help="folder for narration.wav and words.json (default: the script's folder)",
    )
    ap.add_argument(
        "--voice",
        action="append",
        help=f"kokoro voice (default {DEFAULT_VOICE}); with --backend-chain, "
        "BACKEND:VOICE, repeatable",
    )
    ap.add_argument("--speed", type=float, default=1.0)
    ap.add_argument("--data-dir")
    ap.add_argument(
        "--model-dir",
        help="the model_dir option: the folder holding the kokoro-<revision> set",
    )
    ap.add_argument("--backend-chain", help="backends to try in order, comma-separated")
    ap.add_argument(
        "--command",
        default="",
        help="the command backend's template: {script} in, {out} WAV out",
    )
    ap.add_argument(
        "--timeout",
        type=float,
        default=DEFAULT_TIMEOUT_S,
        help="seconds per backend call",
    )
    ap.add_argument(
        "--allow-paid-voice",
        action="store_true",
        help="let the chain call a paid backend",
    )
    ap.add_argument(
        "--openai-model",
        default="",
        help=f"the openai_model option (default {OPENAI_MODEL})",
    )
    ap.add_argument(
        "--openai-voice",
        default="",
        help=f"the openai_voice option (default {OPENAI_VOICE}); --voice openai:NAME wins",
    )
    ap.add_argument(
        "--openai-instructions",
        default="",
        help="the openai_instructions option: tone and pacing, sent only when set",
    )
    ap.add_argument(
        "--openai-instructions-file",
        type=Path,
        help="a UTF-8 file holding the openai_instructions text; --openai-instructions wins",
    )
    ap.add_argument(
        "--scan-pattern",
        action="append",
        default=[],
        help="a regex the floor also refuses (repeatable)",
    )
    a = ap.parse_args(argv)
    out = a.out or a.script.parent
    if a.backend_chain is not None:
        return chain_main(a, out)
    try:
        data = pydeps.data_dir(a.data_dir)
        record = narrate(
            a.script.read_text(encoding="utf-8"),
            out,
            data,
            (a.voice or [DEFAULT_VOICE])[-1],
            a.speed,
            model_dir=a.model_dir,
        )
    except (Missing, pydeps.Broken) as e:
        sys.stderr.write(f"speech: {e}\n")
        return 2
    except (ValueError, OSError, subprocess.CalledProcessError) as e:
        sys.stderr.write(f"speech: {e}\n")
        return 1
    print(
        f"{out / 'narration.wav'}  {record['duration']} s, {len(record['words'])} words"
    )
    print(out / "words.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
