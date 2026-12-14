---
bump: patch
---

### Fixed

- **Evals: three interview cases get room to finish.** `interview-adr-handoff-auto` and `interview-adr-handoff-off` move to `max_turns: 30`, and `interview-coverage-unattended-unexamined` to `max_turns: 45`, so a run that needs more turns than the old cap of 20 is scored instead of erroring.
