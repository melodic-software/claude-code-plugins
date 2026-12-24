---
bump: patch
---

### Fixed

- The comment lint reads a trailing PowerShell comment also when the same text appears earlier in a string on that line.
- The comment census no longer counts C and C++ include file names as comments, so totals for files with includes go down.
- The notes for TODO and doc comment findings also print when the path holds a colon.
