---
bump: patch
---

### Fixed

- `extract-ssot` scopes its never-auto-commit and plan-review rules to the single-cluster `plan`/`execute` path and states that `batch` commits as its `--commit-mode` sets once the user opts in; the execution checklist's plan-review row now cites the rule that holds it.
