---
bump: patch
---

### Fixed

- The `pre-commit-content` git hook entry is valid POSIX shell again, so `shfmt` formats it instead of failing to parse it, and a commit that stages it (such as a merge of `main`) passes the shell formatting hook. The merge-parent list the content scan uses is now built in `content-scan.sh`; merge commits, including octopus merges, are judged the same as before.
