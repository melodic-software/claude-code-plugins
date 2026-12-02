---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `context-budget.yaml` key, turns off the lines in `/context-budget:audit` that suggest running `/context` or `/skill-doctor`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.
