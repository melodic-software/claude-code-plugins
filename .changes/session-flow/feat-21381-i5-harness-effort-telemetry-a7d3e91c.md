---
bump: minor
---

### Added

- Add optional `--effort` (`low|medium|high|xhigh|max`) passthrough and `effort`, `cli_version`, per-hop `duration_ms`, and explicit `capped` classification (`capped:kill_tree`, `capped:cli_timeout`, `capped:max_turns`, `capped:max_budget_usd`) to `plugins/session-flow/scripts/harness/hop_chain.py`, and optional `--effort` passthrough, `effort`/`cli_version` run telemetry, and `report` effort-mismatch warnings to `plugins/session-flow/scripts/harness/resume_eval.py` (Refs: #21381).
