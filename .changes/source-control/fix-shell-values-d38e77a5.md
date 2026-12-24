---
bump: patch
---

### Fixed

- A command that sets a variable itself and then uses it is read in run order, so a delete of a folder the same command made is judged by its real path instead of being refused as unknown. Subshells, `if`, loops, functions and here-documents no longer end the reading. (#23894)
