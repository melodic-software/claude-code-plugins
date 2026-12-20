---
bump: minor
---

### Added

- Support `--repo <dir>`, `--json`, and `--unattended` (`candidate-handoff/v1` envelope with explicit `gaps[]` on absent local stores/tools) across `observability` scripts (`probe-observability-state.sh`, `hook-latency.sh`, `item-rollup.sh`, `hook-transcript-timing.sh`).
- Support `--unattended`, `--repo <dir>` (aliasing `--project-dir`), `--json` (`candidate-handoff/v1`), and explicit `empty_root` / `gaps[]` detection for empty, missing, or unreadable config roots in `audit_performance.py`.
- Register `/harness-ops:observability` and `/harness-ops:audit-performance` as `candidate-handoff/v1` adopters in `docs/contracts/candidate-handoff/adopters/harness-ops.md`.
