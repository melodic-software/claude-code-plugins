---
bump: patch
---

### Fixed

- `ratchet.py add` refuses, and `ratchet.py check` fails, a counter whose goal puts a rule at warn severity without a real date in the form `warn until <YYYY-MM-DD>, then error`. The message says how to clear it. A goal that counts warnings, findings at a warning level or calls to a warn function still passes.
