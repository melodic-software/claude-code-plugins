---
bump: patch
---

### Fixed

- `/bugs:write` and the config reference: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value. `/bugs:setup` now reports and, when asked, writes `native_suggestions`.
