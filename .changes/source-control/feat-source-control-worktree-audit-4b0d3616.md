---
bump: minor
---

### Added

- **`scripts/worktree-audit.py` gives every worktree under every configured root a verdict.** It lists only the worktrees that are dirty (untracked `.work/` aside) or whose HEAD is not in a merged pull request's head (a pull request closed without merging is listed, since its work never landed), marking each branch `pushed`, `in-PR-head` (so a squash merge whose remote branch was deleted reads as merged) or `NOT-ON-REMOTE`, and skips detached HEADs. A directory it cannot read is reported as an `UNREADABLE` row with its error, and the run exits 4. It changes nothing.
- **The `worktree-claim-gate` Stop hook blocks a whole-set worktree claim made without the audit.** When the final reply says every, all or no worktrees are clean, pushed or merged and the turn ran no `worktree-audit.py`, the stop is blocked once with the command to run. It never blocks a stop Claude Code is already continuing for a Stop hook. Turn it off with `worktree_claim_gate_enabled`.
