---
bump: patch
---

### Fixed

- The `interview-round-header-lines` eval's `no-old-header-lines` grader no longer fails a withheld question's `Withheld:` line, which the skill prescribes: the retired header words now need a non-letter before them, so `Held:` still fails and `Withheld:` passes.
- The `interview-tiny-diff-not-cheap-to-retry` eval's `asks-question-round` grader accepts the skill's titled question form, `Q<N> (<topic>):`.
- The `interview-handoff-small-contract-is-plan` eval's `names-implementation` grader accepts "make the change directly" and "implement straight", the wording `context/handoff.md` uses for a contract that is the plan.
