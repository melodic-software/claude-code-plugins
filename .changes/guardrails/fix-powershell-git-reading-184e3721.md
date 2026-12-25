---
bump: patch
---

### Fixed

- PowerShell commands whose git words are all read-only pass beside script blocks, method calls,
  `$( )` in a string and `pwsh -File`. `git grep` counts as read-only, except when it opens a pager.
  ([#23891](https://github.com/melodic-software/claude-code-plugins/issues/23891))
- A recursive PowerShell delete of a variable is judged by the paths behind it when the command sets
  the variable once, or `foreach` takes it from a literal list.
  ([#23890](https://github.com/melodic-software/claude-code-plugins/issues/23890))
