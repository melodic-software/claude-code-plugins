---
bump: patch
---

### Fixed

- Retry transient `EAGAIN` when probing the abstract-socket host lock and raise the listener backlog to `min(SOMAXCONN, 128)` so concurrent readers report the lock holder PID reliably instead of `None`.
