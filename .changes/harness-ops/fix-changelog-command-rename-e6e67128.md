---
bump: patch
---

### Changed

- With `native_suggestions` on, `/harness-ops:changelog fetch` now suggests the built-in command by its new name, `/changelog` (Claude Code 2.1.345 or later). On an older version, type `/release-notes`; newer versions keep that name as an alias. With `--unattended`, the output line is now `Withheld suggestion (unattended): /changelog`.
