---
bump: patch
---

### Fixed

- An observer receipt (a finding auto-send has sent or queued) now offers `9` Dismiss beside `6` Not relevant and `8` Details. Dismiss clears the receipt, records `dismissed` and appends a `Dismissed` ledger line without adding the finding to the not-relevant list, so a still-relevant warning such as a context crossing can be cleared without marking it not relevant; a context, usage-limit, loop or collision finding shows again the next time its check reports it.
