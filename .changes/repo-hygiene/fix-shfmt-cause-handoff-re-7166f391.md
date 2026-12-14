---
bump: patch
---

### Changed

- The destructive guard's shared shfmt reader waits up to 15 s on Windows (5 s elsewhere), and a refusal for an unescaped `find` group or an unclosed quote now names the usual cause.
