---
bump: patch
---

### Fixed

- `/harness-ops:observability` no longer says that machine provisioning supplies the daily prune task, `CC_OTEL_STORE`, the Collector configuration and the Claude Code dashboard. You supply them, and the daily `ClaudeCodeOtelPrune` task is optional.
- On Windows, a missing prune task is no longer a finding or a `probe-observability-state.sh --unattended` candidate; an overdue prune still is.
- `/harness-ops:audit-plugin-landscape` says that the user decides which plugins are installed.
- `/harness-ops:behavior-probes` records 22 and 24 say that the user-level `autoMode` rules behind their real-setup runs have since been removed.
