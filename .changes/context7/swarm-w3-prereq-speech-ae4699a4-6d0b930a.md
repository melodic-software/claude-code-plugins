---
bump: patch
---

### Changed

- Marked `context7-api-key` in `prerequisites.json` with `launcher_supplied: true` so it reports `unverified` (rather than `missing`) when `CONTEXT7_API_KEY` is unset in the session environment.
- Synced shared `lib/prerequisites.mjs` to support platform-scoped probes, launcher-supplied `env` rows, and probe path/option expansion.
