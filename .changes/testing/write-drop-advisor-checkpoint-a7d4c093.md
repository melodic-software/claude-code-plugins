---
bump: major
---

### Removed

- **Breaking:** `/testing:write` Handoff no longer calls the `advisor` tool as a checkpoint for HIGH or CRITICAL suites, and `/testing:plan` no longer points at it. A repository that set `verification: standard` or `strict`, or `verification_skills.write`, in `docs/conventions/testing.yaml` to keep that checkpoint now gets no checkpoint from that setting; use the blind test author mode (`/testing:write`, `context/blind-author.md`) for HIGH-risk or unattended work with written acceptance criteria. The `verification` level no longer governs `/testing:write`, and the `wr-light-skips-advisor-checkpoint` eval case is removed with the rule it tested.
