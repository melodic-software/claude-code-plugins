---
bump: patch
---

### Fixed

- `/docs-naming:setup check` reports `FAIL key shape` when `roots`, or `exempt_paths` of one root, is not a list. Before, jq stopped on such a value and the check printed `PASS key shape`. Any other stop of the shape check is a FAIL too.
