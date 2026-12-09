---
bump: patch
---

### Fixed

- The runner escalation contract routes a `cap-exceeded` stop's `runner-cap-exceeded` item to the lane that owns the work, human-gated only under the guardrail stop rule, as a failed gate already is. `runner-needs-human` stays a kept control that always stops for a person, and the guardrail escalation contract points at the runner escalation leaf for both.
