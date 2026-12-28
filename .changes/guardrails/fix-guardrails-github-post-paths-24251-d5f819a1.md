---
bump: patch
---

### Security

- Scan heredocs for machine-specific paths when unquoted `gh` arguments can
  expand to local files or shell functions can redirect Python errors into a
  GitHub post. (#24251)
