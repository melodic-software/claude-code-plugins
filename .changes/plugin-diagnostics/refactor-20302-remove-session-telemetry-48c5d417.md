---
bump: major
---

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.
  `hook-failure-audit` still emits its envelope to any sink `HOOK_TELEMETRY_SINK` names by path.
