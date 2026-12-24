---
bump: patch
---

### Fixed

- `block-no-verify` again refuses an interpreter in a command that names a git hooks path when the command also names a standard stream device such as `/dev/stdout`, because the printed text can run there.
