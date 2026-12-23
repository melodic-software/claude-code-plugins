---
bump: minor
---

### Changed

- The `native_suggestions` option now defaults to `off`: `/review:council` and `/review:quality-gate pr` no longer end an attended run by suggesting `/code-review ultra`, and an unattended council run no longer writes a withheld line for it. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.
