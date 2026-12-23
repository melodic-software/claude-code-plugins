---
bump: minor
---

### Removed

- `/planning:plan` no longer opens a multi-phase plan's execution shape with a table of gates, shared state, disjoint streams and worker count. The rule to split a shared file, table or config key before making phases wait on each other is now part of the file-overlap step.
