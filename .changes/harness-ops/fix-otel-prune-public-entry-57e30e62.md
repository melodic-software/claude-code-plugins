---
bump: patch
---

### Added

- `/harness-ops:observability` adds `skills/observability/scripts/prune-otel-store.sh`, a public entry for the OTEL store prune that machine provisioning's daily `ClaudeCodeOtelPrune` launcher can run. The `prune-task:` probe reports `provisioned` for a launcher on either the public entry or the older `otel/` path.
