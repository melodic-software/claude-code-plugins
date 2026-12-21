---
bump: patch
---

### Fixed

- Allow a 0-byte regular file at `.git/objects/info/alternates` in
  `scripts/harness/resume_eval.py`'s `git_tampering` guard so live Linux runs
  under Claude Code `2.1.353`'s `bwrap` sandbox (which pre-creates a 0-byte
  read-only mount placeholder there) are not falsely refused as tampered
  repositories; non-empty files, symlinks, directories, and symlinked parents
  remain refused.
