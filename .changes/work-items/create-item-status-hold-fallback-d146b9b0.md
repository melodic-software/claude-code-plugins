---
bump: patch
---

### Fixed

- `create-item` on GitHub keeps a status hold when the `Work status` field write fails after the issue is created: it applies the dropped status names as labels and exits `0`, and when that label write also fails it prints the created item and exits `1`, not the retryable `8`, so a retry no longer files a duplicate.
