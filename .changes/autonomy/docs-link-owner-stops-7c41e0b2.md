---
bump: patch
---

### Changed

- The stop rule in `reference/guardrails.md` says that a stop rule recorded by the organization replaces the three built-in reasons, except that a HIGH or CRITICAL security or cost risk always stops for a person. `structural-plan-approval` now follows the stop rule like the other classes, so a plan with a HIGH or CRITICAL security or cost risk also stops for a person. Nothing else changes for an organization that recorded none.
