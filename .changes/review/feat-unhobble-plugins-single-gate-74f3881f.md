---
bump: minor
---

### Changed

- Run `quality-gate`'s standards-grounded reviewer alone by default in `self`, `code`, and `security` modes instead of duplicating a same-vendor native `code-review`/`security-review` pass (keep native pass as explicit opt-in).
