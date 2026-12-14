---
bump: minor
---

### Changed

- With `observer_harness_check` on, the hook-latency, cache-miss, slow-tool, loop, rate-limit and context findings go to the band, the ledger and the usage rows only: they start no observer turn and are never sent to the agent, whatever `observer_auto_send` says. Collision findings keep their delivery.
- A context reading at or past the heavy edge (the context-usage snapshot's `bands.moderate_max_used_percentage`, else 75%) is sent to the agent once per upward crossing as a `next` note: appended mid-turn, or queued for the next main turn's start while idle, never starting a turn. Its lead is fixed, asks for no stop or reply, and does not follow `observer_auto_note`. A reading below the edge, as after compaction, arms the next crossing, and the crossing counts in zone mode too, so a 1M window that reaches the heavy zone through its token band at 50% still reports the 75% crossing.
- Harness findings read in plain words on the band, with each rule's setting trailing as `(setting: <key>)`. A rate-limit finding reads like "Seven-day usage limit 92% used; resets Thu, 7:00 PM EST", the reset in the host's local time and clock format, with a 24-hour UTC-offset clock where `Intl` is missing.
- A context finding's fix asks to make sure decisions and pending questions are in a durable file, then leaves the compact, clear or hand-off choice to `/session-flow:workflow` at the next natural break.

### Added

- The context usage row of a heavy-edge crossing carries `heavy: true`, and a resumed session reads it back so it does not send the crossing again. A reading that falls below the edge writes a `heavy: false` context row, uncounted as a finding, so a resumed session still sends the next crossing.
