---
bump: patch
---

### Fixed

- `push-branch.sh --dir`, the push `/source-control:pull-request create` runs, now sets the branch's upstream when it has none and the fetch and push remotes are the same, as the push without `--dir` already did. Before, a branch it pushed had no upstream, so after its PR merged it never read `[gone]`, and `worktree-claim.sh handover` re-locked the merged worktree for the next session instead of releasing it.
