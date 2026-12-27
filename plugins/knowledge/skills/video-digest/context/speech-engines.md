# Speech engines

The `asr` transcript rung writes a transcript from the audio itself. Read this page before you ask
for that rung, or to install an engine.

## When it runs

- **By default**, only where captions are absent and `watch` has the video on disk.
- **On request**, with `--transcript-strategy asr` on `watch` or `transcript`. Ask for it when names
  and technical terms matter, because automatic captions often miss them. `transcript` then
  downloads the audio track instead of captions.

A failed or rate-limited caption download still stops a `watch`, and a live stream inside its
caption wait is held, per `watch-queue.md`.

## Engines

`extraction/transcript/speech-engines.js` lists the engines, most accurate first. Each interpreter is
probed in turn (the `asr_python` option when set, then `python`, `python3`, `py`), and the first
engine that one can run is used. The run's JSON names the model in `asrModel`.

| Engine | Needs | Gives |
| --- | --- | --- |
| VibeVoice | A CUDA GPU with 24 GB | Speaker labels, and it accepts a term list |
| faster-whisper | Any machine; a GPU makes it faster | Text and word times |

VibeVoice is slower than faster-whisper: a 29-minute interview took about 7 minutes on an RTX 5090.
Audio over an hour is split, and speaker numbers start afresh in each part.

## Term lists

`--speech-terms <file>` names a file with one expected term per line: people, products, jargon. Always
pass one to VibeVoice. Without it, VibeVoice spelled jargon better than YouTube's captions but people's
names worse. A video's title and description made no difference as hints. A good source is a first
`transcript` run on the captions: list the names that it spells plausibly, then run again with `asr`.

Only VibeVoice receives the list. We withhold it from Whisper, which wrote listed names over speech that never
contained them. Keep the list to terms that the video plausibly mentions, and check a surprising name
against the audio.

## Install

Run these yourself; the skill never does. Replace `<dir>`, then set the `asr_python` option to the
environment's interpreter (`<dir>/bin/python`, or `<dir>\Scripts\python.exe` on Windows). <!-- portability-ok: Windows path, not a shell regex -->
The first run of either engine downloads its model, about 17 GB for VibeVoice.

VibeVoice:

```bash
uv venv <dir> --python 3.13  # prereq-ok: user-run recipe; the skill never runs uv
uv pip install --python <dir> "transformers[torch]>=5.3"  # prereq-ok: user-run recipe; the skill never runs uv
```

faster-whisper:

```bash
uv venv <dir> --python 3.13  # prereq-ok: user-run recipe; the skill never runs uv
uv pip install --python <dir> faster-whisper nvidia-cublas-cu12 nvidia-cudnn-cu12 "av<19"  # prereq-ok: user-run recipe; the skill never runs uv
```

The `nvidia-*` wheels supply the CUDA libraries for GPU runs; skip them for CPU-only. On Windows the
runner script adds each `site-packages/nvidia/*/bin` directory as a DLL directory, so no PATH edit is
needed. The recipe pins `av` for faster-whisper's audio decoding; the live state is
[SYSTRAN/faster-whisper#1589](https://github.com/SYSTRAN/faster-whisper/issues/1589) and its fix,
[SYSTRAN/faster-whisper#1495](https://github.com/SYSTRAN/faster-whisper/pull/1495), merged but in
no release as of 2026-10-20. Recheck when a faster-whisper release ships that includes #1495, then
drop the pin.
