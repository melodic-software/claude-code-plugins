---
bump: patch
---

### Fixed

- `ratchet.py` accepts four kinds of goal that it took for a rule at warn: calls to a `warn!` macro, a hook that decides to warn, a warn verdict or outcome, and log lines at warn level with free text such as "pending" after the goal.
