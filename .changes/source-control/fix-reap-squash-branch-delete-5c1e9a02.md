---
bump: patch
---

### Fixed

- The worktree reaper deletes the branch of a squash-merged worktree again. When landed-work.sh proves the work landed, the branch is deleted only while it still points at the analyzed commit, so a commit made since then keeps its branch. Other branches are still deleted only when Git confirms them merged.
