---
bump: patch
---

### Fixed

- **`explore`: the `explore_output` line names an invalid config value.** The rule was already there, but both example lines showed valid setups, and an inline run could leave the value out. A third example shows the file, the key and the dropped value, for inline and dispatched runs alike.
