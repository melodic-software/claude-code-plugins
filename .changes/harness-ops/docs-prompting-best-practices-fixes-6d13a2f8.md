---
bump: patch
---

### Fixed

- **`changelog`, `known-issues`: an action word in the free-text argument is read as text.** The unfinished sentence about bare words now ends: read it as the range or text (`changelog`) or the action's subject (`known-issues`), like any word.

### Changed

- **`audit-install-state`, `audit-skill-visibility`, `changelog`, `known-issues`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
