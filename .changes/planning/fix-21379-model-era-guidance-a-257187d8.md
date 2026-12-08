---
bump: patch
---

### Fixed

- Every `plan-panel` stage runs as the new `planning:panel-worker` agent, which holds Read, Grep and Glob only, so the panel is read-only by its tools rather than by prompt text.
