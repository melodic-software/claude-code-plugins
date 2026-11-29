---
bump: patch
---

### Fixed

- Friction mining: a tool call the session-flow observer refused is keyed `denied/observer` instead of `denied/rule`, and `/session-flow:audit-friction` names its cause `observer` instead of `rule-unmatched`.
- Friction mining: a reply that says nothing is waiting on the person ("Nothing is waiting on you") no longer counts as a hand-off.
- The collector's digest changes with this release, so the next collect re-reads every transcript once.
