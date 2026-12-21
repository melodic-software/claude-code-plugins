---
bump: patch
---

### Changed

- `harness-ops`: default the headless `claude -p` lanes restart-consumer tick (`restart-consumer.sh print-schedule`) to `--effort low` (measured 6/6 on `claude-sonnet-5-5` / Claude Code `2.1.353`: 100% bash call, verbatim output, and `rc=0`) while preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` overrides (`#21381`).
