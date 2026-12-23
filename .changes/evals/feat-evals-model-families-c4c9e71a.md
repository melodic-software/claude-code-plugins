---
bump: minor
---

### Added

- `model_id.py <family or full ID>` prints the full model ID that the installed Claude Code uses for a family name such as `sonnet`. It makes no model call. The CI guide shows how to fill `--model` and `--judge-model` with it.

### Changed

- The long-task arms name a model family: `opus-medium`, `opus-high` and `fable-medium` with its two variants. The runner looks up the full ID when it starts and refuses to mix two models in one result folder. The two Opus 5.5 arms are gone.
