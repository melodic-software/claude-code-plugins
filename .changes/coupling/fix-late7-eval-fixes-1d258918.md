---
bump: patch
---

### Fixed

- `/coupling:reduce` no longer applies a smaller change nobody asked for when it turns down a requested abstraction. It proposes the change in the reply and the ledger instead, and no later run applies it before you agree.
