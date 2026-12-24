---
bump: patch
---

### Fixed

- `merge-guard` reads a repository, number, subcommand or REST path from a variable that the same command sets once, at its top level and before the merge, to a literal. (#23886)
- `merge-guard` checks every merge of a command, up to eight, instead of refusing a command that holds two. (#23886)
- `merge-guard` sees `--admin` in a variable that follows the pull request number. (#23886)
- `merge-guard` tells an agent to ask the owner when it refuses to lift `do-not-merge`, and no longer prints a command that cannot succeed. (#23886)
- `merge-guard` allows adding a hold label through REST when the path holds a variable. (#24036)
- `block-noncanonical-commit` allows a `git commit -m` message whose variables the same command sets to literals. (#23888)
