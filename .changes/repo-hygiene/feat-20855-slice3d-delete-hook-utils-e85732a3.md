---
bump: patch
---

### Changed

- Migrate `skills/clean/scripts/destructive-guard.sh` from monolithic `hook-utils.sh` to focused `hook-shell-words.sh`, `hook-bash-parse.sh`, and `hook-git-parse.sh` modules, pick up `sudo` and soft-mode parser fixes, and remove `hook-utils.sh` (#20855).
