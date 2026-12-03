# Consumers and launch surfaces: notes

**Known gap: the self-paced shape is version-conditional off the first-party API.** We record a lane
launched on Microsoft Foundry, Amazon Bedrock, Google Cloud's Agent Platform, or Claude Platform on
AWS, or with feature-flag fetching turned off, as having the self-paced shape only on a Claude Code
version at or above the floor the scheduled-tasks page names for those providers; below that floor
it runs without it. Pointer: for the provider and version conditions on a dynamic `/loop`, see
[Let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval)
and the `ScheduleWakeup` row of the [Tools reference](https://code.claude.com/docs/en/tools-reference).
A lane launched below the floor keeps the loop but loses both properties
[consumers-table.md](consumers-table.md)'s self-paced rule depends on: idle backoff cannot lengthen the
wake, and the lane cannot end itself, so a **drain** lane there deadlocks on the first unanswered
escalation exactly as [invariants-pacing.md](invariants-pacing.md)'s terminal state exists to prevent, and runs until stopped by hand or until
[invariants-pacing.md](invariants-pacing.md)'s `/loop` expiry (30 days for a loop created on 2.1.330 or later, 7 days for an older one). No
lane detects the provider or the version today, so this is recorded as a known gap rather than left
as an unstated assumption, on the model [rate-limits-binding-identity.md](rate-limits-binding-identity.md) uses for the single-account assumption.
