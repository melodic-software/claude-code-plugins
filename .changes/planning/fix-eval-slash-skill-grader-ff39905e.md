---
bump: patch
---

### Fixed

- Planning evals: five interview cases that start the skill with `/planning:interview` no longer require a Skill tool call, which a slash invocation never makes; the failing grader counted against their score in every run and marked their runs invalid as "the skill did not fire". `interview-prescribed-solution-rethink` loads again: its `expected_outcome` is quoted, so `settles:` no longer breaks the YAML. The two lightning cases accept a condensed discovery question, which prints `No recommendation:` in place of the bold answer line.
