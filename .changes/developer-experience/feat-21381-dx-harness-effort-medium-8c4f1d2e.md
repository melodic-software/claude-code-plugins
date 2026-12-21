---
bump: patch
---

### Changed

- Default `evals/sources/harness/run-cell.sh` and `evals/sources/judge/judge.py` effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics and isolated child environments (`claude-sonnet-5-5` 24/24 & `claude-opus-5-5` 22/24 matching `high` at 10–40% faster wall time on Claude Code `2.1.353`; Refs: #21381).
