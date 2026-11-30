---
bump: minor
---

### Added

- `code-review`, `security-review`: a review that reports 0 findings writes one `cleared: <thread root link>` summary line for each earlier inline finding it re-checked and found no longer applies, so the pr-unblock resolver can resolve that thread.
