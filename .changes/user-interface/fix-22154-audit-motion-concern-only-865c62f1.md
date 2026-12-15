---
bump: patch
---

### Fixed

- **`/user-interface:audit <concern>` keeps other concerns' defects out of its report.** A defect outside the concern you named no longer shows up in a closing list. The verdict names its concern as one left for a later pass, with no file, value or fix, because that concern's rules were not read in this pass.
