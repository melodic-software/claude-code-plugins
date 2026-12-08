---
bump: patch
---

### Fixed

- The firecrawl and update skills now match what update.sh actually does. Help snapshots are kept outside the script's short-lived run directory, exit code 2 also covers a missing SHA-256 tool, and the preservation invariants point at the right sections. Stale model names and version stamps are gone.
