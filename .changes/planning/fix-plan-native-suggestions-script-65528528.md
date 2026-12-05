---
bump: patch
---

### Fixed

- `/planning:plan` resolves `native_suggestions` by running `scripts/setting.mjs` and offers the built-in `/plan` only when it prints `on`, instead of asking the model to walk the four-layer cascade, which a run could skip.
