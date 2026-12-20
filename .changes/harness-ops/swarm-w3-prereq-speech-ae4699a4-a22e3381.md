---
bump: patch
---

### Changed

- Scoped `noto-sans-symbols-2` in `prerequisites.json` to `platforms: ["linux"]` so it reports `unverified` with its degrade text on macOS and Windows instead of failing as `missing` where `fc-list` does not exist.
- Synced shared `lib/prerequisites.mjs` to support platform-scoped probes, launcher-supplied `env` rows, and probe path/option expansion.
