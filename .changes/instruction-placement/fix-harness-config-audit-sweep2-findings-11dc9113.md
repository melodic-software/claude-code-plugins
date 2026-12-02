---
bump: patch
---

### Fixed

- `/instruction-placement:migrate` verification counts the canary token with `git grep --count` rather than `-c`, which a common `git -C * -c *=*` deny rule matches.
