---
bump: patch
---

### Fixed

- `/debugging:debug` reads `native_suggestions` from `<home>/debugging.yaml` and `<home>/debugging.local.yaml`, the convention home `always_on_signal` uses, and skips both files where that key does; a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.
