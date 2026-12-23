---
bump: major
---

### Removed

- **BREAKING: the `map-events` skill of the `architecture` plugin is gone**, with its collect and render scripts and the `events` view of `build-view.mjs`. It read one shape only, MassTransit calls in tracked C#. To name who publishes and who consumes a message, ask in plain words and ask for the file and line of each. An `events.json` or `events.md` you already committed is not touched, and the other `map-*` skills still do not read it as a source. To keep the skill, copy `skills/map-events/` from the last 7.x version of this plugin.

### Changed

- `/architecture:map-flow` labels a `Publish` or `Send` arrow `handoff` and no longer names a skill there. The record is unchanged.
