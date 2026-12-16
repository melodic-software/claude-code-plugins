---
bump: minor
---

### Changed

- `/harness-config:audit-instructions` now flags more reasoning-echo directives (I10) in its pre-scan: a `<thinking>` or `<reasoning>` tag, a `reasoning` or `thinking` field in JSON or tool input, private notes or a running log of reasoning, and reasoning verbatim or in full. These are the other shapes that the refusals page says can draw a `reasoning_extraction` refusal.
