---
bump: patch
---

### Fixed

- `/planning:interview`: a user who arrives mid-flow, unsure what stage the work is in, is pointed to `/session-flow:workflow` from the hub's Action Router instead of a guessed pipeline step; the route lived only in `context/handoff.md`, which loads at the stop boundary. `context/lightning.md` is now read whenever `question_detail` resolves to `lightning`, the `interview_style: lightning` alias included, not only on the `lightning` argument.
