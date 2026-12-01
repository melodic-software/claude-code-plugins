---
bump: patch
---

### Fixed

- `tidy` waits for a PR's checks through `/source-control:pull-request monitor`, or a background poll of `gh pr checks` at 90 s or longer, instead of `gh pr checks --watch`, which blocks the foreground.
