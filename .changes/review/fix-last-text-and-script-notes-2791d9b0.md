---
bump: patch
---

### Fixed

- `quality-gate pr --unattended` leaves out the withheld-suggestion line when `native_suggestions` is `off`, as `council` does.
- `security-review`: a note in the summary that code bypasses the repository helper or pattern is also recorded as an uncovered rule.
