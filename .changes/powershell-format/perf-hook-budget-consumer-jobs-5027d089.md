---
bump: patch
---

### Changed

- Committing PowerShell takes much less CPU time: added lines that cover several statements are formatted as one block, one formatter call per file finds the statements that need a rewrite, and the formatter no longer searches every `PATH` directory for each command name.
