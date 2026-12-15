---
bump: patch
---

### Changed

- **`babysit-prs`:** the independent-resolution ledger says what to do with a finding answered `INTENTIONAL`: this dispatch cannot resolve it, so never pass it as `incorrect`, leave the thread unresolved and report it.
