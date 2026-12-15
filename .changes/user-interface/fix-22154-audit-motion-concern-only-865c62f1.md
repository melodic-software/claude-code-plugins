---
bump: patch
---

### Fixed

- **`/user-interface:audit <concern>` keeps other concerns' defects out of its report.** A defect outside the concern you named no longer gets a row, list or note of its own. The verdict names its concern as one worth a later pass, with no file, value or fix, because that concern's rules were not read in this pass.
