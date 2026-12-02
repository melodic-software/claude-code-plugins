---
bump: patch
---

### Fixed

- `/source-control:pull-request`, `/source-control:babysit-prs` and the config resolution reference: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.
