---
bump: minor
---

### Changed

- The observer context check (`observer_harness_check`) now follows the zone context-usage publishes. With `observer_context_percents` empty, the new default, it reports each rise of that zone, measured against the auto-compact window, instead of fixed crossings of the full window. A non-empty list is still honored and is compared with the published `used_percentage`. With no fresh context-usage snapshot, no context finding is raised.
- The continuation router (`/session-flow:workflow continue`) follows the Claude Code context docs: within one task with no natural break it lets automatic compaction run, with no command to type; one plan phase into the next, or the start of a long new phase of the same task, routes to `/compact <focus>` restating early constraints; a handoff then `/clear` is kept for work leaving the session and for milestones of multi-session work (interview into design, design into plan, a finished spec or plan into execution).
