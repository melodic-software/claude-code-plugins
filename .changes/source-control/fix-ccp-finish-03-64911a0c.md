---
bump: patch
---

### Changed

- babysit-prs reports a malformed `--pr` to the worktree pruner as an error with exit 2, reads merge queues and review threads for owners and repositories with numeric names, reads the Work status config again after a failed read, stops the skip-unchanged filter when the clone cannot be read, and leaves a draft that carries any merge-hold or human-gated label as it is when it recovers a whole-review request.
