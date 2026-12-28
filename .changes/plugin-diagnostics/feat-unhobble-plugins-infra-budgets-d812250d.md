---
bump: patch
---

### Changed

- Save each hook failure the `Stop` audit detects as a redacted `harness-problem.v1` record in `${CLAUDE_PLUGIN_DATA}/hook-failure-audit/failures-<YYYYMMDD>.jsonl` (newest 200 per day, 7 days), written by the bundled `lib/report-harness-problem.sh`.
- Report a crashing prerequisite probe from `prerequisites-fleet.mjs`, quoting the error line rather than the path and source line Node prints first, and add initial `evals/` coverage.
