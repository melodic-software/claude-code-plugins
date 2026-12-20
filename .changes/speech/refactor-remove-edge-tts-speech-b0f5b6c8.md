---
bump: minor
---

### Removed

- Remove the `edge-tts` voice backend from `scripts/narrate.py`, `edge-tts` (and its transitive dependencies including `tabulate`) from `requirements.in`/`requirements.txt`, and the optional `ffmpeg` entry from `prerequisites.json`. `kokoro` remains the default offline backend, with `openai`, `elevenlabs`, and `command` intact in `--backend-chain`.
