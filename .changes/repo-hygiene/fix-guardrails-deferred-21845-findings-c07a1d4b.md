---
bump: patch
---

### Fixed

- The shared bash parser bounds its bash re-parse and zsh probe of a rejected
  command by the same timeout as its first parse.
