---
bump: patch
---

### Changed

- The docs-fetcher agent's fetch script no longer needs Bash 4, so it can run on the Bash 3.2 that macOS ships.
- An empty or damaged fetch time in the organization standards cache now causes a refresh, not an error on every run.
