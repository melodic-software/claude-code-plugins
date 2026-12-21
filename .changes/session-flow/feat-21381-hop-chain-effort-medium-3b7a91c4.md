---
bump: patch
---

### Changed

- Default `scripts/harness/hop_chain.py` hop effort to `medium` when neither `--effort` nor `CLAUDE_CODE_EFFORT_LEVEL` is set, preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` override semantics and keeping the 40-turn / `$3` / 900s caps intact (`claude-opus-5-5` / Claude Code `2.1.353`: 12/12 PASS at `medium` vs 12/12 PASS at `high`, -15.2% cost, -27.8% turns, -20.8% wall time; Refs: #21381).
