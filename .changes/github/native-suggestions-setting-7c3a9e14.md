---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option, turns off the line in `/github:advise` that suggests `/install-github-app`. A run called with `--unattended` writes `Withheld suggestion (unattended): /install-github-app` instead of the offer. The option's `/config` picker needs Claude Code v2.1.271 or later.
