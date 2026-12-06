---
bump: major
---

### Added

- `scripts/resolve-roles.sh spec` exports a machine-readable JSON routing contract (`tiers`, `allowed_aliases`, `forbidden_aliases`, `effort_levels`, `frontier`, `fanout`, `rules`, and `roles`) derived from `reference/defaults.yaml`.

### Changed

- **Breaking:** `resolve-roles.sh` and `schemas/multi-agent.schema.json` now fail closed on `haiku` (rejecting `haiku` in config layers and exiting 2 on `--session-model haiku` or bundled `haiku` defaults), align the bundled `frontier` default to `best,fable` (`best` primary tier per `docs/contracts/loop-lane/capability-tiers.md` while keeping `fable` guarded), and translate launch-only `best` to `opus` before Agent-tool dispatch.
- `workflows/drift-audit.js` and `workflows/registry-audit.js` drop `haiku` from `MODELS` and accept `best`.
