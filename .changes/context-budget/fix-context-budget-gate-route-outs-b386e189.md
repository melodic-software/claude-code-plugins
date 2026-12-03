---
bump: patch
---

### Fixed

- gate the user-only route-outs on native_suggestions

  The audit's Scope boundary and report Routes named /skill-doctor,
  /doctor and /context with no native_suggestions gate, so off still
  named them. Both now follow the Boundary sections' rule, and the au-*
  native_suggestions graders match any mention again.
