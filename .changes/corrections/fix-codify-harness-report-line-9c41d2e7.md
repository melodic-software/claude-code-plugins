---
bump: patch
---

### Fixed

- `/corrections:codify` proposals for a custom rule now name its test harness in one fixed line, `Harness: <API> in <source> (valid: <n>, invalid: <m>)`, by the test class or function the harness provides rather than the command that runs it.
