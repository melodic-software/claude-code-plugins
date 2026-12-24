---
bump: patch
---

### Fixed

- `block-no-verify` excuses a read-only command that names a git hooks path, next to an interpreter, only when the command cannot print its own words. `echo`, `printf`, `jq`, `date`, here-strings and custom output formats no longer count, because the interpreter could run the printed text.
