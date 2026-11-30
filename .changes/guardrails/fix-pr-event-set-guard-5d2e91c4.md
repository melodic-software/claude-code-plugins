---
bump: patch
---

### Fixed

- `block-pr-poller` blocks a `gh event listen` on a pull request whose `--event` list is not the full set the PR monitor uses (review submitted, state changed, head changed, merge conflict, check suite status changed). A smaller set sleeps through a check finishing, a hold label clearing or a new push. Both of its reasons now print that full command.
