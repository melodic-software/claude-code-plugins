---
bump: minor
---

### Added

- Standalone, zero-dependency, read-only Stage 1 hotspot script (`skills/find/scripts/hotspots.mjs`) with unit tests (`hotspots.test.mjs`, `hotspots.test.sh`), supporting `--repo`, `--since`, `--json`, `--exclude`, `--exclude-author` (with generic bot-author defaults and `--all-authors`), `.gitattributes` mechanical exclusions, and config-cascade `churn_exclude` unioning (#19778).

### Changed

- `skills/find/context/hotspots.md` now delegates execution to `skills/find/scripts/hotspots.mjs` and replaces the stale `"Repo as parameter"` reference with `SKILL.md "Repositories"` (#19778).
