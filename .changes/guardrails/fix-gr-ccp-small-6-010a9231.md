---
bump: patch
---

### Changed

- The program that lists the parts of a Bash command for the hooks is now a file of its own, `hook-bash-parse.jq`, beside `hook-bash-parse.sh`. The hooks read commands as before, and block when that file is missing.
