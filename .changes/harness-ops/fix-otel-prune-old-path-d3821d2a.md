---
bump: patch
---

### Changed

- `/harness-ops:observability` reports `prune-task:provisioned` only for a launcher on the public entry `skills/observability/scripts/prune-otel-store.sh`; a launcher still on the retired `otel/` path now reads `stale path`. Machine provisioning's launcher runs the public entry, so rerun its apply on a host that still shows the old path.
