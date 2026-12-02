---
bump: patch
---

### Fixed

- Planning evals: five interview cases that start the skill with `/planning:interview` no longer require a Skill tool call, which a slash invocation never makes, so the eval gate no longer marks their runs invalid as "the skill did not fire". `interview-prescribed-solution-rethink` loads again: its `expected_outcome` is quoted, so `settles:` no longer breaks the YAML.
