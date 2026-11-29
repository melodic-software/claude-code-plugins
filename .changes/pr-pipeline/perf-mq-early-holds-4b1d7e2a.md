---
bump: patch
---

### Changed

- The merge queue's early hold step in Select Tests also fails a queued pull request whose newest lanes App pin names another head, with ci-status's pin-hold text, so the group fails before its lanes run instead of at the end. It reads the pull request's comments and reviews and the pin's edit time, and leaves the pin to ci-status when a read fails, when any person approved the queued head (ci-status lifts the hold only for a trusted one), or when the base commit's `merge-holds.mjs` has no `queuedPinHold`. ci-status still judges the pin, and every other hold, at the end of the run.
