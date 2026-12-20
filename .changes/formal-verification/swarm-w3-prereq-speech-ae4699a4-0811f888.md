---
bump: patch
---

### Changed

- Updated `tla2tools` in `prerequisites.json` and added `scripts/toolchain.mjs check-jar` so the probe checks the jar installed in the plugin data directory or named by `model_checker_jar`.
- Synced shared `lib/prerequisites.mjs` to support platform-scoped probes, launcher-supplied `env` rows, and probe path/option expansion.
