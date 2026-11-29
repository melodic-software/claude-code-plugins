---
bump: patch
---

### Fixed

- `/corrections:codify` below its occurrence threshold now stops at the count in a paragraph of its own, and its report names no rung or check for a later run. The `below-threshold-three` eval's `no-proof-run` grader no longer counts `git stash list` or an echo of the settings reader's exit code as a proof.
