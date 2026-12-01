---
bump: patch
---

### Changed

- With no usage history, `/plugin-profiles:profile` setup no longer offers to turn on
  session-telemetry; it offers `/harness-ops:audit-skill-visibility`, which reads skill use from
  OTEL or session transcripts.
