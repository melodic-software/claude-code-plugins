---
bump: patch
---

### Fixed

- `/repo-hygiene:setup` also runs the prerequisites checker, so it reports a missing `shfmt`, without which the destructive-command guard denies the commands it reads, and a missing `jq` or `gh`.
