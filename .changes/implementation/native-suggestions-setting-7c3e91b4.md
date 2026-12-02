---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and an `implementation.yaml` key, turns off the line in `/implementation:implement-dispatch` that offers `/batch`. A run called with `--unattended` writes `Withheld suggestion (unattended): /batch` instead of the offer.
