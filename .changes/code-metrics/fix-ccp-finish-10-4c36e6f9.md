---
bump: patch
---

### Changed

- The suppression scanner ends a line only at LF, CRLF or CR, so a form feed or a Unicode line separator in a file no longer shifts the reported line numbers, with or without `--diff`. The settings reader no longer ends a YAML line at a Unicode line separator, so text after one inside a comment stays a comment.
