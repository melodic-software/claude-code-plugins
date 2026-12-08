---
bump: patch
---

### Fixed

- `/work-items:work-loop` and `/work-items:attend-queue` compute the rate-limit snapshot age with `jq` from the same snapshot copy instead of estimating it.
- `/work-items:work-loop` reads the clock with `date -u` at each cycle start for the ages it judges, and again before it writes `heartbeat_at`, `paused_until` or an escalation record's `written_at`.
