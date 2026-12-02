---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `debugging.yaml` key, turns off the line in `/debugging:debug` that offers `/debug` when the broken thing is Claude Code itself. A run called with `--unattended` writes `Withheld suggestion (unattended): /debug` instead of the offer.
