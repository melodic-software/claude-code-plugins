---
bump: patch
---

### Changed

- `evals`: replace the stale `claude-opus-5` six-minute timing anchor in `plugin-eval/SKILL.md` with dated 2026-12-21 Claude Code `2.1.353` measurements in `plugin-eval/reference/records.md` (Sonnet 5.5 run 50719129278, Opus 5.5 run 50719132293, per-run vs. CI job wall time, two-arm ablation scaling, and Item 39 `max_turns: 10` confirmation on runs 50710777283 and 50710779688; `#21381`).
