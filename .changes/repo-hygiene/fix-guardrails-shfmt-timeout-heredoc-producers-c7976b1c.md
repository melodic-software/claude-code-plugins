---
bump: patch
---

### Fixed

- The shared bash parser runs a shfmt found only in ~/.local/bin under its
  timeout, instead of reporting a failed timeout call as a parse error.
