---
bump: patch
---

### Fixed

- Session checks now stop at the timeout even if another service keeps streaming data on the port.
- Resuming a shared interview keeps a live prototype running during a brief sandbox token rewrite. Repeated read failures still close the tunnel, and configuration conflicts close it immediately.
