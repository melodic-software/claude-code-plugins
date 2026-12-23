---
bump: patch
---

The hop-chain harness reads the Claude account once per generated chain and validates each generated hop once, so `--budget` and `--dry-run` start fewer processes.
