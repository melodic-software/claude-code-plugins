---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `harness-ops.yaml` key, turns off the lines in `/harness-ops:audit-performance`, `/harness-ops:audit-install-state` and `/harness-ops:audit-skill-visibility` that suggest running `/doctor` or `/skill-doctor`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.
- `/harness-ops:audit-native-overlap`'s self-check reports, as an advisory, each plugin whose skills carry a suggest sentence but whose `plugin.json` declares no `native_suggestions` option.
