---
bump: patch
---

### Fixed

- `pull-request create` looks for a plan's acceptance criteria even when the request names no plan. When the request names no plan, one the diff does not implement counts as none, and the report names it. With several plans and none for the branch, it compares each with the diff and asks only when more than one fits. The report names the plan it picked. It marks a criterion the diff does not deliver, puts an `@` name in a code span, and leaves out contact details and the names of private repositories.
