---
bump: patch
---

### Fixed

- The daily worktree reaper reaps a worktree's plugin install records before removing it, and keeps the worktree when that reap fails, instead of leaving the records behind.
- After its removals, the reaper also reaps stale project records under a worktree root that is present, when every record at that path is project scope for a plugin installed at user scope; it reports the rest.
- `reap-orphaned-plugin-records.sh` recreates missing parent folders for the reap and removes only the folders it created.
- `/source-control:worktree audit` offers its gated reap for a stale record outside the worktree root too, once the person confirms the path.
