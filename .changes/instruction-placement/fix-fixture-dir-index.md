---
bump: patch
---

### Fixed

- The rules index and rule discovery skip a singular `fixture/` directory as they skip `evals/fixtures/` and `tests/fixtures/`, so an eval task fixture's `AGENTS.md` no longer lands in the index.
