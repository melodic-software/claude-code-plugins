---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `harness-config.yaml` key, turns off the lines in `/harness-config:audit-instructions`, `/harness-config:audit-permission-grants`, `/harness-config:audit-permission-state` and `/harness-config:draft-auto-mode-rules` that suggest running `/doctor`, `/permissions` or `/auto-mode-setup`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion. The option's `/config` picker needs Claude Code v2.1.271 or later.
