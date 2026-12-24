---
bump: patch
---

### Fixed

- `merge-guard` reads a repository, a number or a subcommand from a variable that the same command sets to a known value. (#23886)
- `block-noncanonical-commit` allows a `git commit -m` message whose variables the same command sets. (#23888)
