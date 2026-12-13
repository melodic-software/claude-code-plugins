---
bump: patch
---

### Fixed

- **`setup` no longer fills absent keys with defaults.** Step 4 told the converge pass to write every absent key at its default, which contradicted step 3's rules for `filing_posture` and `native_suggestions` and pinned team values over per-user ones. It now writes only the keys step 3 settled and leaves the rest absent so their documented defaults apply.
