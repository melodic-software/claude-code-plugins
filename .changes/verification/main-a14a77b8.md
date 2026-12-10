---
bump: patch
---

### Fixed

- With `native_suggestions` off, `/verification:confirm` no longer lists the withheld `/verify` offer among Stage 2's gaps or not-run items: the off rule now also sits in Stage 2's report step and the `outcome.md` report template, where the gap list is written.
