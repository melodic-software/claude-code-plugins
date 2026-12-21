---
bump: patch
---

### Fixed

- Clarify `plugin-eval/SKILL.md` headless (`-p`) multi-suite execution so
  models run suites strictly one after another in the foreground (never via
  parallel Bash or Agent calls in one message, `&`/`nohup` wrappers, or
  `run_in_background`, using `-j`/`--concurrency` only within a single suite),
  and trigger `evals:plugin-eval` before planning or answering eval launch
  questions.
