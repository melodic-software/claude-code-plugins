---
bump: patch
---

### Fixed

- `/planning:draft-goal-condition`, `/planning:plan`, the README and the config reference: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.
