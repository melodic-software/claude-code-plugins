---
bump: patch
---

### Fixed

- `worktree-root-resolve.sh --all` lists the global `worktreeroot.path` and every `includeIf` root however the caller's working directory matches, so a worktree reap run from inside a repository an `includeIf` covers still scans the global root; a repository's own resolution keeps last-wins.
- The session-end hook drops worktree-root lists it cached before this fix, so it stops skipping the global root at once instead of after its 24-hour cache expiry.
