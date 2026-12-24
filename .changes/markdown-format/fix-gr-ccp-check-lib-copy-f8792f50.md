---
bump: patch
---

### Fixed

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook without one of them stops and names the file to copy. An installed hook copy reports `stale` until it is refreshed.
