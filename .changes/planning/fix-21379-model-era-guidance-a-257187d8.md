---
bump: patch
---

### Fixed

- `/planning:plan` no longer writes a plan checklist file; the section is now "Design defaults against the plan".
- Every `plan-panel` stage runs as the new `planning:panel-worker` agent, which holds Read, Grep and Glob only, so the panel is read-only by its tools rather than by prompt text.
