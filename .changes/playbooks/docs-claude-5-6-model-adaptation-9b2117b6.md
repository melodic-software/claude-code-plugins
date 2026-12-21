---
bump: minor
---

### Added

- Add pointer-only Claude Opus 5.6 (`reference/model-adaptation/opus-5-6.md`) and Claude Sonnet 5.6 (`reference/model-adaptation/sonnet-5-6.md`) model-adaptation chapters while keeping `opus-5-5.md` and `sonnet-5-5.md` intact for automatic model fallback.
- Add runnable native `fable-5` routing and `5.6 -> 5.5` fallback eval cases with deterministic chapter-read graders under `evals/{route-opus-5-6-session-at-arm-time,route-sonnet-5-6-session-at-arm-time,fallback-opus-5-6-to-opus-5-5-rereads-chapter,fallback-sonnet-5-6-to-sonnet-5-5-rereads-chapter}/`.

### Changed

- Promote Opus 5.6 and Sonnet 5.6 to current chapters (moving Opus 5.5 and Sonnet 5.5 to fallback-only) in `skills/fable-5/SKILL.md` and tighten the skill description below the 300-character ceiling.
