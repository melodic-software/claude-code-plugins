---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `bugs.yaml` key, turns off the line in `/bugs:write` that offers `/bug` for a defect in Claude Code itself. A run called with `--unattended` writes `Withheld suggestion (unattended): /bug` instead of the offer. The option's `/config` picker needs Claude Code v2.1.271 or later.
