---
bump: minor
---

### Changed

- `/harness-config:audit-instructions` now flags more reasoning-echo directives (I10) in its pre-scan: a `<thinking>` or `<reasoning>` tag, a quoted `reasoning`, `thinking` or `trace` key or a `reasoning` or `thinking` field, private notes or a running log of reasoning, and reasoning verbatim or in full. These shapes come from the refusals page's list of requests that can draw a `reasoning_extraction` refusal.
