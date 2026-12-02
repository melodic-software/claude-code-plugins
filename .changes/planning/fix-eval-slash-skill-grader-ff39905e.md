---
bump: patch
---

### Fixed

- Planning evals: five interview cases that start the skill with `/planning:interview` no longer require a Skill tool call, which a slash invocation never makes, so their scores measure the interview instead of failing that grader in every run. `interview-prescribed-solution-rethink` loads again: its `expected_outcome` is quoted, so `settles:` no longer breaks the YAML.
