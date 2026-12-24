---
bump: patch
---

### Fixed

- `ratchet.py add` refuses, and `ratchet.py check` fails, a counter whose goal puts a rule at warn severity without a real date in the form `warn until <YYYY-MM-DD>, then error`. A goal that uses "warn" or "warning" in another sense still passes.
