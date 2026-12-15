---
bump: patch
---

### Fixed

- `pull-request create` looks for a plan's acceptance criteria even when the request names no plan. A plan the diff does not implement counts as none, and stale plans no longer lead to a question.
