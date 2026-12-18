---
bump: patch
---

### Fixed

- The git hook scripts are formatted the way `shfmt` expects for bash, so a commit that stages one of them (such as a merge of `main`) passes the shell formatting hook. They start `#!/bin/sh` and then run under bash, so `shfmt` had parsed them as POSIX shell and failed. No hook behavior changes.
