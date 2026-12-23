---
bump: patch
---

### Changed

- The worktree scripts handle more hosts and states correctly. `worktree-root-doctor.sh` gives the same findings from a subdirectory as from the top level. `worktree-create.sh` copies `settings.local.json` from the main checkout when Git for Windows prints a drive-letter path. `worktree-review-lane.sh` skips a worktree partway through a multi-commit cherry-pick or revert, reads pull requests through `GHX_BIN`, and passes the judge its prompt on a host without `timeout`. Without `flock`, the lane and `worktree-review-release.sh` take their lock through perl. `worktree-reap.sh` compares carried files in several worktrees at once. `worktree-cleanup.sh` limits fetches without a `timeout` tool, failed runs leave no temporary files, and post-merge telemetry counts every demotion issue it filed.
