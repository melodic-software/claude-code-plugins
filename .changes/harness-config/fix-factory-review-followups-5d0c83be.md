---
bump: patch
---

### Fixed

- **`setup`: a missing `python3` has a verdict and a remedy.** `check` reports FAIL scoped to `audit-pass` and `audit-instructions` and names what only degrades, `apply` gives install guidance, and the README Requirements list python3.
- **`setup`: the per-script tool list is corrected.** `automode-entry-diff.sh` does not call python3, and the docs fetcher needs it to convert a page that serves HTML alone.
