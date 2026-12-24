---
bump: patch
---

### Fixed

- `block-no-verify` no longer refuses an archive or copy into a folder held in a variable when the same command sets that variable once, to a literal path or `$(mktemp -d)`, and the path is not a symlink or in a git directory. A refusal names the folder the command writes to.
- `block-no-verify` no longer refuses interpreter code because an unrelated read-only command on the same line names a git hooks path. It now refuses a program that joins `.git` and `hooks` from separate strings.
