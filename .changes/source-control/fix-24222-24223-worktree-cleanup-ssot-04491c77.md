---
bump: patch
---

### Fixed

- Source the shared bounded `with_timeout` helper from `lib/run-capped.sh` and validate `WORKTREE_REAP_FETCH_TIMEOUT` identically in `worktree-cleanup.sh` so fetches cannot hang without `timeout`/`gtimeout` while holding the host lock.
- Delegate the guarded worktree removal sequence in `worktree-cleanup.sh` to the shared `worktree_remove_guarded` helper in `lib/worktree-reap-remove.sh`, eliminating duplicate guard, unlock, remove, and relock logic across cleanup and reap.
