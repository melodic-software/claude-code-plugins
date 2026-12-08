---
bump: patch
---

### Fixed

- `/toolchain:check` accepts the `py` alias for `python` like `/toolchain:lint`. Lint and setup no longer depend on a `$REPO_ROOT` shell variable carrying over between Bash calls. The resolution ladder now documents the `lint-cmd` key.
