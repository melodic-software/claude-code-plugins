---
bump: minor
---

### Added

- `openai_model` (default `gpt-4o-mini-tts`), `openai_voice` (default `marin`) and `openai_instructions` (unset) options set the openai backend's model, voice and tone or pacing instructions, handed to `narrate.py` as `--openai-model`, `--openai-voice` and `--openai-instructions`. With none set the request body is unchanged, and `--voice openai:NAME` still wins over the voice option.
- `voice.json` records the `model` that voiced the run (null for a backend that names none).
