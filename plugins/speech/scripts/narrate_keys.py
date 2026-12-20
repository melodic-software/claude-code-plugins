"""Paid voice backends, argv-only key_wrapper execution, and --check-key probe for narrate.py."""

from __future__ import annotations

import json
import subprocess
import sys
import wave
from collections.abc import Callable, Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import key_wrapper
import openai_voice
from voice_errors import CallTimeout, Unavailable

_PcmFn = Callable[[str, Any, float], bytes]

SAMPLE_RATE = 24000
RETRY_DELAYS_S = (1, 2, 4)
OPENAI_MODEL, OPENAI_VOICE = "gpt-realtime-2.1-mini", "cedar,marin"
ERROR_CHARS = 300
KEY_VARS: dict[str, str] = {
    "openai": "OPENAI_API_KEY",
    "elevenlabs": "ELEVENLABS_API_KEY",
}


@dataclass(frozen=True)
class Backend:
    name: str
    voice: Callable[..., Any]
    default_voice: str = ""
    online: bool = True
    paid: bool = False
    timed: bool = False
    per_paragraph: bool = False
    retry_delays_s: tuple[int, ...] = RETRY_DELAYS_S
    model: str | None = None


@dataclass(frozen=True)
class WrappedCall:
    """Parameters for running one paid backend inside a wrapped child process."""

    backend_name: str
    extra_args: Sequence[str]
    wrapper: str
    env: Mapping[str, str]
    timeout: float


def estimate_words(text: str, duration: float) -> list[dict[str, Any]]:
    tokens = text.split()
    total = sum(len(t) + 1 for t in tokens) or 1
    words: list[dict[str, Any]] = []
    at = 0
    for token in tokens:
        start = at
        at += len(token) + 1
        words.append(
            {
                "word": token,
                "start": round(duration * start / total, 3),
                "end": round(duration * at / total, 3),
            }
        )
    return words


def wav_info(path: Path | str) -> tuple[int, float]:
    with wave.open(str(path), "rb") as w:
        frames, rate = w.getnframes(), w.getframerate()
    if not frames:
        raise RuntimeError("the voice wrote an empty WAV")
    return rate, round(frames / rate, 3)


def write_pcm_wav(path: Path, pcm: bytes, rate: int = SAMPLE_RATE) -> Path:
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm)
    return path


def _wrapped_failure(
    out_dir: Path,
    backend_name: str,
    env_var: str,
    result: subprocess.CompletedProcess[str],
) -> Exception:
    voice_file = out_dir / "voice.json"
    if voice_file.is_file():
        voice_doc: dict[str, Any] = json.loads(voice_file.read_text(encoding="utf-8"))
        attempts: list[dict[str, Any]] = voice_doc.get("attempts") or []
        if attempts:
            last = attempts[-1]
            msg = str(last.get("error") or f"{backend_name} failed")
            status = last.get("status")
            if status == "timeout":
                return CallTimeout(msg)
            if status == "unavailable":
                return Unavailable(msg)
            return RuntimeError(msg)
    tail = (result.stderr or "").strip()[-ERROR_CHARS:]
    suffix = f": {tail}" if tail else ""
    return Unavailable(
        f"key_wrapper could not supply {env_var} (exit {result.returncode}){suffix}"
    )


def run_wrapped_backend(
    call: WrappedCall, script: str, out_dir: Path
) -> tuple[Path, list[dict[str, Any]]]:
    """Run a single paid backend inside a child narrate.py process under key_wrapper (argv-only, no shell)."""
    env_var = KEY_VARS[call.backend_name]
    src = out_dir / "script.txt"
    src.write_text(script, encoding="utf-8")
    narrate_script = Path(__file__).with_name("narrate.py").resolve()
    child_argv = [
        sys.executable,
        "-S",
        str(narrate_script),
        "--script",
        str(src),
        "--out",
        str(out_dir),
        "--backend-chain",
        call.backend_name,
        "--allow-paid-voice",
        "--timeout",
        str(call.timeout),
        *call.extra_args,
    ]
    try:
        result = key_wrapper.run_wrapped(
            call.wrapper,
            env_var,
            child_argv,
            key_wrapper.ProbeEnv(env=call.env),
            timeout=call.timeout,
        )
    except (key_wrapper.InvalidWrapperError, FileNotFoundError) as exc:
        raise Unavailable(str(exc)) from None
    except subprocess.TimeoutExpired:
        raise CallTimeout(f"{call.backend_name} passed {call.timeout:g} s") from None
    except OSError as exc:
        raise Unavailable(f"key_wrapper could not be started ({exc})") from None
    if result is None:
        raise Unavailable(f"{env_var} is not set")
    words_file = out_dir / "words.json"
    wav_file = out_dir / "narration.wav"
    if result.returncode == 0 and wav_file.is_file() and words_file.is_file():
        record: dict[str, Any] = json.loads(words_file.read_text(encoding="utf-8"))
        words: list[dict[str, Any]] = record["words"]
        return wav_file, words
    raise _wrapped_failure(out_dir, call.backend_name, env_var, result)


def _ignore_output(*_args: object) -> None:
    return None


def openai_backend(
    env: Mapping[str, str],
    model: str = OPENAI_MODEL,
    default_voice: str = OPENAI_VOICE,
    instructions: str = "",
    wrapper: str = "",
) -> Backend:
    def voice(
        script: str, out_dir: Path, name: str, timeout: float
    ) -> tuple[Path, list[dict[str, Any]]]:
        key = env.get("OPENAI_API_KEY", "").strip()
        if not key:
            if (
                key_wrapper.normalize_option(wrapper)
                and env.get(key_wrapper.CHILD_VAR) != "1"
            ):
                extra = ["--voice", f"openai:{name}", "--openai-model", model]
                if instructions:
                    inst_file = out_dir / "openai-instructions.txt"
                    inst_file.write_text(instructions, encoding="utf-8")
                    extra += ["--openai-instructions-file", str(inst_file)]
                return run_wrapped_backend(
                    WrappedCall("openai", extra, wrapper, env, timeout),
                    script,
                    out_dir,
                )
            raise Unavailable("OPENAI_API_KEY is not set")
        ov: Any = openai_voice
        send: _PcmFn = (
            ov.speech_pcm if model.startswith(ov.SPEECH_MODELS) else ov.realtime_pcm
        )
        pcm = send(
            key,
            ov.VoiceRequest(
                model=model, script=script, voice=name, instructions=instructions
            ),
            timeout,
        )
        if not pcm or len(pcm) % 2:
            raise RuntimeError(f"{ov.OPENAI_HOST} returned no 16-bit PCM audio")
        wav = write_pcm_wav(out_dir / "narration.wav", pcm)
        return wav, estimate_words(script, wav_info(wav)[1])

    delays = () if env.get(key_wrapper.CHILD_VAR) == "1" else RETRY_DELAYS_S
    return Backend(
        "openai",
        voice,
        default_voice,
        paid=True,
        retry_delays_s=delays,
        model=model,
    )


def elevenlabs_backend(
    env: Mapping[str, str], data_flag: str | None, wrapper: str = ""
) -> Backend:
    import elevenlabs as _elevenlabs

    el: Any = _elevenlabs

    def voice(
        script: str, out_dir: Path, name: str, timeout: float
    ) -> tuple[Path, list[dict[str, Any]]]:
        if (
            not env.get(el.KEY_VAR, "").strip()
            and key_wrapper.normalize_option(wrapper)
            and env.get(key_wrapper.CHILD_VAR) != "1"
        ):
            extra = ["--voice", f"elevenlabs:{name}"]
            if data_flag:
                extra += ["--data-dir", str(data_flag)]
            return run_wrapped_backend(
                WrappedCall("elevenlabs", extra, wrapper, env, timeout),
                script,
                out_dir,
            )
        try:
            record: dict[str, Any] | None = el.narrate(
                script,
                out_dir,
                el.NarrateOptions(
                    voice=name,
                    proceed=True,
                    env=env,
                    say=_ignore_output,
                    cache=el.cache_dir(data_flag),
                    timeout=timeout,
                ),
            )
        except el.TimedOut as exc:
            raise CallTimeout(str(exc)) from None
        except (el.Missing, el.Blocked, el.Failed, ValueError) as exc:
            raise Unavailable(str(exc)) from None
        if record is None:
            raise RuntimeError("elevenlabs returned no narration record")
        words: list[dict[str, Any]] = record["words"]
        return out_dir / "narration.wav", words

    delays = () if env.get(key_wrapper.CHILD_VAR) == "1" else RETRY_DELAYS_S
    return Backend(
        "elevenlabs",
        voice,
        str(el.DEFAULT_VOICE),
        paid=True,
        timed=True,
        retry_delays_s=delays,
    )


def check_key_mode(backend_name: str, wrapper_raw: str) -> int:
    """Non-printing key probe for openai or elevenlabs: prints 'present' (0) or 'missing' (2)."""
    env_var = KEY_VARS[backend_name]
    narrate_script = Path(__file__).with_name("narrate.py").resolve()
    try:
        present, detail = key_wrapper.check_key(
            env_var,
            wrapper_raw,
            [sys.executable, str(narrate_script), "--check-key", backend_name],
        )
    except (key_wrapper.InvalidWrapperError, FileNotFoundError) as exc:
        sys.stderr.write(f"speech: {exc}\n")
        print("missing")
        return 2
    if detail:
        sys.stderr.write(f"speech: {detail}\n")
    print("present" if present else "missing")
    return 0 if present else 2
