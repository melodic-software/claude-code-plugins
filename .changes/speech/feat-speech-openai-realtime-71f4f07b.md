---
bump: minor
---

### Changed

- The openai backend's default model is now `gpt-realtime-2.1-mini`, voiced through one Realtime API WebSocket session per call (`wss://api.openai.com/v1/realtime`), because `gpt-4o-mini-tts`, `tts-1` and `tts-1-hd` shut down on 2027-01-06 and their replacement is not served on `/v1/audio/speech`. The output files and `voice.json` keep their shape. A `tts-1*` or `gpt-4o-mini-tts*` value in `openai_model` still posts `/v1/audio/speech`.
- A Realtime call fails, and counts as a failed attempt so the chain moves on, unless the transcript of its audio holds the script's words exactly: none added, dropped or changed.
- `aiohttp`, already in the hash-locked `requirements.txt` through edge-tts, is now a direct requirement; no package version changed.
- The openai backend's default voice is now `cedar,marin`: `openai_voice` takes a comma-separated list, and the next voice is tried only when one is unavailable (a rejected or retired voice); any other failure sends the script to the next backend. `voice.json` records the voice that spoke.
