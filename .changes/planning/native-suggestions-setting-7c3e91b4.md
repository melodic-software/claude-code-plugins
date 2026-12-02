---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `planning.yaml` key, turns off the lines in `/planning:draft-goal-condition` and `/planning:plan` that suggest running `/goal` or `/plan`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.
