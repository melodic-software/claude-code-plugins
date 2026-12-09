---
bump: none
---

The GitHub adapter's common tests clear inherited `GHX_` settings, so a host that exports `GHX_COOLDOWN_FILE`, `GHX_READ_WRAPPER` or `GHX_ETAG_MAX_MIB` no longer fails the live cool-down cases; no adapter behavior changes.
