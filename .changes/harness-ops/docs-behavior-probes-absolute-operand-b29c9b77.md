---
bump: patch
---

### Fixed

- **`behavior-probes`: the `rule-matching` summary names where the absolute operand sits.** It now says the `git diff --no-index` pair covers an absolute operand outside the cwd, in an added working directory, matching the cases. It said "outside the session's directory", which read as if a path outside every working directory was covered.
