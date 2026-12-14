---
bump: patch
---

### Fixed

- With `native_suggestions` off, `/implementation:implement-dispatch` now also names an invalid, dropped `native_suggestions` layer next to its exact `native_suggestions: off (<layer>)` Settings line, instead of letting the exact-line rule hide it.
