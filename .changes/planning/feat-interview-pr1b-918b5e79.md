---
bump: patch
---

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full. `/planning:interview` now cites the async-round-presentation contract for this rule instead of opting out of it.
