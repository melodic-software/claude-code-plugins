---
bump: patch
---
### Changed

- Default `loadConfig()` `home` parameter in `scripts/lib/config.mjs` to `undefined` so `resolve()` honors `automation.json#conventions.home` (e.g. `config/external-agents.yaml`) with fallback to `docs/conventions/`.
