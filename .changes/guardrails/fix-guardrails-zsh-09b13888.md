---
bump: patch
---

### Fixed

- The guards judge a Bash tool command that is valid zsh but not bash, such as `for d in *(/)` or `echo ${(f)x}`, when they know every part of it. Such a command was always refused as unparsable. Other zsh syntax is still refused, and the message names the part.
