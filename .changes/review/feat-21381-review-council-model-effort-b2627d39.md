---
bump: patch
---

### Changed

- `/review:council` selects Claude member default effort per model via `effort_default_by_model` in `adapters/claude.yaml` (`opus` -> `medium`, `sonnet` -> `high`, preserving `effort_default: high` fallback for unmapped models).
