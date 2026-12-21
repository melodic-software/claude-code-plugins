#!/usr/bin/env python3
"""Text to speech: a script in, narration.wav and words.json out, from kokoro or from a chain of voice backends.

usage: pydeps.py run --data-dir DIR -- narrate.py --data-dir DIR [--model-dir DIR] --script FILE [--out DIR]
       [--voice NAME] [--speed X]
       pydeps.py run --data-dir DIR -- narrate.py ... --backend-chain NAME[,NAME...] [--voice BACKEND:VOICE]...
       [--command TEMPLATE] [--timeout S] [--allow-paid-voice] [--scan-pattern REGEX]...
       [--openai-model M] [--openai-voice V] [--openai-instructions TEXT | --openai-instructions-file FILE]
       [--key-wrapper WRAPPER]
       python3 narrate.py --check-key openai|elevenlabs [--key-wrapper WRAPPER]

Every whitespace-separated token of the script is a word in words.json, with a start and end in seconds.

Without --backend-chain the kokoro backend runs alone, as it always has. Its timings come from the model itself: the
Kokoro-82M export in kokoro-assets.json reports how many frames each input token lasts, and a word spans its own
tokens. espeak-ng, installed by the user, turns each word into the phonemes Kokoro reads; the plugin never ships it.
exit codes: 0 written; 2 a prerequisite is missing (espeak-ng, the model files, the Python packages), named with
its remedy; 1 any other failure.

With --backend-chain the backends are tried in order and one of them voices the whole script, so a video never mixes
voices. A failed call (a non-zero exit, a network error) is retried after 1, 2 and 4 seconds,
then the whole script goes to the next backend. A call that passes its hard timeout (--timeout), or a backend that cannot run at all (a
missing package, model or key), goes to the next backend at once. A backend's voice may be a comma-separated list
(cedar,marin): when a voice is unavailable (rejected, as a retired voice is), the next voice is tried; any other
failure sends the script to the next backend. voice.json records {backend, voice, model, attempts[]};
backend and voice are null when nothing was voiced, model is null for a backend that names none.
  kokoro      local; the backend above, with --speed, --data-dir and --model-dir
  openai      online, paid; OPENAI_API_KEY (or key_wrapper); --openai-model (default gpt-realtime-2.1-mini),
              --openai-voice (default cedar,marin) and --openai-instructions (tone and pacing; unset sends none);
              word times estimated (words.json timing="estimated"; kokoro and elevenlabs give measured timings).
              A tts-1* or gpt-4o-mini-tts* model posts /v1/audio/speech; any other model opens one Realtime WebSocket
              session (aiohttp), and the call fails unless the transcript of its audio holds the script's words exactly
  elevenlabs  online, paid; ELEVENLABS_API_KEY (or key_wrapper); measured per-character word timings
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
import importlib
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
import wave
from collections.abc import Callable, Mapping
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Any

import assets
import pydeps
from narrate_keys import (
    ERROR_CHARS,
    KEY_VARS,
    OPENAI_MODEL,
    OPENAI_VOICE,
    SAMPLE_RATE,
    Backend,
    check_key_mode,
    elevenlabs_backend,
    estimate_words,
    openai_backend,
    wav_info,
)
from narrate_keys import RETRY_DELAYS_S as RETRY_DELAYS_S
from narrate_keys import WrappedCall as WrappedCall
from narrate_keys import run_wrapped_backend as run_wrapped_backend
from narrate_keys import write_pcm_wav as write_pcm_wav
from voice_errors import CallTimeout, Unavailable

MODEL = "onnx/model.onnx"
MAX_TOKENS = 500
DEFAULT_VOICE = "af_heart"
LANGS = {"a": "en-us", "b": "en-gb"}
SENTENCE_END = set(".!?…")
SPACE = " "


class MissingError(Exception):
    """A prerequisite is absent: exit 2 with the remedy."""


Missing = MissingError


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
            r = subprocess.run(  # noqa: S603  # invokes resolved espeak-ng binary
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
        matched = re.fullmatch(r"(\W*)(.*?)(\W*)", token)
        lead, body, trail = matched.groups() if matched else ("", token, "")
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
            if batch and cost([*batch, w]) > limit:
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
    np = importlib.import_module("numpy")

    frames = np.concatenate([[0.0], np.cumsum(np.asarray(durations, dtype=np.float64))])
    return np.round(frames * (samples / frames[-1])).astype(np.int64)


def synthesize(batches, session, style_rows, speed, space_id):
    np = importlib.import_module("numpy")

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
        for w, start in zip(batch, starts, strict=True):
            a, b = w["span"]
            spans.append(
                (offset + int(edges[start + a + 1]), offset + int(edges[start + b + 1]))
            )
        audio.append(waveform)
        offset += len(waveform)
    return (np.concatenate(audio) if audio else np.zeros(0, dtype=np.float32)), spans


def write_wav(path, audio):
    np = importlib.import_module("numpy")

    pcm = (np.clip(audio, -1.0, 1.0) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes(pcm.tobytes())


@dataclass(frozen=True)
class KokoroOptions:
    voice: str = DEFAULT_VOICE
    speed: float = 1.0
    phonemize: Callable[..., Any] | None = None
    model_dir: str | Path | None = None


def narrate(
    text: str, out: str | Path, data: str | Path, options: KokoroOptions | None = None
) -> dict[str, Any]:
    out = Path(out)
    opts = options or KokoroOptions()
    voice, speed, phonemize, model_dir = (
        opts.voice,
        opts.speed,
        opts.phonemize,
        opts.model_dir,
    )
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
        np = importlib.import_module("numpy")
        rt = importlib.import_module("onnxruntime")
    except ImportError as e:
        raise Missing(
            f"the Python packages do not import ({e}); run the repair line that "
            f'python3 "{Path(__file__).with_name("check.py")}" prints, or set '
            "install_python_deps_enabled to true and start a new session."
        ) from e
    root = assets.assets_dir(data, m, model_dir)
    assets.mark_used(root)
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
            for w, (a, b) in zip(words, spans, strict=True)
        ],
    }
    (out / "words.json").write_text(
        json.dumps(record, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    return record


DEFAULT_TIMEOUT_S = 120.0
TIMEOUT_GRACE_S = 1.0
FLOOR_VAR = "SPEECH_EGRESS_FLOOR"
EXIT_PAID, EXIT_FLOOR, EXIT_NO_AUDIO = 3, 4, 5


def option(value, default=""):
    """A plugin option handed over as '${user_config.<key>}': blank, or still unsubstituted, counts as unset."""
    value = (value or "").strip()
    return default if not value or value.startswith("${") else value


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
        p = subprocess.Popen(  # noqa: S603  # user-configured command backend split via shlex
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
                KokoroOptions(voice=name, speed=speed, model_dir=model_dir),
            )
        except (Missing, pydeps.Broken, ValueError) as e:
            raise Unavailable(str(e)) from None
        return out_dir / "narration.wav", record["words"]

    return Backend("kokoro", voice, DEFAULT_VOICE, online=False, timed=True)


@dataclass(frozen=True)
class RegistryOptions:
    command: str = ""
    data_flag: str | None = None
    model_dir: str | None = None
    speed: float = 1.0
    env: Mapping[str, str] | None = None
    openai: dict[str, Any] | None = None
    wrapper: str = ""


def registry(options: RegistryOptions | None = None) -> dict[str, Any]:
    opts = options or RegistryOptions()
    env = os.environ if opts.env is None else opts.env
    openai_cfg: dict[str, Any] = dict(opts.openai or {})
    if opts.wrapper and "wrapper" not in openai_cfg:
        openai_cfg["wrapper"] = opts.wrapper
    found = (
        kokoro_backend(opts.data_flag, opts.model_dir, opts.speed),
        openai_backend(env, **openai_cfg),
        elevenlabs_backend(env, opts.data_flag, wrapper=opts.wrapper),
        command_backend(opts.command),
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


@dataclass(frozen=True)
class ChainOptions:
    voices: dict[str, Any] | None = None
    timeout: float = DEFAULT_TIMEOUT_S
    allow_paid: bool = False
    env: Mapping[str, str] | None = None
    sleep: Callable[..., Any] = time.sleep
    scan: Callable[..., Any] | None = None


def _voice_once(
    b: Any,
    v: str,
    text: str,
    tokens: list[str],
    ctx: tuple[Path, float, Callable[..., Any], Callable[..., Any]],
) -> tuple[Path, list[dict[str, Any]], int, float, Path] | None:
    out, timeout, sleep, note = ctx
    for delay in (0, *b.retry_delays_s):
        if delay:
            sleep(delay)
        work = Path(tempfile.mkdtemp(prefix=f".voice-{b.name}-", dir=out))
        began = time.monotonic()
        try:
            wav, words = bounded(lambda w=work: b.voice(text, w, v, timeout), timeout)
            if [w["word"] for w in words] != tokens:
                raise RuntimeError(
                    "the word timings do not cover every word of the script"
                )
            rate, duration = wav_info(wav)
        except (Unavailable, CallTimeout) as e:
            note(
                (b.name, v),
                "unavailable" if isinstance(e, Unavailable) else "timeout",
                e,
                time.monotonic() - began,
            )
            shutil.rmtree(work, ignore_errors=True)
            return None
        except Exception as e:
            note(
                (b.name, v),
                "failed",
                str(e) or type(e).__name__,
                time.monotonic() - began,
            )
        else:
            note((b.name, v), "ok", "", time.monotonic() - began)
            return wav, words, rate, duration, work
        shutil.rmtree(work, ignore_errors=True)
    return None


def _select_backend_winner(
    text: str,
    tokens: list[str],
    tries: list[tuple[str, str]],
    backends: Any,
    ctx: dict[str, Any],
) -> tuple[Any, int]:
    spent: set[str] = set()
    scanned = False
    code = EXIT_NO_AUDIO
    note = ctx["note"]
    attempts = ctx["attempts"]
    for name, v in tries:
        if name in spent:
            continue
        b = backends[name]
        if b.online and ctx["local_only"]:
            note((name, v), "forbidden", f"{FLOOR_VAR} allows no online backend")
            continue
        if b.paid and not ctx["allow_paid"]:
            note((name, v), "paid-gate", "a paid backend needs --allow-paid-voice")
            return None, EXIT_PAID
        if b.online and not scanned:
            kinds = ctx["scan"](text)
            if kinds:
                note(
                    (name, v),
                    "scan",
                    "the secret and machine-data floor found: " + ", ".join(kinds),
                )
                return None, EXIT_FLOOR
            scanned = True
        got = _voice_once(b, v, text, tokens, ctx["voice_ctx"])
        if got is not None:
            wav, words, rate, duration, work = got
            return (b, v, wav, words, rate, duration, [work]), 0
        if attempts and attempts[-1]["status"] != "unavailable":
            spent.add(name)
    return None, code


def run_chain(text: str, out: Path, chain: Any, backends: Any, **kwargs: Any) -> int:
    base = kwargs.pop("options", None)
    opts = replace(base, **kwargs) if base is not None else ChainOptions(**kwargs)
    env = os.environ if opts.env is None else opts.env
    voices, scan = opts.voices or {}, opts.scan or scan_script
    timeout, allow_paid, sleep = opts.timeout, opts.allow_paid, opts.sleep
    tokens = text.split()
    if not tokens:
        raise ValueError("the script has no words")
    local_only = env.get(FLOOR_VAR, "").strip().lower() not in ("", "any")
    out.mkdir(parents=True, exist_ok=True)
    attempts: list[dict[str, Any]] = []

    def note(
        target: tuple[str, str], status: str, error: object = "", seconds: float = 0.0
    ) -> None:
        name, voice = target
        attempts.append(
            {
                "backend": name,
                "voice": voice,
                "status": status,
                "seconds": round(seconds, 3),
                **({"error": str(error)[:ERROR_CHARS]} if error else {}),
            }
        )

    def voice_list(name: str) -> list[str]:
        spec = voices.get(name, backends[name].default_voice)
        return [v.strip() for v in spec.split(",") if v.strip()] or [spec]

    tries = [(name, v) for name in chain for v in voice_list(name)]
    winner, code = _select_backend_winner(
        text,
        tokens,
        tries,
        backends,
        {
            "local_only": local_only,
            "allow_paid": allow_paid,
            "scan": scan,
            "note": note,
            "attempts": attempts,
            "voice_ctx": (out, timeout, sleep, note),
        },
    )

    if winner:
        b, v, wav, words, rate, duration, works = winner
        Path(wav).replace(out / "narration.wav")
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
        RegistryOptions(
            command=a.command,
            data_flag=a.data_dir,
            model_dir=a.model_dir,
            speed=a.speed,
            openai={
                "model": option(a.openai_model, OPENAI_MODEL),
                "default_voice": option(a.openai_voice, OPENAI_VOICE),
                "instructions": instructions,
            },
            wrapper=a.key_wrapper,
        )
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
            options=ChainOptions(
                voices=voices,
                timeout=a.timeout,
                allow_paid=a.allow_paid_voice,
                scan=lambda text: scan_script(
                    "\n".join(filter(None, (text, instructions))), a.scan_pattern
                ),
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
    ap.add_argument(
        "--key-wrapper",
        default="",
        help="the key_wrapper option: bare executable or JSON argv array (no shell)",
    )
    ap.add_argument(
        "--check-key",
        choices=tuple(KEY_VARS),
        help="report whether the named paid backend's API key resolves without printing its value",
    )
    a = ap.parse_args(argv)
    if a.check_key:
        return check_key_mode(a.check_key, a.key_wrapper)
    if not a.script:
        ap.error("the following arguments are required: --script")
    out = a.out or a.script.parent
    if a.backend_chain is not None:
        return chain_main(a, out)
    try:
        data = pydeps.data_dir(a.data_dir)
        record = narrate(
            a.script.read_text(encoding="utf-8"),
            out,
            data,
            KokoroOptions(
                voice=(a.voice or [DEFAULT_VOICE])[-1],
                speed=a.speed,
                model_dir=a.model_dir,
            ),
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
