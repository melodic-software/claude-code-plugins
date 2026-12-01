---
bump: minor
---

### Removed

- `/testing:write` Handoff no longer calls the `advisor` tool as a checkpoint for HIGH or CRITICAL suites, and `/testing:plan` no longer points at it. For HIGH-risk or unattended work with written acceptance criteria, the Handoff recommends the blind test author mode, which keeps an independent check. The `verification` level no longer governs `/testing:write`, and the `wr-light-skips-advisor-checkpoint` eval case is removed with the rule it tested.
