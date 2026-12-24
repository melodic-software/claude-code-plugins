---
bump: patch
---

### Fixed

- The `repo-sweep` scripts also stop when a command fails inside a command substitution. Bash turns `set -e` off there unless the script asks for it.
