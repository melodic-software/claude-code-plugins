---
bump: patch
---

### Fixed

- `merge-guard`: accept `CI Status` (in addition to `ci-status`) in the hold-lift checks guard filter so lifting `do-not-merge`, `needs-human`, or `needs-session` passes when `CI Status` is the only failing check (#22465).
