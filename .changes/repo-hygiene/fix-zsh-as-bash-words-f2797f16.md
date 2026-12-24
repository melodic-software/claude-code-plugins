---
bump: patch
---

### Fixed

- The shared command reader judges zsh syntax by the words zsh makes of it, and shows the guards the words of a split variable, an array, `$@` or `eval`.
