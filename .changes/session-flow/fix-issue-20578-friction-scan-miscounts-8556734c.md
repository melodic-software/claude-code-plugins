---
bump: patch
---

### Fixed

- audit-sessions friction scan: approve replies, polling, hand-offs and interrupts are counted more precisely. A short `OK ...?` question is no longer an approve reply; `while read` loops no longer count as polling; "Nothing else is waiting on you" and "Nothing needs your action" are no longer hand-offs. An interrupt marker in a subagent transcript now records `subagent-stop` instead of `interrupt`, and a `system` `agents_killed` record records `interrupt`. Trend baseline shift: `polling_calls` and `interrupt` counts drop for sessions with `while read` loops or subagent stops, so compare them against earlier audits with care.
