---
bump: patch
---

### Changed

- `/source-control:babysit-loop`: `reference/paused-wait.md` is now a shared copy of one lane-neutral procedure, so it and `/work-items:work-loop` no longer drift; a resume now resumes the lane's normal work and schedule.
- Long reference files gain a `## Contents` block linking each section.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.
- `/source-control:pull-request` prep cites the loosened-check criterion of `/review:quality-gate` (if enabled) instead of a URL into its private files.

### Fixed

- `/source-control:worktree`: the `pull-request merge` relationship row says merge transitions the worktree and never removes it.
- README and babysit-loop prose state current hook behavior and drop a condition on a superseded plan.

### Removed

- Four retired `.claude/source-control*.md` files under the commit, pull-request and setup skill folders that nothing read.
