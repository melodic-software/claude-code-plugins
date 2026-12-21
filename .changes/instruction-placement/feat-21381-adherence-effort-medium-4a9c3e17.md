---
bump: patch
---

### Changed

- Default `evals/adherence-experiment.sh` effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics (6/6 matching `high` at 10–40% faster wall time on Claude Code `2.1.353`; Refs: #21381).
