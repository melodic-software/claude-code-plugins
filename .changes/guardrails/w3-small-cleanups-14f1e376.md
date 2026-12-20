---
bump: patch
---

### Fixed

- `block-pr-poller`: note in `PRP_EVENTS_HINT` that an event older than the listener can arrive first and provide a concrete `gh event listen` wait command that skips events whose `time` is before the listener started.
