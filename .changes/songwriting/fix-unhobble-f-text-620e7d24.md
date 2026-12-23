---
bump: minor
---

### Changed

- `object-writing generate`: the agent file sets the model and effort. The skill asks before changing them and says when a subagent-model setting overrides them, instead of fetching docs and asking for a fleet level on every run.
- `co-write`: the brainstorm output format is stated once, in the template, and a section brainstorm now loads it.
