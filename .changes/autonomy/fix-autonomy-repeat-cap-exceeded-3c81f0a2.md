---
bump: patch
---

### Fixed

- The runner escalation contract treats a second or later `cap-exceeded` stop on the same work item, where the runner can see that item's earlier `runner-cap-exceeded` escalation item, as a HIGH cost risk under the guardrail stop rule, so it files human-gated on the owning lane's route; the first stop files there without the gate.
