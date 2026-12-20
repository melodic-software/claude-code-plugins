---
bump: patch
---

### Fixed

- Handle `/proc/<pid>` vanishing between `stat`, `environ`, and `cmdline` reads in `lib/worktree-holders.sh` so exiting peer processes on busy Linux hosts do not void live holder snapshots.
