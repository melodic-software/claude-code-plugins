---
bump: minor
---

### Added

- `harness-ops`: add optional `--effort` (`low|medium|high|xhigh|max`) and `--model` passthrough to `restart-consumer.sh` headless `claude -p` schedules and tick scripts, and log resolved `model`, `effort`, and `cli_version` in tick summaries, ledger rows, and telemetry comments (`#21381`).
