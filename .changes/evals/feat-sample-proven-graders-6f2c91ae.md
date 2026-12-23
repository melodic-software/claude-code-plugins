---
bump: minor
---

### Added

- **`plugin-eval select` runs no agent for a grader fix its samples prove.** When a change touches
  only deterministic graders of a case, the recorded must-pass and must-fail answers show the old
  grader wrong and the new one right, and the prompt, scaffold, tools and plugin text are the same,
  the case is listed under `affected-no-run`. Any doubt keeps the run.
