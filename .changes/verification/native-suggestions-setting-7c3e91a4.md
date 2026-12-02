---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `verification.yaml` key, turns off the line in `/verification:confirm` that offers `/verify` for driving the change end to end. A run called with `--unattended` writes `Withheld suggestion (unattended): /verify` instead of the offer.
