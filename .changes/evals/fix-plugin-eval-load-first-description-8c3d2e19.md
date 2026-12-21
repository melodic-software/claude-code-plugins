---
bump: patch
---

### Fixed

- Move the immediate-load instruction (`Load now before planning/answering
  claude plugin eval (never defer)`) to the front of `plugin-eval/SKILL.md`'s
  `description:` so plan-only prompts invoke `evals:plugin-eval` before
  answering instead of deferring skill loading to execution or subagents.
