---
bump: patch
---

### Changed

- Default `skills/audit/evals/judge-calibration/raters.sh` Opus rater effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics (`claude-opus-5-5` / Claude Code `2.1.353`: 5/6 matching `high`, 34.8s vs 37.4s; Refs: #21381).
