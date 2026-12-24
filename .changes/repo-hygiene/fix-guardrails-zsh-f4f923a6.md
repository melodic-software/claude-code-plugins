---
bump: patch
---

### Fixed

- The Bash command hooks judge a command that is valid zsh but not bash when they know every part of it. Such a command was always refused as unparsable. Other zsh syntax is still refused.
