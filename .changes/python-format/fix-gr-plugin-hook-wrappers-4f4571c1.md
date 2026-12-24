---
bump: patch
---

### Changed

- The git-hook check library is the exact copy of the standards one (`standards-check-lib.sh` and `missing-tool.sh`). `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`, which `--resolve` runs and `CHECKS_NO_BYPASS=1` ignore. An installed hook copy reports `stale` until it is refreshed.
- A push to a remote without a default branch checks the whole branch instead of skipping it with a notice.
- The message for a missing tool says that bypassing the hook is not a fix.
