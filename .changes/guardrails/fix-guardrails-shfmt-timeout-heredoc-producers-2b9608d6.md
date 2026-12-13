---
bump: patch
---

### Fixed

- The shared bash parser runs a shfmt found only in ~/.local/bin under its
  timeout, instead of reporting a failed timeout call as a parse error.
- The body-format guard judges a here-doc that any command, not only a bare
  `cat`, pipes into `gh pr create`, `gh pr edit` or `gh issue create`.
