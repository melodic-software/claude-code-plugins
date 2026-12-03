---
bump: patch
---

### Fixed

- Pipe the `judge-lib.sh` prompt over stdin instead of argv to avoid `ENAMETOOLONG` failures on large test files on Windows.
- Guard `git show '<sha>:docs/conventions/workspace-environment.md'` with `git ls-tree --name-only` in `/testing:run-e2e` so repositories without that optional file do not hit exit-128 errors.
