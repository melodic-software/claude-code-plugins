---
bump: patch
---

### Fixed

- Worktree cleanup protects recent and resumed claims. It rechecks processes, Git operations, carried edits, locks and recovery records before removal. Claim changes, session hooks and final removal share a nonblocking guard.
- Cleanup leaves branches Git cannot confirm as merged. Preview no longer prunes remote refs or expires old reports.
- Recovery expiry verifies archive ownership and skips malformed, redirected or changed recovery data.
