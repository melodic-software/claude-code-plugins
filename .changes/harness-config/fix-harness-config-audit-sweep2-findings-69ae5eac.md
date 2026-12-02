---
bump: patch
---

### Fixed

- `/harness-config:audit-instructions` conflict criteria measure the `AskUserQuestion` corpus with `git grep --count` rather than `-c`, which a common `git -C * -c *=*` deny rule matches.
