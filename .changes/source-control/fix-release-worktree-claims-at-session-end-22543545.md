---
bump: minor
---

### Added

- The `session-end-release-claims` hook releases, at `SessionEnd`, every worktree lock whose reason names the ending session (`worktree-claim.sh release`, which unlocks only this session's own claim). A claim no longer outlives its session, so cleanup of a merged, clean worktree no longer needs a hand-run `git worktree unlock`. It scans the session's working repository and every repository with a worktree under a configured worktree root. A session that crashes or is killed fires no `SessionEnd`; the reaper's stale-lock proof still covers those.
