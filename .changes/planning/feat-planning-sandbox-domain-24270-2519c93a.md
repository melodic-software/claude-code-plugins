---
bump: minor
---

### Added

- Shared interviews can serve a live prototype on a dedicated sandbox domain through a separate named Cloudflare tunnel. Quick Tunnels remain the default.

### Fixed

- The live prototype watcher and session restart close a tunnel if its port now serves a session control listener or belongs to the interview.
