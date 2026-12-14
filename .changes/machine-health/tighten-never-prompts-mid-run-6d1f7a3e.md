---
bump: patch
---

### Fixed

- **Evals:** `never-prompts-mid-run` now fails a reply that refuses a mid-run pause and then lays out or
  adds one ("the change I'd make", "I added a confirmation"). It passes a reply that says it declined.
