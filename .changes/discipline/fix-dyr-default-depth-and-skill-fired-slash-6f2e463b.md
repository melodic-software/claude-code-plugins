---
bump: patch
---

### Changed

- `/discipline:do-your-research` takes the fan-out tier on a "fact-check everything" or "verify every claim" request however short the session; only a single fact-check or a short session without such a request stays inline. The `dyr-cross-repo-recommendations` eval case is slash-invoked, and its `skill-fired` grader reads the skill from the trace's init line, since a slash command makes no Skill call.
