---
bump: patch
---

### Fixed

- **`win-test.py` names `failed` as a health reading that keeps its case.** A summary health line can
  now read `skill loaded: failed`. The script leaves out only `no` and `unknown` cases, as before, and
  its usage text says the validity gate judges a failed load.
