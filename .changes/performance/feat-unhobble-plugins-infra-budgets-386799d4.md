---
bump: patch
---

### Fixed

- `/performance:go-faster` passes `model: opus` to `go-faster-sweeper` when the session runs on a weaker model, since the sweeper reads untrusted text.
