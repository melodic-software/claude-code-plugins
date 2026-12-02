---
bump: patch
---

### Fixed

- The `session-end-release-claims` hook runs about 8x faster on Windows, where it took 10 s or more against Claude Code's 1.5 s `SessionEnd` budget and was always cancelled ("Hook cancelled"), releasing no claim; on a busy Windows host it can still overrun the budget. It reads the payload without `jq`, finds the session's repository by walking up to `.git` instead of running `git rev-parse`, resolves worktree roots in its own shell, and releases each claim with one `git worktree unlock`; the session's own repository is released first. On a config with 64 global lines and three include files, a fire with no claims starts 4 git and realpath processes, down from 75, and the count no longer grows with config size.
- `worktree-root-resolve.sh` resolves each config file's path once per run, in one `realpath` call, and reads root keys from the config listing it already makes, so `worktree-discover.sh`, `worktree-root-doctor.sh` and the reaper start fewer processes too.
