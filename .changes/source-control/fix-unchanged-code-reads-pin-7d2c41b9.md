---
bump: patch
---

### Fixed

- Compare the recorded commit of shared files when checking whether the merge policy code changed.
- Branch cleanup keeps a branch that a rebase or bisect in another worktree still uses, and writes a recovery ref (kept 90 days by default) before it deletes a branch whose remote is gone.
