"""Transcribe a media file with VibeVoice-ASR for the video-digest ASR rung.

Prints one JSON object to stdout:

    {"model": ..., "language": null, "segments": [
        {"start": s, "end": s, "text": ..., "speaker": n}
    ]}

`speaker` is a zero-based number, absent when the model names none. Audio longer
than one window is split, and speaker numbers never repeat across windows, because
the model cannot tell whether two windows share a voice. Transformers would otherwise
load `kernels` code from the hub that fails on this model, so that is turned off.

Contract: this script NEVER installs a package. `--probe` prints the Transformers
version when the engine can run here. A machine that cannot run it exits 3 with the
reason on stderr, and the caller records the capability as absent.
"""

import argparse
import importlib
import json
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Sequence
from typing import Any, NamedTuple, TypedDict, cast

MODEL = "microsoft/VibeVoice-ASR-HF"
MODEL_REVISION = "f22241c2062b3b25272bf117397e03d73381037a"
EXIT_UNAVAILABLE = 3
HUB_KERNELS_OFF = {"USE_HUB_KERNELS": "NO"}

MIN_GPU_BYTES = 24_000_000_000
MODEL_SINGLE_PASS_LIMIT_SECONDS = 60 * 60
QUIET_SPLIT_SEARCH_SECONDS = 30
QUIET_SPLIT_FRAME_SECONDS = 0.2
RUNAWAY_TOKENS_PER_SECOND = 12
MIN_NEW_TOKENS = 512

SOUND_EVENT = re.compile(r"\[[^\]]*\]")


class EngineUnavailableError(Exception):
    pass


class Runtime(NamedTuple):
    torch: Any
    processor_class: Any
    model_class: Any
    version: str


class TimedText(TypedDict):
    start: float
    end: float
    text: str


class Segment(TimedText, total=False):
    speaker: int


class Transcript(TypedDict):
    model: str
    language: str | None
    segments: list[Segment]


def load_runtime() -> Runtime:
    os.environ.update(HUB_KERNELS_OFF)
    try:
        torch: Any = importlib.import_module("torch")
        transformers: Any = importlib.import_module("transformers")
        processor_class = transformers.AutoProcessor
        model_class = transformers.VibeVoiceAsrForConditionalGeneration
    except (ImportError, AttributeError) as exc:
        raise EngineUnavailableError(f"VibeVoice-ASR not importable: {exc}") from exc
    if not torch.cuda.is_available():
        raise EngineUnavailableError(
            "VibeVoice-ASR needs a CUDA GPU, and none is available"
        )
    gpu_bytes = int(torch.cuda.get_device_properties(0).total_memory)
    if gpu_bytes < MIN_GPU_BYTES:
        raise EngineUnavailableError(
            f"VibeVoice-ASR needs a GPU with {MIN_GPU_BYTES / 1e9:.0f} GB, "
            f"and this one has {gpu_bytes / 1e9:.0f} GB"
        )
    if shutil.which("ffmpeg") is None:
        raise EngineUnavailableError(
            "VibeVoice-ASR decodes audio with ffmpeg, and it is not on PATH"
        )
    return Runtime(torch, processor_class, model_class, str(transformers.__version__))


def decode_audio(media: str, sampling_rate: int) -> Any:
    numpy: Any = importlib.import_module("numpy")
    decoded = subprocess.run(  # noqa: S603  # false-positive: fixed ffmpeg argv, no shell
        [
            *("ffmpeg", "-nostdin", "-v", "error", "-i", media, "-vn"),
            *("-ac", "1", "-ar", str(sampling_rate), "-f", "f32le", "-"),
        ],
        capture_output=True,
        check=False,
    )
    if decoded.returncode != 0:
        raise RuntimeError(
            f"ffmpeg could not decode the audio: {decoded.stderr.decode(errors='replace').strip()}"
        )
    return numpy.frombuffer(decoded.stdout, dtype=numpy.float32)


def split_windows(
    audio: Sequence[float], sampling_rate: int, window_seconds: float
) -> list[tuple[int, int]]:
    """Return (first sample, last sample) pairs that cover the audio in order."""
    window = int(window_seconds * sampling_rate)
    search = min(int(QUIET_SPLIT_SEARCH_SECONDS * sampling_rate), window // 2)
    frame = max(1, int(QUIET_SPLIT_FRAME_SECONDS * sampling_rate))
    windows: list[tuple[int, int]] = []
    start = 0
    while len(audio) - start > window:
        limit = start + window
        frames = range(limit - search, limit - frame + 1, frame)
        quietest = min(frames, key=lambda at: sum(map(abs, audio[at : at + frame])))
        end = quietest + frame // 2
        windows.append((start, end))
        start = end
    windows.append((start, len(audio)))
    return windows


def to_segments(
    parsed: list[dict[str, Any]], offset_seconds: float, first_speaker: int
) -> tuple[list[Segment], int]:
    """Map one window's output to the contract; return it with the next free speaker."""
    segments: list[Segment] = []
    next_speaker = first_speaker
    for item in parsed:
        text = str(item.get("Content", "")).strip()
        speaker = item.get("Speaker")
        if not text or (speaker is None and SOUND_EVENT.fullmatch(text)):
            continue
        segment: Segment = {
            "start": float(item["Start"]) + offset_seconds,
            "end": float(item["End"]) + offset_seconds,
            "text": text,
        }
        if speaker is not None:
            number = first_speaker + int(speaker)
            segment["speaker"] = number
            next_speaker = max(next_speaker, number + 1)
        segments.append(segment)
    return segments, next_speaker


def transcribe(media: str, terms: str, window_seconds: float) -> Transcript:
    runtime = load_runtime()
    torch = runtime.torch
    processor = runtime.processor_class.from_pretrained(MODEL, revision=MODEL_REVISION)
    sampling_rate = int(processor.feature_extractor.sampling_rate)
    audio = decode_audio(media, sampling_rate)
    if len(audio) == 0:
        raise RuntimeError("the media file has no audio")
    model = runtime.model_class.from_pretrained(
        MODEL, revision=MODEL_REVISION, device_map="cuda:0", dtype=torch.bfloat16
    )

    segments: list[Segment] = []
    next_speaker = 0
    windows = split_windows(audio, sampling_rate, window_seconds)
    for number, (start, end) in enumerate(windows, 1):
        seconds = (end - start) / sampling_rate
        print(
            f"window {number}/{len(windows)}: {seconds:.0f}s of audio", file=sys.stderr
        )
        inputs = processor.apply_transcription_request(
            audio=audio[start:end], prompt=terms or None
        ).to(model.device, model.dtype)
        token_limit = max(MIN_NEW_TOKENS, int(seconds * RUNAWAY_TOKENS_PER_SECOND))
        with torch.inference_mode():
            output = model.generate(
                **inputs, max_new_tokens=token_limit, do_sample=False
            )
        generated = output[:, inputs["input_ids"].shape[1] :]
        if generated.shape[1] >= token_limit:
            raise RuntimeError(
                f"window {number} hit the {token_limit}-token limit, so its text is incomplete"
            )
        parsed: Any = processor.decode(generated, return_format="parsed")[0]
        if not isinstance(parsed, list):
            raise RuntimeError(
                f"window {number} gave output that is not a segment list"
            )
        found, next_speaker = to_segments(
            cast("list[dict[str, Any]]", parsed), start / sampling_rate, next_speaker
        )
        segments.extend(found)
    return {"model": MODEL, "language": None, "segments": segments}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--media")
    action.add_argument("--probe", action="store_true")
    parser.add_argument("--terms", default="", help="comma-separated names to expect")
    parser.add_argument(
        "--window-seconds", type=float, default=MODEL_SINGLE_PASS_LIMIT_SECONDS
    )
    args = parser.parse_args()
    if not 0 < args.window_seconds <= MODEL_SINGLE_PASS_LIMIT_SECONDS:
        parser.error(
            f"--window-seconds must be above 0 and at most {MODEL_SINGLE_PASS_LIMIT_SECONDS}"
        )

    try:
        if args.probe:
            print(load_runtime().version)
            return 0
        result = transcribe(args.media, args.terms, args.window_seconds)
    except EngineUnavailableError as exc:
        print(exc, file=sys.stderr)
        return EXIT_UNAVAILABLE
    json.dump(result, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main())
