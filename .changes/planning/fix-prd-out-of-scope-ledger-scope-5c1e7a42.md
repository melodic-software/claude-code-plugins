---
bump: patch
---

### Fixed

- `/planning:prd` lists creating or appending a `docs/out-of-scope/<concept>.md` file in the consuming repo's rejected-concept ledger among the writes it makes outside the topic's memory slice, and its Non-goals graduation edge now says to record a permanently rejected non-goal there when the repo keeps that ledger.
