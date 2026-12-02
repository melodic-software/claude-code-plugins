---
bump: patch
---

### Fixed

- `/visualization:present`, `/visualization:visualize` and the README: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.
