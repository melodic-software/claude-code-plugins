---
bump: patch
---

### Fixed

- The plugin sync report points every stale project or local-scope record at `/source-control:worktree audit (if enabled)`, which offers a gated reap for each path whose folder is gone, instead of saying nothing reaps local-scope records.
- `converge`'s uninstall command for a linked worktree restores that worktree's tracked `.claude/settings.json` afterwards, so the uninstall no longer leaves the checkout dirty.
