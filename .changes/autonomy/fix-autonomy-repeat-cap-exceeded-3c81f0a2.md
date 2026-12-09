---
bump: patch
---

### Fixed

- The runner escalation contract treats a second `cap-exceeded` stop on the same work item, where the runner can see that item's earlier `runner-cap-exceeded` escalation item, as a HIGH cost risk under the guardrail stop rule, so it files human-gated instead of returning to the owning lane; the first stop stays on the owning lane's route.
