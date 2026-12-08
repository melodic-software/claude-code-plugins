---
bump: none
---

The hook test helpers clear inherited `GHX_` settings, so a host that exports `GHX_COOLDOWN_FILE` or `GHX_STATE_DIR` no longer fails the gh-reads cool-down cases; no hook behavior changes.
