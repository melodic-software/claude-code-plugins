---
bump: patch
---

### Fixed

- `pull-request create` looks for a plan's acceptance criteria even when the request names no plan. When the request names no plan, one the diff does not implement counts as none, and the report names it. It asks nothing when no plan is left, and asks before it carries the one left of several. It marks a criterion the diff does not deliver, and writes an `@` mention as a plain name.
