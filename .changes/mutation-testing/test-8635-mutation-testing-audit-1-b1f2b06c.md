---
bump: patch
---

### Changed

- 18 new `evals/` cases cover the audit `evals.json` cases that need no `testing` plugin stand-in ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)), and `au-dirty-target-stops` gains a grader for the one it already covered. `evals.json` stays until the stand-in cases land.
  - The cases seed a repository from scripts under `evals/fixtures/`.
  - `evals.json` case 13 no longer says the findings file is written when no checkout is found, so it matches the `au-persist-shared-memory-dir` grader that quotes it.
