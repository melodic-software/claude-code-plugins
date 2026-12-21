---
bump: patch
---

### Changed

- Lower bundled `orchestrator` and `verifier` default efforts from `high` to
  `medium` in `reference/defaults.yaml` and workflow fallbacks
  (`drift-audit.js`, `registry-audit.js`), backed by measured Opus 5.5 sweep
  results (Refs #21381), while keeping `verifier` at or above the `medium`
  effort floor and preserving `spec` failure escalation (`medium` -> `high`).
