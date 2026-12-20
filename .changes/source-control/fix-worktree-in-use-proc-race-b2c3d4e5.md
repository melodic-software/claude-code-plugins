---
bump: patch
---

### Fixed

- Ignore exiting sibling processes (`ENOENT`/`ESRCH`) during Linux `/proc` `cwd` and `fd` scans in `worktree_in_use.py` instead of aborting the in-use snapshot.
