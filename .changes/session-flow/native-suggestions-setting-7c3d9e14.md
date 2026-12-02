---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `session-flow.yaml` key, turns off the lines in `/session-flow:audit-sessions`, `/session-flow:clean-stop`, `/session-flow:continue-in-background`, `/session-flow:handoff`, `/session-flow:orient` and `/session-flow:retro` that suggest running `/export`, `/insights`, `/background`, `/fork`, `/subtask` or `/recap`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.
