---
bump: patch
---

### Changed

- The suppression scanner counts lines the way git does, so a form feed or a Unicode line separator in a file no longer shifts the reported line numbers, with or without `--diff`.
