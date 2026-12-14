---
bump: patch
---

### Fixed

- **`setup apply` writes only the keys it settled.** Step 4 filled every absent key at its documented default, which wrote `filing_posture`, the key step 3 forbids, and pinned defaults over options set in other layers. It now writes only the keys step 3 settled and leaves absent keys to resolve to their defaults, as the `verification` and `work-items` setups do.
