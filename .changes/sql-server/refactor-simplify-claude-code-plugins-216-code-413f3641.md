---
bump: patch
---

### Changed

- Lex each write statement and each trigger or procedure definition fewer times during checks, and share the write, audit and catalog-row code that was kept in several copies. What the tools accept, send and return is unchanged.
