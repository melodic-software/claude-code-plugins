---
bump: patch
---

### Changed

- Drop the unused `gh pr review` and `gh pr comment` grants from the `code-review` and `security-review` skills, so neither lane can approve or post on its own; a new grants test fails if either returns.
