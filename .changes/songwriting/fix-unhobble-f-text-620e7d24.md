---
bump: minor
---

### Changed

- The craft skills apply the response filter's boxes that fit and show the artifacts, instead of naming every box as passed, failed or skipped. `revise audit` still gives a verdict per box.
- `object-writing generate`: the agent file sets the model and effort; the skill asks before raising them and says when a subagent-model setting overrides them.
- `co-write`: the brainstorm output format is stated once, in the template, and a section brainstorm now loads it.
