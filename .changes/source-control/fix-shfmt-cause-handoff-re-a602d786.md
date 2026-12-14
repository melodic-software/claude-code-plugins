---
bump: patch
---

### Changed

- The shared shfmt reader waits up to 15 s on Windows (5 s elsewhere), held at 10 s in the PR-linkage and worktree-add gates so a slow parse is refused before their 15 s hook timeout lets the call through. A refusal for an unescaped `find` group or an unclosed quote now names the usual cause.
