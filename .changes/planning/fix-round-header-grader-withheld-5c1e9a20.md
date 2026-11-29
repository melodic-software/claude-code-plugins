---
bump: patch
---

### Fixed

- The `interview-round-header-lines` eval's `no-old-header-lines` grader no longer fails a withheld question's `Withheld:` line, which the skill prescribes: the retired header words now need a non-letter before them, so `Held:` still fails and `Withheld:` passes.
