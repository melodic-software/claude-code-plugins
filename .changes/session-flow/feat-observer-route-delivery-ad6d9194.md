---
bump: minor
---

### Changed

- With auto-send on, an observer finding found while the session is idle starts an observer turn only when its route is `now`. A `next` finding at idle, a `digest` finding at any time, and a `now` finding past `observer_followup_turns` or while an observer prompt waits are queued instead. A `request`, `skill` or `improvement` finding with no urgency line takes its `next` ceiling, so at idle it is queued rather than starting a turn.
- Queued findings wait in the observer's memory, not in the session, and the next main turn delivers them at its start in one append: the full note for each `now` and `next` finding, then one numbered digest block for the `digest` ones under a fixed lead that asks for no stop or reply. Nothing is appended to the session while it is idle, so `/observer off`, a pause, `/clear` or the end of the session drops what is queued instead of leaving it for a later turn.
- A batch held by `observer_defer_kinds` goes out at the turn's end only when it holds a `now` finding, and is queued otherwise. A held batch with a `now` finding is queued while an observer prompt waits, and after an observer turn it takes a counted follow-up turn only under `observer_followup_turns`.

### Added

- `auto_sent` usage rows carry the delivered finding's `route`, and a turn-start delivery of the queue adds `queued`, `digest` and `oldestMs`. A dropped queue writes one `queue_dropped` row with its `reason` (`off`, `paused`, `session-change` or `session-end`) and counts.
