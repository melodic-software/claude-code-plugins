---
bump: patch
---

### Fixed

- With auto-send on, the observer no longer makes its own check stale by starting an observer turn while that check runs. A harness finding found while the session is idle, and deferred findings at a turn's end, now wait for the check in flight or about to start. They then go with that check's finding in one observer turn, which does not count against `observer_followup_turns`.
- A check reply that arrives after the next turn started still clears the finding it was asked about when that finding is still shown, and the ledger records it as resolved.
- A finding from a check whose reply arrived after the next turn started is no longer dropped. The next check is shown it and reports it again only if it still holds, and that check's usage row carries `carried: true`.
