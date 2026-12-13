---
bump: patch
---

### Fixed

- **`block-noncanonical-commit` allows a backslash-escaped `$` in a double-quoted `-m` message.** A message such as `-m "\$expand=members"` was refused even though the shell keeps the `$` literal. A `$` after an odd number of backslashes now counts as literal; after an even number (`"\\$x"`) it still expands and is refused, as are `$x`, `${x}`, `$(...)` and an unescaped backtick in a longer message. The PowerShell check is unchanged.
