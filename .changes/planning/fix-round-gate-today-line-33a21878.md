---
bump: patch
---

### Fixed

- The round gate `check-round-codes.sh` now prints `missing=<question line>:today` when a `My recommendation:` question has a `Context:` block with no line saying what exists today, so a decision question that hides the gap fails before the round goes out.
