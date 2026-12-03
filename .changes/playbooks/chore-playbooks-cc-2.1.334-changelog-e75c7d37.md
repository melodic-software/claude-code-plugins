---
bump: patch
---

### Changed

- The Boris auto-compact window tip (tip 64 in `reference/autonomy.md` and its row in `SKILL.md`) now points at the default auto-compact thresholds before suggesting `CLAUDE_CODE_AUTO_COMPACT_WINDOW`: since Claude Code 2.1.334 the default window on current 1M models may already be the one the tip sets, and the variable overrides `/autocompact` while set (#20411, #20412).
