---
bump: none
---

Test-only improvement in `cloud-shfmt.test.sh`: fail in Linux CI (or emit an explicit `SKIP:` locally) when `shfmt` is absent from `PATH` instead of skipping silently.
