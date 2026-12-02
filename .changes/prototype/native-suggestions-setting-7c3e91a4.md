---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `prototype.yaml` key, turns off the line in `/prototype:explore-directions` that suggests `/design`. A run called with `--unattended` writes `Withheld suggestion (unattended): /design` instead of the suggestion. The option's `/config` picker needs Claude Code v2.1.271 or later.
