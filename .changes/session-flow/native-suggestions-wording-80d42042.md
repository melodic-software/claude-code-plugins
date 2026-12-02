---
bump: patch
---

### Fixed

- `audit-sessions`, `clean-stop`, `continue-in-background`, `handoff`, `orient` and `retro`: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value. `/session-flow:setup apply` now recommends a `native_suggestions` value.
