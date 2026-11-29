---
bump: patch
---

### Fixed

- `pr-dispatch-feedback.yml`'s stale-stop sweep (`sweepStale`) no longer leaves an `address-feedback` failing status for good once one run of the activity started after it. A run that finished without clearing the stop, such as a `dispatcher-stale` run that ran no model, no longer counts: the sweep skips the head only while a run since the stop is still going, or once `SWEEP_HEAD_CAP` (3) have finished since it and left it. A `feedback-already-addressed` stop written by a round selected before pr-verify passed the head is now cleared by the next sweep, as its route says.
