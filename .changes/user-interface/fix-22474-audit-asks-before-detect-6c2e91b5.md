---
bump: patch
---

### Fixed

- The audit checks a target as both a revision and a path before any other step, and when it is both, asks for `<rev> --` or `-- <path>` and stops, instead of picking one reading and reviewing it. It also rejects `launch` with a concern or sub-mode before any other step.
