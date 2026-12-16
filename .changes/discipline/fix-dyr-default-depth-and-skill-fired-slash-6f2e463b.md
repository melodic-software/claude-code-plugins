---
bump: patch
---

### Changed

- `/discipline:do-your-research` takes the fan-out tier on a "fact-check everything" or "verify every claim" request that covers several load-bearing claims, however short the session; without a `tiered` or `full` argument, a session with one claim, or a single fact-check, stays inline. The `dyr-cross-repo-recommendations` eval case is slash-invoked and has no `skill-fired` grader, since a slash command makes no Skill call.
- Under `verification: light` or `off`, a `tiered` or `full` run of `/discipline:do-your-research` still builds its inventory and ledger and marks each item it would have dispatched `verification: skipped (<level>)`, and the skill description leads with fact-checking claims and says to load it before answering any fact-check of earlier claims, so a "fact-check that" request loads it.
