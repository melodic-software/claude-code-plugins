---
bump: major
---

### Removed

- **Breaking:** the hooks module's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now send nothing, from the module and from
  `post-compact-mark` alike. Wire a sink by its path instead.
