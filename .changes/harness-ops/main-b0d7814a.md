---
bump: patch
---

### Fixed

- `/harness-ops:plugins sync` reports a failed project-scope rollback (`--allow-downgrade`) at its own scope instead of `user`, and an `--only-install` re-entry no longer also lists an in-repo update as updated when the first pass reported it failed.
