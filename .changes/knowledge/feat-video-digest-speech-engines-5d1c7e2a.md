---
bump: minor
---

### Added

- `video-digest`: VibeVoice as a speech engine for the `asr` transcript strategy, used ahead of faster-whisper on a machine with a 24 GB CUDA GPU. Its transcripts name each speaker.
- `video-digest`: `transcript <url> --transcript-strategy asr` downloads only the audio track and transcribes it, where the action was captions-only before.
- `video-digest`: `--speech-terms <file>` gives VibeVoice the names and jargon to expect.

### Changed

- `video-digest`: transcript output names the speech model in `asrModel`, and reports `audioDownloaded` beside `videoDownloaded`.
