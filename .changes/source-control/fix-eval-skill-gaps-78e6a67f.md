---
bump: patch
---

### Fixed

- `pull-request create` looks for a plan's acceptance criteria even when the request names no plan. A plan the diff does not implement counts as none. It asks nothing when no plan is left, and asks before it carries the one left of several.
