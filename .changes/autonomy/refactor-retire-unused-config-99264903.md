---
bump: major
---

### Removed

- **Breaking:** `/autonomy:setup` no longer wires telemetry, return capture, trigger adapters, routines or routine prerequisite resolution. Their templates, checkers and the generated prerequisite list are gone, because no repository had a binding that used them. The core binding, the guardrail part with `check-security-binding.mjs`, and every contract under `reference/` stay. To bind one of the removed parts, follow its contract by hand.
