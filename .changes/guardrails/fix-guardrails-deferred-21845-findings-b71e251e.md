---
bump: patch
---

### Fixed

- The merge-readiness check no longer says no newer run of a cancelled check's
  workflow is in flight when it could not read the workflow-run list or another
  app posted the check; it says it could not tell.
- The shared bash parser bounds its bash re-parse and zsh probe of a rejected
  command by the same timeout as its first parse.
- The body-format guard judges each of several `gh pr create`, `gh pr edit` or
  `gh issue create` segments that reads `--body-file -` against its own
  here-doc.
