---
bump: patch
---

### Fixed

- **`pull-request` stashes only this session's leftovers and restores by SHA.** The Gotchas line told
  the model to stash any unrelated change, without `-u`, which contradicted `create.md`. It now
  stashes only this session's own files under a unique tag with `-u` and restores with
  `git stash apply <sha>`, never `pop`, since the stash stack is shared across worktrees and
  sessions; `create.md` §2.3.1 and the post-merge notices in `merge.md` say the same.
- **`babysit-prs` wakes the loop with its own input.** Both `ScheduleWakeup` templates in `loop.md`
  woke a bare `/source-control:babysit-prs`, which runs `default_tier` and drops the typed tier,
  scope and `--unattended`. They now pass the input the loop fired with, verbatim, which also keeps
  a `babysit-loop` cycle waking itself.
