---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `visualization.yaml` key, turns off the lines in `/visualization:present` and `/visualization:visualize` that suggest running `/slides` or `/design`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.
